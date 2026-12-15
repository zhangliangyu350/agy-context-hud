<p align="center">
  <img src="docs/hero-banner.jpg" alt="AgyContextHUD Hero Banner" width="100%" />
</p>

<h1 align="center">AgyContextHUD</h1>

<p align="center">
  <strong>Minimalist macOS floating context usage HUD for Antigravity.</strong><br/>
  Pure SwiftUI + AppKit · Zero third-party dependencies · Read-only local log parsing · Multi-monitor auto-follow
</p>

<p align="center">
  <a href="https://github.com/zhangliangyu350/agy-context-hud/releases"><img src="https://img.shields.io/github/v/release/zhangliangyu350/agy-context-hud?style=flat-square&color=18191D" alt="Release"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-18191D?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5%20%7C%20SwiftUI%20%2B%20AppKit-18191D?style=flat-square&logo=swift&logoColor=white" alt="Swift">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-18191D?style=flat-square" alt="MIT License"></a>
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

---

## Why AgyContextHUD?

Long Antigravity coding sessions silently grow toward the `512k` auto-compaction ceiling. Once a session compacts repeatedly or builds up a heavy post-compaction baseline, context degrades before you notice.

**AgyContextHUD** stays unobtrusively floating in the corner of whichever monitor Antigravity is on — giving you live token awareness, compaction health, and one-click session inspection without stealing window focus or requiring Screen Recording / Accessibility permissions.

---

## Visual Overview

<p align="center">
  <img src="docs/theme-showcase.jpg" alt="Light Mode and Dark Mode Showcase" width="100%" />
</p>

<p align="center">
  <img src="docs/features-overview.jpg" alt="Multi-Monitor Auto-Follow and In-Place Expand" width="100%" />
</p>

---

## Features

- **Unobtrusive 28px Floating Pill**
  - Displays real-time context usage at a glance (`● 132k / 512k · 26% CP1`).
  - Translucent (`78%` idle) and snaps to `100%` clarity on hover; never steals focus (`nonactivatingPanel`).
- **Seamless In-Place Detail Card**
  - Click the pill to expand into a draggable detail card from the exact same corner with zero layout jump.
  - Visual progress bar marking `220k` advisory, `350k` warning, and `512k` compaction ceiling.
  - At-a-glance tiles for **Peak Context**, **Compaction Count (`CP`)**, and **Post-Compaction Baseline**.
  - Lists the 6 most recent active (unarchived) sessions — click any row to preview its breakdown while expanded; collapsing automatically returns to the active Antigravity session.
- **Multi-Monitor Auto-Follow (Zero Extra Permissions)**
  - Automatically detects which display hosts the active Antigravity window (or the frontmost app window in **All Desktops** mode) using `CGWindowListCopyWindowInfo` — no Accessibility or Screen Recording permission prompts.
  - Remembers relative corner offsets (`left/right` + `top/bottom` margins) across displays of different sizes and handles display hot-plug / arrangement changes cleanly.
- **Accurate Read-Only Transcript Parsing**
  - Strictly read-only scanning of `~/.gemini/{antigravity,antigravity-ide,antigravity-cli}/brain/*/.system_generated/logs/transcript.jsonl` and `annotations/*.pbtxt`.
  - Automatically follows the conversation you click in Antigravity via `last_user_view_time`, excludes archived sessions, deduplicates rewind steps, and estimates `~XXk` right after `/compact` before the next model turn.
- **Adaptive Minimalist Theme**
  - Cold-white (`#FFFFFF`) in Light Mode and neutral graphite (`#1B1C1F`) in Dark Mode.
  - Footer controls for `仅 AGY ✓ / 全桌面` (Antigravity-only vs. All Desktops), `复位` (reset to active display top-right), and `退出` (quit).

---

## Install & Run

### Option 1: Download Prebuilt App (Recommended)

Download the latest Universal (`Apple Silicon + Intel`) release zip from [**GitHub Releases**](https://github.com/zhangliangyu350/agy-context-hud/releases):

1. Unzip `AgyContextHUD-v2.0.0-universal.zip` and drag `AgyContextHUD.app` into `/Applications`.
2. Because the app is ad-hoc / unsigned, run once to clear the macOS quarantine attribute (or right-click → **Open**):
   ```bash
   xattr -dr com.apple.quarantine /Applications/AgyContextHUD.app
   open /Applications/AgyContextHUD.app
   ```

### Option 2: Build from Source

Requires **macOS 14+** and **Xcode Command Line Tools** (`swiftc`). No Xcode project or external packages needed:

```bash
git clone https://github.com/zhangliangyu350/agy-context-hud.git
cd agy-context-hud
./build.sh
open -n ./AgyContextHUD.app
```

Optional CLI self-test to inspect parsed recent sessions in your terminal:

```bash
./AgyContextHUD.app/Contents/MacOS/AgyContextHUD --selftest
```

---

## Project Structure

```text
.
├── Sources/
│   ├── TranscriptAnalyzer.swift   # Read-only transcript & annotation parser, health scoring
│   ├── HUDViews.swift             # Adaptive theme, HUDStore, floating pill & detail card SwiftUI views
│   ├── PanelHosting.swift         # Non-activating NSPanel & click-vs-drag hosting views
│   ├── DisplayLocator.swift       # Multi-monitor window lookup & relative corner anchor persistence
│   └── main.swift                 # AppDelegate orchestration, lifecycle & CLI self-test entry
├── docs/                          # README showcase assets
├── build.sh                       # One-step swiftc compiler & .app bundler (macOS 14+)
├── README.md                      # English documentation
├── README.zh-CN.md                # Simplified Chinese documentation
└── LICENSE                        # MIT License
```

---

## Privacy & Security

- **100% local & read-only**: Only reads local Antigravity transcript/annotation files under `~/.gemini/` — never writes to Antigravity data, never makes network requests, and collects zero telemetry.
- **Zero system permissions**: Does not require Accessibility, Input Monitoring, or Screen Recording access.

---

## License

[MIT](LICENSE) © 2026 zhangliangyu350
