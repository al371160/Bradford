import BradfordCore
import SwiftUI

private enum Page: Hashable { case home, notes(Folder), learn, settings }

struct MainView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: Store
    @StateObject private var editor = EditorControl()
    @State private var page = Page.home
    @State private var selected: UUID?

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            VStack(spacing: 0) {
                switch page {
                case .home:
                    HomePage { note in
                        page = .notes(note.folder)
                        selected = note.id
                    }
                case .notes(let folder): notes(folder)
                case .learn: LearnView()
                case .settings: settings
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(white: 0.102))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .circular).stroke(.white.opacity(0.09)))
            .overlay {
                if !state.modelReady && !loadFailed {
                    LoadingTrace(fraction: downloaded, radius: 16).transition(.opacity)
                }
            }
            .padding(.init(top: 38, leading: 0, bottom: 8, trailing: 8))
            .overlay(alignment: .top) { loading }
            .animation(.easeOut(duration: 0.6), value: state.modelReady)
        }
        .dropdownHost()
        .background(Glass(material: .sidebar))
        .frame(minWidth: 960, minHeight: 560)
        .ignoresSafeArea()
        .tint(.accentBlue)
        .background(WindowClear())
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Logo().padding(.horizontal, 8).padding(.top, 44).padding(.bottom, 20)
            row("Home", "house.fill", .home)
            Spacer().frame(height: 6)
            ForEach(Folder.allCases, id: \.self) { folder in
                row(folder.title, folder.symbol, .notes(folder), count: store.notes.count { $0.folder == folder })
            }
            Spacer().frame(height: 6)
            row("Learn", "graduationcap.fill", .learn)
            Spacer().frame(height: 6)
            row("Settings", "gearshape.fill", .settings)
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(width: 215)
    }

    private func row(_ title: String, _ symbol: String, _ target: Page, count: Int? = nil) -> some View {
        SidebarRow(title: title, symbol: symbol, count: count, selected: page == target) {
            page = target
            selected = nil
        }
    }

    private var loadFailed: Bool { state.modelStatus.hasPrefix("The speech model could not") }

    /// Only a download reports how far it has got; its status ends in a percentage.
    private var downloaded: Double? {
        guard state.modelStatus.hasPrefix("Downloading"),
              let percent = Double(state.modelStatus.split(separator: " ").last?.dropLast() ?? "") else { return nil }
        return percent / 100
    }

    /// Sits in the strip above the main panel.
    @ViewBuilder
    private var loading: some View {
        if !state.modelReady {
            HStack(spacing: 10) {
                LoadingCaption(text: state.modelStatus)
                if loadFailed { Button("Try again") { state.prepareModel() }.buttonStyle(Chip()).controlSize(.small) }
            }
            .padding(.horizontal, 16)
            .frame(height: 38)
            .transition(.opacity)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings").font(.system(size: 28, design: .serif)).padding(.horizontal, 20)
            SettingsView()
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 24).padding(.top, 44)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func list(_ folder: Folder) -> some View {
        ListPage(folder: folder, title: folder.title) { note in
            page = .notes(folder)
            selected = note.id
        }
        .id(folder)
    }

    @ViewBuilder
    private func notes(_ folder: Folder) -> some View {
        if let note = store.notes.first(where: { $0.id == selected && $0.folder == folder }) {
            NotePage(note: note, editor: editor) { selected = $0 }
        } else {
            list(folder)
        }
    }
}

private struct SidebarRow: View {
    let title: String
    let symbol: String
    let count: Int?
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Badge(symbol: symbol, size: 26)
                Text(title).lineLimit(1).fixedSize()
                Spacer(minLength: 0)
                if let count { Text("\(count)").foregroundStyle(.secondary) }
            }
            .font(.system(size: 14))
            // The same 5pt around the circle on every side, so the pill's end wraps it evenly.
            .padding(.leading, 5).padding(.trailing, 12).frame(height: 36)
            .background {
                Capsule().fill(Color.gray.opacity(selected ? 0.3 : hovering ? 0.15 : 0))
                    .padding(selected || hovering ? 0 : 3)
                    .animation(.grow, value: hovering)
                    .animation(.grow, value: selected)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Lets the frosted sidebar show the desktop behind the window.
private struct WindowClear: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Probe() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class Probe: NSView {
        override func viewDidMoveToWindow() {
            window?.isOpaque = false
            window?.backgroundColor = .clear
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                card {
                    language("Your dictation language", $state.dictationLanguage)
                    divider
                    language("Captions audio language", $state.language)
                }
                card {
                    Toggle("Show original text in captions", isOn: $state.showOriginal).padding(.vertical, 11)
                    divider
                    Toggle("Save subtitles for Learn", isOn: $state.saveSubtitles).padding(.vertical, 11)
                }
                card {
                    value("Dictate", "Double-tap left Control")
                    divider
                    value("Captions", "Double-tap right Command")
                    divider
                    value("Speech model", state.modelStatus)
                }
                Button("Open Privacy & Security settings") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
                }
                .buttonStyle(Chip())
            }
            .toggleStyle(PillSwitch())
            .padding(20)
        }
        .thinScrollbar()
    }

    private var divider: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .padding(.horizontal, 14)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func language(_ title: String, _ selection: Binding<SpokenLanguage>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Dropdown(items: SpokenLanguage.allCases.map { language in
                DropdownItem(title: language.name, checked: language == selection.wrappedValue) { selection.wrappedValue = language }
            }) {
                HStack(spacing: 8) {
                    Text(selection.wrappedValue.name)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 11).frame(height: 30)
                .hoverFill(rest: 0.07, over: 0.14)
            }
        }
        .padding(.vertical, 8)
    }

    private func value(_ title: String, _ text: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
    }
}
