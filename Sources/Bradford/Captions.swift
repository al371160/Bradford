import AppKit
import Combine
import SwiftUI
import Translation

/// Runs Apple's on-device translation. macOS 15 only hands out sessions through a SwiftUI view.
@MainActor
final class Translator: ObservableObject {
    @Published var configuration: TranslationSession.Configuration?
    private var text = ""
    private var reply: CheckedContinuation<String?, Never>?
    private var previous: Task<String?, Never>?

    func translate(_ input: String, from language: String) async -> String? {
        let earlier = previous
        let task = Task { () -> String? in
            _ = await earlier?.value
            return await self.send(input, from: language)
        }
        previous = task
        return await task.value
    }

    private func send(_ input: String, from language: String) async -> String? {
        await withCheckedContinuation { continuation in
            text = input
            reply = continuation
            let source = Locale.Language(identifier: language == "zh" ? "zh-Hans" : language)
            if configuration?.source == source { configuration?.invalidate() }
            else { configuration = .init(source: source, target: Locale.Language(identifier: "en")) }
            // Do not wait forever if the system never starts the session.
            let pending = input
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(60))
                if self?.text == pending { self?.finish(nil) }
            }
        }
    }

    func run(_ session: TranslationSession) async {
        guard reply != nil else { return }
        let result = try? await session.translate(text).targetText
        finish(result)
    }

    private func finish(_ result: String?) {
        reply?.resume(returning: result)
        reply = nil
        text = ""
    }
}

struct Caption: Equatable {
    var original: String
    var english: String
}

/// Subtitles along the bottom of the screen. Clicks pass straight through.
@MainActor
final class CaptionController {
    private let panel = OverlayPanel.make(size: CGSize(width: 960, height: 180))

    private var watcher: AnyCancellable?

    init(state: AppState) {
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.contentView = NSHostingView(rootView: CaptionView(translator: state.translator).environmentObject(state))
        place()
        // Stays ordered in, though invisible when empty, so the translation task can run.
        panel.orderFrontRegardless()
        // Captions appear on whichever screen you are using when you turn them on.
        watcher = state.$captionsOn.removeDuplicates().filter { $0 }.sink { [weak self] _ in self?.place() }
    }

    private func place() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.screens.first
        guard let frame = screen?.visibleFrame else { return }
        panel.setFrameOrigin(CGPoint(x: frame.midX - 480, y: frame.minY + 74))
    }
}

private struct CaptionView: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var translator: Translator

    var body: some View {
        VStack {
            Spacer()
            if let caption = state.caption {
                VStack(spacing: 4) {
                    if state.showOriginal && !caption.original.isEmpty && caption.original != caption.english {
                        Text(caption.original).font(.system(size: state.textSize * 0.65)).foregroundStyle(.secondary)
                    }
                    Text(caption.english).font(.system(size: state.textSize))
                }
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .translationTask(translator.configuration) { session in
            await translator.run(session)
        }
    }
}
