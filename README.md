<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-escuro.png">
    <img src="docs/assets/banner-claro.png" alt="Foca: record your Mac. The video comes out edited." width="100%">
  </picture>
</p>

<p align="center"><strong>English</strong> · <a href="README.pt-BR.md">Português</a></p>

<p align="center"><a href="https://foca.rafaelcesar.com">Website</a> · <a href="https://foca.rafaelcesar.com/roadmap/">Roadmap</a> · <a href="https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg">Download</a></p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#edit-with-your-ai-agent">AI agent</a> ·
  <a href="#free-and-open-source">Open source</a> ·
  <a href="#install">Install</a> ·
  <a href="#requirements">Requirements</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#license">License</a>
</p>

---

**Foca records your Mac's screen, and the video comes out edited.** While you record, it notes where you clicked, what
you typed and what you said. When you stop, the zoom, the smooth cursor, the background and the captions are already in
place. Want more? Ask Claude Code or Codex, and they edit it for you with the `foca` command.

<!-- DEMO: put the 30-second GIF or video here (screen recording of an agent editing a video with `foca`). -->

## Features

- **Record** the whole screen or a single window, with camera, microphone and the Mac's sound. Global shortcut: <kbd>⌥</kbd><kbd>⇧</kbd><kbd>⌘</kbd><kbd>R</kbd>.
- **Automatic zoom** on clicks on buttons and fields and on text you type, following the cursor without shaking.
- **Redrawn cursor** (smooth, with your choice of style and size) and **click effects**.
- **Keystrokes on screen**, so viewers see the shortcuts you press.
- **Automatic captions**, transcribed on your Mac, with the spoken word highlighted.
- **Cut silences** in one click, keeping the parts where you click or type.
- **Cut by text**: read what you said, select the words to drop and delete them. The video cuts along.
- **Automatic camera**: when the screen sits still and you are just talking, the video shows only you.
- **Clean voice**: background noise comes out of your voice with macOS's own voice isolation.
- **Timeline** that opens already filled in: split, trim, reorder, with transitions, speed from 0.1× to 20×, music and sound effects.
- **Safe recording**: Foca warns you when the microphone is muted and recovers the recording if the app quits midway.
- **Aspect ratios**: auto, 16:9, 1:1, 4:5 and 9:16. In vertical, the camera follows your face.
- **Backgrounds and frame**: wallpaper, gradient, color or photo, with adjustable blur, margin, corners and shadow.
- **Export** MP4 up to 4K at 30 or 60 fps, or a **GIF that always fits in 10 MB** (GitHub's limit).
- **Interface in 5 languages**: English, Simplified Chinese, Spanish, Brazilian Portuguese and French.

Recordings live in `~/Movies/Foca`, one `.foca` folder each. The raw recording is never modified: your edits go to an
`edits.json` next to it, so you can always go back.

## Edit with your AI agent

Foca has no AI of its own. Your agent (Claude Code or Codex) does the thinking, and Foca is its tool. The app
installs a `foca` command and a skill that teaches the agent how to use it. Run from a terminal, the same app reads, edits and
exports recordings without opening a window. If the recording is open in the editor, each change shows up there
live, and you can undo it.

Just ask:

| You say | The agent runs |
|---|---|
| "Cut the silences." | `foca cut-silences last` |
| "Make it vertical for Reels." | `foca aspect last 9:16` |
| "Make a GIF from 0:12 to 0:20." | `foca export last demo.gif --start 12 --end 20` |
| "Export it in 1080p." | `foca export last ~/Desktop/video.mp4 --resolution 1080` |

For bigger jobs ("edit the whole video"), it reads the transcript, cuts stutters and restarts word by word, reorders
parts, fixes the captions and checks the zooms. Every command is in [docs/comando-foca.md](docs/comando-foca.md) (written in Portuguese, which is what the agent reads).

Nothing leaves your Mac except what your own agent already sends to its provider.

## Free and open source

Foca is free, with everything unlocked, no account and no sign-in. The code is open under the [MIT license](LICENSE).

If Foca saves you time, you can [donate](https://foca.rafaelcesar.com/donate/) through GitHub Sponsors, PayPal, Buy Me a
Coffee or Ko-fi. Donations pay, for example, for the Apple developer account that removes the "Open Anyway" step below.

## Install

[Download Foca.dmg](https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg) (always the latest version), open it and drag Foca to Applications. Or, with [Homebrew](https://brew.sh), which also installs the `foca` command:

```bash
brew install --cask rafaelcesartec/foca/foca
```

For Foca (Aurora), the development builds that get new features first: `brew install --cask rafaelcesartec/foca/foca-aurora` (with the `foca-aurora` command).

Foca isn't notarized by Apple yet, so the first time macOS blocks it. To open it:

1. Open Foca. macOS says it could not verify the app: click **Done** (or **OK**).
2. Open **System Settings → Privacy & Security**, scroll down to Security and click **Open Anyway** next to Foca. Confirm with your Mac password.
3. Open Foca again and click **Open**.

Only the first time: after that it opens right away. Every release is signed and ships with a SHA-256 checksum.

Foca updates itself: when a new version is out, it offers to update.

To uninstall, drag Foca to the Trash. Your recordings stay in `~/Movies/Foca`.

## Requirements

- macOS 15 or newer.
- **Automatic captions need macOS 26 or newer** (they use Apple's on-device speech model). Everything else works on macOS 15.
- Permissions, asked on first use:

| Permission | What for | |
|---|---|---|
| Screen recording | Recording the screen and windows | Required |
| Accessibility | Knowing whether a click was on a button or a field, so the zoom lands right | Optional |
| Camera | Showing you in the video | Optional |
| Microphone | Recording your voice | Optional |

## Privacy

No telemetry and no account. Recording, editing, captions and export all happen on your Mac. The only network use is
checking GitHub for a new release, and downloading it when you ask.

## Build from source

```bash
swift build   # compile
swift test    # run the tests
make run      # build, sign and open Foca (Aurora) locally (build/FocaDev.app): a separate app, with its own permissions and recordings folder
```

You need Xcode 26: the app icon and the translated strings are compiled with its tools. Read [AGENTS.md](AGENTS.md) first.

## License

[MIT](LICENSE). The name Foca and the seal icon are trademarks, not covered by the license: see
[TRADEMARK.md](TRADEMARK.md). Contributions are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md).

Made by Rafael César ([GitHub](https://github.com/rafaelcesartec) · [rafaelcesar.com](https://rafaelcesar.com)).
