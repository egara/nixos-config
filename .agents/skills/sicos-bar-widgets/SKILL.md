---
name: sicos-bar-widgets
description: >
  Create, style, and register custom third-party widgets for SicOS-Bar (QuickShell)
  in NixOS configurations. Use when building new bar pills, hover popups, or custom
  status indicators outside modules/sicos/, or when configuring programs.sicos.hyprland.bar.
  Triggers: custom widget, third-party widget, sicos-bar widget, bar.widgets, extraRight,
  extraLeft, extraCenter, popupContent, quickshell widget.
---

# SicOS-Bar Custom Widget Development Skill

Create modular, theme-aware custom widgets for **SicOS-Bar** (QuickShell) directly from any NixOS flake configuration without modifying `modules/sicos/`.

---

## 1. Where Files Should Live

Keep custom widgets outside `modules/sicos/` so the core SicOS module stays clean and upgradeable:

- **Inside this repository:**
  - Widget files: `home-manager/desktop/hyprland/quickshell/widgets/<name>.nix`
- **In an external user NixOS flake:**
  - Anywhere alongside your NixOS/Home Manager modules, e.g. `my-widgets/<name>.nix`.

> [!IMPORTANT]
> **Git-backed Nix Flakes:** Any newly created `.nix` widget file MUST be staged with `git add <file>` before running `nix eval` or `nixos-rebuild`, otherwise Nix will ignore the untracked file.

---

## 2. Registering Widgets in NixOS Configuration

Configure widgets under `programs.sicos.hyprland.bar`:

- **Single host only** (e.g. `hosts/strange/configuration.nix`):
  ```nix
  programs.sicos.hyprland.bar = {
    widgets.myWidget.module = ../../home-manager/desktop/hyprland/quickshell/widgets/my-widget.nix;
    extraRight = [ "myWidget" ];
  };
  ```
- **All Hyprland hosts** (`hosts/default.nix`):
  Add the same `programs.sicos.hyprland.bar` block next to the other `programs.sicos.hyprland.*` options.

### Placement Options

| Option | Default | Behavior |
|---|---|---|
| `bar.extraLeft` / `extraCenter` / `extraRight` | `[]` | **Recommended.** Appends widget names to the corresponding zone while preserving SicOS defaults. |
| `bar.left` / `center` / `right` | Built-in lists | Replaces the full ordered list for that zone (use to remove built-in widgets like `battery`, or insert a custom widget at an exact position). |
| `bar.widgets.<builtinName>` | `{}` | Overrides a built-in widget (`system`, `sysinfo`, `workspaces`, `clock`, `tray`, `wallpaper`, `battery`, `misc`, `controlcenter`) while keeping the rest of the bar intact. |

---

## 3. Widget Module Contract

A widget `.nix` file is a Nix function with the exact same signature as SicOS built-in components:

```nix
{ config, lib, pkgs, c, fontName }:
{
  # Return attributes below
}
```

### Supported Return Attributes (and Inline `bar.widgets.<name>` Options)

| Attribute | Type | Default | Purpose |
|---|---|---|---|
| `widget` | `str` | `""` | QML item placed in the bar's `RowLayout`. Must set `Layout.preferredWidth` and `Layout.preferredHeight: 32` (or `implicitWidth` / `implicitHeight`). |
| `popupContent` | `str` | `""` | **(Recommended)** Inner QML body for a **Managed Popup**. SicOS-Bar automatically wraps it in a `PopupWindow` with hover-to-open (`200ms`), hover-to-close (`400ms` grace across pill and popup), `HyprlandFocusGrab`, `OutBack` slide/fade animation, and Stylix card styling. |
| `popupWidth` | `int` | `260` | Width in pixels of the managed popup. |
| `popupHeight` | `int` | `160` | Height in pixels of the managed popup. |
| `openOnHover` | `bool` | `true` | Automatically opens the managed popup when hovering the bar pill. |
| `needsKeyboard` | `bool` | `false` | Grants `WlrKeyboardFocus.OnDemand` while the managed popup is open (set `true` if using `TextInput`). |
| `popup` | `str` | `""` | Raw `PopupWindow` QML (escape hatch for custom anchoring/masks instead of `popupContent`). |
| `scope` | `str` | `""` | QML declarations injected once into `mainScope` (shared across all monitors). |
| `imports` | `listOf str` | `[]` | Extra QML `import` lines (deduplicated automatically). |

> **Shortcut:** If a widget has no popup or scope, `module` may return a plain QML string directly, or you can define `widget = ''...'';` inline in `bar.widgets.<name>` without a separate file.

---

## 4. Design & Stylix Look & Feel Guidelines

Follow these rules so third-party widgets match SicOS-Bar natively in both dark and light modes:

1. **Zero Hardcoded Colors — Always Use Stylix (`c`):**
   - `c` provides Base16 hex strings without `#` (`c.base00`–`c.base0F`).
   - Standard bar pill:
     - Height: `Layout.preferredHeight: 32`
     - Radius: `radius: 12`
     - Width: `Layout.preferredWidth: label.implicitWidth + 20` (or `32`–`34` for icon-only pills with `font.pixelSize: 20`)
     - Background:
       - Normal: `"#CC${c.base01}"`
       - Active popup: `"#E6${c.base02}"`
       - Hover: `"#${c.base03}"`
     - Pill icon color:
       - Idle / inactive: `"#${c.base05}"`
       - Active / pending state (matching notifications & active toggles): `"#${c.base0D}"`
   - Popup background (managed `popupContent` uses this automatically; raw `popup` must match):
     - Background: `"#F0${c.base01}"`
     - Border: `"#${c.base02}"` (`border.width: 1`)
     - Radius: `16`
   - Toggle buttons (Control Center / Caffeine style):
     - Keep a constant label (e.g., `"Enable"` rather than switching `"Start"` / `"Stop"`).
     - Inactive: uncolored (`"transparent"` with `border.color: "#${c.base03}"`, or `"#${c.base02}"`, hover `"#${c.base03}"`) and text `"#${c.base05}"`.
     - Active: `"#33${c.base0D}"` background (with optional `"#${c.base0D}"` border) and `"#${c.base0D}"` text.
   - Typography:
     - Always set `font.family: "${fontName}"`
     - Popup header title: plain text without icons, `font.pixelSize: 18`, color `"#${c.base05}"` (matching `System Monitor` and other built-in popups)
     - Primary text: `"#${c.base05}"` (`font.pixelSize: 13`, `font.bold: true` for bar pills)
     - Muted / secondary text: `"#${c.base04}"`
   - Semantic accents:
     - Primary accent / active highlight: `"#${c.base0D}"`
     - Success / running: `"#${c.base0B}"`
     - Warning / charging: `"#${c.base0A}"`
     - Error / critical: `"#${c.base08}"`
2. **Multi-Monitor Architecture (`scope` vs `widget`):**
   - `widget` and `popupContent` are instantiated **once per connected monitor** inside `Variants { model: Quickshell.screens }`.
   - Any `Timer`, `Process`, or shared state **must** live in `scope` (`mainScope`) so multi-monitor setups do not spawn duplicate background processes or drift out of sync.
3. **Click + Hover Harmony:**
   - With `popupContent`, hover open/close is automatic. Add a `MouseArea` with `onClicked: root.togglePopup("<widgetName>")` on the pill so clicking also toggles it cleanly.
4. **Nix Store Binaries:**
   - Reference external CLI tools via `${pkgs.<pkg>}/bin/<cmd>` rather than assuming they exist in `$PATH`.
5. **Language:**
   - All code, comments, and UI strings must be in **English**.

---

## 5. QML Runtime APIs Available to Widgets

- **On `root` (per-screen `PanelWindow`):**
  - `root.activePopup` (`string`): Currently open popup ID, or `""`.
  - `root.openPopup(id, needsKeyboard)` / `root.closePopup(id)` / `root.closePopups()` / `root.togglePopup(id, needsKeyboard)`
  - `root.screen` (`modelData`): Current screen (`root.screen.name` gives the Wayland output name).
- **On `mainScope` (global `Scope`):**
  - `mainScope.showTargetOsd(outputs, value, durationMs)`: Show per-monitor feedback pill (monitor icon + screen name) on target output names; an empty `value` falls back to each screen's own name.
  - `cmdRunner.exec(["cmd", "arg1", ...])`: Fire-and-forget command runner.
- **Pre-imported QML Modules:**
  `QtQuick`, `QtQuick.Controls`, `QtQuick.Layouts`, `QtQuick.Effects`, `Quickshell`, `Quickshell.Wayland`, `Quickshell.Hyprland`, `Quickshell.Widgets`, `Quickshell.Services.UPower`, `Quickshell.Services.Mpris`, `Quickshell.Services.Pipewire`, `Quickshell.Services.SystemTray`, `Quickshell.Services.Notifications`, `Quickshell.Io`, `Qt5Compat.GraphicalEffects`.

---

## 6. Starter Template

```nix
{ config, lib, pkgs, c, fontName }:
{
  scope = ''
    property string myWidgetStatus: "Ready"
  '';

  popupWidth = 240;
  popupHeight = 120;
  popupContent = ''
    ColumnLayout {
      anchors.centerIn: parent
      spacing: 10

      Text {
        Layout.alignment: Qt.AlignHCenter
        text: "My Custom Widget"
        color: "#${c.base05}"
        font.family: "${fontName}"
        font.pixelSize: 18
      }

      Text {
        Layout.alignment: Qt.AlignHCenter
        text: "Status: " + mainScope.myWidgetStatus
        color: "#${c.base04}"
        font.family: "${fontName}"
        font.pixelSize: 12
      }
    }
  '';

  widget = ''
    Rectangle {
      Layout.preferredHeight: 32
      Layout.preferredWidth: label.implicitWidth + 20
      radius: 12
      color: (root.activePopup === "myWidget") ? "#E6${c.base02}" : "#CC${c.base01}"

      Text {
        id: label
        anchors.centerIn: parent
        text: "󰀻 " + mainScope.myWidgetStatus
        color: "#${c.base0D}"
        font.family: "${fontName}"
        font.pixelSize: 13
        font.bold: true
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.togglePopup("myWidget")
      }
    }
  '';
}
```

---

## 7. Verification Workflow

1. **Stage any new files and validate Nix/QML generation:**
   ```bash
   git add home-manager/desktop/hyprland/quickshell/widgets/<name>.nix
   nix eval --raw '.#nixosConfigurations.<host>-hyprland.config.home-manager.users.egarcia.home.file.".config/quickshell/shell.qml".text' > /dev/null
   ```
2. **Apply and reload QuickShell:**
   ```bash
   sudo nixos-rebuild switch --flake .#<host>-hyprland
   pkill quickshell && uwsm app -- quickshell &
   ```
3. **Check runtime logs:**
   ```bash
   quickshell log | tail -n 20
   ```
