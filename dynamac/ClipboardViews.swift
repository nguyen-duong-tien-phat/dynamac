import SwiftUI

struct ClipboardCard: View {
    let clipboard: Clipboard

    var body: some View {
        VStack(spacing: 8) {
            CardHeading(title: clipboard.title, canClear: !clipboard.clips.isEmpty,
                        clearHint: "Removes everything from the clipboard history", clear: clipboard.clear)
            if !clipboard.isEnabled {
                CardMessage("Clipboard history is off", "Turn it on in Settings, under General.")
            } else if clipboard.isBlocked {
                CardMessage("macOS is protecting the clipboard",
                            "To keep a history, allow Dynamac under\nPaste from Other Apps.") {
                    Button("Open System Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:"
                            + "com.apple.settings.PrivacySecurity.extension?Privacy_Pasteboard")!)
                    }
                }
            } else if clipboard.clips.isEmpty {
                CardMessage("Nothing copied yet",
                            "Text and images you copy show up here, until you quit.\nmacOS may ask you to allow this.")
            } else {
                CardList {
                    ForEach(clipboard.clips) { ClipRow(clip: $0, clipboard: clipboard) }
                }
            }
        }
    }
}

private struct ClipRow: View {
    let clip: Clip
    let clipboard: Clipboard

    var body: some View {
        CardRow {
            Button { Task { await clipboard.copy(clip) } } label: {
                HStack(spacing: 10) {
                    Group {
                        if let thumbnail = clip.thumbnail {
                            Image(decorative: thumbnail, scale: 2).resizable().scaledToFill()
                        } else {
                            Image(systemName: "text.alignleft").foregroundStyle(.secondaryText)
                        }
                    }
                    .frame(width: 24, height: 24)
                    .clipShape(.rect(cornerRadius: 5))
                    Text(clip.label).frame(maxWidth: .infinity, alignment: .leading)
                    if clipboard.copiedID == clip.id {
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark").foregroundStyle(.accent)
                            Text("Copied")
                        }
                        .font(.system(size: 11, weight: .semibold))
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Copies it again")

            RemoveButton(label: "Remove") { clipboard.remove(clip) }
        }
    }
}
