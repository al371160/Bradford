import SwiftUI

private let hairline = Color.white.opacity(0.08)

/// The start page: words drifting by as they are recorded, ways to start, and what happened lately.
struct HomePage: View {
    let open: (Note) -> Void
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: Store
    @State private var scroll = ScrollOffset()
    @State private var shown = false

    var body: some View {
        let recent = store.notes.sorted { $0.date > $1.date }.prefix(100)
        GeometryReader { space in
            VStack(spacing: 0) {
                // This part stays put; only the recent list below scrolls.
                Text(status)
                    .font(.system(size: 28, weight: .regular, design: .serif))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .written(status, duration: 1.1)
                    .frame(maxWidth: .infinity)

                HStack(spacing: 8) {
                    start(state.meetingOn ? "Stop meeting" : "New meeting", Folder.meeting.symbol) { state.toggleMeeting() }
                    start(state.captionsOn && !state.meetingOn ? "Stop transcript" : "New transcript", Folder.subtitles.symbol) {
                        state.toggleCaptions(record: true)
                    }
                    .disabled(state.meetingOn)
                    start(state.dictating ? "Stop dictation" : "New dictation", Folder.dictation.symbol, primary: true) { state.toggleDictation() }
                        .disabled(state.transcribing)
                }
                .padding(.top, 20)
                .opacity(shown ? 1 : 0)
                .animation(.easeIn(duration: 0.5), value: shown)

                Text("Recent Activity").font(.system(size: 17, design: .serif)).foregroundStyle(.secondary)
                    .frame(maxWidth: 440, alignment: .leading)
                    .padding(.top, 32).padding(.bottom, 6)
                    .cascade(0, shown)

                ScrollView {
                    LazyVStack(spacing: 2) {
                        if recent.isEmpty {
                            Text("Nothing yet. Start with one of the buttons above.").foregroundStyle(.secondary)
                        }
                        ForEach(Array(recent.enumerated()), id: \.element.id) { index, note in
                            RecentRow(note: note, open: open).cascade(index + 1, shown)
                        }
                    }
                    // Equal gutters keep the rows centered and leave the scroll handle clear of them.
                    .padding(.horizontal, 18)
                    .padding(.bottom, 24)
                }
                .thinScrollbar()
                .frame(maxWidth: 440 + 2 * 18)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, y in scroll.y = y }
            }
            .padding(.top, 56)
            .frame(maxWidth: .infinity)
        }
        .background { WordField(column: 480, scroll: scroll, meter: state.meter) }
        .onAppear { shown = true }
    }

    private var status: String {
        if state.transcribing { return "Transcribing…" }
        if state.dictating || state.meetingOn { return "Listening to you." }
        if state.captionsOn { return "Listening to your Mac." }
        return "Ready when you are."
    }

    private func start(_ title: String, _ symbol: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol) }
            .buttonStyle(Chip(primary: primary))
    }
}

private struct RecentRow: View {
    let note: Note
    let open: (Note) -> Void
    @State private var hovering = false

    var body: some View {
        Button { open(note) } label: {
            HStack(spacing: 12) {
                Badge(symbol: note.folder.symbol)
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title).lineLimit(1)
                    Text(note.folder.title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(note.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.init(top: 10, leading: 10, bottom: 10, trailing: 18))
            .background {
                Capsule().fill(Color.gray.opacity(hovering ? 0.14 : 0))
                    .padding(hovering ? 0 : 4)
                    .animation(.grow, value: hovering)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// A folder's homepage: past notes grouped by day, with an overview of the one under the pointer.
struct ListPage: View {
    let folder: Folder
    let title: String
    let open: (Note) -> Void
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: Store
    @State private var query = ""
    @State private var hovered: UUID?
    @State private var appeared = false
    /// Shared with the overview column so the two dividing lines meet.
    private static let headerHeight: CGFloat = 88

    var body: some View {
        let all = store.notes.filter { $0.folder == folder }
        let shown = query.isEmpty ? all : all.filter { ($0.text + ($0.thoughts ?? "")).localizedCaseInsensitiveContains(query) }
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                // The heading and its line stay; the notes scroll underneath.
                header.padding(.horizontal, 32).frame(height: Self.headerHeight)
                Rectangle().fill(hairline).frame(height: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if shown.isEmpty {
                            Text(query.isEmpty ? empty : "No matches.").foregroundStyle(.secondary).padding(.top, 20)
                        }
                        ForEach(days(shown), id: \.0) { day, notes in
                            Text(day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased())
                                .font(.system(size: 11, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
                                .padding(.top, 22).padding(.bottom, 8).padding(.leading, 4)
                            ForEach(notes) { note in
                                row(note).cascade(shown.firstIndex { $0.id == note.id } ?? 0, appeared)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 32).padding(.bottom, 32)
                }
                .thinScrollbar()
            }
            .onAppear { appeared = true }
            if let note = shown.first(where: { $0.id == hovered }) ?? shown.first {
                Rectangle().fill(hairline).frame(width: 1)
                overview(note).frame(width: 260)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 26, design: .serif)).lineLimit(1)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).frame(width: 140, height: 32)
            .hoverFill(rest: 0.06, over: 0.1)
            Button { open(store.note(store.add(folder, title: "New note"))) } label: { Image(systemName: "square.and.pencil") }
                .buttonStyle(Chip()).help("New note").accessibilityLabel("New note")
            if folder == .dictation {
                Button(state.dictating ? "Stop dictation" : "New dictation", systemImage: folder.symbol) { state.toggleDictation() }
                    .buttonStyle(Chip(primary: true))
                    .disabled(state.transcribing)
            }
            if folder == .meeting {
                Button(state.meetingOn ? "Stop meeting" : "Start meeting", systemImage: "record.circle") { state.toggleMeeting() }
                    .buttonStyle(Chip(primary: true))
            }
            if folder == .subtitles {
                Button(state.captionsOn ? "Stop captions" : "Start captions", systemImage: folder.symbol) { state.toggleCaptions() }
                    .buttonStyle(Chip(primary: true))
            }
        }
    }

    private var empty: String {
        switch folder {
        case .meeting: "No meetings yet. Press Start meeting to record one."
        case .dictation: "No dictation yet. Double-tap left Control and speak."
        case .subtitles: "No saved subtitles yet. Turn on Save subtitles for Learn in Settings, then start captions on audio that isn't English."
        }
    }

    private func days(_ notes: [Note]) -> [(Date, [Note])] {
        Dictionary(grouping: notes) { Calendar.current.startOfDay(for: $0.date) }
            .sorted { $0.key > $1.key }
            .map { ($0.key, $0.value.sorted { $0.date > $1.date }) }
    }

    private func row(_ note: Note) -> some View {
        HStack(spacing: 8) {
            Button { open(note) } label: {
                HStack(spacing: 12) {
                    Badge(symbol: note.folder.symbol)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(note.title).lineLimit(1)
                        Text(note.date, style: .time).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Dropdown(items: [DropdownItem(title: "Delete note", symbol: "trash", destructive: true) { store.delete(note.id) }]) {
                Image(systemName: "ellipsis").foregroundStyle(.white).frame(width: 28, height: 28).hoverFill()
            }
            .accessibilityLabel("More")
        }
        .padding(10)
        .background {
            Capsule().fill(Color.gray.opacity(hovered == note.id ? 0.14 : 0))
                .padding(hovered == note.id ? 0 : 4)
                .animation(.grow, value: hovered)
        }
        .onHover { if $0 { hovered = note.id } }
    }

    private func overview(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(note.title).font(.system(size: 16, weight: .semibold)).lineLimit(2)
                Text(note.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: Self.headerHeight, maxHeight: Self.headerHeight, alignment: .leading)
            Rectangle().fill(hairline).frame(height: 1)
            VStack(alignment: .leading, spacing: 14) {
                Text("Overview").font(.system(size: 15, design: .serif)).foregroundStyle(.secondary)
                Text(note.body.isEmpty ? "Nothing here yet." : note.body)
                    .foregroundStyle(.primary.opacity(0.8)).lineSpacing(6).lineLimit(14)
            }
            .padding(22)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One note: recents menu, serif title, chips, tabs and the text.
struct NotePage: View {
    let note: Note
    let editor: EditorControl
    let show: (UUID?) -> Void
    @EnvironmentObject private var store: Store
    @State private var thinking = false

    var body: some View {
        let siblings = store.notes.filter { $0.folder == note.folder }
        let index = siblings.firstIndex { $0.id == note.id } ?? 0
        let tabbed = note.folder != .dictation
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button("Back", systemImage: "chevron.left") { show(nil) }
                    .buttonStyle(Chip())
                Spacer()
                Dropdown(items: [
                    DropdownItem(title: "Copy text", symbol: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(note.text, forType: .string)
                    },
                    DropdownItem(title: "Delete note", symbol: "trash", destructive: true) { show(nil); store.delete(note.id) },
                ]) {
                    Image(systemName: "ellipsis").foregroundStyle(.white).frame(width: 28, height: 28).hoverFill()
                }
                .accessibilityLabel("More")
                arrow("chevron.left", "Newer note", index > 0 ? siblings[index - 1].id : nil)
                arrow("chevron.right", "Older note", index + 1 < siblings.count ? siblings[index + 1].id : nil)
            }
            .padding(20)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    chip(Text(note.date.formatted(.dateTime.month(.abbreviated).day())))
                    chip(Text("\(Image(systemName: note.folder.symbol))  \(note.folder.title)"))
                }
                TextField("Title", text: Binding(get: { note.title }, set: { store.rename(note.id, $0) }))
                    .textFieldStyle(.plain).font(.system(size: 30, design: .serif))
                if tabbed {
                    HStack(spacing: 12) {
                        tab("My Thoughts", on: thinking) { thinking = true }
                        tab("Transcript", on: !thinking) { thinking = false }
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 32)
            // Without tabs under it, the title needs its own space above the line.
            .padding(.bottom, tabbed ? 0 : 12)
            .frame(maxWidth: 680, alignment: .leading)
            Rectangle().fill(hairline).frame(height: 1).padding(.horizontal, 12)

            Group {
                if tabbed && thinking {
                    TextEditor(text: Binding(get: { note.thoughts ?? "" }, set: { store.think(note.id, $0) }))
                        .font(.system(size: 15)).lineSpacing(5).scrollContentBackground(.hidden)
                        .padding(.horizontal, 27).padding(.vertical, 16)
                        .id(note.id)
                } else {
                    VStack(spacing: 0) {
                        tools.padding(.horizontal, 28).padding(.top, 8)
                        RichEditor(note: note, control: editor)
                    }
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func arrow(_ symbol: String, _ title: String, _ target: UUID?) -> some View {
        Button { show(target) } label: { Image(systemName: symbol).frame(width: 28, height: 28).hoverFill() }
            .buttonStyle(.plain).disabled(target == nil).help(title).accessibilityLabel(title)
    }

    private func chip(_ text: Text) -> some View {
        text.font(.caption).foregroundStyle(.secondary)
            .padding(.horizontal, 9).frame(height: 26)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(hairline))
    }

    private func tab(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).fontWeight(on ? .semibold : .regular).foregroundStyle(on ? .primary : .secondary)
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) { Rectangle().frame(height: 2).opacity(on ? 1 : 0) }
                .padding(.horizontal, 6).padding(.top, 5)
                .hoverFill(over: 0.07)
        }
        .buttonStyle(.plain)
        .animation(.fade, value: on)
    }

    private var tools: some View {
        HStack(spacing: 4) {
            Dropdown(items: [
                DropdownItem(title: "Heading") { editor.style(size: 19, bold: true) },
                DropdownItem(title: "Body") { editor.style(size: 15, bold: false) },
                DropdownItem(title: "Bulleted line") { editor.view?.insertText("• ", replacementRange: editor.view?.selectedRange() ?? NSRange()) },
            ]) {
                Image(systemName: "textformat").frame(width: 28, height: 28).hoverFill()
            }
            .help("Text style").accessibilityLabel("Text style")
            tool("Bold", "bold") { editor.toggle(.boldFontMask) }
            tool("Italic", "italic") { editor.toggle(.italicFontMask) }
            tool("Highlight", "highlighter") { editor.highlight() }
            tool("Checklist", "checklist") { editor.checklist() }
            tool("Table", "tablecells") { editor.table() }
            Spacer()
        }
        .foregroundStyle(.secondary)
    }

    private func tool(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 28, height: 28).hoverFill() }
            .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}
