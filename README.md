<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-escuro.jpg">
    <img src="docs/assets/banner-claro.jpg" alt="Foca — Record your screen. Skip the edit." width="100%">
  </picture>
</p>

<p align="center">
  <strong><a href="https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg">Download for Mac</a></strong> ·
  <a href="https://foca.rafaelcesar.com/#comparar">Watch the demo · 28s</a> ·
  <a href="#install">Install</a> ·
  <a href="https://foca.rafaelcesar.com/roadmap/">Roadmap</a> ·
  <a href="README.pt-BR.md" lang="pt-BR">Português</a>
</p>

**Foca is a free, open-source screen recorder for Mac.** Record a walkthrough at your usual pace. Foca zooms in on the controls you click and follows the text as you type. You can adjust every zoom afterward.

Or ask Claude Code or Codex. Your agent records the demo, checks what made it into the video, edits it and adds a presenter. [See how](#record-and-edit-with-your-ai-agent).

## One recording, two views

Watch the command palette, the Python code, then the output in the terminal. **On the left**, the original recording. **On the right**, the same moments with Foca.

<a href="https://foca.rafaelcesar.com/#comparar">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/assets/foca-demo.png">
    <img src="docs/assets/foca-demo.gif" width="100%" alt="VS Code side by side. The full window stays on the left while Foca zooms in on the code and then the terminal on the right.">
  </picture>
</a>

[Pause and scrub through the full comparison →](https://foca.rafaelcesar.com/#comparar)

## Install

**macOS 15 or later · Apple Silicon and Intel · No account required**

[Download Foca.dmg](https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg), open it and drag Foca to Applications. Foca is signed with a Developer ID and notarized by Apple. It offers updates when a new version is available.

<details>
<summary>Install with Homebrew or a shell script</summary>

With [Homebrew](https://brew.sh), including the `foca` command:

```bash
brew install --cask rafaelcesartec/foca/foca
```

Or run the [installer](site/public/install.sh) in Terminal:

```bash
curl -fsSL https://foca.rafaelcesar.com/install.sh | bash
```

</details>

## Your first recording

1. **Choose a screen or window** from the seal in the menu bar. Add your camera, microphone or Mac audio if you need them.
2. **Record your walkthrough.** Press <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>R</kbd> to start or stop and <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>P</kbd> to pause or resume.
3. **Review the purple blocks.** Each one is an automatic zoom. Drag its edges to change the timing, click to adjust the framing or delete it to show the full screen.

[![Foca editor with the screen preview, background controls and purple zoom blocks beneath the recording](site/public/img/editor-2000.webp)](site/public/img/editor-2784.webp)

## Features

| What you're making | What to try |
| --- | --- |
| A bug report | Show keyboard shortcuts and highlight clicks. Export the steps as a GIF that fits in 10 MB. |
| A narrated tutorial | Isolate your voice, cut silent stretches and keep the parts where you're clicking or typing. |
| A second take | Select the false start in the transcript and delete it. Foca cuts the matching video and audio together. |
| A vertical demo | Choose 9:16. Put your camera above the screen and let the view follow the cursor. |
| A product launch | Add a background, adjust the margins and shadow, then export an MP4 in H.264 or HEVC at up to 4K and 60 fps. |

Automatic captions and transcript editing require **macOS 26 or later**. You can highlight each word as you say it or export subtitles as an SRT file.

[Explore all features](https://foca.rafaelcesar.com/features/) · [See what's coming](https://foca.rafaelcesar.com/roadmap/)

## Record and edit with your AI agent

> Record a tutorial in the VS Code window. Wait three seconds, check the first action in the preview, then save the project.

An agent with local command access can use `foca record sources` to choose a window or display and `foca record status` to check the app’s permissions. Once recording starts, `foca record preview` shows a raw frame. The camera, microphone and system audio are off by default for CLI recordings. You can pause or stop from the menu bar at any time.

> Make a GIF of the bug from 0:02 to 0:10. Then export a vertical copy of the full demo for Reels.

Ask Claude Code or Codex, or run the same commands yourself. `last` means the most recent recording. These exports leave the project's aspect ratio unchanged.

```bash
foca export last bug.gif --start 2 --end 10
foca export last demo.mp4 --aspect 9:16 --resolution 1080
```

After editing, run `foca narration` with the project ID to prepare a script by scene. Import a presenter video from your preferred tool with `foca add-presenter` or **Video → Import presenter**. Its voice replaces the microphone during the clip. Use `--audio off` to keep the original voice.

Find projects with `foca list --search tutorial`. Use the project's `name` with `foca project duplicate` to make a separate edit. `foca settings` shows your recording defaults and `foca styles` lists reusable looks.

On first launch or in Settings → Agents, choose where to install the Foca skill. Claude Code uses `.claude`. Codex, Antigravity and Grok Build can share `.agents`. If you ask an agent to edit the project, the changes appear in the open editor and you can undo them.

[Read the CLI guide in Portuguese](docs/comando-foca.md)

## Privacy

Recording, editing, transcription and export run on your Mac. Each recording has its own `.foca` folder in `~/Movies/Foca` by default. Edits live in `edits.json`, so the original stays intact even if you remove the app.

Screen recording permission is required to capture a screen or window. Accessibility helps Foca recognize controls and follow typing. Camera and microphone access are optional.

Usage data and crash reports are opt-in. If you use an AI agent, it may send material to its provider. [Privacy policy](https://foca.rafaelcesar.com/privacy/)

## Build from source

Foca is written in Swift with SwiftUI and AppKit. Use Xcode 26 and read [the project guide](AGENTS.md) before making changes.

```bash
swift build
swift test
make run
```

`make run` opens **Foca Dev**, a separate app with its own permissions and recordings in `~/Movies/Foca Dev`.

## License

The code is [MIT licensed](LICENSE). The Foca name and seal icon are covered separately by the [trademark policy](TRADEMARK.md).

Made by [Rafael César](https://rafaelcesar.com). [Contribute](CONTRIBUTING.md) or [help cover signing and notarization costs](https://foca.rafaelcesar.com/donate/).
