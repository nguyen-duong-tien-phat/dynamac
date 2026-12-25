import AppKit
import Security

/// Fetches a new version from GitHub and puts it in place of this one when the app quits or the user restarts it.
/// Never by itself while the app runs: a restart empties the Shelf and the clipboard history.
@Observable
final class Updater {
    enum State: Equatable {
        case idle, checking, upToDate, failed
        case downloading(String)
        case ready(String)
        /// There is one, but this copy cannot replace itself: it is on a disk image, or in a folder of someone else.
        case manual(String)
    }

    static let releases = URL(string: "https://github.com/nguyen-duong-tien-phat/dynamac/releases")!
    private static let automaticKey = "updatesAutomatically"

    private(set) var state = State.idle
    var isAutomatic: Bool {
        didSet {
            defaults.set(isAutomatic, forKey: Self.automaticKey)
            if !isAutomatic { discard() }
            start()
        }
    }

    @ObservationIgnored var onReady: (Notice) -> Void = { _ in }
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var schedule: Task<Void, Never>?
    /// The checked copy that waits to be installed.
    @ObservationIgnored private var staged: URL?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isAutomatic = defaults.object(forKey: Self.automaticKey) as? Bool ?? true
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    /// Checks now and once a day, or sooner after a failure such as no connection.
    func start() {
        schedule?.cancel()
        schedule = nil
        guard isAutomatic, Update.ownRequirement != nil else { return }
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                let failed = self?.state == .failed
                try? await Task.sleep(for: .seconds(failed ? 3600 : 86400))
            }
        }
    }

    func check() async {
        switch state {
        case .checking, .downloading: return
        default: break
        }
        let before = state
        state = .checking
        do {
            let latest = try await Update.latestVersion()
            if case .ready(let version) = before, !Update.isNewer(latest, than: version) {
                state = before
                return
            }
            guard Update.isNewer(latest, than: Update.ownVersion) else {
                state = .upToDate
                return
            }
            let app = Bundle.main.bundleURL
            guard let requirement = Update.ownRequirement,
                  FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
                state = .manual(latest)
                return
            }
            state = .downloading(latest)
            let copy = try await Update.fetch(latest, toReplace: app, requirement: requirement)
            // Turned off while it was on its way.
            guard state == .downloading(latest) else { return Update.remove(copy) }
            discard()
            staged = copy
            state = .ready(latest)
            onReady(Self.notice(latest))
        } catch {
            state = staged == nil ? .failed : before
        }
    }

    /// True once the new version is in place.
    @discardableResult
    func install() -> Bool {
        guard let staged, let requirement = Update.ownRequirement else { return false }
        self.staged = nil
        defer { Update.remove(staged) }
        do {
            // Again, as it may have waited for days.
            try Update.verify(staged, requirement: requirement)
            _ = try FileManager.default.replaceItemAt(Bundle.main.bundleURL, withItemAt: staged, options: .usingNewMetadataOnly)
            return true
        } catch {
            state = .failed
            return false
        }
    }

    func restart() {
        guard install() else { return }
        let opener = Process()
        opener.executableURL = URL(filePath: "/bin/sh")
        // Opened any earlier, macOS would only bring this process to the front.
        opener.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; open \"$2\"", "sh",
                            "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath]
        try? opener.run()
        NSApplication.shared.terminate(nil)
    }

    private func discard() {
        staged.map(Update.remove)
        staged = nil
        state = .idle
    }

    /// Real notifications count up from 1, the sample is 0.
    static let noticeID = -1

    private static func notice(_ version: String) -> Notice {
        Notice(id: noticeID, content: Notice.Content(
            app: "Dynamac", bundleID: Bundle.main.bundleIdentifier, title: "Version \(version) is ready",
            body: "It installs when you quit. Click to restart now, which empties the Shelf and the clipboard history."))
    }
}

/// The steps of an update.
nonisolated enum Update {
    enum Failure: Error { case badAnswer, tool(String), signature(OSStatus), notNewer }

    static var ownVersion: String { version(of: Bundle.main.bundleURL) ?? "" }

    /// What this app's signature demands of any other version: the same bundle identifier and the same certificate.
    /// Nil for a build without a certificate, which nothing else could satisfy.
    static let ownRequirement: SecRequirement? = {
        var code: SecCode?, file: SecStaticCode?, requirement: SecRequirement?, text: CFString?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopyDesignatedRequirement(file, [], &requirement) == errSecSuccess, let requirement,
              SecRequirementCopyString(requirement, [], &text) == errSecSuccess,
              (text as String?)?.contains("certificate leaf") == true else { return nil }
        return requirement
    }()

    static func isNewer(_ version: String, than other: String) -> Bool {
        isVersion(version) && version.compare(other, options: .numeric) == .orderedDescending
    }

    /// The version becomes part of a link, so nothing but numbers and dots.
    static func isVersion(_ text: String) -> Bool {
        text.wholeMatch(of: /[0-9]{1,4}(\.[0-9]{1,4}){1,2}/) != nil
    }

    static func latestVersion() async throws -> String {
        struct Release: Decodable { let tag_name: String }
        let url = URL(string: "https://api.github.com/repos/nguyen-duong-tien-phat/dynamac/releases/latest")!
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badAnswer }
        let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
        let version = String(tag.trimmingPrefix("v"))
        guard isVersion(version) else { throw Failure.badAnswer }
        return version
    }

    /// Downloads a version and returns a checked copy of its app, on the same disk as the one it will replace.
    static func fetch(_ version: String, toReplace app: URL, requirement: SecRequirement) async throws -> URL {
        let link = URL(string: "https://github.com/nguyen-duong-tien-phat/dynamac/releases/download/v\(version)/Dynamac.dmg")!
        let (image, response) = try await URLSession(configuration: .ephemeral).download(from: link)
        defer { try? FileManager.default.removeItem(at: image) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badAnswer }
        return try await Task.detached {
            let folder = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                     appropriateFor: app, create: true)
            do {
                let disk = folder.appending(path: "disk"), copy = folder.appending(path: "Dynamac.app")
                try FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
                try run("/usr/bin/hdiutil", "attach", image.path, "-quiet", "-nobrowse", "-readonly", "-noautoopen",
                        "-mountpoint", disk.path)
                defer { try? run("/usr/bin/hdiutil", "detach", disk.path, "-quiet", "-force") }
                try FileManager.default.copyItem(at: disk.appending(path: "Dynamac.app"), to: copy)
                try verify(copy, requirement: requirement)
                // An older version has a good signature too.
                guard self.version(of: copy) == version else { throw Failure.notNewer }
                return copy
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }
        }.value
    }

    /// Everything in the app must be as it was signed, by the certificate that signed this app.
    static func verify(_ app: URL, requirement: SecRequirement) throws {
        var file: SecStaticCode?
        var status = SecStaticCodeCreateWithPath(app as CFURL, [], &file)
        if let file {
            status = SecStaticCodeCheckValidity(file, SecCSFlags(rawValue: kSecCSCheckAllArchitectures
                | kSecCSCheckNestedCode | kSecCSStrictValidate), requirement)
        }
        guard status == errSecSuccess, file != nil else { throw Failure.signature(status) }
    }

    /// The folder made for it goes too.
    static func remove(_ copy: URL) {
        try? FileManager.default.removeItem(at: copy.deletingLastPathComponent())
    }

    private static func version(of app: URL) -> String? {
        // Not through Bundle, which remembers what it read before.
        NSDictionary(contentsOf: app.appending(path: "Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    private static func run(_ tool: String, _ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.tool(tool) }
    }
}
