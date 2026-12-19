# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{
  pkgs,
  pkgs-stable,
  inputs,
  username,
  ...
}:
#{ config, pkgs, inputs, username, stylix, ... }:

{
  # Download Buffer
  nix.settings.download-buffer-size = 524288000;

  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking = {
    networkmanager = {
      enable = true;
      # Enabling some NetworkManager plugins for managing VPNs
      plugins = with pkgs; [
        networkmanager-openconnect
        networkmanager-l2tp
        networkmanager-openvpn
        networkmanager_strongswan
      ];
    };

    # /etc/hosts
    extraHosts = ''
      	 # StandarStripesUleApplication
      	 127.0.0.1	uleapp	uleapp
      	 127.0.0.1   uleapp-ldap-test	uleapp-ldap-test
      	 '';
  };

  # sudoers
  # https://dev.to/patimapoochai/how-to-edit-the-sudoers-file-in-nixos-with-examples-4k34
  security.sudo = {
    # place top level options (like wheelNeedPassword) here
    enable = true; # make sure to enable the sudo package
    execWheelOnly = false;
    wheelNeedsPassword = true;

    extraConfig = "#includedir /etc/sudoers.d"; # write custom config in here

    extraRules = [
      {
        # Rule for egarcia ALL=(ALL) NOPASSWD: /usr/bin/openconnect
        users = [ "egarcia" ]; # apply this rule to this user
        # groups = [ "wheel" ]; # replace the line above with this line to apply the rule to groups
        host = "ALL"; # host portion of ALL=(ALL:ALL) (i.e. the "ALL=" part), optional
        runAs = "ALL"; # the "(ALL:ALL)" part in ALL=(ALL:ALL), optional

        # commands = [ # takes in a list of commands
        #   "/run/wrappers/bin/passwd" # you can write the commands as only a string

        #   # or write more complex commands uses an attribute set
        #   {
        #     command = "ALL"; # this would be NOPASSWD: ALL
        #     options = [ "NOPASSWD" ]; # don't need the ":" at the end
        #   }
        # ];

        commands = [
          {
            command = "/run/current-system/sw/bin/openconnect"; # this would be NOPASSWD: ALL
            options = [ "NOPASSWD" ]; # don't need the ":" at the end
          }
          {
            # Needed by the SicVPN bar widget to kill the root-owned
            # openconnect process when disconnecting
            command = "/run/current-system/sw/bin/kill";
            options = [ "NOPASSWD" ];
          }
        ];

      }
    ];
  };

  # Services for managing VPNs via NetworkManager
  services = {
    mullvad-vpn = {
      enable = true;
    };
    # softether = {
    #  enable = true;
    # };
    strongswan = {
      enable = true;
    };
    tailscale = {
      enable = true;
    };
    wg-netmanager = {
      enable = true;
    };
    xl2tpd = {
      enable = true;
    };
  };

  # Set your time zone.
  time.timeZone = "Europe/Madrid";

  # I18n.
  i18n = {
    defaultLocale = "en_US.UTF-8";
    extraLocaleSettings = {
      LC_ADDRESS = "es_ES.utf8";
      LC_IDENTIFICATION = "es_ES.utf8";
      LC_MEASUREMENT = "es_ES.utf8";
      LC_MONETARY = "es_ES.utf8";
      LC_NAME = "es_ES.utf8";
      LC_NUMERIC = "es_ES.utf8";
      LC_PAPER = "es_ES.utf8";
      LC_TELEPHONE = "es_ES.utf8";
      LC_TIME = "es_ES.utf8";
    };
  };

  # Deleting /tmp directory every time the system boots
  boot.tmp.cleanOnBoot = true;

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # JACK applications: services.pipewire.jack.enable is deprecated because it
    # introduces global impurity via LD_LIBRARY_PATH. Use the pw-jack wrapper
    # instead: pw-jack <jack-application>

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # Keyboard layouts

  # Configure console layout
  console.keyMap = "es";

  # Configure keyboard layout for graphical environment
  services.xserver = {
    enable = true;
    xkb = {
      layout = "es";
      variant = "";
    };
  };

  # Enable OpenGL
  # 20240623 - It seems hardware.opengl has...
  #hardware = {
  #  opengl = {
  #    enable = true;
  #    driSupport = true;
  #    driSupport32Bit = true;
  #  };
  #};
  # This is the new way to do it
  # More info:
  # https://github.com/NixOS/nixos-hardware/pull/997/commits/a3a9747e2846f92dad5b45b674af017f61f1408e
  # https://github.com/NixOS/nixos-hardware/issues/996
  # As it is said in the documentation, this options are not needed to be set to true because the graphics modules
  # (amdgpu for example) should enabled them by default, but just in case...
  # https://search.nixos.org/options?channel=unstable&show=hardware.graphics.enable&from=0&size=50&sort=relevance&type=packages&query=hardware.graphics
  hardware = {
    graphics = {
      enable = true;
      enable32Bit = true;
    };
  };

  # Administrator account. Don't forget to set a password with ‘passwd’.
  users.users.${username} = {
    password = "administrador";
    isNormalUser = true;
    description = "Eloy";
    extraGroups = [
      "wheel"
      "video"
      "audio"
      "networkmanager"
      "docker"
      "input"
      "libvirtd"
      "bluetooth"
      "kvm"
      "render"
    ];
  };

  # Increase inotify limits to prevent "No space left on device" errors
  # when systemd creates cgroups for applications (e.g., Flatpak via uwsm).
  boot.kernel.sysctl = {
    "fs.inotify.max_user_watches" = 1048576; # default: 8192
    "fs.inotify.max_user_instances" = 524298; # default: 128
    "fs.inotify.max_queued_events" = 32768; # default: 16384
  };

  # Environment variables
  environment.sessionVariables = {
    EDITOR = "nano";
    KUBE_EDITOR = "nano";
    BROWSER = "firefox";
    TERMINAL = "kitty";
    FAST_FLOW_LM_API_KEY = "local";
    LMSTUDIO_API_KEY = "local";
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # Allow certain packages marked as insecure
  nixpkgs.config.permittedInsecurePackages = [
    #"openssl-1.1.1w" # Needed for sublime4
    "jitsi-meet-1.0.8792" # Needed for element-desktop
  ];

  # Enabling flatpaks and installing some of them
  # via nix-flatpak module
  services.flatpak = {
    enable = true;
    packages = [
      "com.stremio.Stremio"
      "fr.arnaudmichel.launcherstudio"
    ];
  };

  # List of stable and unstable packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    nvd # NixOS package version diff tool
    firefox
    google-chrome
    #kdePackages.okular
    papers
    pkgs-stable.qmmp
    audacity
    #pkgs-stable.carla
    # Changing carla to helvum (native patchbay for PipeWire based on GTK4)
    helvum
    nano
    #tailscale
    libreoffice
    ntfs3g
    fltk
    portaudio
    lame
    libvorbis
    libogg
    flac
    wireplumber
    pavucontrol
    # pkgs-stable.python3
    # pkgs-stable.python3Packages.pip
    p7zip
    unzip
    unrar
    zip
    gnome-disk-utility
    distrobox
    #fastfetch
    #sublime4
    vlc
    telegram-desktop
    pkgs-stable.insync
    pciutils
    spotify
    bind
    gocryptfs
    #pkgs-stable.quickemu
    #pkgs-stable.quickgui
    quickemu
    quickgui
    yt-dlp
    kubectl
    kubie
    kubecolor
    minikube
    kubernetes-helm
    usbutils
    fragments
    inputs.wallpaperdownloader.packages.x86_64-linux.default
    fd
    wl-clipboard
    nmap
    element-desktop
    tcpdump
    pkgs-stable.wireshark
    killall
    #gradia
    posting
    k9s
    mesa-demos
    pkgs-stable.buttermanager
    openssl
    lazyssh # For SSH management
    inetutils # Network utilities
    virtiofsd
    glow # TUI for viewing markdown files
    # Tools to encrypt/decrypt and manage keys
    age
    sops
    keepassxc
    # AI Tools
    # OpenCode version 2 will be installed from Wes Payne's flake
    inputs.opencode-flake.packages.x86_64-linux.opencode2-avx
    antigravity-cli
    herdr
    spec-kit
    # VPN tools
    trayscale # Tailscale GUI
    openconnect # For VPN extranet
    proton-vpn

  ];

  # List of programs that must be enabled
  programs = {
    # GNUPG for encryption/decryption
    gnupg.agent = {
      enable = true;
      pinentryPackage = pkgs.pinentry-tty;
    };

    # AppImage (this configuration allows to execute an AppImage directly)
    appimage = {
      enable = true;
      binfmt = true;
      # nixpkgs removed libgcrypt and libgpg-error from appimageTools' FHS env
      # (https://github.com/NixOS/nixpkgs/commit/3b5bba1a98148fe502ac053fce7e0af8792d07ac)
      # but some AppImages (e.g. Navicat) still need them at runtime
      package = pkgs.appimage-run.override {
        extraPkgs = pkgs: [
          pkgs.libgpg-error
          pkgs.libgcrypt
        ];
      };
    };

    # Virtual Manager
    virt-manager = {
      enable = true;
    };
  };

  # Enabling SSH
  services = {
    # OpenSSH daemon
    openssh = {
      enable = true;
    };

    # Userspace OOM killer to prevent system freezes under heavy memory pressure
    earlyoom = {
      enable = true;
      freeMemThreshold = 1;
      freeSwapThreshold = 90;
    };
  };

  # Preventing xterm emulator to be installed
  services.xserver.excludePackages = [ pkgs.xterm ];

  # Virtualisation
  virtualisation = {

    # KVM-QUEMU and Virtual Manager
    libvirtd = {
      enable = true;
      # Adding virtifsd to enable filesystem sharing between host and guest
      qemu = {
        vhostUserPackages = with pkgs; [ virtiofsd ];
      };
    };

    # Allow SPICE USB redirection for USB passthrough in QEMU
    spiceUSBRedirection = {
      enable = true;
    };

    # Docker
    docker = {
      enable = true;
      storageDriver = "overlay2";
    };
    #oci-containers = {
    #  backend = "docker";
    #  containers = {
    #    # Darkice docker container
    #    darkice = {
    #      image = "jwater7/darkice";
    #      autoStart = true;
    #      extraOptions = ["--privileged"];
    #      volumes = ["/home/administrador/config/docker/darkice/darkice.cfg:/etc/darkice.cfg:ro"];
    #    };
    #  };
    #};
  };

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  networking.firewall.enable = false;

  # Enabling experimental Nix flakes and disabling 'Git tree ... is dirty' message
  nix = {
    package = pkgs.nixVersions.latest;
    extraOptions = ''
      experimental-features = nix-command flakes
      warn-dirty = false
    '';
  };

  # Copying display manager avatars for every user
  system.activationScripts.script.text = ''
    mkdir -p /var/lib/AccountsService/icons/
    cp /home/egarcia/Zero/nixos-config/modules/display-manager/avatars/egarcia.png /var/lib/AccountsService/icons/egarcia
  '';

  # Fonts
  fonts.packages = with pkgs; [
    font-awesome
    nerd-fonts.jetbrains-mono
    meslo-lgs-nf
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-color-emoji
    liberation_ttf
    fira-code
    fira-code-symbols
    mplus-outline-fonts.githubRelease
    dina-font
    proggyfonts
  ];

  # Nix pragmatism: nix-ld and envfs -- BEGIN
  # For more information check out https://fzakaria.com/2025/02/26/nix-pragmatism-nix-ld-and-envfs
  # This tricks pre-compiled Linux binaries into finding libraries on NixOS
  programs = {
    nix-ld = {
      enable = true;
      # put whatever libraries you think you might need
      # nix-ld includes a strong sane-default as well
      # in addition to these
      libraries = with pkgs; [
        stdenv.cc.cc.lib
        zlib
      ];
    };
  };

  # A fuse filesystem that dynamically populates contents of /bin and /usr/bin/ so that it contains
  # all executables from the PATH of the requesting process. This allows executing FHS based
  # programs on a non-FHS system. For example, this is useful to execute shebangs on NixOS
  # that assume hard coded locations like /bin or /usr/bin etc.
  # By default, binaries are only available whenever the calling process executes or open a
  # program, not when using stat or listing the directory
  services = {
    envfs = {
      enable = true;
    };
  };
  #  Nix pragmatism: nix-ld and envfs -- FINISH

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "22.11"; # Did you read the comment?
}
