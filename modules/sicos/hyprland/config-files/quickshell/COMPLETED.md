# SicOS-Bar (Quickshell) - Completed Modules

This document contains a historical record of all features, modules, and integrations that have already been developed and stabilized for the SicOS bar.

## System Core & Architecture
- **Setup and Modular Architecture:** Refactoring completed via Nix interpolation (`quickshell-bar.nix` injecting files in `components/`), ensuring scalability and incredibly clean QML code.
- **Base Layout (QML):** Floating pill-style design, transparent, correctly anchored to the graphical environment.
- **Multi-Monitor Architecture:** Full multi-display support using `Variants { model: Quickshell.screens }` mapping separate bars with independent popups and exclusive zones to all active monitors managed by Kanshi.
- **Dynamic Theming:** Full integration with **Stylix** (instant light/dark switching via reload triggered by `uwsm app`).

## Developed Modules

### 1. Clock and Calendar (Premium UX)
- Interactive, natively centered central clock avoiding Wayland *Edge Clamping* issues.
- Split-panel modal: Calendar (navigable months) and *Memento Mori* (life expectancy progress bar).
- Correct Wayland keyboard focus management (`HyprlandFocusGrab` + `WlrLayershell.keyboardFocus`).

### 2. Notifications
- Integration of Quickshell's notification API.
- History grouped by applications inside the clock island.
- Dynamic floating OSD popups with fluid animations, icon rendering, and support for click actions (dismiss or invoke).

### 3. Workspaces
- Bidirectional integration with Hyprland (`Quickshell.Hyprland`).
- Dynamic rendering of pills per workspace.
- Heuristic system to identify app icons, including advanced mapping for TUI terminal applications (btop, yazi, neovim) by reading window titles.

### 4. Multimedia Module (MPRIS)
- Modern visual player, extraction of track cover art with blurred *FastBlur* effect as the island's background.
- Fully functional progress bar (Interactive Slider) anchored to `activePlayer.position`.
- Foundational architecture of the "Beak" using a borderless Vector Opacity Mask (`OpacityMask`) for an Apple-style design.

### 5. Power Management and Battery
- **Power Profiles:** Persistent performance selector in the Misc island.
- **Advanced Battery:** Predictive calculation (Time remaining, Capacity, Health) from `UPower`.
- Interactive modal anchored to the right, with support for an intelligent 80% warning (hardware charge limit on laptops).

### 6. System Monitor (CPU/RAM)
- Real-time system reading in the bar.
- Informative modal firmly anchored to the left edge.
- Top 5 resource-consuming processes lists (Hidden dynamic button on hover to kill the process).
- Circular ring charts drawn using `Canvas`.

### 7. System Tray
- Integration with `Quickshell.Services.SystemTray`.
- Native mouse interactions supporting all external providers (NetworkManager, Bluetooth, Insync, etc.).

### 8. Control Center
- Centralized action hub accessible via a dedicated sliders icon on the bar.
- **User Profile Header:** Dynamic, expandable header displaying the user avatar, username, and host. Clicking expands the section to reveal system Uptime, OS details, and Omarchy-style real-time Network Statistics (Ping, Packet Loss, current Rx/Tx speeds, and total downloaded data), all fetched via an internal background polling mechanism.
- **Toggles & Services:** Integrated bottom row featuring Caffeine (controlling `hypridle` for screensaver/sleep) and Night Mode (controlling `hyprsunset` for color temperature), complete with visual active states and custom stylized notifications.
- **System Information:** Dedicated "Info" action button that spawns a perfectly centered, floating terminal window running `fastfetch` for instant system specs.
- **Snapshot Utility:** Dedicated "Camera" action button that closes the control center and triggers `hyprshot` with `satty` for on-the-fly region screenshotting and annotation.
- **Keybindings Cheatsheet:** Dedicated "Keybindings" action button that invokes a clean, read-only `walker` menu containing an automatically parsed list of all active Hyprland keybindings (`show-hyprland-keybindings.sh`).
- **Power Menu:** Quick access to the system shutdown/reboot menu via `wlogout`.
- **Monitor Scaling Pill:** Collapsible monitor scaling module inside the Control Center. Displays a stylized Nerdfont monitor icon (`󰍹`), current monitor name, and scale. Expanding reveals step buttons (`-`/`+`) and a continuous slider to dynamically adjust resolution scaling. Integrates with `sicos-monitor-scale.sh` to update scale in real-time and persist changes to Kanshi configurations (`home-manager/desktop/hyprland/programs/kanshi/config`) while bypassing `/nix/store` read-only symlinks.

### 9. Audio & Brightness Controls
- **Volume Management:** Real-time volume slider integration via Quickshell's internal services. Mute toggle on interaction and dynamic icon updating (speaker waves) based on the volume percentage.
- **Brightness Management:** Dynamic brightness slider adjusting screen backlight (`brillo`/`brightnessctl`), coupled with real-time UI synchronization and proper icon updates (sun with varying rays).

### 10. Network & Connectivity
- **Real-time Network Statistics:** Real-time upload and download speed metrics dynamically displayed, scaled in Kbps/Mbps.
- **Visual State Indicators:** Active interface icons updating based on connectivity status (WiFi signal strength icons, Ethernet wired icon, or disconnected state), fully integrated into the system tray area.

### 11. Window Switcher (Alt + Tab Overlay)
- **Visual Window Switcher:** A full-screen overlay triggered by `ALT + Tab` showing live thumbnails of **all windows across all workspaces and monitors**.
- **Live Previews:** Each window card renders a real-time clone via `ScreencopyView` with `scaleToFit` scaling, centered in the card while maintaining aspect ratio.
- **Keyboard Navigation:** `Left`/`Right` arrow keys or `Tab`/`Shift+Tab` cycle the selection. `Enter` confirms and focuses the selected window. `Escape` dismisses the switcher without changing focus.
- **Mouse Interaction:** Hover highlights a card, click focuses the window and closes the switcher. Clicking outside the modal dismisses it.
- **Auto-selection:** The currently focused window is automatically selected when the switcher opens.
- **Hyprland Integration:** Communicates with Hyprland via a FIFO pipe (`/tmp/sicos-switcher-fifo`), triggered by the `toggle-switcher.sh` script bound to `ALT + Tab` in `hyprland.lua`.
- **Keyboard Focus Strategy:** Uses `WlrKeyboardFocus.OnDemand` (not `Exclusive`) so that the overlay can receive keyboard input while still allowing Hyprland to transfer focus to other windows when a selection is made.
- **Consistent Theming:** Uses the same Stylix color palette, animations (`OutBack`/`OutCubic`), and border-radius patterns as the Workspace Overview and other Premium UX modals.

### 12. Force Kill Window Overlay (Window Killer)
- **Interactive Process & Window Killer:** A specialized overlay modal designed to forcibly terminate (`SIGKILL` / `kill -9`) frozen, uncooperative, or rogue applications directly from the GUI.
- **Sysinfo Launcher Button:** Triggered directly from the System Monitor pill popup (`sysinfo.nix`), positioned side-by-side with the Btop launcher with a skull icon (`󰚌`) and danger red hover effects (`#${c.base08}`).
- **Skull Badges & Visual Cues:** Every open window thumbnail features a prominent skull tab (`󰚌 KILL`), PID indicator, window icon, and app title. Hovering over any window transitions the card with red danger border and tint animations.
- **Reliable Process Termination:** Automatically extracts the window's PID (`modelData.lastIpcObject.pid` or `modelData.pid`) from Hyprland IPC and sends `kill -9 <pid>` via `Quickshell.Io (Process)`, followed by instant Hyprland toplevel synchronization.
- **Full Keyboard Navigation:** Arrow keys, `Tab`, `Enter`/`Delete` to kill selected, and `Escape` to cancel.

### 13. Display & Monitor Manager (Super + K Overlay)
- **Interactive 2D Drag & Drop Placement:** Visual canvas allowing seamless multi-monitor repositioning in 2D space (horizontal, vertical stacked, T-shaped arrangements) with collision-free snapping.
- **Dynamic Live Resolution & Refresh Rate Selector:** Dropdown selector populated dynamically with all hardware-supported modes for each display, with preselection of currently active resolution.
- **Toggle Enable / Disable:** Per-monitor toggle switches with border state indicators and unified Stylix accent colors (`#${c.base0D}`), safely calculating fallback positions upon activation.
- **Automatic Kanshi Profile Generation:** Automatically generates a default profile (`profile default-<hostname> { ... }`) when Kanshi is enabled but no profile is defined or matched, ensuring zero-configuration setups.
- **Robust Port ID & EDID Matching:** Multi-tiered output resolution supporting both physical connector IDs (`DP-1`, `DP-2`) and EDID descriptions, automatically differentiating identical multi-monitor setups at work or home.
- **Persistent Synchronization:** Modifies Kanshi configuration files directly (`home-manager/desktop/hyprland/programs/kanshi/config`) bypassing Nix Store read-only symlinks and reloads Kanshi live via `kanshictl reload`.
- **Hyprland Keybinding:** Seamless toggle via `Super + K` communicating through `/tmp/sicos-monitors-fifo`.

### 14. Wallpaper Gallery Selector
- **Bar Widget Pill:** Dedicated pill button situated directly to the left of the Power Management widget displaying a wallpaper icon (`󰋩`). Left click toggles the modal; middle-click instantly applies a random wallpaper.
- **Visual Thumbnail Gallery:** Multi-column interactive grid displaying thumbnails for all images in `~/.config/sicos/wallpapers` (including nested subfolders and symlinks like `wallpaperdownloader/`).
- **Interactive Wallpapers Directory Banner:** Prominently displays `~/.config/sicos/wallpapers` so the user knows exactly where wallpapers reside, along with a direct button (``) to open the folder in Nautilus.
- **Categorization & Filtering:** Top chips to filter by nested folder categories ("All", "Root", "wallpaperdownloader", etc.) and real-time live text search box.
- **Optimistic Selection & Visual Feedback:** Border highlight (`#${c.base0B}`) and checkmark badge on active wallpaper; applies wallpaper instantly via `awww img` with smooth transition (`grow`).
- **Target Output OSD:** Selecting an output in the Outputs dropdown triggers the shared target OSD on the referenced screen (one per screen for `All Outputs`) so the user sees where the wallpaper will be applied.
- **Thumbnail Engine:** Background helper `sicos-wallpapers.py` using `magick` for high-performance thumbnail caching in `~/.cache/sicos-wallpaper-thumbs`.

### 15. Shared Target OSD (Multi-Monitor Feedback)
- **Per-Screen Feedback Pill:** Shared `targetosd.nix` component instantiated once per monitor inside the bar `Variants` block; displays a large bottom-center pill (`margins { bottom: 60 }`, `340x110`, `radius: 35`, border `#${c.base0D}`, `WlrLayer.Overlay`) only on the targeted output. Its geometry mirrors the Display Manager's identify popup, unifying all monitor-identification feedback.
- **Generic API:** `mainScope.showTargetOsd(outputs, value, durationMs)` in `quickshell-bar.nix` with auto-dismiss (`targetOsdTimer`, 2s by default, 3s for screen identification); an empty `value` falls back to the rendering screen name so each monitor identifies itself.
- **Wallpaper Gallery Integration:** Selecting an output in the Outputs dropdown shows the screen name on that screen; `All Outputs` fires one OSD per connected monitor, each identifying itself.
- **Control Center Integration:** Switching the configured monitor or applying a scale change (`-`/`+`/slider release, funneled through `setMonitorScale()`) shows the screen name on the affected screen.
- **Display Manager Integration:** The "Identify Screens" pill fires one OSD per connected monitor (value = each screen's name, 3s duration), so displays can be matched to the manager cards and canvas.
- **Output Name Matching:** Backend output names (`hyprctl monitors -j`) match QuickShell `screen.name`, making target gating a direct string comparison.
- **Golden Rule:** Every new multi-monitor setting must trigger the shared Target OSD instead of inventing a new feedback UI, keeping the "Premium UX" language consistent.
