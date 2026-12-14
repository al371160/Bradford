# Bradford

A local Mac app for dictation, live English captions and meeting notes. Audio and text stay on your Mac.

Requires macOS 15 or later on Apple silicon, and Xcode to build.

## Build and run

```bash
./scripts/build.sh && open dist/Bradford.app
```

On first launch it downloads the speech model (about 630 MB).

## Use

| Action | How |
|---|---|
| Dictate into any app | Double-tap left Control, speak, double-tap again |
| Live captions | Double-tap right Command |
| Meeting notes | Hover the bar at the bottom of the screen, press the record button |
| Move the bar | Drag it to the bottom, a side or a bottom corner |

## Permissions

macOS asks as each is first needed:

- **Accessibility:** for the shortcuts and for pasting dictated text. Quit and reopen Bradford after allowing it.
- **Microphone:** dictation and meetings.
- **System Audio Recording:** captions and meetings.
- Translation may ask to download a language the first time you use it.

## Tests

```bash
swift test
```
