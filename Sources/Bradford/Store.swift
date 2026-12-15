import AppKit
import BradfordCore

enum Folder: String, Codable, CaseIterable {
    case meeting, dictation, subtitles
    var title: String {
        switch self {
        case .meeting: "Meeting Notes"
        case .dictation: "Dictation"
        case .subtitles: "Saved Subtitles"
        }
    }
    var symbol: String {
        switch self {
        case .meeting: "person.3.fill"
        case .dictation: "waveform"
        case .subtitles: "quote.bubble.fill"
        }
    }
}

struct Note: Codable, Identifiable {
    var id = UUID()
    var folder: Folder
    var date = Date()
    var rtf: Data
    var text: String
    /// Bumped when the app itself adds text, so an open editor knows to reload.
    var revision = 0
    /// The "My thoughts" tab. Optional so older libraries still load.
    var thoughts: String?

    var title: String { text.split(separator: "\n").first.map(String.init) ?? "New note" }
    /// Everything after the title line.
    var body: String { text.split(separator: "\n").dropFirst().joined(separator: "\n") }
}

@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    nonisolated static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Bradford")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    @Published private(set) var notes: [Note] = []
    @Published private(set) var lines: [SavedLine] = []
    private var pendingSave: Task<Void, Never>?

    private struct Contents: Codable { var notes: [Note]; var lines: [SavedLine] }
    private var file: URL { Self.folder.appendingPathComponent("library.json") }

    private init() {
        guard let data = try? Data(contentsOf: file) else { return }
        do {
            let contents = try JSONDecoder().decode(Contents.self, from: data)
            notes = contents.notes
            lines = contents.lines
            // Lines left behind by sections deleted in earlier builds.
            prune()
        } catch {
            // Keep the unreadable file instead of overwriting it at the next save.
            try? FileManager.default.moveItem(at: file, to: Self.folder.appendingPathComponent("library-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
        }
    }

    static func attributed(_ note: Note) -> NSAttributedString {
        NSAttributedString(rtf: note.rtf, documentAttributes: nil) ?? NSAttributedString(string: note.text)
    }

    private static func rtf(_ text: NSAttributedString) -> Data {
        text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:]) ?? Data()
    }

    static let bodyAttributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.textColor]
    static let titleAttributes: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 26), .foregroundColor: NSColor.textColor]

    @discardableResult
    func add(_ folder: Folder, title: String) -> UUID {
        let text = NSAttributedString(string: title.isEmpty ? "" : title + "\n", attributes: Self.titleAttributes)
        let note = Note(folder: folder, rtf: Self.rtf(text), text: text.string)
        notes.insert(note, at: 0)
        scheduleSave()
        return note.id
    }

    func append(_ line: String, to id: UUID) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        let text = NSMutableAttributedString(attributedString: Self.attributed(notes[i]))
        text.append(NSAttributedString(string: line + "\n", attributes: Self.bodyAttributes))
        notes[i].rtf = Self.rtf(text)
        notes[i].text = text.string
        notes[i].revision += 1
        scheduleSave()
    }

    /// Splits a note into its title line and the rest.
    static func split(_ text: NSAttributedString) -> (title: NSAttributedString, body: NSAttributedString) {
        let string = text.string as NSString
        var start = 0
        while start < string.length, string.character(at: start) == 10 { start += 1 }
        let newline = string.range(of: "\n", range: NSRange(location: start, length: string.length - start))
        let end = newline.location == NSNotFound ? string.length : newline.location
        let rest = newline.location == NSNotFound ? string.length : NSMaxRange(newline)
        return (text.attributedSubstring(from: NSRange(location: start, length: end - start)),
                text.attributedSubstring(from: NSRange(location: rest, length: string.length - rest)))
    }

    func note(_ id: UUID) -> Note { notes.first { $0.id == id }! }

    /// Saves what the editor shows, which is the note without its title line.
    func edit(_ id: UUID, body: NSAttributedString) {
        guard let note = notes.first(where: { $0.id == id }) else { return }
        replace(id, title: Self.split(Self.attributed(note)).title, body: body)
    }

    func rename(_ id: UUID, _ title: String) {
        guard let note = notes.first(where: { $0.id == id }), title != note.title else { return }
        replace(id, title: NSAttributedString(string: title, attributes: Self.titleAttributes),
                body: Self.split(Self.attributed(note)).body)
    }

    private func replace(_ id: UUID, title: NSAttributedString, body: NSAttributedString) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        let text = NSMutableAttributedString(attributedString: title.length > 0 ? title
            : NSAttributedString(string: "Untitled", attributes: Self.titleAttributes))
        text.append(NSAttributedString(string: "\n", attributes: Self.titleAttributes))
        text.append(body)
        notes[i].rtf = Self.rtf(text)
        notes[i].text = text.string
        scheduleSave()
    }

    func think(_ id: UUID, _ thoughts: String) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[i].thoughts = thoughts
        scheduleSave()
    }

    func delete(_ id: UUID) {
        notes.removeAll { $0.id == id }
        prune()
        scheduleSave()
    }

    private func prune() {
        lines = Quiz.surviving(lines, notes: notes.filter { $0.folder == .subtitles }.map { ($0.id, $0.text) })
    }

    func save(_ line: SavedLine) {
        lines.append(line)
        scheduleSave()
    }

    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { saveNow() }
        }
    }

    func saveNow() {
        do {
            try JSONEncoder().encode(Contents(notes: notes, lines: lines)).write(to: file, options: .atomic)
        } catch {
            NSLog("Bradford: could not save: \(error)")
        }
    }
}
