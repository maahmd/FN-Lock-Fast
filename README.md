# FN-Lock-Fast

Lightweight, zero-delay **Fn-Key Lock** utility for Windows 11 built with **AutoHotkey v2.0** (ideal for 75% mechanical keyboards such as the **Redragon K652 Pro** in Windows Mode without registry hacks).

## Features

- **Zero-delay dynamic hotkeys:** Unmapped F-keys (`F5`, `F6`, or any key set to `FKey`) are never hooked and remain 100% native.
- **System shortcuts untouched:** `Alt+F4`, `Ctrl+F5`, `Shift+F3`, `Win+F1`, and `PrtSc` pass straight through to Windows.
- **Windows 11-style Brightness OSD:** Compact, DPI-aware pill overlay with native DWM rounded corners and debounced WMI brightness control (no lag or race conditions).
- **Quick mode toggle:** Press `Ctrl+Alt+L` (configurable) or double-click the tray icon to switch between **Media Mode** and **F-Keys Mode**.
- **Portable & customizable:** Auto-generates a Unicode (`UTF-16`) `config.ini` next to the executable with support for custom `send:` shortcuts and non-blocking `run:` commands.
- **Run at Startup:** Toggle directly from the system tray menu.

## Quick Start

1. Download `FN-Lock-Fast.exe` (or `FN-Lock-Fast-Portable.zip`) from the [Releases](https://github.com/maahmd/FN-Lock-Fast/releases) page.
2. Place it in a permanent folder (e.g., `D:\Tools\FN-Lock-Fast\`).
3. Run `FN-Lock-Fast.exe` — a default `config.ini` will be created automatically.
4. Right-click the tray icon to toggle **Run at Startup** or click **Edit Config** to customize keys.

## Default Key Mapping

| Key | Default Action |
|---|---|
| `F1` / `F2` | Screen Brightness Down / Up |
| `F3` | Windows Task View (`Win+Tab`) |
| `F4` | Snipping Tool (`Win+Shift+S`) |
| `F5` / `F6` | Native `F5` / `F6` (unhooked) |
| `F7` / `F8` / `F9` | Previous / Play-Pause / Next Track |
| `F10` / `F11` / `F12` | Volume Mute / Down / Up |

## Customizing `config.ini`

Right-click the tray icon, choose **Edit Config**, save your changes, then click **Reload**.

```ini
[General]
StartInMediaMode=1
ToggleHotkey=^!l
BrightnessStep=10
ShowToolTips=1

[Keys]
; Examples of custom actions:
; Send custom shortcut (e.g., Ctrl+Shift+D)
F4=send:^+d
; Launch an app without blocking the script
F6=run:calc.exe
; Keep as native unhooked F-key
F5=FKey