# SourceShift User Guide

> A tiny macOS menu bar utility that switches your LG monitor's input source (Type C / DP / HDMI1 / HDMI2) over DDC/CI — without ever touching the monitor.
>
> [中文版 →](USER_GUIDE.zh-CN.md)

---

## Contents

1. [Use Cases](#use-cases)
2. [Features](#features)
3. [How to Use](#how-to-use)
4. [Scope & Limitations](#scope--limitations)
5. [FAQ](#faq)
6. [Uninstall](#uninstall)

---

## Use Cases

SourceShift is useful whenever one LG monitor is shared between multiple devices:

| Scenario | Typical setup | Pain point |
|---|---|---|
| **Two-machine desk** | Mac (Type C) + work PC (DP) | Reaching for the joystick behind the monitor every switch |
| **Work + play** | Mac (Type C) + Switch / PS5 (HDMI1) | Digging through OSD menus to get back to the Mac |
| **Desktop + laptop** | Mac mini (DP) + MacBook (Type C) | Re-plugging cables or manual switching every day |
| **KVM replacement** | Any multi-device combo | No extra hardware box, no KVM compatibility quirks |

In short: **turn "reach for the monitor" into "tap a hotkey."**

## Features

### ⭐ Switch from any input source (signature feature)

This is what sets SourceShift apart from pressing physical buttons:

**Even while the monitor is displaying another device (your PC, a game console…), you can still press the hotkey on your Mac keyboard to pull the monitor back to the Mac — or send it to any other input.**

How it works: the switch command travels over DDC/CI — the I²C data channel inside the USB-C / DP / HDMI cable between your Mac and the monitor. As long as the cable stays connected, that channel stays available; **the Mac's video does not need to be on screen**. The hotkeys are global macOS shortcuts, so they work "blind" — no need to see the Mac's screen.

Requirements:

- The cable between the Mac and the monitor stays physically connected;
- The Mac is awake (keep it from deep sleep when used in clamshell mode);
- The keyboard is attached to the Mac (macOS is what receives the hotkey).

Typical flow: the monitor is showing your PC, and you want your Mac back → press `⌘⇧1` (Type C). The monitor switches immediately; the monitor itself is never touched.

### Everything else

- 🖥️ **One-click switching from the menu bar** — click the icon for a Type C / DP / HDMI1 / HDMI2 button panel
- ⌨️ **Global hotkeys** — `⌘⇧1` through `⌘⇧4`, available from any app
- 🎨 **Native menu bar icon** — monochrome template glyph (display + switch arrow) that adapts to light/dark menu bars and click highlighting
- 🚀 **Launch at login** — auto-registered on first launch, can be toggled off in the popover any time
- 🍎 **Universal binary** — Apple Silicon and Intel Macs
- 👻 **Stays out of the way** — runs as a background agent (`LSUIElement`): no Dock icon, no ⌘⇥ app-switcher entry
- 🪶 **Lightweight** — no network access, no dependencies; it only sends DDC commands when you ask it to (each one goes out twice to improve delivery)

## How to Use

### Install

**Option 1: Pre-built app (recommended)**

1. Download the latest `SourceShift.app.zip` from [Releases](https://github.com/Toyzcool/InputShifter/releases) and unzip it;
2. Drag `SourceShift.app` into your **Applications** folder;
3. Double-click to launch — a display icon appears in the menu bar.

> The build is not signed with an Apple Developer ID. If Gatekeeper blocks the first launch, go to **System Settings → Privacy & Security** and click "Open Anyway".

**Option 2: Build from source**

Requirements: macOS 12+. A full Xcode install is needed to produce the universal binary (see the note below if you only have the Command Line Tools).

```bash
git clone https://github.com/Toyzcool/InputShifter.git
cd InputShifter
# Provide an AppIcon.icns (any 1024×1024 icns file works)
cp /path/to/your/AppIcon.icns /tmp/AppIcon.icns
make
cp -R SourceShift.app /Applications/
open /Applications/SourceShift.app
```

> **Build fails with `plugin for module 'SwiftUIMacros' not found`?**
>
> Recent Command Line Tools (Swift 6.4 / macOS 27 SDK) no longer ship the SwiftUI macro plugin, so `@State` fails to compile. Two ways out:
>
> - **Recommended:** install the full Xcode, accept its license, and build — this still produces the universal binary
>   ```bash
>   sudo xcodebuild -license accept
>   DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer make
>   ```
> - Or pin an older SDK as a workaround: `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk make`
>   Note that the Command Line Tools' Swift compatibility libraries have no x86_64 slice, so this only yields a single-architecture build for your current Mac.

### Daily use

**Option 1: menu bar**

Click the display icon in the menu bar, then click the target input in the popover. The popover is titled **SourceShift**; it closes automatically when you click outside it, or after the pointer has been away from it for about 2 seconds.

**Option 2: global hotkeys (recommended)**

| Hotkey | Input | Port |
|---|---|---|
| `⌘⇧1` | Type C | USB-C / Thunderbolt |
| `⌘⇧2` | DP | DisplayPort |
| `⌘⇧3` | HDMI1 | HDMI port 1 |
| `⌘⇧4` | HDMI2 | HDMI port 2 |

The hotkeys are registered globally: they work no matter which app has focus — and even while the monitor is showing a different input source (see the [signature feature](#-switch-from-any-input-source-signature-feature)).

**Launch at login**

Enabled automatically on first launch. To disable: click the menu bar icon → untick "开机自动启动" (Launch at Login).

> On macOS 12 (Monterey), enabling it the first time triggers an Automation permission prompt for "System Events" — please allow it. macOS 13+ has no such prompt.

**Quit**

Click the menu bar icon → click "Quit".

## Scope & Limitations

Before troubleshooting, know what the tool does and does not do:

| Item | Actual behavior |
|---|---|
| **What it controls** | External displays only. The Mac's built-in screen has no DDC/CI and is unaffected |
| **Multiple external displays** | Commands go to the system's current default display channel — **you cannot pick a target display**, so with several external displays it may act on one you did not intend |
| **Result feedback** | The app fires the command without reading back or verifying it, and shows no success/failure indicator — judge by what the monitor does |
| **Available inputs** | Fixed set of Type C / DP / HDMI1 / HDMI2; the values are hard-coded and not yet customizable |
| **Hotkeys** | Fixed `⌘⇧1` – `⌘⇧4`; remapping is not supported yet |
| **Network & data** | Fully offline: no network access, no data collection; the only thing stored is a local "first launch handled" preference flag |

## FAQ

**Hotkeys do nothing?**

1. If you also hear a system beep, the switch command could not reach the display (the DDC link between the Mac and the monitor is down — see the known issue below);
2. Make sure the Mac is **directly connected** to the monitor — some Thunderbolt docks and HDMI/DP adapters block DDC traffic;
3. Make sure the monitor is an LG (the default control code is LG-specific, see below);
4. Make sure the Mac is awake.
5. The app gives no success/failure feedback and writes no DDC logs (filtering Console.app by the process name `SourceShift` only surfaces a few login-item messages) — judge by what the monitor actually does;
6. With more than one external display attached, the command may have landed on the other one — see [Scope & Limitations](#scope--limitations).

**Known issue: "pull back from another input" broken on macOS 26 (Tahoe) beta**

Confirmed in July 2026 on macOS 26.6 Beta 5: when the monitor switches to another input, the system now **tears down the entire display link** (older macOS kept it warm), which causes two problems:

1. The Mac-side DDC service disappears with the link, so the monitor can no longer be pulled back from another input (hotkeys beep instead);
2. After manually switching back to the Mac with the monitor's buttons, the link may fail to renegotiate and the screen stays black — **re-plug the cable or power-cycle the monitor** to recover.

This is an OS behavior change, unrelated to the app version. If affected, please report it to Apple via Feedback Assistant; if you hit the same issue on a stable macOS release, feel free to open an Issue.

**Can I use a non-LG monitor?**

By default SourceShift sends LG's vendor-specific DDC control code (`0xF4`). For other brands, try the standard VCP input code instead: set `isLGSpecific` to `false` in [`DDCWrapper.swift`](../DDCWrapper.swift) and rebuild. The input source values may need adjusting per your monitor's manual.

**⌘⇧3 / ⌘⇧4 clash with macOS screenshot shortcuts?**

While SourceShift is running it registers these combos, which may override the system screenshot shortcuts. If you rely on them, remap screenshots under **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**, or use the `⌘⇧5` capture toolbar.

**The monitor goes black for a few seconds after switching?**

Normal — the monitor re-handshakes with the new signal source; it usually recovers within 1–3 seconds.

**Launch-at-login toggle has no effect (macOS 12)?**

On macOS 12, login items are managed by driving "System Events" via AppleScript. If the Automation permission prompt was denied, the toggle cannot work. Grant it under **System Preferences → Security & Privacy → Privacy → Automation** — allow SourceShift to control "System Events".

## Uninstall

1. Click the menu bar icon → "Quit";
2. Move `/Applications/SourceShift.app` to the Trash;
3. (Optional) If a stale entry remains under **System Settings → General → Login Items**, remove SourceShift there;
4. (Optional) Clear its preferences: run `defaults delete com.toyz.SourceShift` in Terminal.
