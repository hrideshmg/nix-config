# PreToolUse guard for Claude Code. Reads the hook JSON on stdin and prints a decision.
#   deny = a known mistake with one right answer; Claude sees the reason and retries.
#   ask  = something I approve by hand (one keypress), even in auto mode.
# Each rule is here because the same instruction kept being broken as prose.

input=$(cat)
tool=$(jq -r '.tool_name // ""' <<<"$input")

decide() {
  jq -n --arg decision "$1" --arg reason "$2" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: $decision, permissionDecisionReason: $reason}}'
  exit 0
}

case "$tool" in
  Bash)
    cmd=$(jq -r '.tool_input.command // ""' <<<"$input")
    nl=$'\n'
    # cmdpos: the word starts a command. word: the word appears anywhere (also after xargs).
    cmdpos="(^|[;&|({]|${nl})[[:space:]]*"
    word='(^|[;&|({]|[[:space:]])'
    git="${cmdpos}git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+"

    re="${cmdpos}wl-copy([[:space:]]|\$)"
    if [[ $cmd =~ $re && $cmd != *--type* ]]; then
      decide deny "Use 'wl-copy --type text/plain'. A bare wl-copy sets a MIME type that Firefox will not paste."
    fi

    re="${cmdpos}pkill[[:space:]]+(-[A-Za-z0-9]+[[:space:]]+)*-f[[:space:]]"
    if [[ $cmd =~ $re && $cmd != *"["* ]]; then
      decide deny "pkill -f also matches this shell's own command line and kills it (exit 144). Bracket one character of the pattern, for example: pkill -f '[t]sx src/api/index.ts'."
    fi

    re="${word}(sed([[:space:]]+-[A-Za-z]+)*[[:space:]]+(--in-place|-[A-Za-z]*i)|perl([[:space:]]+-[A-Za-z0-9]+)*[[:space:]]+-[A-Za-z0-9]*i)"
    if [[ $cmd =~ $re ]]; then
      decide ask "In-place edit through the shell. Code changes go through the Edit tool so the diff is visible."
    fi
    if [[ $cmd == *python* && $cmd == *".replace("* && ($cmd == *".write("* || $cmd == *"write_text("*) ]]; then
      decide ask "This Python snippet rewrites a file. Code changes go through the Edit tool so the diff is visible."
    fi

    re="${word}(npm|pnpm|bun|yarn)[[:space:]]+(run[[:space:]]+)?db:generate|drizzle-kit[[:space:]]+generate"
    if [[ $cmd =~ $re ]]; then
      decide ask "This generates a Drizzle migration. I write migrations myself; only the schema should change."
    fi

    re="${git}stash([[:space:]]|\$)"
    ro="${git}stash[[:space:]]+(list|show)"
    if [[ $cmd =~ $re && ! $cmd =~ $ro ]]; then
      decide ask "Other sessions may have uncommitted work in this checkout, and stash moves all of it."
    fi

    re="${git}(reset[[:space:]]+--hard|clean[[:space:]]+-[A-Za-z]*f|checkout[[:space:]]+(--[[:space:]]+)?\\.([[:space:]]|\$)|restore[[:space:]]+\\.([[:space:]]|\$))"
    if [[ $cmd =~ $re ]]; then
      decide ask "This discards uncommitted work, which may belong to me or to another session in this checkout."
    fi

    re="${git}commit[[:space:]][^;&|]*--amend"
    if [[ $cmd =~ $re ]]; then
      decide ask "Amending rewrites the top commit, which may belong to another session or already be on the remote."
    fi

    re="${git}add[[:space:]]+(-A|--all|\\.)([[:space:]]|\$)"
    if [[ $cmd =~ $re ]]; then
      decide ask "This stages every changed file, including ones other sessions edited. Stage the paths you changed by name."
    fi

    re="${git}push([[:space:]]|\$)"
    if [[ $cmd =~ $re ]]; then
      decide ask "Pushing is my step unless I asked for it in this conversation."
    fi
    ;;
  Edit | Write)
    path=$(jq -r '.tool_input.file_path // ""' <<<"$input")
    if [[ $path == */drizzle/* ]]; then
      decide ask "This writes a Drizzle migration file. I write migrations myself; only the schema should change."
    fi
    ;;
esac
exit 0
