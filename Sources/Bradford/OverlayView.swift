import BradfordCore
import SwiftUI

private enum Slot { case dictate, captions, meeting }
private enum Shape3 { case full, tab, gone }

struct OverlayView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var meter: LevelMeter
    let move: () -> Void
    let drop: () -> Void

    @State private var hovering = false
    @State private var tip: Slot?
    @State private var showSettings = false
    @State private var closing: Task<Void, Never>?

    /// Waits a moment before closing, so crossing a gap between the bar and its panel doesn't dismiss it.
    private func hover(_ inside: Bool) {
        closing?.cancel()
        if inside { hovering = true; return }
        closing = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            tip = nil
            showSettings = false
            hovering = false
        }
    }

    private var sideways: Bool { state.anchor == .left || state.anchor == .right }
    private var expanded: Bool { hovering || showSettings }
    private var active: Bool { state.dictating || state.transcribing || state.captionsOn || state.meetingOn }
    private var primary: Slot { state.dictating || state.transcribing ? .dictate : state.meetingOn ? .meeting : .captions }

    private var alignment: Alignment {
        switch state.anchor {
        case .bottom: .bottom
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        case .left: .leading
        case .right: .trailing
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            if showSettings {
                settings.transition(.opacity.combined(with: .offset(y: 10)).combined(with: .scale(scale: 0.95, anchor: .bottom)))
            }
            if let message = state.message { bubble(Text(message)) }
            bar
        }
        .contentShape(Rectangle())
        .onHover(perform: hover)
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        // Both directions bounce; closing is a little slower so it does not read as a snap.
        .animation(expanded ? .spring(response: 0.27, dampingFraction: 0.55) : .spring(response: 0.34, dampingFraction: 0.62), value: expanded)
        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: showSettings)
        .animation(.spring(response: 0.27, dampingFraction: 0.58), value: state.dictating)
        .animation(.spring(response: 0.27, dampingFraction: 0.58), value: state.transcribing)
        .animation(.spring(response: 0.27, dampingFraction: 0.58), value: state.captionsOn)
        .animation(.spring(response: 0.27, dampingFraction: 0.58), value: state.meetingOn)
    }

    private var bar: some View {
        let layout = sideways ? AnyLayout(VStackLayout(spacing: expanded || active ? 8 : 0))
                              : AnyLayout(HStackLayout(spacing: expanded || active ? 8 : 0))
        return layout {
            dictateButton
            captionButton
            meetingButton
        }
        .overlay {
            // Collapsed, the three parts share one outline so there are no dividers.
            Capsule().stroke(.gray.opacity(0.9), lineWidth: 1).opacity(expanded || active ? 0 : 1)
        }
        .padding(6)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { _ in move() }.onEnded { _ in drop() })
    }

    private func shape(_ on: Bool) -> Shape3 { expanded || on ? .full : active ? .gone : .tab }

    private func radii(_ slot: Slot, _ s: Shape3) -> RectangleCornerRadii {
        guard s == .tab else { return .init(topLeading: 22, bottomLeading: 22, bottomTrailing: 22, topTrailing: 22) }
        let first: CGFloat = slot == .dictate ? 5 : 0
        let last: CGFloat = slot == .meeting ? 5 : 0
        return sideways ? .init(topLeading: first, bottomLeading: last, bottomTrailing: last, topTrailing: first)
                        : .init(topLeading: first, bottomLeading: first, bottomTrailing: last, topTrailing: last)
    }

    private func surface<Content: View>(_ slot: Slot, on: Bool, width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        let s = shape(on)
        let w: CGFloat = s == .full ? width : s == .tab ? (sideways ? 10 : 22) : 0
        let h: CGFloat = s == .full ? 44 : s == .tab ? (sideways ? 22 : 10) : (sideways ? 0 : 10)
        let outline = UnevenRoundedRectangle(cornerRadii: radii(slot, s), style: .continuous)
        return content()
            .opacity(s == .full ? 1 : 0)
            .frame(width: w, height: h)
            .background {
                ZStack {
                    outline.fill(.ultraThinMaterial)
                    outline.fill(Color(white: 0.11).opacity(0.55))
                }
                .shadow(color: .black.opacity(on ? 0.5 : 0), radius: 10)
            }
            .overlay { outline.stroke(on ? .white.opacity(0.14) : .gray.opacity(0.9), lineWidth: 1).opacity(s == .full ? 1 : 0) }
            .clipShape(outline)
            .opacity(s == .gone ? 0 : 1)
            .foregroundStyle(.white)
    }

    private var dictateButton: some View {
        let on = state.dictating || state.transcribing
        return surface(.dictate, on: on, width: on ? 156 : 44) {
            Button { state.toggleDictation() } label: {
                Group {
                    if state.transcribing { ProgressView().controlSize(.small) }
                    else if state.dictating { Waveform(levels: meter.mic) }
                    else { Image(systemName: "mic.fill").font(.system(size: 17)) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dictate")
        }
        .modifier(Tip(slot: .dictate, tip: $tip, text: Text("Dictate ") + Text("left ⌃ ⌃").bold(), anchor: state.anchor))
    }

    private var captionButton: some View {
        let on = state.captionsOn
        let width: CGFloat = !on ? 44 : primary == .captions ? 100 : 66
        let arrow = expanded && (tip == .captions || showSettings)
        return surface(.captions, on: on, width: width + (arrow ? 39.5 : 0)) {
            HStack(spacing: 0) {
                Button { state.toggleCaptions() } label: {
                    Group {
                        if on { StretchGlyphs(language: state.language, level: meter.system.last ?? 0, tick: meter.tick, large: primary == .captions) }
                        else { Image(systemName: "translate").font(.system(size: 18)) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Matches the space right of the arrow: the wide translate icon needs 5.5pt more.
                    .padding(.leading, arrow ? 5.5 : 0)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Live captions")
                Button { showSettings.toggle() } label: {
                    Image(systemName: "chevron.up").font(.system(size: 12, weight: .bold))
                        .frame(width: arrow ? 30 : 0).frame(maxHeight: .infinity)
                        .padding(.trailing, arrow ? 4 : 0)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(arrow ? 1 : 0)
                .accessibilityLabel("Caption settings")
            }
        }
        .animation(.spring(response: 0.23, dampingFraction: 0.6), value: arrow)
        .modifier(Tip(slot: .captions, tip: $tip, text: Text("Live captions ") + Text("right ⌘ ⌘").bold(), anchor: state.anchor, hidden: showSettings))
    }

    private var meetingButton: some View {
        let on = state.meetingOn
        let width: CGFloat = !on ? 44 : primary == .meeting ? 104 : 66
        return surface(.meeting, on: on, width: width) {
            Button { state.toggleMeeting() } label: {
                Group {
                    if on { Scribble(levels: meter.mixed, pitch: meter.pitch) }
                    else { Image(systemName: "record.circle").font(.system(size: 21)) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Meeting notes")
        }
        .modifier(Tip(slot: .meeting, tip: $tip, text: Text("Meeting notes"), anchor: state.anchor))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Live captions", isOn: Binding(get: { state.captionsOn }, set: { _ in state.toggleCaptions() }))
            Divider()
            Picker("Audio language", selection: $state.language) {
                ForEach(SpokenLanguage.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline)
            Picker("Text size", selection: $state.textSize) {
                Text("S").tag(17.0); Text("M").tag(22.0); Text("L").tag(28.0)
            }
            .pickerStyle(.segmented)
            Toggle("Show original text", isOn: $state.showOriginal)
            Toggle("Save subtitles for Learn", isOn: $state.saveSubtitles)
            LabeledContent("Subtitle language", value: "English").foregroundStyle(.secondary)
            Button("Done") { showSettings = false }
        }
        .toggleStyle(.checkbox)
        .padding(14)
        .frame(width: 280)
        .background {
            RoundedRectangle(cornerRadius: 16).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.11).opacity(0.75))
        }
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(.gray.opacity(0.7)) }
    }

    private func bubble(_ text: Text) -> some View {
        text.font(.system(size: 13)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.9)))
            .overlay(Capsule().stroke(.gray.opacity(0.6)))
    }
}

/// The name bubble shown beside a hovered button.
private struct Tip: ViewModifier {
    let slot: Slot
    @Binding var tip: Slot?
    let text: Text
    let anchor: OverlayAnchor
    var hidden = false

    func body(content: Content) -> some View {
        content
            .onHover { if $0 { tip = slot } else if tip == slot { tip = nil } }
            .overlay(alignment: anchor == .left ? .leading : anchor == .right ? .trailing : .top) {
                if tip == slot && !hidden {
                    text.font(.system(size: 13)).foregroundStyle(.white).fixedSize()
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(.black.opacity(0.92)))
                        .overlay(Capsule().stroke(.gray.opacity(0.6)))
                        .offset(x: anchor == .left ? 56 : anchor == .right ? -56 : 0,
                                y: anchor == .left || anchor == .right ? 0 : -48)
                        .allowsHitTesting(false)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: tip == slot && !hidden)
            .zIndex(tip == slot ? 1 : 0)
    }
}
