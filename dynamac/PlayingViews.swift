import SwiftUI

struct PlayingPill: View {
    let playing: Playing

    var body: some View {
        HStack(spacing: 10) {
            Artwork(image: playing.artwork, size: 20, cornerRadius: 5)
            Text(playing.pillText)
                .frame(maxWidth: .infinity, alignment: .leading)
            if playing.isActive { Waveform() }
        }
    }
}

struct PlayingCard: View {
    let playing: Playing

    var body: some View {
        Group {
            switch playing.status {
            case .off:
                message("Playing is off", "Turn it on in Settings, under Sources.")
            case .nothing:
                message("Nothing playing", "Play audio or video in any app.")
            case .unavailable:
                message("Not available", "This version of macOS does not say what is playing.")
            case .track(let playback):
                VStack(spacing: 8) {
                    trackRow(playback)
                    Scrubber(playback: playback, seek: playing.seek)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
        }
    }

    private func trackRow(_ playback: Playback) -> some View {
        HStack(spacing: 10) {
            Artwork(image: playing.artwork, size: 48, cornerRadius: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(playing.pillText).font(.system(size: 13, weight: .semibold))
                HStack(spacing: 4) {
                    if let app = appURL(playback.appID) {
                        FileIcon(path: app.path, size: 14)
                            .accessibilityElement()
                            .accessibilityLabel(appName(playback.appID))
                    }
                    Text(playback.artist.isEmpty ? appName(playback.appID) : playback.artist)
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            HStack(spacing: 0) {
                control("backward.end.fill", "Previous", .previous, of: playback)
                if playback.isPlaying {
                    control("pause.fill", "Pause", .pause, of: playback)
                } else {
                    control("play.fill", "Play", .play, of: playback)
                }
                control("forward.end.fill", "Next", .next, of: playback)
            }
        }
    }

    private func control(_ symbol: String, _ label: String, _ command: Playback.Command,
                         of playback: Playback) -> some View {
        HoverHighlight {
            Button { playing.send(command) } label: {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .frame(width: 26, height: 26)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }
        .disabled(!playback.allows(command))
        .opacity(playback.allows(command) ? 1 : 0.35)
    }
}

private struct HoverHighlight<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        content
            .background(.white.opacity(isHovered && isEnabled ? 0.16 : 0), in: .circle)
            .onHover { isHovered = $0 }
    }
}

private struct Artwork: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: size, height: size)
                    .background(.white.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }
}

/// Decorative bars, not real audio levels.
struct Waveform: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        WaveformBars(isMoving: !reduceMotion)
            .frame(width: 17, height: 14)
            .accessibilityHidden(true)
    }
}

/// Core Animation runs the bars outside the app. They move for as long as something plays, so SwiftUI redrawing
/// them would keep the app busy all that time.
private struct WaveformBars: NSViewRepresentable {
    let isMoving: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let root = CALayer()
        for bar in 0..<4 {
            let layer = CALayer()
            layer.backgroundColor = NSColor(resource: .accent).cgColor
            layer.cornerRadius = 1
            layer.bounds.size = CGSize(width: 2, height: 8)
            layer.position = CGPoint(x: 1 + 5 * bar, y: 7)
            root.addSublayer(layer)
        }
        view.layer = root
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        for (index, layer) in (view.layer?.sublayers ?? []).enumerated() {
            guard isMoving else {
                layer.removeAllAnimations()
                continue
            }
            guard layer.animation(forKey: "wave") == nil else { continue }
            let wave = CABasicAnimation(keyPath: "bounds.size.height")
            wave.fromValue = 4
            wave.toValue = 12
            wave.duration = [0.62, 0.48, 0.55, 0.4][index]
            wave.timeOffset = [0, 0.3, 0.15, 0.5][index]
            wave.autoreverses = true
            wave.repeatCount = .infinity
            wave.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            wave.isRemovedOnCompletion = false
            layer.add(wave, forKey: "wave")
        }
    }
}

private struct Scrubber: View {
    let playback: Playback
    let seek: (TimeInterval) -> Void
    @State private var dragged: TimeInterval?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = dragged ?? playback.position(at: context.date)
            HStack(spacing: 8) {
                Text(formatTime(position))
                // Streams have no length to seek in.
                if playback.duration > 0 {
                    track(position)
                    Text(formatTime(playback.duration))
                } else {
                    Spacer()
                }
            }
        }
        .font(.system(size: 10).monospacedDigit())
        .foregroundStyle(.white.opacity(0.6))
    }

    private func track(_ position: TimeInterval) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(.white).frame(width: width * position / playback.duration)
            }
            .frame(height: 3)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { dragged = time(at: $0.location.x, width: width) }
                .onEnded {
                    seek(time(at: $0.location.x, width: width))
                    dragged = nil
                })
        }
        .frame(height: 14)
        .allowsHitTesting(playback.allows(.seek))
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(formatTime(position)) of \(formatTime(playback.duration))")
        .accessibilityAdjustableAction { direction in
            guard playback.allows(.seek) else { return }
            let step: TimeInterval = direction == .increment ? 10 : -10
            seek(min(playback.duration, max(0, position + step)))
        }
    }

    private func time(at x: CGFloat, width: CGFloat) -> TimeInterval {
        playback.duration * min(1, max(0, x / width))
    }
}
