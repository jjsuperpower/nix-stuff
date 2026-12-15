# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).
{
  config,
  pkgs,
  lib,
  inputs,
  sops,
  ...
}:
let
  sops.defaultSopsFile = ./secrets/secrets.yaml;
  sops.defaultSopsFormat = "yaml";
  sops.age.keyFile = "/home/jon/.config/sops/age/keys.txt";

  arcMaxMiB = 512;
  stablePkgs = import inputs.nixpkgs-stable {
    system = "x86_64-linux";
    config.allowUnfree = true;
  };

  # get latest kernel package that is compatible with zfs
  zfsCompatibleKernelPackages = lib.filterAttrs (
    name: kernelPackages:
    (builtins.match "linux_[0-9]+_[0-9]+" name) != null
    && (builtins.tryEval kernelPackages).success
    && (!kernelPackages.${config.boot.zfs.package.kernelModuleAttribute}.meta.broken)
  ) pkgs.linuxKernel.packages;
  latestKernelPackage = lib.last (
    lib.sort (a: b: (lib.versionOlder a.kernel.version b.kernel.version)) (
      builtins.attrValues zfsCompatibleKernelPackages
    )
  );

in
{
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  nix.settings.trusted-users = [
    "jon"
    "@wheel"
  ];
  imports = [
    ./disko.nix
    ./secrets.nix
  ];

  boot.kernelPackages = latestKernelPackage;
  boot.loader.grub.configurationLimit = 10;

  # zfs mount stuff
  networking.hostId = "e321370e";
  boot.loader.grub = {
    enable = true;
    zfsSupport = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
    mirroredBoots = [
      {
        devices = [ "nodev" ];
        path = "/boot";
      }
    ];
  };

  boot.kernelParams = [
    "nohibernate"
    "zfs.zfs_arc_max=8884901888"
    "amdgpu.ppfeaturemask=0xffffffff"
  ];
  boot.initrd.systemd.services.zfsRollback = {
    description = "Rollback ZFS datasets to a pristine state";
    wantedBy = [
      "initrd.target"
    ];
    after = [
      "zfs-import-zroot.service"
    ];
    before = [
      "sysroot.mount"
    ];
    path = with pkgs; [
      zfs
    ];
    unitConfig.DefaultDependencies = "no";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.zfs}/bin/zfs rollback -r zroot/root@blank";
    };
  };

  boot.zfs.forceImportRoot = false;

  fileSystems = {
    "/" = {
      device = "zroot/root";
      fsType = "zfs";
      neededForBoot = true;
    };
    "/persistent".neededForBoot = true;
    "/var/log".neededForBoot = true;
    "/games" = {
      device = "games";
      fsType = "zfs";
      neededForBoot = false;
      options = [
        "users"
        "nofail"
      ];
    };
  };

  services.udev.extraRules = ''
    # STMicroelectronics ST-LINK V1
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="3744", MODE="660", GROUP="plugdev", TAG+="uaccess"

    # STMicroelectronics ST-LINK/V2
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="3748", MODE="660", GROUP="plugdev", TAG+="uaccess"

    # STMicroelectronics ST-LINK/V2.1
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="374b", MODE="660", GROUP="plugdev", TAG+="uaccess"
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="3752", MODE="660", GROUP="plugdev", TAG+="uaccess"

    # STMicroelectronics STLINK-V3
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="374d", MODE="660", GROUP="plugdev", TAG+="uaccess"
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="374e", MODE="660", GROUP="plugdev", TAG+="uaccess"
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="374f", MODE="660", GROUP="plugdev", TAG+="uaccess"
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="3753", MODE="660", GROUP="plugdev", TAG+="uaccess"
    ATTRS{idVendor}=="0483", ATTRS{idProduct}=="3754", MODE="660", GROUP="plugdev", TAG+="uaccess"

    # Digilent USB Devices
    ATTR{idVendor}=="0403", ATTR{idProduct}=="6010", MODE="0660", GROUP="plugdev"
    ATTR{idVendor}=="0403", ATTR{idProduct}=="6014", MODE="0660", GROUP="plugdev"
    ATTR{idVendor}=="1443", MODE="0660", GROUP="plugdev"

    # T1000-E SenseCap Meshcore device
    SUBSYSTEM=="tty", ATTRS{idVendor}=="239a", ATTRS{idProduct}=="8029", MODE="0660", GROUP="plugdev"

    # Heltec V4
    ATTRS{idVendor}=="303a", ATTRS{idProduct}=="0002", MODE="0660", GROUP="plugdev", TAG+="uaccess"
  '';

  #   swapDevices = [];
  services.zfs.autoScrub.enable = true;
  services.zfs.autoSnapshot.enable = true;
  #   services.zfs-mount.enable = false;

  # add mnt folder at boot
  systemd.tmpfiles.rules = [
    "d /mnt 0755 root root -"
  ];

  # minimize swap usage
  boot.kernel.sysctl = {
    "vm.swappiness" = 20;
  };

  # Enable OpenGL
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.cpu.amd.ryzen-smu.enable = true;
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };
  # hardware.pulseaudio.enable = true;

  # services.pipewire.wireplumber.extraConfig = {
  #   "99-amd-hdmi-split" = {
  #     "monitor.alsa.rules" = [
  #       {
  #         matches = [
  #           {
  #             "device.name" = "alsa_card.pci-0000_0c_00.1";
  #           }
  #         ];
  #         actions = {
  #           update-props = {
  #             "api.alsa.split-enable" = true;
  #             "api.acp.auto-profile" = false;
  #           };
  #         };
  #       }
  #     ];
  #   };
  # };

  networking.hostName = "enterprise"; # Define your hostname.
  # networking.wireless.enable = true;  # Enables wireless support via wpa_supplicant.

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking
  networking.networkmanager.enable = true;
  systemd.network.wait-online.enable = false; # Disable wait-online, as it can cause issues with NetworkManager
  networking.networkmanager.plugins = with pkgs; [
    networkmanager-openvpn
  ];

  # Set your time zone.
  time.timeZone = "America/New_York";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # Enable the X11 windowing system.
  # You can disable this if you're only using the Wayland session.
  #services.xserver.enable = true;

  services.displayManager.sddm.wayland.enable = true;

  # Enable the KDE Plasma     Desktop Environment.
  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;

  # Configure keymap in X    11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # Enable CUPS to print     documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    wireplumber.enable = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # vpn stuff
  services.openvpn.servers = {
    bitbyteVPN = {
      config = "config bitbyte.ovpn ";
      autoStart = false;
    };
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  users.groups.plugdev = { }; # stm32 programmer group
  users.users.jon = {
    isNormalUser = true;
    description = "jon";
    extraGroups = [
      "networkmanager"
      "wheel"
      "docker"
      "plugdev"
      "dialout"
    ];
    shell = pkgs.fish;
    packages = with pkgs; [
      kdePackages.kate
      #  thunderbird
    ];
  };

  # Install firefox.
  programs.firefox.enable = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [

    #### System utilities ####
    sudo-rs
    lm_sensors
    cryptsetup

    #### terminal stuff ####
    starship
    ghostty

    # fish stuff
    fishPlugins.done
    fishPlugins.fzf-fish
    fishPlugins.forgit
    fishPlugins.hydro
    fzf
    fishPlugins.grc
    grc

    # rust utilities
    bat
    rip2
    ripgrep
    fd
    eza
    scc
    zoxide
    zellij
    jujutsu
    helix
    nushell

    # Must haves
    vim
    helix
    git
    pre-commit
    wget
    htop
    btop
    rustup

    # misc
    file
    usbutils
    dnsutils
    zfs-prune-snapshots
    alejandra
    androidenv.androidPkgs.platform-tools

    #### python packages ####
    uv
    (python313.withPackages (
      ps: with ps; [
        pip
        virtualenv
        python-pipedrive
        requests
        numpy
        pandas
        matplotlib
        scikit-learn
        scikit-image
        scipy
        jupyterlab
      ]
    ))

    #### GUI Applications ####

    # kde stuff
    kdePackages.discover # Optional: Install if you use Flatpak or fwupd firmware update sevice
    kdePackages.kcalc # Calculator
    kdePackages.kcharselect # Tool to select and copy special characters from all installed fonts
    kdePackages.kcolorchooser # A small utility to select a color
    kdePackages.kolourpaint # Easy-to-use paint program
    kdePackages.ksystemlog # KDE SystemLog Application
    kdePackages.sddm-kcm # Configuration module for SDDM
    kdiff3 # Compares and merges 2 or 3 files or directories
    kdePackages.isoimagewriter # Optional: Program to write hybrid ISO files onto USB disks
    kdePackages.partitionmanager # Optional Manage the disk devices, partitions and file systems on your computer
    wayland-utils # Wayland utilities
    wl-clipboard # Command-line copy/paste utilities for Wayland
    networkmanager-openvpn
    kdePackages.wallpaper-engine-plugin
    kdePackages.filelight

    # other applications
    hardinfo2 # System information and benchmarks for Linux systems
    haruna # Open source video player built with Qt/QML and libmpv
    krita
    zed-editor
    obsidian
    meld
    corectrl
    flatpak
    gparted
    gnome-disk-utility
    gparted
    coolercontrol.coolercontrol-gui
    coolercontrol.coolercontrold
    peek
    cheese
    kicad
    freecad-wayland
    evince
    cargo-generate
    chromium
    signal-desktop
    onlyoffice-desktopeditors
    virt-viewer
    orca-slicer
    r2modman
    nmap
    darktable
    prismlauncher
    rustdesk-flutter
    pkgsRocm.lmstudio
    ntfs3g
    smartmontools
    testdisk
    restic

    vscode
    makemkv
    alsa-utils
    pkgsRocm.llama-cpp
    # non-free apps
    discord
    spotify

    # stable packages

  ];

  # exclude packages
  # I don't need to search for files, balboo is a resource hog
  environment.plasma6.excludePackages = [ pkgs.kdePackages.baloo ];

  # sudo stuff
  security.sudo-rs.enable = true;
  security.sudo.enable = false;

  #cooler control
  programs.coolercontrol.enable = true;
  boot.kernelModules = [
    "nct6775"
    "lm75"
    "sg"
  ]; # needed for sensors

  # flatpak
  services.flatpak.enable = true;

  # terminal stuff
  programs.fish.enable = true;
  programs.starship.enable = true;

  # setup direnv stuff for vscode + projects
  # programs.direnv.enable = true;

  # make sure emergency bash shells switch to fish
  # https://nixos.wiki/wiki/Fish
  programs.bash = {
    interactiveShellInit = ''
      if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]
      then
        shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
        exec ${pkgs.fish}/bin/fish $LOGIN_OPTION
      fi
    '';
  };

  # docker
  virtualisation.docker.enable = true;

  # steam install
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
    dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
    localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers
  };

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # restic needs fusermount not fusermount3
  # so just create a softlink
  security.wrappers = {
    fusermount = {
      owner = "root";
      group = "root";
      setuid = true;
      source = "${pkgs.fuse3}/bin/fusermount3";
    };
  };

  # List services that you want to enable:

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;

  # Open ports in the firewall.
  networking.firewall.allowedTCPPorts = [ 8080 ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?

  environment.etc."sysconfig/lm_sensors".text = ''
    # Generated by sensors-detect on Wed Jul  9 00:06:28 2025
    # This file is sourced by /etc/init.d/lm_sensors and defines the modules to
    # be loaded/unloaded.
    #
    # The format of this file is a shell script that simply defines variables:
    # HWMON_MODULES for hardware monitoring driver modules, and optionally
    # BUS_MODULES for any required bus driver module (for example for I2C or SPI).

    HWMON_MODULES="lm75 nct6775"
  '';

  # impermanence stuff
  #    security.sudo-rs.extraConfig = ''
  #     # Rollback results in sudo lectures after each reboot
  #     Defaults lecture = false
  #   '';

  environment.persistence."/persistent" = {
    enable = true; # NB: Defaults to true, not needed
    hideMounts = true;
    directories = [
      "/etc/nixos"
      "/var/lib/nixos"
      "/var/lib/systemd/coredump"
      "/etc/NetworkManager/system-connections"
      "/var/lib/docker"
      "/etc/coolercontrol/"
      "/var/lib/flatpak/"
    ];
    files = [
      "/etc/machine-id"
    ];
  };
}
