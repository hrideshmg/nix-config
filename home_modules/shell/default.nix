{ pkgs, ... }:

{
  imports = [
    ./fish
    ./tmux
    ./herdr
    ./foot.nix
    ./direnv.nix
  ];

  home.packages = with pkgs; [
    fastfetch
    vivid
  ];
}
