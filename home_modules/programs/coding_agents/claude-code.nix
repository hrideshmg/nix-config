{
  config,
  secrets,
  pkgs,
  lib,
  inputs,
  ...
}:
let
  statusline = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
    ];
    text = ''
      input=$(cat)

      MODEL=$(echo "$input" | jq -r '.model.display_name')
      DIR=$(echo "$input" | jq -r '.workspace.current_dir')
      COST=$(echo "$input" | jq -r '.cost.total_cost_usd // 0')
      PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)
      DURATION_MS=$(echo "$input" | jq -r '.cost.total_duration_ms // 0')

      CYAN='\033[36m'; GREEN='\033[32m'; YELLOW='\033[33m'; RED='\033[31m'; RESET='\033[0m'

      # Pick bar color based on context usage
      if [ "$PCT" -ge 90 ]; then BAR_COLOR="$RED"
      elif [ "$PCT" -ge 70 ]; then BAR_COLOR="$YELLOW"
      else BAR_COLOR="$GREEN"; fi

      FILLED=$((PCT / 10)); EMPTY=$((10 - FILLED))
      printf -v FILL "%''${FILLED}s"; printf -v PAD "%''${EMPTY}s"
      BAR="''${FILL// /█}''${PAD// /░}"

      MINS=$((DURATION_MS / 60000)); SECS=$(((DURATION_MS % 60000) / 1000))

      BRANCH=""
      git rev-parse --git-dir > /dev/null 2>&1 && BRANCH=" | 🌿 $(git branch --show-current 2>/dev/null)"

      # Session name: the generated title, or the /rename one.
      TITLE=$(echo "$input" | jq -r '.session_name // empty')
      [ -n "$TITLE" ] && TITLE=" | 🏷️ $TITLE"

      echo -e "''${CYAN}[$MODEL]''${RESET} 📁 ''${DIR##*/}$BRANCH$TITLE"
      COST_FMT=$(printf "$%.2f" "$COST")
      echo -e "''${BAR_COLOR}''${BAR}''${RESET} ''${PCT}% | ''${YELLOW}''${COST_FMT}''${RESET} | ''${MINS}m ''${SECS}s"
    '';
  };

  # agent-sh/computer-use-linux: the plugin's launcher downloads a generic Linux
  # binary, which NixOS cannot run, so package the release binary here and point
  # the plugin at it with COMPUTER_USE_LINUX_BIN.
  computerUseVersion = "0.7.49";
  # The module only registers marketplaces from its `marketplaces` option, so the
  # plugin repo is pinned to the same tag as the binary below.
  computerUseMarketplace = pkgs.fetchFromGitHub {
    owner = "agent-sh";
    repo = "computer-use-linux";
    rev = "v${computerUseVersion}";
    hash = "sha256-7tjEYla8l86n0OuOJCY0U33qUmpgtV+INEBuTQOGkQE=";
  };
  computerUseBin = pkgs.stdenvNoCC.mkDerivation {
    pname = "computer-use-linux";
    version = computerUseVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/agent-sh/computer-use-linux/releases/download/v${computerUseVersion}/computer-use-linux-x86_64-unknown-linux-gnu";
      hash = "sha256-dyAtVy/8bhzDCj2N9UJkunm1R/yTQaV0PSk9zP4JbrA=";
    };
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [ pkgs.stdenv.cc.cc.lib ];
    installPhase = ''
      install -Dm755 $src $out/bin/computer-use-linux
    '';
  };
  # Its screenshot fallback runs `gnome-screenshot -f FILE`; on Hyprland the
  # portal route is denied, so answer that call with grim.
  gnomeScreenshotShim = pkgs.writeShellScriptBin "gnome-screenshot" ''
    if [ "$1" = "--version" ]; then echo "gnome-screenshot 41.0 (grim shim)"; exit 0; fi
    if [ "$1" = "-f" ] && [ -n "$2" ]; then exec ${pkgs.grim}/bin/grim "$2"; fi
    echo "gnome-screenshot shim: unsupported args: $*" >&2
    exit 2
  '';
  computerUse = pkgs.writeShellApplication {
    name = "computer-use-linux";
    runtimeInputs = [
      gnomeScreenshotShim
      pkgs.wtype
      pkgs.grim
      pkgs.slurp
      pkgs.wl-clipboard
      pkgs.glib
      pkgs.at-spi2-core
    ];
    text = ''
      export COMPUTER_USE_LINUX_SCREENSHOT_BACKEND="''${COMPUTER_USE_LINUX_SCREENSHOT_BACKEND:-gnome-screenshot}"
      exec ${computerUseBin}/bin/computer-use-linux "$@"
    '';
  };

  # Checks that kept failing as prose rules: clipboard type, self-killing pkill,
  # shell edits to code, migrations, and git commands that hit other sessions' work.
  guard = pkgs.writeShellApplication {
    name = "claude-guard";
    runtimeInputs = [ pkgs.jq ];
    text = builtins.readFile ./hooks/guard.sh;
  };

  # Tamatar's Stop hook blocks the end of every turn until a handoff report is
  # posted. Drop just that hook; its MCP tools and other hooks stay.
  tamatarMarketplace =
    pkgs.runCommand "tamatar-marketplace-no-stop" { nativeBuildInputs = [ pkgs.jq ]; }
      ''
        cp -r ${inputs.tamatar} $out
        chmod -R u+w $out
        jq 'del(.hooks.Stop)' ${inputs.tamatar}/plugin/hooks/hooks.json > $out/plugin/hooks/hooks.json
      '';

  # Patch after autoPatchelf so we can boot the candidate before installing it.
  claudeLive = pkgs.claude-code.overrideAttrs (old: {
    postPhases = (old.postPhases or [ ]) ++ [ "patchThinking" ];
    patchThinking = ''
      binary="$out/bin/.claude-unwrapped"
      candidate="$TMPDIR/claude-live"
      if ${pkgs.python3}/bin/python ${./claude-live-thinking.py} "$binary" "$candidate" \
        && HOME="$TMPDIR" timeout 20 "$candidate" --version; then
        mv "$candidate" "$binary"
      else
        echo "warning: live thinking unsupported; keeping stock Claude Code" >&2
      fi
    '';
  });

  claudeBin = "${config.programs.claude-code.finalPackage}/bin/claude";

  # Bare `claude` uses the subscription login; this runs it against Bedrock.
  # These must not live in settings.env, which overrides the process environment.
  claudews = pkgs.writeShellScriptBin "claudews" ''
    export CLAUDE_CODE_USE_BEDROCK=1
    export AWS_REGION=ap-south-1
    export AWS_BEARER_TOKEN_BEDROCK=${secrets.claude.bedrock_key}
    exec ${claudeBin} "$@"
  '';
in
{
  # Prefer the managed build even when the native installer owns ~/.local/bin/claude.
  home.shellAliases.claude = claudeBin;

  home.packages = [
    pkgs.mcp-nixos
    claudews
  ];
  programs.claude-code = {
    enable = true;
    # Disable the built-in Claude in Chrome integration. Its default lives in
    # ~/.claude.json (mutable state), so force it off with a CLI flag instead.
    package = pkgs.symlinkJoin {
      name = "claude-code-no-chrome";
      paths = [ claudeLive ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/claude --add-flags "--no-chrome"
      '';
      inherit (pkgs.claude-code) meta;
    };
    marketplaces = {
      tamatar = tamatarMarketplace;
      computer-use-linux = computerUseMarketplace;
    };
    skills = {
      buildbox = ./skills/buildbox;
      humanizer = ./skills/humanizer;
      herdr = ./skills/herdr;
      ship = ./skills/ship;
      socratic-tutor = ./skills/socratic-tutor;
    };
    mcpServers = {
      nixos = {
        command = "mcp-nixos";
        args = [
          "--"
        ];
      };
      figma = {
        type = "http";
        url = "https://mcp.figma.com/mcp";
      };
      firecrawl = {
        type = "http";
        url = "https://mcp.firecrawl.dev/v2/mcp";
        headers = {
          Authorization = "Bearer ${secrets.firecrawl.api_key}";
        };
      };
      open-claude-in-chrome-hybrid = {
        command = "${pkgs.nodejs}/bin/node";
        args = [ "/home/hridesh/coding/repositories/open-claude-in-chrome/host/codemode/server-hybrid.js" ];
      };
    };
    settings = {
      # The default lives in `model`, not env.ANTHROPIC_MODEL: the env var outranks
      # the setting, so a model saved with /model never took effect.
      model = "sonnet";
      # Transcripts are deleted after 30 days by default; keep a quarter so the
      # agent-audit script has history to compare against.
      cleanupPeriodDays = 90;
      # Without this, 1M models compact near 400K. Set here because `rebuild`
      # deletes settings.json, dropping anything saved with /autocompact.
      autoCompactWindow = 1000000;
      env = {
        COMPUTER_USE_LINUX_BIN = "${computerUse}/bin/computer-use-linux";
        CLAUDE_CODE_DISABLE_SHIP = "1";
      };
      enabledPlugins = {
        "tamatar@tamatar" = true;
        "computer-use-linux@computer-use-linux" = true;
      };
      pluginConfigs = {
        "tamatar@tamatar".options.api_endpoint = "https://tamatar.gvine.app";
      };
      showThinkingSummaries = true;
      statusLine = {
        type = "command";
        command = "${statusline}/bin/claude-statusline";
      };
      #effortLevel = "low";
      hooks = {
        PreToolUse = [
          {
            matcher = "Bash|Edit|Write";
            hooks = [
              {
                type = "command";
                command = "${guard}/bin/claude-guard";
              }
            ];
          }
        ];
        # Lets herdr record Claude session ids so it can resume them after a restart.
        SessionStart = [
          {
            hooks = [
              {
                type = "command";
                command = "$HOME/.claude/hooks/herdr-agent-state.sh session";
              }
            ];
          }
        ];
        Stop = [
          {
            hooks = [
              {
                type = "command";
                command = "notify-send 'Claude Code' 'Session Completed'";
              }
            ];
          }
        ];
        Notification = [
          {
            matcher = "permission_prompt|elicitation_dialog";
            hooks = [
              {
                type = "command";
                command = "notify-send 'Claude Code' 'Has A Question'";
              }
            ];
          }
        ];
      };
    };
    context = builtins.readFile ./role.md + "\n\n" + builtins.readFile ./nixos-apps.md;
  };

  home.file.".claude/keybindings.json".text = builtins.toJSON {
    "$schema" = "https://www.schemastore.org/claude-code-keybindings.json";
    "$docs" = "https://code.claude.com/docs/en/keybindings";
    bindings = [
      {
        context = "ModelPicker";
        bindings = {
          h = "modelPicker:decreaseEffort";
          l = "modelPicker:increaseEffort";
        };
      }
      {
        context = "EffortSlider";
        bindings = {
          h = "effortSlider:decreaseEffort";
          l = "effortSlider:increaseEffort";
        };
      }
    ];
  };

  # makeClaudeSettingsWritable leaves a regular file here, which home-manager
  # would otherwise refuse to overwrite on the next activation.
  home.file."${config.programs.claude-code.configDir}/settings.json".force = true;

  home.activation.makeClaudeSettingsWritable = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ -L "$HOME/.claude/settings.json" ]; then
      target=$(readlink "$HOME/.claude/settings.json")
      cp "$target" "$HOME/.claude/settings.json.tmp.$$"
      mv "$HOME/.claude/settings.json.tmp.$$" "$HOME/.claude/settings.json"
    fi
  '';
}
