import SwiftUI

extension Animation {
    /// Every hover and selection highlight fades at this pace.
    static let fade = Animation.easeOut(duration: 0.18)
    /// The overlay's bounce, for shapes growing under the pointer.
    static let grow = Animation.spring(response: 0.27, dampingFraction: 0.55)
}

/// A lighter pill (a circle, on square buttons) that grows a little under the pointer.
private struct HoverFill: ViewModifier {
    let radius: CGFloat
    let rest: Double
    let over: Double
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let lit = hovering && enabled
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .circular)
                    .fill(Color.white.opacity(lit ? over : rest))
                    // A shape already showing swells past its edge; a hidden one grows into place.
                    .padding(rest > 0 ? (lit ? -2 : 0) : (lit ? 0 : 4))
                    .animation(.grow, value: lit)
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverFill(radius: CGFloat = 100, rest: Double = 0, over: Double = 0.11) -> some View {
        modifier(HoverFill(radius: radius, rest: rest, over: over))
    }
}

extension Color {
    /// Marks the action a screen is mainly for.
    static let accentBlue = Color(red: 0.04, green: 0.44, blue: 0.91)
}

/// The round icon used in the sidebar and in lists.
struct Badge: View {
    let symbol: String
    var size: CGFloat = 34

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42))
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.07), in: Circle())
    }
}

struct Chip: ButtonStyle {
    var primary = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, primary: primary)
    }

    private struct Face: View {
        let configuration: Configuration
        let primary: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let over = hovering && enabled
            configuration.label
                .padding(.horizontal, 13).frame(height: 32)
                .foregroundStyle(.white)
                .background {
                    Capsule().fill(primary ? Color.accentBlue : Color.white.opacity(over ? 0.14 : 0.07))
                        .brightness(primary && over ? 0.08 : 0)
                        .padding(over ? -2 : 0)
                        .animation(.grow, value: over)
                }
                .opacity(configuration.isPressed ? 0.7 : enabled ? 1 : 0.5)
                .fixedSize()
                .onHover { hovering = $0 }
                .animation(.fade, value: configuration.isPressed)
        }
    }
}

struct PillSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label
                Spacer()
                Capsule()
                    .fill(configuration.isOn ? Color.accentBlue : Color.white.opacity(0.14))
                    .frame(width: 36, height: 21)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).padding(2)
                    }
                    .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isOn)
                    .padding(3)
                    .hoverFill(over: 0.14)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

// MARK: - Dropdown

struct DropdownItem {
    var title: String
    var symbol: String? = nil
    var checked = false
    var destructive = false
    var action: () -> Void
}

private struct OpenDropdown {
    let anchor: Anchor<CGRect>
    let items: [DropdownItem]
    let close: () -> Void
}

private struct DropdownKey: PreferenceKey {
    static var defaultValue: [OpenDropdown] { [] }
    static func reduce(value: inout [OpenDropdown], nextValue: () -> [OpenDropdown]) { value += nextValue() }
}

/// A button that opens our own menu. The menu is drawn by `dropdownHost()`, so nothing clips it.
struct Dropdown<Label: View>: View {
    let items: [DropdownItem]
    @ViewBuilder var label: Label
    @State private var open = false

    var body: some View {
        Button { set(!open) } label: { label.contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .anchorPreference(key: DropdownKey.self, value: .bounds) { anchor in
                open ? [OpenDropdown(anchor: anchor, items: items, close: { set(false) })] : []
            }
    }

    private func set(_ value: Bool) {
        withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) { open = value }
    }
}

private struct DropdownPanel: View {
    static let width: CGFloat = 200
    static let rowHeight: CGFloat = 32
    let menu: OpenDropdown
    @State private var hovered: Int?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(menu.items.indices, id: \.self) { index in
                let item = menu.items[index]
                Button {
                    menu.close()
                    item.action()
                } label: {
                    HStack(spacing: 9) {
                        if let symbol = item.symbol { Image(systemName: symbol).frame(width: 16) }
                        Text(item.title).lineLimit(1)
                        Spacer()
                        if item.checked { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)) }
                    }
                    .foregroundStyle(item.destructive ? Color(red: 1, green: 0.45, blue: 0.42) : .white)
                    .padding(.horizontal, 10).frame(height: Self.rowHeight)
                    .background(hovered == index ? Color.white.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? index : hovered == index ? nil : hovered }
                .animation(.fade, value: hovered)
            }
        }
        .font(.system(size: 13))
        .padding(5)
        .frame(width: Self.width)
        .background(Color(white: 0.15), in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white.opacity(0.13)))
        .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
    }
}

extension View {
    func dropdownHost() -> some View {
        overlayPreferenceValue(DropdownKey.self) { menus in
            GeometryReader { space in
                if let menu = menus.last {
                    let button = space[menu.anchor]
                    let width = DropdownPanel.width
                    let height = CGFloat(menu.items.count) * DropdownPanel.rowHeight + 10
                    let below = button.maxY + 6 + height < space.size.height - 8
                    // Opens rightward where there is room, otherwise ends at the button's right edge.
                    let x = button.minX + width < space.size.width - 8 ? button.minX : button.maxX - width
                    ZStack(alignment: .topLeading) {
                        Color.clear.contentShape(Rectangle()).onTapGesture(perform: menu.close)
                        Button("Close menu", action: menu.close)
                            .keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
                        DropdownPanel(menu: menu)
                            .offset(x: x, y: below ? button.maxY + 6 : button.minY - 6 - height)
                            .transition(.scale(scale: 0.94, anchor: below ? .top : .bottom).combined(with: .opacity))
                    }
                }
            }
        }
    }
}
