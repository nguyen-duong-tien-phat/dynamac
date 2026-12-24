import AppKit

/// A volume or brightness key.
nonisolated enum MediaKey: Int, Sendable {
    // The numbers are NX_KEYTYPE_* in IOKit's ev_keymap.h.
    case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7

    struct Press: Equatable, Sendable {
        let key: MediaKey
        let isDown: Bool
        var isRepeat = false
        /// Option and Shift: a quarter of a step.
        var isFine = false
    }

    /// Nil for every other key, and for the combinations that mean something else to macOS.
    static func press(subtype: Int, data: Int, modifiers: NSEvent.ModifierFlags) -> Press? {
        guard subtype == 8, let key = MediaKey(rawValue: data >> 16 & 0xFFFF) else { return nil }
        let held = modifiers.intersection([.option, .shift, .command, .control])
        guard held.isEmpty || held == .shift || held == [.option, .shift] else { return nil }
        return Press(key: key, isDown: data >> 8 & 0xFF == 0xA, isRepeat: data & 1 == 1, isFine: held.contains(.option))
    }
}

/// Where volume and brightness keys come from. MediaKeyTap is the real one.
protocol MediaKeySource: AnyObject {
    /// `onPress` returns true to keep the key from macOS, which then neither acts on it nor shows its own display.
    func start(_ onPress: @escaping (MediaKey.Press) -> Bool)
    func stop()
}

/// Sees the special keys before macOS does. It asks for that kind of event only, so it never sees what is typed.
final class MediaKeyTap: MediaKeySource {
    private static let systemDefined: UInt32 = 14 // NX_SYSDEFINED

    private var tap: CFMachPort?
    private var loop: CFRunLoopSource?
    private var onPress: (MediaKey.Press) -> Bool = { _ in false }

    // Without this the implicit main-actor deinit crashes in the Swift runtime back-deployed to macOS 14.
    nonisolated deinit {}

    func start(_ onPress: @escaping (MediaKey.Press) -> Bool) {
        self.onPress = onPress
        guard tap == nil else { return }
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << Self.systemDefined,
            callback: { _, type, event, info in
                let keep = MainActor.assumeIsolated {
                    Unmanaged<MediaKeyTap>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
                }
                return keep ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        loop = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), loop, .commonModes)
    }

    func stop() {
        if let loop { CFRunLoopRemoveSource(CFRunLoopGetMain(), loop, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        loop = nil
        tap = nil
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // macOS turns a tap off when it once answered too slowly.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type.rawValue == Self.systemDefined, let event = NSEvent(cgEvent: event),
              let press = MediaKey.press(subtype: Int(event.subtype.rawValue), data: event.data1,
                                         modifiers: event.modifierFlags) else { return false }
        return onPress(press)
    }
}
