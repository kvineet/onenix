{
  inputs,
  lib,
  config,
  pkgs,
  globals,
  ...
}:
{
  imports = [
    ../../features/shell
  ];

  nixpkgs = {
    overlays = [
    ];
    config = {
      allowUnfree = true;
      allowUnfreePredicate = _: true;
    };
  };

  home = {
    username = "${globals.username}";
    homeDirectory = "/home/${globals.username}";
  };

  programs.home-manager.enable = true;
  home = {
    stateVersion = "23.05";
    packages = with pkgs; [
      rar
      fzf
      jq
      yq-go
    ];
  };
  # Nicely reload system units when changing configs
  systemd.user.startServices = "sd-switch";
  # SSH rejects store-backed configs when the store owner is neither root nor the user.
  home.file.".ssh/config".enable = false;
  home.activation.installSshConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${pkgs.coreutils}/bin/install -d -m 700 "$HOME/.ssh"
    run ${pkgs.coreutils}/bin/install -T -m 600 \
      ${lib.escapeShellArg (toString config.home.file.".ssh/config".source)} \
      "$HOME/.ssh/config"
  '';
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      "*" = {
        forwardAgent = false;
        serverAliveInterval = 0;
        serverAliveCountMax = 3;
        compression = false;
        addKeysToAgent = "no";
        hashKnownHosts = false;
        userKnownHostsFile = "~/.ssh/known_hosts";
        controlMaster = "no";
        controlPath = "~/.ssh/master-%r@%n:%p";
        controlPersist = "no";
      };
    };
  };
  # https://nixos.wiki/wiki/FAQ/When_do_I_update_stateVersion
}
