import SwiftUI

/// How the drop moves: it falls with an icon in it, the icon becomes the number, and both wobble with every change.
/// Knows nothing about windows or time of day, so it can be stepped by hand.
nonisolated struct DropMotion {
    /// How long it stays after the last press, and at least in all, so the number is always seen.
    static let stay = 1.5, shortest = 2.6

    private(set) var kind = LevelChange.Kind.volume
    /// What the number says. It changes at once; only `level` moves.
    private(set) var target = 0.0
    private(set) var level = 0.0
    private var speed = 0.0
    /// More than 0 is stretched, less is squashed.
    private(set) var wobble = 0.0
    private var wobbleSpeed = 0.0
    /// 0 inside the Island, 1 all the way out.
    private(set) var fall = 0.0
    /// 0 for the number, 1 for the muted icon.
    private(set) var muting = 0.0
    private var zeroFor = 0.0
    /// Since the icon came in, and since the last press.
    private(set) var age = 0.0
    private var idle = 0.0
    private(set) var clock = 0.0

    var isGone: Bool { isLeaving && fall == 0 }
    private var isLeaving: Bool { idle >= Self.stay && age >= Self.shortest }
    private var isMuted: Bool { kind == .volume && target == 0 }

    mutating func show(_ new: LevelChange, still: Bool) {
        if fall == 0 || new.kind != kind {
            // Out of the Island, or from volume to brightness: the icon comes first.
            age = fall == 0 ? 0 : 0.4
            kind = new.kind
            target = new.value
            level = fall == 0 ? new.value / 2 : level
            muting = isMuted ? 1 : 0
        } else {
            let change = new.value - target
            wobbleSpeed += 10.5 * max(-1, min(1, change * 16)) * (new.value == 0 ? 0.6 : 1)
            target = new.value
            // Still at the icon, which then turns into the muted one with no number in between.
            if isMuted, age < 1 { muting = 1 }
            if !isMuted, muting > 0 { age = max(age, 1.6) }
        }
        idle = 0
        zeroFor = 0
        if still {
            (level, speed, wobble, wobbleSpeed) = (target, 0, 0, 0)
            muting = isMuted ? 1 : 0
            age = max(age, 1.6)
        }
    }

    mutating func advance(_ time: Double) {
        let steps = max(1, Int((min(time, 0.1) * 480).rounded(.up))), dt = min(time, 0.1) / Double(steps)
        for _ in 0..<steps {
            speed += (900 * (target - level) - 30 * speed) * dt
            level += speed * dt
            wobbleSpeed += (-706 * wobble - 18 * wobbleSpeed) * dt
            wobble += wobbleSpeed * dt
        }
        wobble = max(-0.32, min(0.32, wobble))
        age += time
        idle += time
        clock += time
        fall = max(0, min(1, fall + (isLeaving ? -time : time) / 0.4))
        zeroFor = isMuted ? zeroFor + time : 0
        muting = isMuted && (muting > 0 || zeroFor > 0.55)
            ? min(1, muting + time / 0.6) : isMuted ? muting : max(0, muting - time / 0.6)
    }
}

/// One moment of the drop, in points from the middle of the Island's bottom edge, y down.
nonisolated struct DropLook {
    let path: CGPath
    let center: CGPoint
    let radius: CGFloat
    var iconScale: CGFloat = 1, iconOpacity: CGFloat = 0
    var beadOpacity: CGFloat = 0
    var numberSize: CGFloat = 0, numberOpacity: CGFloat = 0
    var stretch = CGSize(width: 1, height: 1)
    let showsMuted: Bool

    /// Half the width where the drop leaves the Island.
    static let shoulder: CGFloat = 33.5
    static let maxDepth: CGFloat = 75

    init(_ motion: DropMotion) {
        func part(_ x: Double) -> Double { max(0, min(1, x)) }
        func ease(_ x: Double) -> Double { let x = part(x); return x * x * (3 - 2 * x) }
        func mix(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }

        let level = max(0, motion.level), wobble = motion.wobble, fall = ease(motion.fall)
        let bottom = fall * (20 + 12 * part(level / 0.08) + 34 * level) + wobble * 9
        let r = 11.5 + 7.5 * level - wobble * 3
        let y = bottom - r, x = sin(motion.clock * 1.7) * 0.7 * level
        let neck = mix(max(r, 11.5), 11.5, part((y - 8.5) / 14))
        let y1 = min(11, y - 1), ym = (y1 + y) / 2, a = Self.shoulder

        let path = CGMutablePath()
        path.move(to: CGPoint(x: -a, y: -1))
        path.addLine(to: CGPoint(x: -a, y: 0))
        path.addCurve(to: CGPoint(x: -neck, y: y1), control1: CGPoint(x: -a + 12, y: 0), control2: CGPoint(x: -neck, y: 1))
        path.addCurve(to: CGPoint(x: x - r, y: y), control1: CGPoint(x: -neck, y: ym),
                      control2: CGPoint(x: x - r, y: y - r * 0.8))
        path.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .pi, endAngle: 0, clockwise: true)
        path.addCurve(to: CGPoint(x: neck, y: y1), control1: CGPoint(x: x + r, y: y - r * 0.8),
                      control2: CGPoint(x: neck, y: ym))
        path.addCurve(to: CGPoint(x: a, y: 0), control1: CGPoint(x: neck, y: 1), control2: CGPoint(x: a - 12, y: 0))
        path.addLine(to: CGPoint(x: a, y: -1))
        path.closeSubpath()
        self.path = path
        center = CGPoint(x: x, y: y)
        radius = r

        // The icon shrinks to a bead, and the bead opens into the number.
        let shown = part((motion.fall - 0.5) / 0.4), turn = (motion.age - 1) / 0.6
        let shrink = ease(turn * 2), closing = ease(motion.muting * 2), muted = ease(motion.muting * 2 - 1)
        let open = ease(turn * 2 - 1) * (1 - closing)
        showsMuted = motion.muting > 0
        iconScale = showsMuted ? 0.2 + 0.8 * muted : 1 - 0.8 * shrink
        iconOpacity = shown * (showsMuted ? part(muted / 0.25) : part((1 - shrink) / 0.25))
        beadOpacity = shown * (showsMuted ? part((closing - 0.6) / 0.3) * (1 - part(muted / 0.4))
            : part((shrink - 0.6) / 0.3) * (1 - part(open / 0.4)))
        numberOpacity = shown * part((open - 0.2) / 0.4)
        numberSize = (11 + 4 * level) * (0.2 + 0.8 * open)
        stretch = CGSize(width: 1 - wobble * 0.9, height: 1 + wobble * 1.1)
    }
}

/// The window the drop hangs in, over the Island's. Clicks go through it.
final class DropPanel: NSPanel {
    private static let width: CGFloat = 120
    private let island: Island
    private let drop = DropView()

    init(island: Island) {
        self.island = island
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Dynamac Level"
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        contentView = drop
        drop.place = { [weak self] in self?.follow() ?? .zero }
        drop.onGone = { [weak self] in self?.orderOut(nil) }
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(_ level: LevelChange) {
        _ = follow()
        orderFrontRegardless()
        drop.show(level)
    }

    /// Keeps the window over the Island, which can move to another display. Returns the Island in the window, y down.
    private func follow() -> CGRect {
        let frame = island.targetFrame, screen = island.geometry.screenFrame
        let height = screen.maxY - frame.maxY + island.maxSize.height + DropLook.maxDepth
        let mine = CGRect(x: frame.midX - Self.width / 2, y: screen.maxY - height, width: Self.width, height: height)
        if mine != self.frame { setFrame(mine, display: true) }
        return CGRect(x: frame.minX - mine.minX, y: mine.maxY - frame.maxY, width: frame.width, height: frame.height)
    }
}

/// Draws with Core Animation layers, and only while the drop is out.
final class DropView: NSView {
    /// A Dot without a notch is too narrow to hang from, so it widens to this.
    private static let capWidth: CGFloat = 100

    var place: () -> CGRect = { .zero }
    var onGone: () -> Void = {}

    private(set) var motion = DropMotion()
    private var link: CADisplayLink?
    private var drawnAt: CFTimeInterval = 0
    /// The Island's bottom edge, which moves with the Island when it opens or closes.
    private var edge: CGFloat = 0
    private var edgeSpeed: CGFloat = 0
    private var numberShown: Int?
    private var iconShown: String?

    private let cap = CAShapeLayer(), clip = CALayer(), shape = CAShapeLayer()
    private let icon = CALayer(), bead = CAShapeLayer(), number = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(cap)
        layer?.addSublayer(clip)
        clip.masksToBounds = true // While it falls, its top would cover what the Island shows.
        for part in [shape, icon, bead, number] { clip.addSublayer(part) }
        shape.fillColor = .black
        cap.fillColor = .black
        number.fillColor = .white
        bead.fillColor = NSColor(.accent).cgColor
        bead.path = CGPath(ellipseIn: CGRect(x: -2.2, y: -2.2, width: 4.4, height: 4.4), transform: nil)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ level: LevelChange) {
        motion.show(level, still: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        guard link == nil else { return }
        (edge, edgeSpeed) = (place().maxY, 0)
        drawnAt = CACurrentMediaTime()
        link = displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        advance(now - drawnAt)
        drawnAt = now
    }

    private func advance(_ time: TimeInterval) {
        motion.advance(time)
        guard !motion.isGone else {
            link?.invalidate()
            link = nil
            return onGone()
        }
        let island = place()
        // The same movement as the Island's own spring.
        let pull = 2 * .pi / Island.animationDuration, dt = min(time, 0.1) / 8
        for _ in 0..<8 {
            edgeSpeed += (pull * pull * (island.maxY - edge) - 2 * pull * edgeSpeed) * dt
            edge += edgeSpeed * dt
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { edge = island.maxY }
        draw(DropLook(motion), island: island)
    }

    private func draw(_ look: DropLook, island: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        clip.frame = CGRect(x: 0, y: edge - 1, width: bounds.width, height: DropLook.maxDepth + 1)
        let origin = CGPoint(x: bounds.midX, y: 1)
        shape.position = origin
        shape.path = look.path

        cap.isHidden = island.width >= Self.capWidth
        if !cap.isHidden {
            let width = island.width + (Self.capWidth - island.width) * min(1, motion.fall * 2)
            cap.path = CGPath(roundedRect: CGRect(x: bounds.midX - width / 2, y: island.minY,
                                                  width: width, height: island.height),
                              cornerWidth: island.height / 2, cornerHeight: island.height / 2, transform: nil)
        }

        let center = CGPoint(x: origin.x + look.center.x, y: origin.y + look.center.y)
        for part in [icon, bead, number] { part.position = center }
        icon.opacity = Float(look.iconOpacity)
        bead.opacity = Float(look.beadOpacity)
        number.opacity = Float(look.numberOpacity)

        setIcon(look.showsMuted ? "speaker.slash.fill" : motion.kind == .volume ? "speaker.wave.2.fill" : "sun.max.fill",
                color: look.showsMuted ? .white : NSColor(.accent))
        let size = look.radius * 1.13 * look.iconScale / max(icon.bounds.width, icon.bounds.height, 1)
        icon.setAffineTransform(CGAffineTransform(scaleX: size, y: size))

        setNumber(Int((motion.target * 100).rounded()))
        let scale = look.numberSize / Self.fontSize
        number.setAffineTransform(CGAffineTransform(scaleX: scale * look.stretch.width, y: scale * look.stretch.height))
    }

    private func setIcon(_ name: String, color: NSColor) {
        guard name != iconShown else { return }
        iconShown = name
        let style = NSImage.SymbolConfiguration(pointSize: 40, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(style) else { return }
        icon.bounds.size = image.size
        icon.contentsScale = 2
        icon.contents = image.layerContents(forContentsScale: 2)
    }

    private static let fontSize: CGFloat = 100
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)

    /// As an outline, so it stays sharp at every size it moves through.
    private func setNumber(_ value: Int) {
        guard value != numberShown else { return }
        numberShown = value
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: "\(value)", attributes: [.font: Self.font]))
        let path = CGMutablePath()
        let left = -CTLineGetTypographicBounds(line, nil, nil, nil) / 2
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            for index in 0..<CTRunGetGlyphCount(run) {
                var glyph = CGGlyph(), at = CGPoint.zero
                CTRunGetGlyphs(run, CFRange(location: index, length: 1), &glyph)
                CTRunGetPositions(run, CFRange(location: index, length: 1), &at)
                // y down, with the middle of the digits at 0.
                let move = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: left + at.x, ty: Self.font.capHeight / 2)
                if let outline = CTFontCreatePathForGlyph(Self.font, glyph, nil) { path.addPath(outline, transform: move) }
            }
        }
        number.path = path
    }
}
