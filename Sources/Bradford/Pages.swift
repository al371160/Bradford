import SwiftUI

private let hairline = Color.white.opacity(0.08)

/// The start page: a blob that moves with the audio, ways to start, and what happened lately.
struct HomePage: View {
    let open: (Note) -> Void
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var store: Store

    var body: some View {
        let recent = store.notes.sorted { $0.date > $1.date }.prefix(8)
        ScrollView {
            VStack(spacing: 0) {
                VoiceBlob(meter: state.meter, live: state.dictating || state.meetingOn || state.captionsOn)
                    .frame(height: 220)
                Text(status).font(.callout).foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    start(state.meetingOn ? "Stop meeting" : "New meeting", "person.2") { state.toggleMeeting() }
                    start(state.captionsOn && !state.meetingOn ? "Stop transcript" : "New transcript", "captions.bubble") {
                        state.toggleCaptions(record: true)
                    }
                    .disabled(state.meetingOn)
                    start(state.dictating ? "Stop dictation" : "New dictation", "mic") { state.toggleDictation() }
                        .disabled(state.transcribing)
                }
                .padding(.top, 20)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Recent activity").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                        .padding(.leading, 10).padding(.bottom, 8)
                    if recent.isEmpty {
                        Text("Nothing yet. Start with one of the buttons above.").foregroundStyle(.secondary).padding(.leading, 10)
                    }
                    ForEach(recent) { RecentRow(note: $0, open: open) }
                }
                .padding(.top, 36)
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .padding(32)
        }
    }

    private var status: String {
        if state.transcribing { return "Transcribing…" }
        if state.dictating || state.meetingOn { return "Listening to you" }
        if state.captionsOn { return "Listening to your Mac" }
        return "Ready when you are"
    }

    private func start(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action).buttonStyle(Chip())
    }
}

private struct RecentRow: View {
    let note: Note
    let open: (Note) -> Void
    @State private var hovering = false

    var body: some View {
        Button { open(note) } label: {
            HStack(spacing: 12) {
                Image(systemName: note.folder.symbol).frame(width: 34, height: 34)
                    .background(Color.white.opacity(0.07), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title).lineLimit(1)
                    Text(note.folder.title).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(note.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(hovering ? Color.gray.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Soft layered blobs that breathe when idle and swell with the volume while recording.
private struct VoiceBlob: View {
    @ObservedObject var meter: LevelMeter
    let live: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let level = live ? CGFloat(meter.mixed.suffix(3).reduce(0, +) / 3) : 0
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack {
                // Rings that travel outward, only while there is sound.
                ForEach(0..<3, id: \.self) { ring in
                    let phase = (time * 0.6 + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    Circle().stroke(Color.accentColor.opacity((1 - phase) * min(1, Double(level) * 2)), lineWidth: 1.5)
                        .frame(width: 110 + 100 * phase, height: 110 + 100 * phase)
                }
                Blob(time: time * 0.9, wobble: 0.07 + level * 0.14).fill(Color.accentColor.opacity(0.22))
                    .frame(width: 140, height: 140).scaleEffect(1 + level * 0.45)
                Blob(time: -time * 1.3 + 2, wobble: 0.06 + level * 0.12).fill(Color.accentColor.opacity(0.4))
                    .frame(width: 112, height: 112).scaleEffect(1 + level * 0.3)
                Blob(time: time * 1.7 + 4, wobble: 0.04 + level * 0.1).fill(Color.accentColor)
                    .frame(width: 82, height: 82).scaleEffect(1 + level * 0.2)
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: level)
        }
        .accessibilityHidden(true)
    }
}

private struct Blob: Shape {
    var time: Double
    var wobble: CGFloat

    func path(in rect: CGRect) -> Path {
        let count = 90
        let points = (0..<count).map { i -> CGPoint in
            let angle = Double(i) / Double(count) * 2 * .pi
            let wave = sin(angle * 3 + time) * 0.6 + sin(angle * 5 - time * 1.4) * 0.4
            let radius = rect.width / 2 * (1 + wobble * CGFloat(wave))
            return CGPoint(x: rect.midX + radius * CGFloat(cos(angle)), y: rect.midY + radius * CGFloat(sin(angle)))
        }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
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

    var body: some View {
        let all = store.notes.filter { $0.folder == folder }
        let shown = query.isEmpty ? all : all.filter { ($0.text + ($0.thoughts ?? "")).localizedCaseInsensitiveContains(query) }
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    Text("Past notes").fontWeight(.semibold)
                        .padding(.bottom, 10)
                        .overlay(alignment: .bottom) { Rectangle().frame(height: 2) }
                        .padding(.top, 28)
                    Rectangle().fill(hairline).frame(height: 1)
                    if shown.isEmpty {
                        Text(query.isEmpty ? empty : "No matches.").foregroundStyle(.secondary).padding(.top, 20)
                    }
                    ForEach(days(shown), id: \.0) { day, notes in
                        Text(day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()).uppercased())
                            .font(.system(size: 11, weight: .semibold)).kerning(0.8).foregroundStyle(.secondary)
                            .padding(.top, 22).padding(.bottom, 8).padding(.leading, 4)
                        ForEach(notes) { row($0) }
                    }
                }
                .padding(32)
            }
            if let note = shown.first(where: { $0.id == hovered }) ?? shown.first {
                Rectangle().fill(hairline).frame(width: 1)
                overview(note).frame(width: 260)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 24, weight: .semibold)).lineLimit(1)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $query).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).frame(width: 140, height: 32)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            Button { open(store.note(store.add(folder, title: "New note"))) } label: { Image(systemName: "square.and.pencil") }
                .buttonStyle(Chip()).help("New note").accessibilityLabel("New note")
            if folder == .meeting {
                Button(state.meetingOn ? "Stop meeting" : "Start meeting", systemImage: "record.circle") { state.toggleMeeting() }
                    .buttonStyle(Chip())
            }
            if folder == .subtitles {
                Button(state.captionsOn ? "Stop captions" : "Start captions", systemImage: "captions.bubble") { state.toggleCaptions() }
                    .buttonStyle(Chip())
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
                    Image(systemName: "doc.text").frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(note.title).lineLimit(1)
                        Text(note.date, style: .time).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Delete note", role: .destructive) { store.delete(note.id) }
            } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 28)
                .accessibilityLabel("More")
        }
        .padding(10)
        .background(hovered == note.id ? Color.gray.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .onHover { if $0 { hovered = note.id } }
    }

    private func overview(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(note.title).font(.system(size: 16, weight: .semibold))
                Text(note.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            .padding(22)
            Rectangle().fill(hairline).frame(height: 1)
            VStack(alignment: .leading, spacing: 14) {
                Text("OVERVIEW").font(.system(size: 11, weight: .semibold)).kerning(1).foregroundStyle(.secondary)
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
                recents(siblings)
                Spacer()
                Menu {
                    Button("Copy text") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(note.text, forType: .string)
                    }
                    Button("Delete note", role: .destructive) { show(nil); store.delete(note.id) }
                } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 30).accessibilityLabel("More")
                arrow("chevron.left", "Newer note", index > 0 ? siblings[index - 1].id : nil)
                arrow("chevron.right", "Older note", index + 1 < siblings.count ? siblings[index + 1].id : nil)
            }
            .padding(20)

            VStack(alignment: .leading, spacing: 12) {
                TextField("Title", text: Binding(get: { note.title }, set: { store.rename(note.id, $0) }))
                    .textFieldStyle(.plain).font(.system(size: 34, design: .serif))
                HStack(spacing: 8) {
                    chip(Text(note.date.formatted(.dateTime.month(.abbreviated).day())))
                    chip(Text("\(Image(systemName: note.folder.symbol))  \(note.folder.title)"))
                }
                if tabbed {
                    HStack(spacing: 24) {
                        tab("My thoughts", on: thinking) { thinking = true }
                        tab("Transcript", on: !thinking) { thinking = false }
                    }
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 32)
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

    private func recents(_ siblings: [Note]) -> some View {
        Menu {
            Button("All \(note.folder.title.lowercased())") { show(nil) }
            Section("Recent") {
                ForEach(siblings.prefix(10)) { other in
                    Button("\(other.title) · \(other.date.formatted(date: .abbreviated, time: .shortened))") { show(other.id) }
                }
            }
        } label: {
            Label("Recent", systemImage: "list.bullet")
        }
        .menuStyle(.button).buttonStyle(Chip()).menuIndicator(.hidden).fixedSize()
    }

    private func arrow(_ symbol: String, _ title: String, _ target: UUID?) -> some View {
        Button { show(target) } label: { Image(systemName: symbol).frame(width: 26, height: 26).contentShape(Rectangle()) }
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
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var tools: some View {
        HStack(spacing: 4) {
            Menu {
                Button("Heading") { editor.style(size: 19, bold: true) }
                Button("Body") { editor.style(size: 15, bold: false) }
                Button("Bulleted line") { editor.view?.insertText("• ", replacementRange: editor.view?.selectedRange() ?? NSRange()) }
            } label: { Image(systemName: "textformat") }
                .menuStyle(.borderlessButton).frame(width: 44).help("Text style")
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
        Button(action: action) { Image(systemName: symbol).frame(width: 28, height: 26).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}

private struct Chip: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 11).frame(height: 32)
            .background(Color.white.opacity(configuration.isPressed ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 8))
            .fixedSize()
    }
}
