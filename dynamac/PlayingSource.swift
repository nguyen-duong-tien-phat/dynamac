import Foundation

/// Runs the helper that reads what is playing on the Mac, and restarts it when it dies.
///
/// macOS only answers Apple-signed processes, so the helper is our library loaded into the system's perl.
/// See PlayingHelper.m.
final class PlayingSource {
    enum Event {
        case message(PlayingMessage)
        /// The helper keeps failing, most likely because macOS changed.
        case unavailable
    }

    var onEvent: (Event) -> Void = { _ in }

    private let executable: URL
    private let arguments: [String]
    private let firstRetryDelay: TimeInterval
    private var process: Process?
    private var input: FileHandle?
    private var startedAt = Date.distantPast
    private var failures = 0
    private var retry: Task<Void, Never>?

    private static let perlLoader = """
        use DynaLoader; \
        my $library = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error(); \
        DynaLoader::dl_install_xsub('main::run', DynaLoader::dl_find_symbol($library, 'dynamac_run')); \
        main::run();
        """

    init(executable: URL = URL(filePath: "/usr/bin/perl"), arguments: [String]? = nil,
         firstRetryDelay: TimeInterval = 1) {
        self.executable = executable
        self.arguments = arguments
            ?? ["-e", Self.perlLoader, Bundle.main.bundlePath + "/Contents/Frameworks/libPlayingHelper.dylib"]
        self.firstRetryDelay = firstRetryDelay
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    var processIdentifier: Int32? { process?.processIdentifier }

    func start() {
        guard process == nil else { return }
        retry?.cancel()

        let process = Process()
        let output = Pipe(), input = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = [:] // PERL5OPT and friends could load other code.
        process.standardOutput = output
        process.standardInput = input
        // A dead helper must cause an error on write, not kill the app with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        var buffer = LineBuffer()
        output.fileHandleForReading.readabilityHandler = { [weak self, weak process] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            let messages = buffer.append(data).compactMap(PlayingMessage.init)
            guard !messages.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self, let process, self.process === process else { return }
                messages.forEach { self.onEvent(.message($0)) }
            }
        }
        process.terminationHandler = { [weak self] process in
            DispatchQueue.main.async { self?.ended(process) }
        }

        self.process = process
        self.input = input.fileHandleForWriting
        startedAt = .now
        do {
            try process.run()
        } catch {
            ended(process)
        }
    }

    func stop() {
        retry?.cancel()
        failures = 0
        // The helper leaves by itself when its input closes; terminate covers one that hangs.
        try? input?.close()
        input = nil
        if let process, process.isRunning { process.terminate() }
        process = nil
    }

    func send(_ command: String) {
        try? input?.write(contentsOf: Data((command + "\n").utf8))
    }

    private func ended(_ ended: Process) {
        guard ended === process else { return } // Stopped on purpose.
        process = nil
        input = nil
        onEvent(.message(.nothing))

        failures = Date.now.timeIntervalSince(startedAt) > 60 ? 1 : failures + 1
        if failures >= 3 { onEvent(.unavailable) }
        let delay = min(60, firstRetryDelay * pow(2, Double(failures - 1)))
        retry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.start()
        }
    }
}
