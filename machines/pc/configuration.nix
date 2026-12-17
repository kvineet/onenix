# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ pkgs, globals, ... }:

{
  imports = [
    ./disk-config.nix
    ./hardware-configuration.nix
    ../common/configuration.nix
  ];

  # hardware.graphics.extraPackages32 = with pkgs; [
  #   driversi686Linux.amdvlk
  # ];

  # Enable the X11 windowing system.
  # You can disable this if you're only using the Wayland session.
  services = {
    avahi = {
      enable = true;
      nssmdns4 = true;
      nssmdns6 = true;

      settings.publish = {
        disable-publishing = false;
        publish-addresses = true;
        publish-domain = true;
        disable-user-service-publishing = false;
      };
    };
    desktopManager.plasma6.enable = true;
    displayManager.sddm.enable = true;
    flatpak.enable = true;
    joycond.enable = true;
    printing.enable = true;
    pulseaudio.enable = false;
    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      # If you want to use JACK applications, uncomment this
      #jack.enable = true;

      # use the example session manager (no others are packaged yet so this is enabled by default,
      # no need to redefine it in your config for now)
      #media-session.enable = true;
    };
    sonarr = {
      enable = false;
      openFirewall = true;
      user = "${globals.username}";
      group = "users";
      dataDir = "${globals.dirs.downloads}";
    };
    prowlarr = {
      enable = false;
      openFirewall = true;
    };
    transmission = {
      package = pkgs.transmission_4;
      enable = false; # Enable transmission daemon
      openRPCPort = true; # Open firewall for RPC
      settings = {
        # Override default settings
        rpc-bind-address = "0.0.0.0"; # Bind to own IP
        rpc-whitelist = "127.0.0.1"; # Whitelist your remote machine (10.0.0.1 in this example)
      };
    };
    xserver = {
      enable = true;
      videoDrivers = [ "amdgpu" ];
      xkb = {
        layout = "in";
        variant = "eng";
      };
    };
    sunshine = {
      enable = true;
      autoStart = true;
      capSysAdmin = true; # Needed for KMS/screen capture permissions
      openFirewall = true; # Automatically opens UDP/TCP ports 47984-48010
      settings = {
        csrf_allowed_origins = "http://kvpc.local,http://192.168.68.100:47989";
        output_name = "HDMI-A-1";
      };
      applications.apps = [
        {
          name = "Desktop";
          image-path = "desktop.png";
        }
        {
          name = "Low Res Desktop";
          image-path = "desktop.png";
          prep-cmd = [
            {
              do = "${pkgs.xrandr}/bin/xrandr --output HDMI-1 --mode 1920x1080";
              undo = "${pkgs.xrandr}/bin/xrandr --output HDMI-1 --mode 1920x1200";
            }
          ];
        }
        {
          name = "Steam Big Picture";
          image-path = "steam.png";
          auto-detach = true;
          exclude-global-prep-cmd = false;
          exit-timeout = 5;
          wait-all = true;
          detached = [
            "${pkgs.util-linux}/bin/setsid ${pkgs.steam}/bin/steam steam://open/bigpicture"
          ];
          prep-cmd = [
            {
              do = "${pkgs.dbus}/bin/dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP";
              undo = "";
            }
          ];
        }
      ];
    };
  };

  systemd.user.services.sunshine = {
    serviceConfig = {
      NoNewPrivileges = false;
      ProtectSystem = false;
      ProtectHome = false;
      PrivateTmp = false;

      # Ensure system environment PATH is inherited
      Environment = [
        "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/etc/profiles/per-user/%u/bin"
        "QT_QPA_PLATFORM=offscreen"
      ];
    };
  };

  services.udev.extraRules = ''
    KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"
    # Match physical devices: both expose mouse and keyboard HID interfaces.
    ACTION=="add|change", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1532", ATTR{idProduct}=="00b9", TEST=="power/wakeup", ATTR{power/wakeup}="disabled"
    ACTION=="add|change", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1b1c", ATTR{idProduct}=="1b49", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
  '';

  # Enable CUPS to print documents.

  # Enable sound with pipewire.
  security = {
    rtkit.enable = true;
  };

  # Keep root usable after rebuilds and during boot. Replace the temporary password
  # immediately after first login if you want to move to a custom root credential.
  users.users.root = {
    initialPassword = "nixos";
    shell = pkgs.zsh;
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE9cZDQjzlmMTw2PStQMWlk+XbLfP4KMKeKM3C9izsyf kvineet@kvineet-pc"
    ];
  };

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  programs = {
    firefox.enable = true;
    gamescope = {
      enable = true;
      capSysNice = true;
    };
    kdeconnect.enable = true;
    steam = {
      enable = true;
      dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers
    };
    appimage = {
      enable = true;
      binfmt = true;
      package = pkgs.appimage-run.override 
      {
        extraPkgs = pkgs: 
        [
        ]; 
      };
    };
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment = {
    sessionVariables = {
      NIXOS_OZONE_WL = "1";
      SDL_VIDEODRIVER = "wayland,x11";
    };
    systemPackages = with pkgs; [
      #  vim # Do not forget to add an editor to edit configuration.nix! The Nano editor is also installed by default.
      #  wget
      git
      clinfo
      nfs-utils
      kdePackages.yakuake
      lact
      fusee-nano
      (retroarch.withCores (
        cores: with cores; [
          nestopia
          bsnes-mercury-balanced
          dosbox-pure
        ]
      ))
      # retroarch-full
      podman-compose
      ums
      kdePackages.partitionmanager
    ];
  };

  systemd.packages = with pkgs; [ lact ];
  systemd.services.lactd.wantedBy = [ "multi-user.target" ];

  systemd.tmpfiles.rules = [
    "f /var/lib/systemd/linger/${globals.username} 0644 root root -"
    "L+    /opt/rocm/hip   -    -    -     -    ${pkgs.rocmPackages.clr}"
  ];

  virtualisation.podman = {
    enable = true;
    dockerCompat = true; # Creates a symlink from docker to podman
    defaultNetwork.settings.dns_enabled = true; # Required for containers under podman-compose to be able to talk to each other.
  };

  networking = {
    hostName = "kvpc"; # Define your hostname.
    # Enable networking
    networkmanager.enable = true;
    interfaces = {
      "enp8s0" = {
        wakeOnLan = {
          enable = true;
          policy = [
            "magic"
          ];
        };
      };
    };
    # Open ports in the firewall.
    firewall.allowedTCPPorts = [
      8465
      5001
      9001
      48010 # sunshine
    ];
    firewall.allowedUDPPorts = [
      8554
      1900
      5353 # mDNS
      48000 # sunshine
      48010 # sunshine
    ];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.05"; # Did you read the comment?

  users.users."${globals.username}".uid = 1000;

}
