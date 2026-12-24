{ inputs, pkgs, ... }:
{
  imports = [
    inputs.nvim-pkg.homeModules.default # import the HM module from the nvim flake
  ];

  home.packages = with pkgs; [
    # nix
    git-crypt
    nix-index
    nh
    devenv

    # development
    android-tools
    azure-cli
    nodejs
    mprocs
    docker
    python3
    bruno
    ngrok
    cloudflared
    jq
    inputs.tuicr.packages.${pkgs.stdenv.hostPlatform.system}.default
    inputs.herdr-nix.packages.${pkgs.stdenv.hostPlatform.system}.default

    # productivity
    keepassxc
    obsidian

    # file manager
    nemo-with-extensions

    # misc
    obs-studio
    libnotify
    tldr
    ncdu
    imv
  ];

  # Primary editor
  nvim.enable = true;

  # Smarter cd command
  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
    options = [ "--cmd cd" ];
  };

  # disable middle mouse button paste
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      gtk-enable-primary-paste = false;
    };
  };
}
