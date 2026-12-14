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
                if !state.modelReady { banner }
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
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.09)))
            .padding(.init(top: 38, leading: 0, bottom: 8, trailing: 8))
        }
        .background(Glass(material: .sidebar))
        .frame(minWidth: 960, minHeight: 560)
        .ignoresSafeArea()
        .tint(Color(red: 0.04, green: 0.44, blue: 0.91))
        .background(WindowClear())
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Logo().padding(.horizontal, 8).padding(.top, 44).padding(.bottom, 20)
            row("Home", "house", .home)
            Spacer().frame(height: 6)
            ForEach(Folder.allCases, id: \.self) { folder in
                row(folder.title, folder.symbol, .notes(folder), count: store.notes.count { $0.folder == folder })
            }
            Spacer().frame(height: 6)
            row("Learn", "graduationcap", .learn)
            Spacer().frame(height: 6)
            row("Settings", "gearshape", .settings)
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(width: 215)
    }

    private func row(_ title: String, _ symbol: String, _ target: Page, count: Int? = nil) -> some View {
        Button {
            page = target
            selected = nil
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer()
                if let count { Text("\(count)").foregroundStyle(.secondary) }
            }
            .font(.system(size: 14))
            .padding(.horizontal, 10).frame(height: 32)
            .background(page == target ? Color.gray.opacity(0.3) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var banner: some View {
        HStack {
            Text(state.modelStatus).font(.callout)
            Spacer()
            if state.modelStatus.hasPrefix("The speech model could not") { Button("Try again") { state.prepareModel() } }
        }
        .padding(.horizontal, 20).padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.25))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings").font(.system(size: 28, weight: .bold)).padding(.horizontal, 20)
            SettingsView().scrollContentBackground(.hidden)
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
        Form {
            Picker("Your dictation language", selection: $state.dictationLanguage) {
                ForEach(SpokenLanguage.allCases) { Text($0.name).tag($0) }
            }
            Picker("Captions audio language", selection: $state.language) {
                ForEach(SpokenLanguage.allCases) { Text($0.name).tag($0) }
            }
            Toggle("Show original text in captions", isOn: $state.showOriginal)
            Toggle("Save subtitles for Learn", isOn: $state.saveSubtitles)
            LabeledContent("Dictate", value: "Double-tap left Control")
            LabeledContent("Captions", value: "Double-tap right Command")
            LabeledContent("Speech model", value: state.modelStatus)
            Button("Open Privacy & Security settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security")!)
            }
        }
        .formStyle(.grouped)
    }
}
