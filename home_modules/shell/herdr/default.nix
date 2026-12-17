{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:

let
  herdr = inputs.herdr-nix.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Fork of testy-cool/herdr-sidebar-config: lists each workspace's agents flat
  # instead of as a per-tab tree.
  sidebarPlugin = pkgs.fetchFromGitHub {
    owner = "hrideshmg";
    repo = "herdr-sidebar-config";
    rev = "06935968b7ccd97050006fdd44b978550bd9211a";
    hash = "sha256-EKnM9aNWZiAVFoY1V8GSNIqazehdXE1Tblo+Irs7ejM=";
  };
  sidebarId = "testy-cool.herdr-sidebar";

  # ctrl+hjkl: forward to nvim when it is in the foreground, else focus the
  # neighbouring pane. Herdr can't pass keys through on its own.
  navPlugin = pkgs.runCommand "herdr-nvim-nav" { } ''
    cp -r ${./nav-plugin} $out
    chmod -R u+w $out
    substituteInPlace $out/nav.sh --replace-fail @jq@ ${pkgs.jq}/bin/jq
  '';
  navId = "local.nvim-nav";
in
{
  xdg.configFile."herdr/config.toml".source = ./config.toml;
  xdg.configFile."herdr/agent-detection/opencode.toml".source = ./agent-detection/opencode.toml;

  # Let Herdr merge its TUI plugin into OpenCode's mutable cli.json.
  home.activation.herdrOpenCode = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    if ! ${herdr}/bin/herdr integration status | ${pkgs.gnugrep}/bin/grep '^opencode: current ' >/dev/null; then
      run ${herdr}/bin/herdr integration install opencode
    fi
  '';

  # Herdr keeps its plugin registry in a mutable plugins.json, so link the
  # pinned store path into it rather than managing the file. Plugin settings
  # ($XDG_CONFIG_HOME/herdr/plugins/config/) stay mutable for the settings UI.
  home.activation.herdrSidebarPlugin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    registry="${config.xdg.configHome}/herdr/plugins.json"
    current=""
    if [ -f "$registry" ]; then
      current=$(${pkgs.jq}/bin/jq -r '.[] | select(.plugin_id == "${sidebarId}") | .plugin_root' "$registry")
    fi
    if [ "$current" != "${sidebarPlugin}" ]; then
      run ${herdr}/bin/herdr plugin link ${sidebarPlugin} >/dev/null
    fi
  '';

  home.activation.herdrNavPlugin = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    registry="${config.xdg.configHome}/herdr/plugins.json"
    current=""
    if [ -f "$registry" ]; then
      current=$(${pkgs.jq}/bin/jq -r '.[] | select(.plugin_id == "${navId}") | .plugin_root' "$registry")
    fi
    if [ "$current" != "${navPlugin}" ]; then
      run ${herdr}/bin/herdr plugin link ${navPlugin} >/dev/null
    fi
  '';
}
