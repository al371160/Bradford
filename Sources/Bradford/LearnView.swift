import BradfordCore
import SwiftUI

struct LearnView: View {
    @EnvironmentObject private var store: Store
    @State private var language = "ja"
    @State private var quiz: [Question] = []
    @State private var index = 0
    @State private var chosen: Int?

    private let languages = [("ja", "Japanese"), ("es", "Spanish"), ("zh", "Chinese")]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Learn").font(.system(size: 28, design: .serif))
            Text("Quizzes made from your saved subtitles.").foregroundStyle(.secondary)
            Dropdown(items: languages.map { code, name in
                DropdownItem(title: name, checked: code == language) { language = code }
            }) {
                HStack(spacing: 8) {
                    Text(languages.first { $0.0 == language }?.1 ?? "")
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12).frame(height: 32)
                .hoverFill(rest: 0.07, over: 0.14)
            }
            .accessibilityLabel("Language")
            if quiz.isEmpty {
                Text("Turn on “Save subtitles for Learn” and watch something in this language. A quiz needs at least three saved lines.")
                    .foregroundStyle(.secondary).frame(maxWidth: 420, alignment: .leading)
            } else {
                question(quiz[index % quiz.count])
            }
            Spacer()
        }
        .padding(44)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear(perform: rebuild)
        .onChange(of: language) { rebuild() }
        .onChange(of: store.lines.count) { old, new in
            if quiz.isEmpty || new < old { rebuild() }
        }
    }

    private func rebuild() {
        var random = SystemRandomNumberGenerator()
        quiz = Quiz.make(from: store.lines, language: language, using: &random)
        index = 0
        chosen = nil
    }

    private func question(_ q: Question) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Question \(index % quiz.count + 1) of \(quiz.count). What does this mean?").font(.caption).foregroundStyle(.secondary)
            Text(q.prompt).font(.title2)
            ForEach(q.choices.indices, id: \.self) { i in
                Button { if chosen == nil { chosen = i } } label: {
                    Text(q.choices[i]).frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(color(i, q), in: RoundedRectangle(cornerRadius: 9))
                        .hoverFill(radius: 9, over: chosen == nil ? 0.08 : 0)
                        .animation(.fade, value: chosen)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.gray.opacity(0.6)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let chosen {
                HStack {
                    Text(chosen == q.answer ? "Correct" : "Not quite. The answer is highlighted.")
                    Spacer()
                    Button("Next") { index += 1; self.chosen = nil }
                        .buttonStyle(Chip(primary: true))
                }
            }
        }
        .padding(22)
        .frame(width: 500)
        .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 14))
    }

    private func color(_ i: Int, _ q: Question) -> Color {
        guard let chosen else { return .clear }
        return i == q.answer ? .green.opacity(0.35) : i == chosen ? .red.opacity(0.35) : .clear
    }
}
