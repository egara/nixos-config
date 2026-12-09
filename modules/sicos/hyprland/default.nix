# /home/egarcia/Zero/nixos-config/modules/sicos/hyprland/default.nix
{ config, pkgs, lib, sicos-source-path, inputs, ... }:

let
  cfg = config.programs.sicos.hyprland;

  sddm-theme-sicos = pkgs.callPackage ./sddm-theme {
    mode = cfg.theming.mode;
  };
in
{
  # 1. OPTIONS DEFINITION
  options.programs.sicos.hyprland = {
    enable = lib.mkEnableOption "Enable sicos's Hyprland configuration module";

    # Group Hyprland's own config files
    hyprland = {
      configFile = lib.mkOption {
        type = lib.types.path;
        # Default config file will depend on if kanshi is
        # enabled or disabled by the user
        # default = "${sicos-source-path}/modules/sicos/hyprland/config-files/hyprland.lua";
        description = "Path to hyprland.lua file.";
      };
    };

    # Shell
    shell = lib.mkOption {
      type = lib.types.enum [ "waybar" "sicos-bar" ];
      default = "sicos-bar";
      description = "Which shell to use (waybar or sicos-bar).";
    };

    # SicOS-Bar (QuickShell) layout & extensibility
    bar = {
      left = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "system" "sysinfo" "workspaces" ];
        description = "Ordered list of widget names displayed on the left side of SicOS-Bar.";
      };

      center = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "clock" ];
        description = "Ordered list of widget names displayed in the center of SicOS-Bar.";
      };

      right = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ "tray" "wallpaper" "battery" "misc" "controlcenter" ];
        description = "Ordered list of widget names displayed on the right side of SicOS-Bar.";
      };

      extraLeft = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional widget names appended to the left side of SicOS-Bar without overriding defaults.";
      };

      extraCenter = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional widget names appended to the center of SicOS-Bar without overriding defaults.";
      };

      extraRight = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [];
        description = "Additional widget names appended to the right side of SicOS-Bar without overriding defaults.";
      };

      widgets = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          options = {
            module = lib.mkOption {
              type = lib.types.nullOr (lib.types.either lib.types.path (lib.types.functionTo (lib.types.either lib.types.str lib.types.attrs)));
              default = null;
              description = "Path to a Nix component file or a function `{ config, lib, pkgs, c, fontName }: { widget, popup ? \"\", scope ? \"\", imports ? [] } | str`.";
            };
            widget = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Inline QML string for the bar widget (used when `module` is null).";
            };
            popup = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Raw QML string for a custom PopupWindow (used when `module` is null).";
            };
            popupContent = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Managed popup body QML, automatically wrapped by SicOS-Bar with hover-to-open/close, Stylix card styling, animations, and HyprlandFocusGrab.";
            };
            popupWidth = lib.mkOption {
              type = lib.types.int;
              default = 260;
              description = "Width in pixels for the managed popup.";
            };
            popupHeight = lib.mkOption {
              type = lib.types.int;
              default = 160;
              description = "Height in pixels for the managed popup.";
            };
            openOnHover = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Whether hovering the bar widget automatically opens its managed popup.";
            };
            needsKeyboard = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Whether the managed popup requires WlrKeyboardFocus.OnDemand.";
            };
            scope = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Optional QML declarations injected into mainScope (shared across screens).";
            };
            imports = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [];
              description = "Extra QML import statements required by this widget.";
            };
          };
        });
        default = {};
        description = "Custom widget definitions for SicOS-Bar, referenced by name in `left`, `center`, `right`, or `extra*`.";
      };
    };

    # Group lock and idle configs
    hyprlock = {
      configFile = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/config-files/hyprlock.conf";
        description = "Path to the hyprlock.conf file.";
      };
      profilePicture = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/config-files/user.jpg";
        description = "Path to the profile picture used in the lockscreen.";
      };
    };

    hypridle.configFile = lib.mkOption {
      type = lib.types.path;
      default = "${sicos-source-path}/modules/sicos/hyprland/config-files/hypridle.conf";
      description = "Path to the hypridle.conf file.";
    };

    # Group Waybar configs
    waybar = {
      overwrite = lib.mkEnableOption "Overwrite waybar configurations. If it is set to true, then configFile and styleFile MUST be provided by the user.";
      default = false;

      configFile = lib.mkOption {
        type = lib.types.path;
        description = "Path to the Waybar config.jsonc file.";
      };
      styleFile = lib.mkOption {
        type = lib.types.path;
        description = "Path to the Waybar style.css file.";
      };
    };

    # Wlogout
    wlogout = {
      overwrite = lib.mkEnableOption "Overwrite wlogout configurations. If it is set to true, then styleFile MUST be provided by the user.";
      default = false;
      layoutFile = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/layout";
        description = "Path to the wlogout layout file.";
      };
      styleFile = lib.mkOption {
        type = lib.types.path;
        description = "Path to the wlogout style.css file.";
      };
      hibernateIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/hibernate.png"; description = "Path to the hibernate icon for the logout screen."; };
      lockIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/lock.png"; description = "Path to the lock icon for the logout screen."; };
      logoutIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/logout.png"; description = "Path to the logout icon for the logout screen."; };
      rebootIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/reboot.png"; description = "Path to the reboot icon for the logout screen."; };
      shutdownIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/shutdown.png"; description = "Path to the shutdown icon for the logout screen."; };
      suspendIcon = lib.mkOption { type = lib.types.path; default = "${sicos-source-path}/modules/sicos/hyprland/config-files/wlogout/icons/suspend.png"; description = "Path to the suspend icon for the logout screen."; };
    };

    # Swaync
    swaync = {
      overwrite = lib.mkEnableOption "Overwrite swaync configurations. If it is set to true, then configFile and styleFile MUST be provided by the user.";
      default = false;

      configFile = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/config-files/swaync/config.json";
        description = "Path to the swaync config.json file.";
      };
      styleFile = lib.mkOption {
        type = lib.types.path;
        description = "Path to the swaync style.css file.";
      };
    };

    # Kanshi
    kanshi = {
      enable = lib.mkEnableOption "Enable Kanshi integration for automated monitors layout switching.";
      default = false;
      configFile = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/config-files/kanshi/config";
        description = "Path to the kanshi config file.";
      };
    };



    # Custom scripts
    scripts = {
      path = lib.mkOption {
        type = lib.types.path;
        default = "${sicos-source-path}/modules/sicos/hyprland/scripts/";
        description = "Path where all the scripts are located.";
      };
    };

    # Theming
    theming = {
      enable = lib.mkEnableOption "Enable sicos theming";
      default = true;

      mode = lib.mkOption {
        type = lib.types.enum [ "dark" "light" ];
        default = "dark";
        description = "Set the theme mode for the system.";
      };

      base16Scheme = lib.mkOption {
        type = lib.types.str;
        default = "catppuccin-mocha";
        description = "Set the base16 scheme for Stylix.";
      };

      fontSize = lib.mkOption {
        type = lib.types.int;
        default = 10;
        description = "Set the font size for Stylix.";
      };
    };

    # Power Management using power profiles daemon
    powerManagement = {
      enable = lib.mkEnableOption "Enable sicos's power management configuration";
      default = true;
    };

    # Insync integration
    insync = {
      enable = lib.mkEnableOption "Enable Insync and its Waybar integration.";
      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.insync;
        description = "The Insync package to use.";
      };
    };
  };

  imports = [
    ./power-management.nix
    ./insync-integration.nix
  ];

  disabledModules = [ "services/misc/elephant.nix" ];

  # 2. CONFIGURATION (USING THE OPTIONS)
  config = lib.mkIf cfg.enable {

      #####################
      # Hyprland defaults #
      #####################
      programs.sicos.hyprland.hyprland.configFile = lib.mkDefault (
        if config.programs.sicos.hyprland.kanshi.enable then
            "${sicos-source-path}/modules/sicos/hyprland/config-files/hyprland-with-kanshi.conf"
        else
            "${sicos-source-path}/modules/sicos/hyprland/config-files/hyprland-without-kanshi.conf"
      );



      ##########################################
      # Hyprland Environment
      ##########################################

      services = {
        # SDDM
        displayManager = {
          sddm = {
            enable = lib.mkForce true;
            wayland.enable = true;
            theme = "sicos";
            #theme = "catppuccin-mocha-mauve";
            extraPackages = [
              sddm-theme-sicos
            ];
          };
        };

        # Mount, trash, and other functionalities for Nautilus
        gvfs.enable = true;

        # Thumbnail support for images
        tumbler.enable = true;

        # Udisks2 to automount USB devices
        udisks2.enable = true;

        dbus.enable = true;

        # Accountsservice for user avatars and info
        accounts-daemon.enable = true;

        # Upower for battery status (used by DMS and other shells)
        upower.enable = true;
      };

      # Hyprland
      programs.hyprland = {
        enable = true;
        # Using uwsm for initializing Hyprland using systemd
        withUWSM = true;
        xwayland.enable = true;
      };



      programs.xfconf.enable = true;

      # Enable dconf system service
      programs.dconf.enable = true;

      # Walker (Launcher)
      programs.walker.enable = true;

      # Polkit for user authentication
      security.polkit.enable = true;

      # XDG Portal
      xdg.portal = {
        enable = true;
        wlr.enable = lib.mkForce true;
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        config = {
          common = {
            default = [ "gtk" ];
          };
        };
      };

      # Waybar and Satty overlays for experimental features and bugfixes
      nixpkgs.overlays = [
        (self: super: {
          waybar = super.waybar.overrideAttrs (oldAttrs: {
            mesonFlags = oldAttrs.mesonFlags ++ [ "-Dexperimental=true" ];
          });
          # Patch satty so notification thumbnails are not deleted on early-exit
          satty = super.satty.overrideAttrs (oldAttrs: {
            patches = (oldAttrs.patches or [ ]) ++ [
              ./patches/satty-notification-thumbnail.patch
            ];
          });
        })
      ];

      # Hint Electron apps to use wayland and force Adwaita color scheme preference
      # Force Adwaita color scheme for GTK applications
      environment.sessionVariables = {
        NIXOS_OZONE_WL = "1";
        ADW_DEBUG_COLOR_SCHEME = if cfg.theming.mode == "dark" then "prefer-dark" else "prefer-light";
	# Allow to write spanish accents in GTK apps like Papers
	GTK_IM_MODULE = "gtk-im-context-simple";
        XDG_MENU_PREFIX = "gnome-";
      };

      # Add packages required for the Hyprland setup
      environment.systemPackages = with pkgs; [
        # Hyprland and related tools
        hyprland
        hyprlock
        hypridle
        hyprsunset
        nautilus # File manager
        # hyprland-qtutils has been removed upstream, successor hyprland-guiutils is already on PATH
        hyprland-guiutils
        wlogout
        xdg-desktop-portal-gtk
        xdg-desktop-portal-hyprland
        gsettings-desktop-schemas
        glib
        xwayland
        meson
        wayland-protocols
        wayland-utils
        wlroots

        # App launchers
        libqalculate # For walker

        # Networking
        networkmanagerapplet # GUI for networkmanager

        # Terminal emulator
        kitty

        # Notification daemon
        libnotify
        pamixer # For volume control

        # SDDM Theming
        sddm-theme-sicos
        # catppuccin-sddm

        # Other tools
        wtype
        udiskie # Automount USB devices
        awww # for wallpapers
        feh # Image viewer
        hyprshot # Screenshots tool
        satty # Screenshot editor
        file-roller # Archive manager for Nautilus
        brightnessctl # Screen brightness control
        playerctl # Media player control
        # Ensure you have a Polkit Authentication Agent running (required for Hyprland)
        hyprland-protocols
        polkit_gnome # Polkit agent
        # NixOS does not symlink libexec to /run/current-system/sw/libexec by default.
        # This wrapper exposes the agent executable to the global PATH (bin/) so it can be
        # seamlessly executed from raw .lua configuration files without hardcoding nix store paths.
        (pkgs.writeShellScriptBin "polkit-gnome-authentication-agent-1" "exec ${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1")
        gnome-calculator # Calculator
        system-config-printer # CUPs GUI
        fastfetch # For system information
        gdu # Fast TUI disk usage analyzer

        # Tools for the screensaver and helper scripts
        python3
        terminaltexteffects
        jq
        socat
        libinput

        # Optional features for shell components
        matugen
        gnome-menus

      ] ++ lib.optionals (cfg.shell == "waybar") [
        waybar
        swaynotificationcenter
      ] ++ lib.optionals (cfg.shell == "sicos-bar") [
        (pkgs.symlinkJoin {
          name = "quickshell-wrapped";
          paths = [ pkgs.quickshell ];
          buildInputs = [ pkgs.makeWrapper ];
          postBuild = ''
            wrapProgram $out/bin/quickshell \
              --prefix QML2_IMPORT_PATH : "${pkgs.qt6.qt5compat}/${pkgs.qt6.qtbase.qtQmlPrefix}" \
              --prefix QT_PLUGIN_PATH : "${pkgs.kdePackages.qtimageformats}/${pkgs.qt6.qtbase.qtPluginPrefix}:${pkgs.kdePackages.kimageformats}/${pkgs.qt6.qtbase.qtPluginPrefix}" \
              --add-flags '--log-rules=qt.qpa.wayland.textinput.warning=false'
          '';
        })
      ];
    };
}
