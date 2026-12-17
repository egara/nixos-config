# nixos-config
This repository gathers all the configuration needed to install NixOS on several machines using flakes. It also provides **SicOS**, a complete Hyprland-based desktop environment module for any NixOS flake-based system. It is a work in progress.

# SicOS Desktop Environment

SicOS is a complete and opinionated desktop environment based on [Wayland](https://wayland.freedesktop.org/) and the [Hyprland](https://hyprland.org/) tiling compositor. It is provided as a NixOS module that simplifies its installation and setup, allowing users to enjoy a functional and customizable desktop experience out of the box.

This module handles the installation and configuration of all necessary components, including the customized display manager (SDDM), status bar (Waybar), application launcher (Walker), notification manager (swaync), screen locker (hyprlock), and much more. This module has been inspired by the amazing [Omarchy project](https://github.com/basecamp/omarchy) which is based on Arch. Thanks and kudos to all their talented people!

## Features

- **Desktop Shell Choices (SicOS-Bar, Waybar)**: Choose your desktop status bar via `programs.sicos.hyprland.shell`. By default, SicOS activates **SicOS-Bar**—a native, QML-based desktop shell built on QuickShell. It features floating pill-style islands, interactive MPRIS music player, workspace app icon heuristics, an Alt+Tab Window Switcher overlay with live window thumbnails, a **Display & Monitor Manager overlay (`Super + K`)** featuring an interactive 2D Drag & Drop visual canvas for multi-directional display positioning (horizontal/vertical/stacked layouts), live resolution dropdown selector, dynamic enable/disable controls, automatic default profile generation, and persistent Kanshi config synchronization, and a macOS-style Control Center featuring Volume/Brightness sliders, real-time Network Telemetry, Caffeine/Night Mode toggles, and a **Monitor Scaling Pill** for live and persistent resolution scaling via Kanshi.

- **Power Management**: If activated, this option is ideal for laptops. It provides three power profiles (`performance`, `balanced`, and `power-saver`). The system automatically switches to `power-saver` mode when the AC adapter is disconnected and returns to `balanced` mode when reconnected.

- **Default Hyprland Keybindings**: A sensible set of default keybindings for common actions is included:
  - `Mod + Q`: Close the active window.
  - `Mod + E`: Launch the file manager.
  - `Mod + F`: Toggle floating mode for a window.
  - `Mod + K`: Open the Display & Monitor Manager overlay.
  - `Ctrl + Alt + T`: Launch a terminal.
  - `Mod + Arrow Keys`: Move focus between windows.

- **Audible and Visual Feedback**: Get instant feedback when adjusting system settings:
  - **Volume Control**: A notification and a sound effect are triggered when you raise or lower the volume.
  - **Brightness Control**: A notification visually indicates the new screen brightness level.

- **SicOS settings menu**: Press `Mod + S` to open a menu with a basic SicOS settings menu. By default, it includes:
  - A script to clean the system by removing old NixOS generations and garbage-collecting unused store paths.
  - A wallpaper selector tool to pick any official wallpaper included. Those wallpapers are located in ~/.config/sicos/wallpapers and new wallpapers can be added an automatically recognized here.

- **Screensaver**: A custom screensaver utility has been implemented. It is based on the amazing [Omarchy's screensaver](https://github.com/basecamp/omarchy)

- **Wallpaper Management**: A collection of wallpapers is included in `modules/sicos/hyprland/wallpapers/`. You can press `Mod + 1` to randomly switch between them too.

- **Insync Integration**: Due to rendering issues with the official Insync tray icon in some Wayland environments, this module provides a custom Waybar integration that displays the current sync status.

- **Light & Dark Mode Theming**: The module offers full system integration for both light and dark themes via **Stylix**. It automatically switches wallpapers, icons, cursors, and configuration files for all components (Waybar, Walker, Wlogout, Swaync, etc.) to ensure a consistent and beautiful look in either mode.

- **Customized SDDM Theme**: A minimalist, terminal-inspired SDDM theme. It features a dynamic clock, user selection, and power management buttons (shutdown/reboot). It includes two static versions (light and dark) that are automatically selected based on the system's `theming.mode` setting.

- **base16Scheme & Font Sizing**: The module offers full system integration for Base16 color schemes and global font sizing via Stylix. Font sizes are propagated consistently to applications, terminal, popups, and desktop interfaces. More information below.

## Prerequisites

- **Flake-based System**: Your NixOS system must be configured to use **flakes**.

- **Desktop Environment Conflicts**: If your existing NixOS configuration defines another desktop environment (e.g., GNOME, Plasma, XFCE), you must comment out or remove those configurations. SicOS provides its own desktop environment based on Hyprland, and conflicting definitions can lead to issues.

  *Example (in `configuration.nix` or a similar module):*
  ```nix
  # services.desktopManager.plasma6.enable = true;
  # services.xserver.desktopManager.gnome.enable = true;
  ```

- **Display Manager Conflicts**: The SicOS module enables SDDM by default. If you have another display manager configured (e.g., GDM, LightDM), you must comment out or remove its configuration to avoid conflicts.

  *Example (in `configuration.nix` or a similar module):*
  ```nix
  # services.xserver.displayManager.gdm.enable = true;
  # services.displayManager.lightdm.enable = true;
  ```

## How to Use

To enable SicOS in your NixOS configuration, you need to add the `nixos-config` flake as an input in your `flake.nix` and import the `nixosModules.sicos-hyprland` and `homeManagerModules.sicos-hyprland` modules.

Below is a complete example of a `flake.nix` file:

```nix
{
  description = "My NixOS Flake Configuration using the remote sicos module";

  inputs = {
    # 1. NixOS Unstable
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # 2. Home Manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    
    # 3. SicOS Module from GitHub
    sicos-config = {
      url = "github:egara/nixos-config";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager, sicos-config, ... }@inputs:
  let
    # Set the username for the system configuration
    username = "egarcia";
  in
  {
    nixosConfigurations = {
      # Change 'my-nixos-pc' to your system's hostname
      "my-nixos-pc" = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux"; # Adjust if you use ARM (aarch64-linux)
        
        # Pass inputs to modules so they can use them
        specialArgs = { inherit inputs; };

        modules = [
          # Import your existing hardware-configuration.nix and configuration.nix here
          ./hardware-configuration.nix
          ./configuration.nix

          # Import the NixOS module for SicOS and enable the desired options
          sicos-config.nixosModules.sicos-hyprland
          {
            programs.sicos.hyprland = {
              enable = true; # Enable SicOS
              shell = "sicos-bar"; # Select desktop shell: sicos-bar (default) or waybar
              theming.enable = true; # Enable default theming (recommended)
              theming.mode = "dark"; # Set theme mode to dark or light
              theming.base16Scheme = "catppuccin-mocha"; # Set theme base16 schema
              theming.fontSize = 10; # Set global font size for Stylix (default: 10)
              powerManagement.enable = true; # Enable power management for laptops
              insync.enable = true; # Enable Insync integration
              kanshi.enable = true; # Enable monitor profile management
              waybar.overwrite = false; #Set the default waybar configurations for SicOS
              swaync.overwrite = false; #Set the default swaync configurations for SicOS
            };
          }

          # Import the Home Manager module
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            
            # Configure Home Manager for the specified user
            home-manager.users.${username} = { pkgs, ... }: {
              # Import the Home Manager module for SicOS
              imports = [ sicos-config.homeManagerModules.sicos-hyprland ];
              home.stateVersion = "23.11"; # Or your corresponding version
            };
          }
        ];
      };
    };
  };
}
```

## Module Options

The SicOS module offers several options to customize your environment. All options are located under the `programs.sicos.hyprland` namespace.

| Option | Type | Default Value | Description |
| --- | --- | --- | --- |
| `enable` | boolean | `false` | Enables or disables the SicOS module entirely. |
| `shell` | string | `"sicos-bar"` | Selects the desktop status bar/shell. Options: `"sicos-bar"` (default native QuickShell bar with Control Center and Window Switcher) or `"waybar"`. |
| `theming.enable` | boolean | `true` | Enables theme configuration (GTK, Qt, icons, cursors) through Home Manager and Stylix. |
| `theming.mode` | string | `"dark"` | Sets the theme to either `"dark"` or `"light"`. |
| `theming.base16Scheme` | string | `"catppuccin-mocha"` | Selects the Base16 color scheme for Stylix. It can be set to `catppuccin-mocha`, `equilibrium-light`, `everforest`, `gruvbox-dark`, `gruvbox-light-soft` and many more. Plese, read **Note on Theming** for more information |
| `theming.fontSize` | integer | `10` | Sets the global font size configured in Stylix across applications, desktop, popups, and terminal. |
| `powerManagement.enable` | boolean | `true` | Enables power management for laptops, using `power-profiles-daemon` and automatically adjusting brightness and power profiles when plugging/unplugging the AC adapter. |
| `insync.enable` | boolean | `false` | Enables integration with Insync, including a Waybar status indicator. |
| `insync.package` | package | `pkgs.insync` | Allows specifying a different Insync package version (e.g., from `pkgs-stable`). |
| `kanshi.enable` | boolean | `false` | Enables [Kanshi](https://sr.ht/~emersion/kanshi/) for automatic monitor profile management. Requires a custom configuration file. |
| `hyprland.configFile` | path | Depends on `kanshi.enable` | Path to the `hyprland.conf` file. The module selects a default file that enables `kanshi` if it is active. |
| `hyprlock.configFile` | path | Internal file | Path to the `hyprlock.conf` file. |
| `hyprlock.profilePicture` | path | Internal file | Path to the profile picture displayed on the lock screen. |
| `hypridle.configFile` | path | Internal file | Path to the `hypridle.conf` file for idle management. |
| `waybar.overwrite` | boolean | `false` | It allows the user to overwrite waybar's configFile and styleFile with custom files designed by the user. It it is set to false, Waybar will be set to the stock SicOS configurations and the look and feel will be dynamic and depend on the theming.base16Scheme selected |
| `waybar.configFile` | path | Internal file | Path to Waybar's `config.jsonc` file. **It must be provided by the user if waybar.overwrite option is set to true.** |
| `waybar.styleFile` | path | Internal file | Path to Waybar's `style.css` file. **It must be provided by the user if waybar.overwrite option is set to true.** |
| `wlogout.overwrite` | boolean | `false` | It allows the user to overwrite wlogout's styleFile with a custom file designed by the user. It it is set to false, wlogout will be set to the stock SicOS configurations and the look and feel will be dynamic and depend on the theming.base16Scheme selected |
| `wlogout.layoutFile` | path | Internal file | Path to the `wlogout` layout file (shutdown menu). |
| `wlogout.styleFile` | path | Internal file | Path to the `wlogout` style file. **It must be provided by the user if wlogout.overwrite option is set to true.** |
| `swaync.overwrite` | boolean | `false` | It allows the user to overwrite swaync's configFile and styleFile with custom files designed by the user. It it is set to false, swaync will be set to the stock SicOS configurations and the look and feel will be dynamic and depend on the theming.base16Scheme selected |
| `swaync.configFile` | path | Internal file | Path to the `config.json` file for the `swaync` notification center. **It must be provided by the user if swaync.overwrite option is set to true.** |
| `swaync.styleFile` | path | Internal file | Path to the `style.css` file for `swaync`. **It must be provided by the user if swaync.overwrite option is set to true.** |
| `kanshi.configFile` | path | Internal (empty) file | Path to the `kanshi` configuration file. **You must override this with your own monitor setup.** |
| Scripts | `programs.sicos.hyprland.scripts.path` | [scripts/](https://github.com/egara/nixos-config/tree/main/modules/sicos/hyprland/scripts) |

> **Note on Theming:** The `theming.base16Scheme` option uses [Base16](https://github.com/chriskempson/base16) schemes to style the system via Stylix. You can preview these schemes at the [Tinted Theming Gallery](https://tinted-theming.github.io/tinted-gallery/). Currently, only base16 schemes are supported to ensure a cohesive look. If you want to know the meaning of all the different colors within a base16Scheme you can check the official documentation [https://github.com/chriskempson/base16/blob/main/styling.md](https://github.com/chriskempson/base16/blob/main/styling.md).

## Theme Switching Script

Included in this repository is a script named [`theme-switcher.sh`](https://github.com/egara/nixos-config/blob/main/home-manager/desktop/hyprland/scripts/theme-switcher.sh), located in `home-manager/desktop/hyprland/scripts/`.

**Note:** This script is **not** part of the core SicOS module because it relies on specific paths and configurations unique to my personal setup (e.g., the location of the flake configuration). However, it is provided here as a reference and inspiration for users who wish to implement similar functionality in their own environments.

The script automates the process of switching between "light" and "dark" themes as well as the base16 scheme selected by performing the following steps:

1. **Locates the Configuration:** Finds the relevant NixOS configuration file containing the `themeMode` setting.
2. **Updates the Theme:** Modifies the configuration file to set the desired theme (`light` or `dark`).
3. **Updates the Scheme:** Modifies the configuration file to set the desired basic16Scheme.
4. **Rebuilds the System:** Executes `nixos-rebuild switch` to apply the changes system-wide.
5. **Restarts Services:** Refreshes UI components like Waybar, SwayNC, and Walker to reflect the new theme immediately.
6. **Updates Wallpaper:** Changes the desktop wallpaper to match the selected theme.

Feel free to adapt this script to fit your own configuration structure!

## Customization

One of the advantages of this module is that you can easily override any configuration file to suit your needs. Simply define the path to your custom file in your `flake.nix`.

Below is a table with the components you can customize and a link to their default configuration in the repository.

| Component | Option to Override | Default Configuration File |
| --- | --- | --- |
| Hyprland | `programs.sicos.hyprland.hyprland.configFile` | [hyprland.conf](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/hyprland-with-kanshi.conf) |
| Hyprlock | `programs.sicos.hyprland.hyprlock.configFile` | [hyprlock.conf](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/hyprlock.conf) |
| Hypridle | `programs.sicos.hyprland.hypridle.configFile` | [hypridle.conf](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/hypridle.conf) |
| wlogout (layout) | `programs.sicos.hyprland.wlogout.layoutFile` | [layout](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/wlogout/layout) |
| wlogout (style) | `programs.sicos.hyprland.wlogout.styleFile` | [style.css](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/wlogout/style.css) |
| Swaync (config) | `programs.sicos.hyprland.swaync.configFile` | [config.json](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/swaync/config.json) |
| Swaync (style) | `programs.sicos.hyprland.swaync.styleFile` | [style.css](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/swaync/style.css) |
| Kanshi | `programs.sicos.hyprland.kanshi.configFile` | [config](https://github.com/egara/nixos-config/blob/main/modules/sicos/hyprland/config-files/kanshi/config) |
| Scripts | `programs.sicos.hyprland.scripts.path` | [scripts/](https://github.com/egara/nixos-config/tree/main/modules/sicos/hyprland/scripts) |

### Customization Example

If you want to use your own configuration file for Hyprland, simply add the following line to your `flake.nix` within the module's configuration section:

```nix
programs.sicos.hyprland = {
  enable = true;
  # ... other options
  hyprland.configFile = ./my-custom-hyprland.conf;
};
```

## Extending SicOS-Bar (Custom Widgets)

When `programs.sicos.hyprland.shell = "sicos-bar"` (the default), SicOS-Bar can be customized and extended directly from your NixOS configuration without modifying the SicOS module itself. You can reorder or remove built-in widgets, override any built-in widget, or inject your own custom QML widgets with popups, global state, and Stylix theming.

### 1. Bar Layout Options

All layout options live under `programs.sicos.hyprland.bar`:

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `bar.left` | `listOf str` | `[ "system" "sysinfo" "workspaces" ]` | Ordered widget names rendered in the left `RowLayout`. |
| `bar.center` | `listOf str` | `[ "clock" ]` | Ordered widget names rendered in the center `RowLayout`. |
| `bar.right` | `listOf str` | `[ "tray" "wallpaper" "battery" "misc" "controlcenter" ]` | Ordered widget names rendered in the right `RowLayout`. |
| `bar.extraLeft` | `listOf str` | `[]` | Widget names appended to `bar.left` without overriding defaults. |
| `bar.extraCenter` | `listOf str` | `[]` | Widget names appended to `bar.center` without overriding defaults. |
| `bar.extraRight` | `listOf str` | `[]` | Widget names appended to `bar.right` without overriding defaults. |
| `bar.widgets` | `attrsOf submodule` | `{}` | Custom widget definitions referenced by name in `left`/`center`/`right` or `extra*`. |

> **Tip:** Prefer `extraLeft` / `extraCenter` / `extraRight` when you just want to append a widget, so you automatically keep any new built-in widgets added in future SicOS updates. Override `left` / `center` / `right` when you want to remove a built-in widget (for example, `battery` on a desktop) or change the exact order.

#### Built-in Widget Reference

| Name | Default Zone | Description |
| --- | --- | --- |
| `system` | `left` | Launcher button (`walker`) and power menu trigger (`wlogout`). |
| `sysinfo` | `left` | CPU/RAM ring gauges with interactive top-processes popup. |
| `workspaces` | `left` | Hyprland workspace pills with active app icons. |
| `clock` | `center` | DND bell toggle, date/time pill, and calendar/Memento Mori popup. |
| `tray` | `right` | System tray (`Quickshell.Services.SystemTray`) with nested menu popup. |
| `wallpaper` | `right` | Visual wallpaper gallery popup and quick randomizer. |
| `battery` | `right` | UPower battery pill and health/drain-rate popup (auto-hidden if no battery). |
| `misc` | `right` | Caps/Num Lock, PipeWire privacy indicators, and MPRIS media popup. |
| `controlcenter` | `right` | Audio/brightness sliders, network telemetry, scaling, and quick toggles. |

### 2. Defining a Custom Widget (`bar.widgets.<name>`)

Each entry in `programs.sicos.hyprland.bar.widgets.<name>` accepts the following options:

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `module` | `nullOr (path \| function)` | `null` | Path to a `.nix` component file or a Nix function `{ config, lib, pkgs, c, fontName }: ...` returning either a QML string or `{ widget, popupContent ? "", popupWidth ? 260, popupHeight ? 160, openOnHover ? true, needsKeyboard ? false, popup ? "", scope ? "", imports ? [] }`. |
| `widget` | `str` | `""` | Inline QML item placed inside the bar's `RowLayout` (used when `module` is `null`). |
| `popupContent` | `str` | `""` | **(Recommended)** Managed popup body QML. SicOS-Bar automatically wraps it in a `PopupWindow` with hover-to-open (`200ms`) / hover-to-close (`400ms`), `HyprlandFocusGrab`, Stylix card styling, and SicOS animations. |
| `popupWidth` | `int` | `260` | Width in pixels for the managed popup. |
| `popupHeight` | `int` | `160` | Height in pixels for the managed popup. |
| `openOnHover` | `bool` | `true` | Whether hovering the bar widget automatically opens its managed popup. |
| `needsKeyboard` | `bool` | `false` | Whether the managed popup requires `WlrKeyboardFocus.OnDemand`. |
| `popup` | `str` | `""` | Raw QML `PopupWindow` (or sibling element inside `root`) for advanced cases where you want full manual control instead of `popupContent`. |
| `scope` | `str` | `""` | Optional QML declarations injected into `mainScope` (shared across all monitors, e.g. `Process`, `Timer`, or global properties). |
| `imports` | `listOf str` | `[]` | Extra QML `import` lines (e.g. `''import QtQuick.Controls''`), deduplicated automatically. |

If `module` is provided, it receives the exact same arguments as SicOS's built-in components:

- `c`: `config.lib.stylix.colors` (Base16 hex strings without `#`, e.g. `#${c.base00}` to `#${c.base0F}`, or with alpha like `#CC${c.base01}`).
- `fontName`: `config.stylix.fonts.monospace.name` (use `font.family: "${fontName}"`).
- `pkgs`, `lib`, `config`: Home Manager's `pkgs`, `lib`, and `config` (useful for referencing Nix store binaries like `${pkgs.curl}/bin/curl`).

#### Stylix Look & Feel Cheat Sheet

To match SicOS-Bar's built-in aesthetic across both dark and light themes:

| Element | Recommended Values |
| --- | --- |
| **Bar Pill Geometry** | `Layout.preferredHeight: 32`, `radius: 12`, horizontal padding `+ 20` |
| **Pill Background** | Normal `#CC${c.base01}`, Hover `#${c.base03}`, Active `#E6${c.base02}` |
| **Text & Icons** | Primary `#${c.base05}`, Muted `#${c.base04}`, Font `font.family: "${fontName}"` |
| **Semantic Accents** | Accent `#${c.base0D}`, Success `#${c.base0B}`, Warning `#${c.base0A}`, Error `#${c.base08}` |
| **Managed Popup Card** | Provided automatically (`#F0${c.base01}`, `radius: 16`, border `#${c.base02}`) |

### 3. QML Runtime Contract & Available APIs

When your widget is rendered inside `shell.qml`, it runs inside a per-screen `PanelWindow { id: root }` wrapped by a global `Scope { id: mainScope }`:

- **Unified Popup API (on `root`):**
  - `root.activePopup` (`string`): ID of the currently open popup on this screen, or `""` when none is open.
  - `root.openPopup(id, needsKeyboard)`: Opens popup `id` (closing any other open popup). Set `needsKeyboard = true` if your popup contains a `TextInput` or needs `WlrKeyboardFocus.OnDemand`.
  - `root.closePopup(id)`: Closes `id` only if it is currently active (safe for hover-out timers).
  - `root.closePopups()`: Closes whichever popup is currently open (automatically called when clicking outside via `backgroundCatcher`).
  - `root.togglePopup(id, needsKeyboard)`: Toggles popup `id`.
  - `root.activePopupAnchorX` (`real`): Optional helper property you can set from your bar widget to align a popup/beak.
- **Screen & Bar Geometry (on `root`):**
  - `root.screen` / `modelData`: The QuickShell screen object (`root.screen.name` gives the Wayland output name, e.g. `"DP-1"`).
  - `root.width`, `root.height`: Dimensions of the floating bar window.
- **Global Helpers (on `mainScope`):**
  - `mainScope.showTargetOsd(outputs, value, durationMs)`: Triggers the shared multi-monitor feedback pill (monitor icon + screen name) on the specified output names (e.g. `["DP-1"]`); an empty `value` falls back to each screen's own name.
  - `cmdRunner.exec([...])`: Fire-and-forget `Process` helper for launching commands.
- **Pre-imported QML Modules:**
  `QtQuick`, `QtQuick.Controls`, `QtQuick.Layouts`, `QtQuick.Effects`, `Quickshell`, `Quickshell.Wayland`, `Quickshell.Hyprland`, `Quickshell.Widgets`, `Quickshell.Services.UPower`, `Quickshell.Services.Mpris`, `Quickshell.Services.Pipewire`, `Quickshell.Services.SystemTray`, `Quickshell.Services.Notifications`, `Quickshell.Io`, and `Qt5Compat.GraphicalEffects`.

### 4. Examples

#### Example A: Simple Inline Pill Widget (No Popup)

```nix
programs.sicos.hyprland.bar = {
  widgets.hostnameBadge = {
    module = { c, fontName, ... }: ''
      Rectangle {
        Layout.preferredHeight: 32
        Layout.preferredWidth: label.implicitWidth + 20
        radius: 12
        color: "#CC${c.base01}"

        Text {
          id: label
          anchors.centerIn: parent
          text: "󰌢 nixos"
          color: "#${c.base0D}"
          font.family: "${fontName}"
          font.pixelSize: 13
          font.bold: true
        }
      }
    '';
  };

  extraLeft = [ "hostnameBadge" ];
};
```

#### Example B: Standalone Component File with Managed Hover Popup & Global `Timer`

Create `my-widgets/pomodoro.nix`:

```nix
{ pkgs, c, fontName, ... }:
{
  # Shared state across all monitors inside mainScope
  scope = ''
    property int pomodoroSeconds: 1500
    property bool pomodoroRunning: false

    Timer {
      interval: 1000
      repeat: true
      running: mainScope.pomodoroRunning
      onTriggered: {
        if (mainScope.pomodoroSeconds > 0) {
          mainScope.pomodoroSeconds -= 1;
        } else {
          mainScope.pomodoroRunning = false;
          cmdRunner.exec(["${pkgs.libnotify}/bin/notify-send", "Pomodoro", "Time is up!"]);
        }
      }
    }
  '';

  # Managed popup: SicOS-Bar wraps this in a PopupWindow with hover-to-open/close,
  # HyprlandFocusGrab, animations, and Stylix card styling automatically.
  popupWidth = 240;
  popupHeight = 130;
  popupContent = ''
    ColumnLayout {
      anchors.centerIn: parent
      spacing: 12

      Text {
        Layout.alignment: Qt.AlignHCenter
        text: "Pomodoro Timer"
        color: "#${c.base05}"
        font.family: "${fontName}"
        font.pixelSize: 14
        font.bold: true
      }

      RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 10

        Rectangle {
          width: 84; height: 34; radius: 12
          color: "#${c.base0D}"
          Text {
            anchors.centerIn: parent
            text: mainScope.pomodoroRunning ? "Pause" : "Start"
            color: "#${c.base00}"
            font.family: "${fontName}"
            font.bold: true
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mainScope.pomodoroRunning = !mainScope.pomodoroRunning
          }
        }

        Rectangle {
          width: 84; height: 34; radius: 12
          color: "#${c.base02}"
          Text {
            anchors.centerIn: parent
            text: "Reset"
            color: "#${c.base05}"
            font.family: "${fontName}"
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              mainScope.pomodoroRunning = false;
              mainScope.pomodoroSeconds = 1500;
            }
          }
        }
      }
    }
  '';

  # Bar pill widget placed in the RowLayout
  widget = ''
    Rectangle {
      Layout.preferredHeight: 32
      Layout.preferredWidth: pomoText.implicitWidth + 20
      radius: 12
      color: (root.activePopup === "pomodoro") ? "#E6${c.base02}" : "#CC${c.base01}"

      Text {
        id: pomoText
        anchors.centerIn: parent
        text: {
          let m = Math.floor(mainScope.pomodoroSeconds / 60);
          let s = mainScope.pomodoroSeconds % 60;
          return "󰔛 " + String(m).padStart(2, "0") + ":" + String(s).padStart(2, "0");
        }
        color: mainScope.pomodoroRunning ? "#${c.base0B}" : "#${c.base05}"
        font.family: "${fontName}"
        font.pixelSize: 13
        font.bold: true
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.togglePopup("pomodoro")
      }
    }
  '';
}
```

Then register it in your host config:

```nix
programs.sicos.hyprland.bar = {
  widgets.pomodoro.module = ./my-widgets/pomodoro.nix;
  extraRight = [ "pomodoro" ];
};
```

#### Example C: Reordering or Removing Built-in Widgets

```nix
programs.sicos.hyprland.bar = {
  # Remove "battery" on a desktop and move "clock" to the right
  center = [];
  right = [ "tray" "wallpaper" "misc" "clock" "controlcenter" ];
};
```

> **Note:** Defining `bar.widgets.<builtinName>` (for example `bar.widgets.clock`) overrides that built-in widget while keeping the rest of the bar intact.

# NixOS System Configurations

This section details the pre-defined system configurations available in this repository.

## Installation

- Boot the system using a NixOS live USB.
- Execute the installation script located in **scripts/install.sh**.

      curl -sL https://raw.githubusercontent.com/egara/nixos-config/main/scripts/install.sh | bash -s <host> <profile> <username>
      

Please, change **host**, **profile**, and **username** to one of their accepted values:

- **host**: [`vm`, `rocket`, `ironman`, `taskmaster`, `strange`]
- **profile**: [`vm`, `rocket-plasma`, `rocket-hyprland`, `rocket-cosmic`, `ironman-plasma`, `ironman-hyprland`, `taskmaster-plasma`, `taskmaster-hyprland`, `strange-hyprland`]
- **username**: `egarcia` (this is the default value if omitted)

This script will:

1. Clone this repository [https://github.com/egara/nixos-config.git](https://github.com/egara/nixos-config.git)
2. Format and create all the needed partitions using [Disko](https://github.com/nix-community/disko)
3. Install NixOS
4. Copy this repo into the newly installed system

## Available Systems

There are several systems defined in this flake. Each system can have one or multiple outputs (NixOS configurations).

### VM

This is intended to be installed on a virtual machine for testing purposes. This is the specific profile that **anyone will be able to use in order to provision a totally functional NixOS system without any modification**. It is perfect for tinkering.

-   **Desktop environment**: KDE Plasma
-   **Features**: Spice guest additions for QEMU are installed by default for a seamless out-of-the-box experience.

### Rocket

This is intended for an old custom-built PC. The configuration is very specific to its hardware.

-   **Desktop environments**: `plasma`, `hyprland`, `cosmic`.

### Ironman

This is intended for an older laptop. The configuration is very specific to its hardware (Intel Core i7 6700HQ, Nvidia GTX 960M).

-   **Desktop environments**: `plasma`, `hyprland`.
-   **Note**: This configuration uses an older kernel version (`6.1`) and specific kernel parameters for hardware compatibility.

### Taskmaster

This is a work laptop configuration with a static IP address and work-related software.

-   **Desktop environments**: `plasma`, `hyprland`.

### Strange

This is a **Framework Laptop 13 (AMD Ryzen AI 300 Series)** configuration. It uses the `nixos-hardware` flake for optimal support.

-   **Desktop environments**: `hyprland`.

## Partitioning Layouts

This stage is created automatically by **Disko**.

### VM

This is the selected layout for a UEFI/GPT system:

| Mount point | Partition | Partition type      | FS Type | Label | Bootable flag | Size |
|-------------|-----------|---------------------|---------|--------|------|------------|
| /boot/efi   | /dev/vda1 | EFI System Partition| FAT32   | UEFI   | Yes | 512 MiB     |
| [SWAP]      | /dev/vda2 | Linux swap 		  | SWAP    | swap   | No  | 4 GiB     |
| /           | /dev/vda3 | Linux 			  | BTRFS   | system | No  | Available |

### Rocket

This is the selected layout for a BIOS/MBR system:

| Mount point | Partition | Partition type      | FS Type | Label | Bootable flag | Size |
|-------------|-----------|---------------------|---------|--------|------|--------------|
| --          | /dev/sda1 | MBR                 | EF02    | --     | Yes   | 1 MiB       |
| /boot/      | /dev/sda2 | EF00                | VFAT    | --     | Yes   | 512 MiB     |
| /           | /dev/sda3 | Linux               | ext4    | system | No    | Available   |
| [SWAP]      | /dev/sda4 | Linux swap          | SWAP    | swap   | No    | 8 GiB       |

### Ironman

This is the selected layout for a UEFI/GPT system:

| Mount point | Partition | Partition type      | FS Type | Label | Bootable flag | Size |
|-------------|-----------|---------------------|---------|--------|------|-------------|
| /boot/efi   | /dev/sda1 | EFI System Partition| FAT32   | UEFI   | Yes  | 512 MiB     |
| [SWAP]      | /dev/sda2 | Linux swap            | SWAP    | swap   | No  | 16 GiB     |
| /           | /dev/sda3 | Linux                 | BTRFS   | system | No  | Available  |

### Taskmaster

This is the selected layout for a UEFI/GPT system (`/dev/nvme0n1`):

| Mount point | Partition | Partition type      | FS Type | Label | Bootable flag | Size |
|-------------|-----------|---------------------|---------|--------|------|-------------|
| /boot/efi   | /dev/nvme0n1p1 | EFI System Partition| FAT32   | UEFI   | Yes  | 512 MiB     |
| [SWAP]      | /dev/nvme0n1p3 | Linux swap            | SWAP    | swap   | No  | 32 GiB     |
| /           | /dev/nvme0n1p2 | Linux                 | BTRFS   | system | No  | Available  |

### Strange

This is the selected layout for a UEFI/GPT system (`/dev/nvme0n1`):

| Mount point | Partition | Partition type      | FS Type | Label | Bootable flag | Size |
|-------------|-----------|---------------------|---------|--------|------|-------------|
| /boot/efi   | /dev/nvme0n1p1 | EFI System Partition| FAT32   | UEFI   | Yes  | 512 MiB     |
| [SWAP]      | /dev/nvme0n1p3 | Linux swap            | SWAP    | swap   | No  | 16 GiB     |
| /           | /dev/nvme0n1p2 | Linux                 | BTRFS   | system | No  | Available  |

# BTRFS Layout
This is the layout defined for all machines which use BTRFS:

```
(Volume)
|
├─ @ (Subvolume - It will be the current /)
|
├─ @home (Subvolume -  It will be the current /home)
|
├─ @snapshots (Subvolume -  It will contain all the snapshots which are subvolumes too)
```

The whole volume will be mounted and available at **/mnt/defvol** once the system is installed.

# Resources
These are the resources I have used to get inspiration and learn a little bit about NixOS.

- Matthias Benaets on GitHub [https://github.com/MatthiasBenaets/nixos-config](https://github.com/MatthiasBenaets/nixos-config)
- Wimpy's World on GitHub [https://github.com/wimpysworld/nix-config](https://github.com/wimpysworld/nix-config)
- NixOS Tutorial and basic concepts on YouTube by Matthias Benaets [https://www.youtube.com/watch?v=AGVXJ-TIv3Y](https://www.youtube.com/watch?v=AGVXJ-TIv3Y)
