import SwiftUI

/// Switches the Card between Modules, with a glass capsule that slides to the selected icon.
struct TabBar: View {
    static let height: CGFloat = 28
    private static let tabWidth: CGFloat = 40

    let modules: [any Module]
    let selection: Int
    let select: (Int) -> Void
    @State private var hovered: Int?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(modules.indices, id: \.self) { index in
                let isSelected = index == selection
                Button { select(index) } label: {
                    Image(systemName: modules[index].symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(isSelected ? .accent : .secondaryText)
                        .frame(width: Self.tabWidth, height: Self.height)
                        .background(.white.opacity(hovered == index && !isSelected ? 0.1 : 0), in: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? index : hovered == index ? nil : hovered }
                .help(modules[index].title)
                .accessibilityLabel(modules[index].title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(alignment: .leading) {
            GlassEdge(radius: Self.height / 2, fill: 0.1)
                .frame(width: Self.tabWidth)
                .offset(x: CGFloat(selection) * Self.tabWidth)
        }
    }
}
