{
  config,
  pkgs,
  pkgs-stable,
  ...
}:

{
  ##############################################
  # Special configurations only for taskmaster #
  ##############################################

  # Networking configuration
    networking = {
      # Hostname
      hostName = "taskmaster";

      # Static IP address (v4)
      interfaces = {
        enp195s0f0 = {
          useDHCP = false;
          ipv4 = {
            addresses = [
              {
                address = "10.18.8.82";
                prefixLength = 24;
              }
            ];
          };
        };
      };

      # Gateway
      defaultGateway = "10.18.8.1";
      # DNS
      # NOTE: .145 and .171 are unreachable from this network,
      # .133/.132 are the ones handed out by the campus DHCP
      nameservers = [
        "193.146.97.133"
        "193.146.97.132"
      ];
    };

  # Global power management for laptops
  powerManagement.enable = true;

  # Changing TLP to power profiles daemon for adjusting the
  # laptop performance
  # This service is enabled via sicos module if it's desired
  # services.power-profiles-daemon.enable = true;

  # # TLP
  # services.tlp = {
  #   enable = true;
  #   settings = {
  #     CPU_SCALING_GOVERNOR_ON_AC = "performance";
  #     CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

  #     CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
  #     CPU_ENERGY_PERF_POLICY_ON_AC = "performance";

  #     CPU_MIN_PERF_ON_AC = 0;
  #     CPU_MAX_PERF_ON_AC = 100;
  #     CPU_MIN_PERF_ON_BAT = 0;
  #     CPU_MAX_PERF_ON_BAT = 20;

  #     # Optional helps save long term battery health
  #     # START_CHARGE_THRESH_BAT0 = 40; # 40 and bellow it starts to charge
  #     # STOP_CHARGE_THRESH_BAT0 = 90; # 90 and above it stops charging
  #   };
  # };

  # Thermald proactively prevents overheating on Intel CPUs and works well with other tools
  services.thermald.enable = true;

  # Special behaviours
  services.logind = {
    settings = {
      Login = {
        # When laptop lid is closed
        HandleLidSwitch = "suspend";
        # When power button is pushed
        HandlePowerKey = "suspend";
      };
    };
  };

  # Kernel
  boot.kernelPackages = pkgs.linuxPackages_zen;

  # Kernel parameters passed in GRUB in order to
  # allow the laptop starts normally due to the
  # hardware of this machine
  boot.kernelParams = [
  ];

  # Docker
  virtualisation.docker.package = pkgs.docker;

  # Bluetooth support and management
  hardware.bluetooth.enable = true; # enables support for Bluetooth
  hardware.bluetooth.powerOnBoot = true; # powers up the default Bluetooth controller on boot
  services.blueman.enable = true;

  # List of packages installed in system profile only for this host
  environment.systemPackages = with pkgs; [
    apache-directory-studio
    eclipses.eclipse-jee
    # NOTE: Use jdk8 from the same nixpkgs (unstable) as Eclipse. If it comes from
    # nixpkgs-stable it is built against an older glibc and, when Eclipse spawns it,
    # the LD_LIBRARY_PATH injected by Eclipse's wrapper makes the JVM crash with
    # "version `GLIBC_2.43' not found", so Eclipse cannot detect the Java version
    # and Tomcat fails to start.
    jdk8
    python3
    # TEMP (2026-12-21): freerdp 3.34.0 (bumped in nixos-26.11) breaks Remmina:
    # the RDP connection closes abruptly right after entering the password
    # (reported upstream). Pin freerdp back to 3.33.1 until the fix reaches
    # nixpkgs-stable, then restore plain "pkgs-stable.remmina".
    (pkgs-stable.remmina.override {
      freerdp = pkgs-stable.freerdp.overrideAttrs (old: {
        version = "3.33.1";
        src = pkgs-stable.fetchFromGitHub {
          owner = "FreeRDP";
          repo = "FreeRDP";
          tag = "3.33.1";
          hash = "sha256-MjfkJKZhVq2Kp4JvUy04CtwXZFslO6RMmOgBTIf4duk=";
        };
      });
    })
  ];

  # Mounting openjdk8 via bind mount so Eclipse properly recognizes it as a static path without symlink issues
  fileSystems."/var/lib/jvm/openjdk8" = {
    device = "${pkgs.jdk8}/lib/openjdk";
    fsType = "none";
    options = [
      "bind"
      "nofail"
    ];
  };

  # Third-party SicOS-Bar AI Stack widget
  programs.sicos.hyprland.bar = {
    widgets.aiStack.module = ../../home-manager/desktop/hyprland/quickshell/widgets/ai-stack.nix;
    left = [ "system" "aiStack" "sysinfo" "workspaces" ];

    # Third-party SicOS-Bar SicVPN widget (between tray and wallpaper)
    widgets.sicVpn.module = ../../home-manager/desktop/hyprland/quickshell/widgets/sic-vpn-stack.nix;
    right = [ "tray" "sicVpn" "wallpaper" "battery" "misc" "controlcenter" ];
  };
}
