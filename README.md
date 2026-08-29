# SourceShift

> macOS 菜单栏小工具：通过 DDC/CI 一键切换 LG 显示器的输入信号源（Type C / DP / HDMI1 / HDMI2）。

📖 使用手册 / User Guide：[中文](docs/USER_GUIDE.zh-CN.md) · [English](docs/USER_GUIDE.en.md)

---

## 中文说明

### 解决了什么问题

在使用一台 LG 显示器同时连接多台主机（如 Mac + PC、Mac + 游戏机、Mac + 公司笔记本）时，每次切换信号源都要：

- 伸手摸到显示器背后的物理按键，
- 或翻找原装小遥控/OSD 摇杆，
- 或在屏幕菜单里一层层点进去。

**SourceShift** 让你直接用键盘快捷键或菜单栏按钮，一键把 LG 显示器切到指定的输入源，无需触碰显示器本体。

底层通过 macOS 的 IOKit 向显示器发送 LG 私有的 DDC/CI VCP 命令（控制码 `0xF4`，源地址 `0x50`），即可远程改变输入源。

### 功能特性

- 🖥️ 常驻菜单栏，点击图标弹出 4 个输入源按钮
- ⌨️ 全局快捷键：⌘⇧1 / ⌘⇧2 / ⌘⇧3 / ⌘⇧4
- 🔁 显示器正在显示其他输入源时也能切换——直接在 Mac 键盘上"盲按"快捷键即可把显示器拉回来
- 🚀 拖入"应用程序"文件夹首次启动后自动加入"开机启动项"，弹窗内可随时关闭
- 🍎 同时支持 Apple Silicon 与 Intel Mac

| 按钮 | 快捷键 | 信号源 |
|---|---|---|
| Type C | ⌘⇧1 | USB-C / Thunderbolt |
| DP | ⌘⇧2 | DisplayPort |
| HDMI1 | ⌘⇧3 | HDMI 1 |
| HDMI2 | ⌘⇧4 | HDMI 2 |

### 安装

#### 方式一：下载预构建的 App（推荐）

1. 在本仓库 [Releases](../../releases) 下载最新的 `SourceShift.app.zip` 并解压。
2. 把 `SourceShift.app` **拖入"应用程序"文件夹**。
3. 双击运行，菜单栏右上角会出现一个显示器图标。
4. 首次启动会自动注册"开机自动启动"，可在弹窗中取消勾选。

> 因为没有 Apple 开发者签名，首次打开如果被 Gatekeeper 拦截，请到 *系统设置 → 隐私与安全性* 中点击"仍要打开"。

#### 方式二：从源码构建

依赖：macOS 12+（Monterey 起）；构建通用二进制需要完整 Xcode——只装 Command Line Tools 时 `@State` 会因缺少 SwiftUI 宏插件而编译失败，解法见[使用手册](docs/USER_GUIDE.zh-CN.md#使用方法)。

```bash
git clone https://github.com/Toyzcool/InputShifter.git
cd InputShifter
# 准备一个 AppIcon.icns（任意 1024×1024 的 icns 文件即可）
cp /path/to/your/AppIcon.icns /tmp/AppIcon.icns
make
# 把构建产物拖进 /Applications
cp -R SourceShift.app /Applications/
open /Applications/SourceShift.app
```

### 使用方法

1. 点击菜单栏的显示器图标，弹出面板。
2. 直接点击 **Type C / DP / HDMI1 / HDMI2** 按钮切换信号源。
3. 或在任意应用前台直接按 **⌘⇧1 ~ ⌘⇧4** 切换。
4. 在弹窗最下方的「开机自动启动」复选框可控制是否随登录启动。
5. 点击「Quit」退出应用。

### 兼容性说明

- 默认使用 LG 厂商私有 DDC 控制码 (`0xF4`)，**仅在 LG 显示器上验证有效**（如 27UP 系列、UltraFine 系列等）。
- 其他品牌显示器请改用标准 VCP 输入码 (`0x60`)，可在 [`DDCWrapper.swift`](DDCWrapper.swift) 中把 `isLGSpecific` 改为 `false` 试用。
- 通过 USB-C / Thunderbolt 直连 Mac 的显示器一般 DDC 通道更稳定；雷电扩展坞或 HDMI/DP 转接器可能导致 DDC 失败。
- 仅作用于外接显示器，且指令发往系统默认显示通道——接多台外接显示器时无法指定目标；应用也不校验切换结果、不提示成功失败，详见[使用手册](docs/USER_GUIDE.zh-CN.md#工作范围与限制)。
- ⚠️ macOS 26 (Tahoe) Beta（约 26.6 Beta 5 起）会在显示器切走后拆除显示链路，导致「从其他输入源拉回」失效、切回后可能黑屏需重插线缆——系统行为变化，详见[使用手册 FAQ](docs/USER_GUIDE.zh-CN.md#常见问题)。
- macOS 13+ 使用 `SMAppService` 注册登录项；macOS 12 (Monterey) 自动回退到 AppleScript 控制 *系统事件*，**首次启用"开机自动启动"时系统会弹窗请求 Automation 权限**，请点允许；不允许则该选项无法生效。

### 技术栈

- SwiftUI + AppKit (NSStatusItem / NSPopover) 菜单栏 UI
- Carbon `RegisterEventHotKey` 注册全局快捷键
- IOKit + I²C 直发 DDC/CI 写命令（参考自社区 [`ddcctl`](https://github.com/kfix/ddcctl) 的实现）
- `ServiceManagement.SMAppService` 管理登录启动项

---

## English

### What problem does it solve?

When one LG monitor is shared between multiple computers (e.g. Mac + PC, Mac + game console, Mac + work laptop), switching the input source normally means reaching for the joystick on the back of the monitor or digging through OSD menus.

**SourceShift** lets you switch the LG monitor's input source from the keyboard or the menu bar — without ever touching the monitor itself. Under the hood it sends LG's vendor-specific DDC/CI VCP command (control `0xF4`, source address `0x50`) over IOKit's I²C channel.

### Features

- 🖥️ Lives in the menu bar — click the icon for a 4-button popover
- ⌨️ Global hotkeys: ⌘⇧1 / ⌘⇧2 / ⌘⇧3 / ⌘⇧4
- 🔁 Works even while the monitor is showing another input — press the hotkey "blind" to pull the display back to the Mac
- 🚀 Auto-registers as a Login Item on first launch (toggle in the popover)
- 🍎 Universal binary (Apple Silicon + Intel)

| Button | Hotkey | Input |
|---|---|---|
| Type C | ⌘⇧1 | USB-C / Thunderbolt |
| DP | ⌘⇧2 | DisplayPort |
| HDMI1 | ⌘⇧3 | HDMI 1 |
| HDMI2 | ⌘⇧4 | HDMI 2 |

### Install

#### Option 1: Pre-built app (recommended)

1. Download the latest `SourceShift.app.zip` from [Releases](../../releases) and unzip it.
2. **Drag `SourceShift.app` into your `/Applications` folder.**
3. Double-click to launch — a display icon appears in the menu bar.
4. On first launch it automatically enables "Launch at Login"; you can untick it in the popover any time.

> The build is not signed with an Apple Developer ID, so on first launch you may need to allow it in *System Settings → Privacy & Security*.

#### Option 2: Build from source

Requirements: macOS 12 (Monterey) or later. A full Xcode install is needed for the universal binary — with only the Command Line Tools, `@State` fails to compile because the SwiftUI macro plugin is missing; see the [User Guide](docs/USER_GUIDE.en.md#how-to-use) for the workaround.

```bash
git clone https://github.com/Toyzcool/InputShifter.git
cd InputShifter
cp /path/to/your/AppIcon.icns /tmp/AppIcon.icns
make
cp -R SourceShift.app /Applications/
open /Applications/SourceShift.app
```

### Usage

1. Click the menu-bar icon to open the popover.
2. Click **Type C / DP / HDMI1 / HDMI2** to switch the input.
3. Or press **⌘⇧1 – ⌘⇧4** from any app — the hotkeys are global.
4. Use the **Launch at Login** checkbox at the bottom to control startup behavior.
5. Click **Quit** to exit.

### Compatibility

- Uses LG's **vendor-specific** DDC control code (`0xF4`); tested on LG monitors only (27UP series, UltraFine series, etc.).
- For other brands, change `isLGSpecific` to `false` in [`DDCWrapper.swift`](DDCWrapper.swift) to fall back to the standard VCP input code (`0x60`).
- USB-C / Thunderbolt direct connections give the most reliable DDC channel; some Thunderbolt docks or HDMI/DP adapters block DDC traffic.
- External displays only, and commands go to the system's default display channel — with several external displays you cannot pick the target. The app also never verifies the result or reports success/failure; see [Scope & Limitations](docs/USER_GUIDE.en.md#scope--limitations).
- ⚠️ On macOS 26 (Tahoe) beta (since ~26.6 Beta 5) the system tears down the display link once the monitor switches away, breaking "pull back from another input" and sometimes requiring a cable re-plug after switching back — an OS behavior change, see the [User Guide FAQ](docs/USER_GUIDE.en.md#faq).
- Login Item is managed by `SMAppService` on macOS 13+; on macOS 12 (Monterey) it falls back to driving *System Events* via AppleScript — **the first time you enable "Launch at Login" macOS will prompt for Automation permission**, please allow it.

### Tech stack

- SwiftUI + AppKit (`NSStatusItem` / `NSPopover`)
- Carbon `RegisterEventHotKey` for global shortcuts
- IOKit + I²C for raw DDC/CI writes (based on the community [`ddcctl`](https://github.com/kfix/ddcctl) project)
- `ServiceManagement.SMAppService` for Login Item management

### License

MIT — see [LICENSE](LICENSE) if present, otherwise treat as MIT-style.
