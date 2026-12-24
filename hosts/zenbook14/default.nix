{ config, pkgs, ... }:
{
  imports = [
    ../../nix_modules/system.nix
    ../../nix_modules/hyprland.nix
    ../../nix_modules/syncthing.nix
    ../../nix_modules/bluetooth.nix
    ../../nix_modules/vpn.nix

    ../../nix_modules/laptop_power.nix
    ./hardware-configuration.nix
  ];

  services.asusd.enable = true;
  boot.zswap = {
    enable = true;
    maxPoolPercent = 25;
    shrinkerEnabled = true;
    compressor = "zstd";
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 8 * 1024;
    }
  ];

  services.earlyoom = {
    enable = true;
    freeMemThreshold = 5;
    freeSwapThreshold = 10;
  };

  nix.gc.options = "--delete-older-than 7d";

  # Virtual webcam sink for ~/facescramble
  boot.extraModulePackages = [ config.boot.kernelPackages.v4l2loopback ];
  boot.kernelModules = [ "v4l2loopback" ];
  boot.extraModprobeConfig = ''
    options v4l2loopback devices=1 video_nr=10 card_label="Integrated Camera: Integrated C" exclusive_caps=1
  '';

  networking.hostName = "zenbook14";
  networking.networkmanager.enable = true;
  services.tailscale.enable = true;
  services.cloudflared = {
    enable = true;
    tunnels."bc5677ad-b475-475d-bb6e-e7de0313e4ed" = {
      credentialsFile = "/home/hridesh/.cloudflared/bc5677ad-b475-475d-bb6e-e7de0313e4ed.json";
      default = "http_status:404";
      ingress."tal.hrideshmg.com" = "http://localhost:4111";
      ingress."gv.hrideshmg.com" = "http://localhost:8000";
      ingress."trk.hrideshmg.com" = "http://localhost:8001";
    };
  };
}
