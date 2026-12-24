import AppKit
import AudioToolbox
import CoreAudio

/// The volume or brightness after a key was pressed.
nonisolated struct LevelChange: Equatable, Sendable {
    enum Kind: Sendable { case volume, brightness }

    let kind: Kind
    /// 0 to 1. Muted counts as 0.
    let value: Double

    /// The next of 16 steps, or of 64 with `fine`, as macOS counts them.
    static func step(from value: Double, up: Bool, fine: Bool) -> Double {
        let steps = fine ? 64.0 : 16.0
        return min(1, max(0, ((value * steps).rounded() + (up ? 1 : -1)) / steps))
    }
}

/// What changes the volume and brightness. SystemLevels is the real one.
protocol LevelSource {
    /// Nil when this Mac cannot do it, such as the volume of an HDMI display. macOS then gets the key.
    func change(_ key: MediaKey, fine: Bool) -> LevelChange?
}

/// Volume and brightness keys, shown in the Island in place of macOS's own display.
@Observable
final class Levels {
    private static let enabledKey = "showLevels"

    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            apply()
        }
    }

    /// Accessibility, which `Notices` watches. macOS lets no app hold back a key without it.
    @ObservationIgnored var isAllowed = false {
        didSet { if isAllowed != oldValue { apply() } }
    }
    @ObservationIgnored var onChange: (LevelChange) -> Void = { _ in }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let keys: any MediaKeySource
    @ObservationIgnored private let source: any LevelSource
    @ObservationIgnored private var held: Set<MediaKey> = []

    init(defaults: UserDefaults = .standard, keys: any MediaKeySource = MediaKeyTap(),
         source: any LevelSource = SystemLevels()) {
        self.defaults = defaults
        self.keys = keys
        self.source = source
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    private func apply() {
        held = []
        guard isEnabled, isAllowed else { return keys.stop() }
        keys.start { [weak self] in self?.handle($0) ?? false }
    }

    private func handle(_ press: MediaKey.Press) -> Bool {
        // The release of a key goes where its press went.
        guard press.isDown else { return held.remove(press.key) != nil }
        if press.key == .mute, press.isRepeat { return held.contains(.mute) }
        guard let level = source.change(press.key, fine: press.isFine) else {
            held.remove(press.key)
            return false
        }
        held.insert(press.key)
        onChange(level)
        return true
    }
}

struct SystemLevels: LevelSource {
    func change(_ key: MediaKey, fine: Bool) -> LevelChange? {
        switch key {
        case .volumeUp, .volumeDown: changeVolume(up: key == .volumeUp, fine: fine)
        case .mute: toggleMute()
        case .brightnessUp, .brightnessDown: changeBrightness(up: key == .brightnessUp, fine: fine)
        }
    }

    // MARK: Volume

    private static let volume = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let mute = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute, mScope: kAudioObjectPropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain)
    private static let output = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    private func changeVolume(up: Bool, fine: Bool) -> LevelChange? {
        guard let device = outputDevice, let old = read(Self.volume, of: device, as: Float32(0)) else { return nil }
        let new = LevelChange.step(from: Double(old), up: up, fine: fine)
        guard write(Self.volume, of: device, Float32(new)) else { return nil }
        if read(Self.mute, of: device, as: UInt32(0)) == 1 { _ = write(Self.mute, of: device, UInt32(0)) }
        return LevelChange(kind: .volume, value: new)
    }

    private func toggleMute() -> LevelChange? {
        guard let device = outputDevice, let muted = read(Self.mute, of: device, as: UInt32(0)),
              write(Self.mute, of: device, UInt32(muted == 0 ? 1 : 0)) else { return nil }
        return LevelChange(kind: .volume,
                     value: muted == 0 ? 0 : Double(read(Self.volume, of: device, as: Float32(0)) ?? 1))
    }

    private var outputDevice: AudioObjectID? {
        read(Self.output, of: AudioObjectID(kAudioObjectSystemObject), as: AudioObjectID(0))
            .flatMap { $0 == kAudioObjectUnknown ? nil : $0 }
    }

    private func read<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, of object: AudioObjectID,
                                          as empty: T) -> T? {
        var address = address, value = empty, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func write<T: BitwiseCopyable>(_ address: AudioObjectPropertyAddress, of object: AudioObjectID,
                                           _ value: T) -> Bool {
        var address = address, value = value, settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(object, &address, &settable) == noErr && settable.boolValue
            && AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    // MARK: Brightness

    /// macOS has no public way to set the brightness. Without these functions the keys go to macOS.
    private struct DisplayServices {
        typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
        typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
        let canChange: CanChange, get: Get, set: Set

        init?() {
            guard let library = dlopen(
                "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
                let canChange = dlsym(library, "DisplayServicesCanChangeBrightness"),
                let get = dlsym(library, "DisplayServicesGetBrightness"),
                let set = dlsym(library, "DisplayServicesSetBrightness") else { return nil }
            self.canChange = unsafeBitCast(canChange, to: CanChange.self)
            self.get = unsafeBitCast(get, to: Get.self)
            self.set = unsafeBitCast(set, to: Set.self)
        }
    }

    private static let displays = DisplayServices()

    /// The built-in display, or an Apple one. Others only listen to their own buttons.
    private func changeBrightness(up: Bool, fine: Bool) -> LevelChange? {
        guard let services = Self.displays else { return nil }
        let screens = NSScreen.screens.sorted { a, _ in NSMouseInRect(NSEvent.mouseLocation, a.frame, false) }
        let ids = screens.compactMap {
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        }
        var old: Float = 0
        guard let id = ids.first(where: services.canChange), services.get(id, &old) == 0 else { return nil }
        let new = LevelChange.step(from: Double(old), up: up, fine: fine)
        return services.set(id, Float(new)) == 0 ? LevelChange(kind: .brightness, value: new) : nil
    }
}
