# Bradford: system design outline

A free, local-first Mac app for dictation, live translated captions and meeting notes.

**Target Mac:** M4 Pro, 24 GB memory, macOS 15.6. Built with Xcode 26.2 and Swift.

## 1. Goals

- Dictate into any app, with no usage limits.
- Show live English captions for English, Spanish, Chinese and Japanese audio playing on the Mac.
- Record meetings and keep their transcripts and notes.
- Run models on the device. No accounts, API keys or fees.

Not in version 1: Windows or mobile, cloud sync, teams, telling apart individual remote speakers.

## 2. What you see

### Overlay

| State | Behavior |
|---|---|
| Collapsed | A small tab, bottom center by default |
| Hover | The bar stretches and splits into three icon buttons with a smooth, interpolated transition, and reverses on leave |
| Drag | Moves and snaps to the bottom, a side or a corner; the position is remembered |
| Active | Active modes stay expanded and animated; inactive buttons hide |

Every button is black with a gray outline. Hovering one shows its name (and shortcut) in a bubble above it. The overlay has no other instructions.

Buttons, left to right:

1. **Dictate** (microphone): start or stop dictation.
2. **Captions** (translate icon): the left half of a pill turns subtitles on or off. On hover, an up arrow slides out as the right half and opens a panel with the spoken language (Auto, English, Spanish, Chinese, Japanese), show-original text and text size.
3. **Meeting notes** (record icon): record system audio and microphone, turn captions on, and save a meeting.

#### Active animations

An active button's solid black turns into a blurred, feathered surface, and its icon animates with the volume.

| Mode | Animation | Reacts to |
|---|---|---|
| Dictation | A wide capsule of white vertical pills, tall in the middle and thin at the sides, flowing right to left | Microphone volume |
| Captions | The translate icon stretches apart; the language character and "A" squash and stretch | System audio volume |
| Meeting notes | A pencil scribbles a line that scrolls left | Volume and pitch of both inputs |

Caption characters follow the chosen language (Japanese あ, Chinese 中, Spanish Ñ; Auto 文 until a language is detected).

**Several at once:** each mode keeps its own slot. Only the highest-priority one is full size (Dictation, then Meeting notes, then Captions); the others shrink but keep animating. Turning on meeting notes turns captions on; captions can be hidden without stopping the recording.

Captions appear at the bottom of the screen, above the overlay, in their own click-through window.

### Shortcuts

| Keys | Action |
|---|---|
| Double-tap left Control | Start or stop dictation |
| Double-tap right Command | Start or stop captions |

Both will be changeable in Settings.

### Main window

Dark gray with blue accents. A semi-transparent frosted sidebar surrounds an inset, rounded content panel.

- **Sidebar:** Home; Notes folders (Meeting notes, Dictation, Saved subtitles) with counts; Learn.
- **Home:** a fixed status line and buttons over a scrolling recent list, and words from the current recording drifting one at a time around the content column, New meeting, New transcript and New dictation buttons, and recent activity. Dictation has its own language setting, separate from the captions audio language.
- **Notes folders:** a homepage of past notes grouped by day, with an overview of the hovered note. A note opens full width with a serif title, a Recent menu, and (except dictation) My thoughts and Transcript tabs. There is no Summary tab yet.
- **Learn:** language quizzes made from saved subtitles, grouped by detected language.
- **Toolbar:** new, delete, search, text styles, bold, italic, highlight, checklist and table.
- **Settings:** languages, shortcuts, microphone, models, storage. Its place in the window is not decided.

## 3. Architecture

```
Microphone ──────┐
                 ├─> Audio capture ─> Voice activity ─> Speech-to-text + language ID
System audio ────┘                    detection                  │
                                       ┌─────────────────────────┼──────────────────────┐
                                       v                         v                      v
                                   Dictation                 Captions                Meetings
                                   paste at cursor           translate, show         save, summarize
```

| Module | Job | Built with |
|---|---|---|
| App shell | Menu bar item, main window | SwiftUI |
| Overlay | Floating tab and caption window | AppKit `NSPanel` hosting SwiftUI |
| Hotkeys | Detect double-taps of right-side keys | `CGEventTap` |
| Audio capture | Microphone and system audio | `AVAudioEngine`, Core Audio process taps |
| Speech engine | Audio to text, detect language | WhisperKit |
| Translation | Text to target language | Apple Translation framework |
| Text insertion | Put dictated text in the active app | Pasteboard plus simulated Command-V, then restore the clipboard |
| Note editor | Rich text, checklists and tables | `NSTextView` (TextKit) |
| Meeting summaries | Summaries and action items | Small local LLM through MLX |
| Storage | Meetings, notes, segments, settings | SwiftData; audio as local files |

## 4. How the overlay works

- A borderless, non-activating `NSPanel`: clicking it does not take focus from the app you are typing in.
- Floating window level, set to join all Spaces and appear over full-screen apps.
- A tracking area detects hover and animates between the tab and the three buttons.
- On drag release it snaps to the nearest allowed spot on the current screen.
- The caption window ignores mouse events, except while you are repositioning it.

## 5. Models

| Job | First choice | Why | Fallback |
|---|---|---|---|
| Speech-to-text | Whisper large-v3-turbo (compressed, about 630 MB) | Covers all four languages and detects which is spoken | Parakeet TDT v3 through FluidAudio for faster English and Spanish dictation; it does not cover Chinese or Japanese |
| Translation | Apple Translation | Free, on-device, already in macOS 15 | A local translation model if quality is not good enough |
| Summaries | A 4 to 8 billion parameter instruct model, 4-bit | Should fit comfortably in 24 GB | Skip summaries and keep transcripts |

Spanish, Chinese and Japanese are translated to English; English is shown as transcribed. Dictation types the language you speak, without translating it.

The speech engine sits behind one interface, so the model can be swapped without touching the features.

Models download once; after that the features are meant to work offline.

## 6. The three flows

**Dictation:** double-tap, record the microphone, double-tap again, transcribe, paste. A later step can use the local LLM to remove filler words.

**Captions:** tap system audio, split at pauses (with a maximum chunk length), show a draft line, replace it with the final transcription, translate, display. Expect a few seconds of delay; this needs measuring.

**Meeting notes:** capture both streams separately and label them "You" (microphone) and "Others" (system audio). Save segments as they arrive so a crash loses little. Summarize when the meeting ends. Headphones keep remote voices out of the microphone.

**Saved subtitles and Learn:** when "Save subtitles" is on, store each line with its original text, English translation and detected language. A local LLM turns saved lines into quiz questions (meaning, then fill in the blank). Check generated answers against the stored translation, and let bad questions be discarded.

**Dictation history:** each dictation is also saved to the Dictation folder.

## 7. Permissions and privacy

| Permission | Needed for |
|---|---|
| Microphone | Dictation, meetings |
| System audio recording | Captions, meetings |
| Accessibility and Input Monitoring | Global shortcuts, pasting text |

- Audio and text stay on the Mac.
- Sign builds with a free Apple Development certificate, so macOS is less likely to ask for permissions again after each rebuild.
- Get consent before recording other people.

## 8. Build order

1. **Overlay and shortcuts:** tab, hover, snapping, double-taps.
2. **Dictation:** microphone, Whisper, paste.
3. **Captions:** system audio, streaming, translation, language menu.
4. **Meetings:** recording, storage, main window.
5. **Notes:** list, editor and annotation tools.
6. **Learn:** saved subtitles and quiz generation.
7. **Polish:** summaries, filler-word cleanup, settings.

## 9. Risks to test early

- Whether Whisper is fast and stable enough on short chunks for live captions.
- Language detection on short or mixed-language audio.
- Whether translation into English reads well, especially from Japanese and Chinese in short chunks.
- Whether WhisperKit's open-source streaming is enough, or chunking must be written here.
- Core Audio taps can return silence without an error if permission is missing.

## 10. Open questions

- Dictating during a meeting: should that speech also appear in the meeting transcript?
- Should subtitle saving be on or off by default?

- Should meeting audio be kept, or only the text?

## 11. What the first build does differently

- Storage is a single JSON file in `~/Library/Application Support/Bradford`, not SwiftData. Audio is not kept.
- Shortcuts use `NSEvent` monitors rather than `CGEventTap`.
- Captions finalise at each pause (or every 6 seconds), with a draft line while the sentence is spoken.
- Not built yet: meeting summaries, filler-word cleanup, shortcut and microphone settings.
- Learn builds multiple-choice questions directly from saved subtitles, without a local LLM.

Latency and cleanup: dictation is transcribed phrase by phrase while recording; captions show a draft while a sentence is spoken; stutters, hesitations and spoken corrections are removed by rules, not a language model. Deleting a saved subtitle section removes its lines from Learn.
