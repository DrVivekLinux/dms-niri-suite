<div align="center">

# Niri Suite

**Turn Niri into a hybrid scrolling + floating powerhouse inside DMS — complete with Specular Glass window controls, a 64-slice macOS Dock Genie, and 9 live theme-synced GLSL shaders.**

[![Version](https://img.shields.io/badge/version-1.0.10-blue?style=flat-square)](https://github.com/DrVivekLinux/dms-niri-suite/releases/tag/v1.0.10)
[![Niri](https://img.shields.io/badge/Niri-26.04%2B-informational?style=flat-square)](https://github.com/YaLTeR/niri)
[![DMS](https://img.shields.io/badge/DMS-2.2%2B%20Plugin-success?style=flat-square)](https://github.com/AvengeMedia/DankMaterialShell)
[![Theme Sync](https://img.shields.io/badge/Colors-Live%20Theme%20Sync-purple?style=flat-square)](#9-live-theme-synced-glsl-shaders)
[![License](https://img.shields.io/badge/license-MIT-green?style=flat-square)](./LICENSE)

</div>

https://github.com/user-attachments/assets/ca0b51b8-4736-4bba-9a1e-6ce7265a1789

<img src="./assets/preview.png" alt="Niri Suite v1.0.10 preview showing floating window with Specular Glass sticky tab and DankBar segmented switcher" width="100%" />

---

## Why Niri Suite?

Niri is brilliant at scrollable tiling, but if you love mixing scrolling workspaces with a polished floating desktop experience, stock Niri leaves gaps:

- No one-click toggle between **Scrolling** and **Floating** modes
- No native **Minimize** with original-workspace memory or Dock animations
- No cohesive, border-merged **window controls** (Minimize / Maximize / Snap / Close)
- No **theme-synced GLSL** open/close/resize shader pack

**Niri Suite** bridges every gap as a single drop-in DMS composite plugin — with **~0% idle CPU**, **zero edits to DMS core**, **zero hardcoded colors**, and **zero external `.qsb` shader binaries**.

---

## Features

### 1. Hybrid Scroll ↔ Float Mode
- **Per-workspace or global mode switching** directly from the DankBar segmented switcher or via Niri keybinds.
- **Frame-zero native floating spawns** — writes Niri `open-floating true` + `proportion` rules dynamically into `dms/niri-suite.kdl` so new windows spawn floating at your target percentage on frame 0 with zero tiled/scroll flash.
- **Per-app regex exclusions** to keep specific apps tiled (or untouched) even in Float mode.
- **Auto-cascade placement** & smart default floating width/height sliders.

### 2. Floating Specular Glass Controls Pill
- **Border-merged sticky tab** (`top-right`, `top-center`, or `top-left`) with concave inverse shoulder fillets that fuse seamlessly into Niri's live focus ring/border (`focus-ring`, `border`, or borderless auto-detected from your KDL config).
- **4 Theme-native appearances:** `Border Match`, `Outline`, `Tinted`, and `Surface` — plus `COSMIC` monochrome or `macOS` traffic-light button styles.
- **Snap Layout Popover** on Maximize hover/right-click (`Left 50%`, `Center`, `Right 50%`) with a live click-through preview ghost.
- **Automatic inward drop-tab flip** when a window is maximized or snapped flush against the top panel.
- **Opt-in Idle Zen Whisper** — gently dims the pill after inactivity while keeping border seams and hit regions locked; wakes instantly on hover, move, focus, or resize.
- **Click-through Mode-Switch HUD** toast when toggling Scroll ↔ Float.

### 3. True 2-Phase 64-Slice Dock Genie
- **Real captured window pixels** (via Niri's `zwlr_screencopy_manager_v1` output capture + HiDPI-aware 6-entry LRU cache freed on restore/close).
- **64 GPU slices** trimmed by an antialiased `MultiEffect` + cubic smoothstep `Shape` vector mask — razor-smooth curved sides at 144Hz with **zero early mid-air fade**.
- **Frame-zero blur-free unveil on Dock clicks** — temporarily veils uniquely-matched floating windows (`opacity 0.0`, `border/focus-ring/shadow off`, `background-effect { blur false; xray false; }`) so native DMS Dock clicks play the exact mirrored Reverse Dock Genie with zero frosted backdrop leak (with a hard `600ms` watchdog failsafe and unload cleanup).
- **Duplicate-titled twins** fall back cleanly to a smooth `Theme.primary` Dock Rise ribbon.
- **Smart Dock slot targeting:** matches the app's exact icon slot on the DMS Dock, respects **Separate pinned and running apps** (aiming at the right-side running section when ON, pinned slot when OFF), and gracefully handles **auto-hide** and **no-dock** screens.
- **Cross-workspace Genie suppression:** skips the Reverse Genie when restoring to a different workspace so Niri's native workspace transition feels crisp.
- **Full 4-edge support:** `bottom`, `top`, `left`, and `right` docks.

### 4. 9 Live Theme-Synced GLSL Shaders
Mix and match **independent** presets for Window Open, Window Close, and Window Resize. Every shader dynamically injects your live DMS `Theme.primary` and highlight core color into Niri's GLSL — switching themes updates your shaders automatically.

| Preset | Key | Open | Close | Resize | Visual Style |
| :--- | :--- | :---: | :---: | :---: | :--- |
| **Prism Glass** | `prism` | ✅ | ✅ | ✅ | Diagonal glass light sheen + subtle scale |
| **Ember Burn** | `ember` | ✅ | ✅ | — | Procedural fBM noise dissolve with glowing rim |
| **CRT Snap-Off** | `crt` | ✅ | ✅ | — | 2-phase horizontal CRT beam collapse / bloom |
| **Portal Ripple** | `portal` | ✅ | ✅ | ✅ | Aspect-corrected shockwave ring reveal / collapse |
| **Cyber Glitch** | `glitch` | ✅ | ✅ | ✅ | Banded horizontal digital tear + flash |
| **Laser Print** | `laser` | ✅ | ✅ | — | Top-to-bottom scanline phosphor print / cut |
| **Cinema Bokeh** | `lens` | ✅ | ✅ | ✅ | 9-tap circular bokeh pull + anamorphic flare |
| **Singularity Vortex** | `vortex` | ✅ | ✅ | — | Polar radial spiral twist + accretion ring |
| **Chromatic Warp** | `warp` | ✅ | ✅ | ✅ | Directional 5-tap R/G/B hyperdrive streak |

### 5. Smart Minimize & Original-Workspace Memory
- Minimized windows are stashed cleanly on a hidden `scratchpad:dms-minimized` workspace (zero DankBar workspace-strip clutter).
- Remembers exact origin workspace (`id`, `name`, `idx`, `output`), floating state, and geometry — with configurable `Current workspace` or `Original workspace` restore destination.
- Unified auto-unstash across **DMS Dock clicks**, **Alt+Tab**, **Niri Overview**, **hotkeys**, and the **DankBar widget** (`dock`, `panel`, or `popout` targets).
- **Floating-native Maximize:** keeps maximized windows in the floating layer (fixing Z-order!) with optional square flush corners.

### 6. Universal DMS Layout & Multi-Monitor Engine
- **4-edge DankBar safe-area resolver** (`top`, `bottom`, `left`, `right`, `auto-hide`, or no bar) driving panel-collision bounce-back guards, sticky-tab clamping, and snap popover bounds.
- **Multi-monitor `proportion` spawns** so floating windows always match your target percentage on differently sized displays.
- **Fractional HiDPI scaling (`1.0x`–`2.0x`)** — logical coordinate alignment with physical-resolution `devicePixelRatio` snapshot capture.

### 7. Zero-Overhead Architecture
- Strict **4-file QML architecture**: `SuiteDaemon.qml`, `SuiteOverlay.qml`, `SuiteSettings.qml`, `SuiteWidget.qml`.
- Event-driven live state via DMS's built-in `NiriService` (`NiriService.windows`, `NiriService.allWorkspaces`, `NiriService.outputs`, `NiriService.send`) — **~0% idle CPU**, zero duplicate event streams, `dms:niri-suite-stash-fx` strictly unmapped at rest.
- Clean teardown on unload/reload (`Component.onDestruction` moves minimized windows back from `scratchpad:dms-minimized` and clears veil rules, open-float rules, `tiled-state false`, and shader overrides).
- **Uninstall / disable tip:** Run `dms ipc call niriSuite restoreAll` beforehand as a manual safety command if you want to confirm all minimized windows are restored before removing the plugin.
- **Privacy & window rules disclosure:** Minimize animations (enabled by default) capture the output in memory (up to 6 snapshots, never written to disk or sent anywhere). While loaded, Niri Suite sets `tiled-state false` on floating windows so GTK/Firefox CSD edge resize handles remain active.
- **Zero hardcoded hex literals** — 100% DMS `Theme.*` tokens.

---

## Installation

### Option A: DMS Plugin Store
Search for **Niri Suite** inside DMS Settings → Plugins once listed in the registry, then click **Install & Enable**.

### Option B: Manual Install
```bash
git clone https://github.com/DrVivekLinux/dms-niri-suite.git ~/.config/dms/plugins/niri-suite
dms ipc call plugin-scan scan
dms ipc call plugins enable niriSuite
```

### Niri Config Include (Auto-Managed)
Niri Suite automatically creates and safely appends this line at the bottom of `~/.config/niri/config.kdl` (validated with `niri validate` and backed up once to `config.kdl.niriSuite.bak` before editing). Disabling or unloading Niri Suite clears `~/.config/niri/dms/niri-suite.kdl` back to a comment-only file so no window rules or shader overrides remain active.

```kdl
include optional=true "dms/niri-suite.kdl" // niriSuite
```

### Optional GTK / CSD Button-Layout Sync (`gsettings`)
Disabled by default (`csdSyncEnabled: false`). When enabled in Settings, Niri Suite uses `gsettings` (`org.gnome.desktop.wm.preferences button-layout`) to hide duplicate GTK headerbar buttons in Scrolling mode or while the Floating Window Pill is active, and saves/restores your exact original layout (including an empty `""` string) when disabled or unloaded.

> **Tip:** Comment out or disable `focus-follows-mouse` in `~/.config/niri/config.kdl` for the best Float mode experience. Niri Suite detects it automatically and surfaces a helpful notice inside Settings.

> [!NOTE]
> After changing plugin settings (especially if editing `~/.config/dms/plugin_settings.json` directly), restart DMS to ensure all changes and Niri rules apply cleanly:
> ```bash
> systemctl --user restart dms.service
> ```

---

## Recommended Niri Keybinds

Add these inside your `binds { ... }` block in `~/.config/niri/config.kdl`:

```kdl
Mod+Shift+F    { spawn "dms" "ipc" "call" "niriSuite" "toggle"; }
Mod+M          { spawn "dms" "ipc" "call" "niriSuite" "minimizeFocused"; }
Mod+Shift+M    { spawn "dms" "ipc" "call" "niriSuite" "maximizeFocused"; }
Mod+Ctrl+M     { spawn "dms" "ipc" "call" "niriSuite" "restoreLast"; }
Mod+Ctrl+Left  { spawn "dms" "ipc" "call" "niriSuite" "snapLeft"; }
Mod+Ctrl+Right { spawn "dms" "ipc" "call" "niriSuite" "snapRight"; }
Mod+Ctrl+C     { spawn "dms" "ipc" "call" "niriSuite" "snapCenter"; }
Mod+Ctrl+T     { spawn "dms" "ipc" "call" "niriSuite" "cascadeAll"; }
```

---

## IPC Reference

All commands are invoked via `dms ipc call niriSuite <command> [arg]`:

| Command | Arguments | Description |
| :--- | :--- | :--- |
| `toggle` | — | Toggle active workspace (or global) between `scroll` and `float` |
| `mode` | — | Return current mode (`scroll` or `float`) |
| `setMode` | `scroll \| float` | Switch explicitly to Scrolling or Floating mode |
| `minimize` / `minimizeFocused` | — | Minimize the focused window to stash |
| `restore` | `<windowId>` | Restore a specific minimized window |
| `restoreLast` | — | Restore the most recently minimized window |
| `restoreAll` | — | Restore all minimized windows immediately |
| `maximize` / `maximizeFocused` | — | Toggle floating-layer maximize / restore |
| `snapLeft` | — | Snap focused floating window to full-height left 50% |
| `snapRight` | — | Snap focused floating window to full-height right 50% |
| `snapCenter` | — | Resize to default floating % and center |
| `cascadeAll` | — | Cascade all floating windows on the active workspace |
| `toggleTile` | — | Toggle focused window between floating and tiled |
| `close` | — | Close the focused window |
| `setOpenShader` | `off \| prism \| ember \| crt \| portal \| glitch \| laser \| lens \| vortex \| warp` | Set Window Open GLSL shader |
| `setCloseShader` | `off \| prism \| ember \| crt \| portal \| glitch \| laser \| lens \| vortex \| warp` | Set Window Close GLSL shader |
| `setResizeShader` | `off \| prism \| portal \| glitch \| lens \| warp` | Set Window Resize GLSL shader |
| `setShaderPreset` | `<preset>` | Apply one preset across open/close (and resize if supported) |
| `setMinimizeRestoreStyle` | `genie \| shader \| off` | Set minimize/restore animation style |
| `setMinimizeRestoreFx` | `true \| false` | Legacy toggle (`true` → `genie`, `false` → `off`) |
| `status` | — | Return live JSON state snapshot |

---

## Requirements & Compatibility

- **Niri** `26.04+` (GLSL custom shaders, `zwlr_screencopy_manager_v1`, `background-effect` rules, `proportion` spawn rules)
- **DMS (DankMaterialShell)** `>= 2.2.0` (Quickshell / Qt 6 with `QtQuick.Effects` & `QtQuick.Shapes`)
- **Python 3** (used for safe atomic KDL edits & `niri validate` checks)
- Works with **any** DMS color scheme, wallpaper, DankBar placement (`top`, `bottom`, `left`, `right`, `auto-hide`, none), Dock placement (`bottom`, `top`, `left`, `right`, `auto-hide`, none), and display scale (`1.0x`–`2.0x`).

---

## License

[MIT](./LICENSE) © 2026 Vivekkumar Chauhan ([DrVivekLinux](https://github.com/DrVivekLinux))
