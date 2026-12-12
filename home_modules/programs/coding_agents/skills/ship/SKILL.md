---
name: ship
description: Commit the current work, get it pushed, and open a pull request in the user's style. Use when the user asks to commit, push, "make a PR", "raise a PR", or ship a branch.
---

# Ship

Do only the steps the user asked for: a commit-only request stops after step 2. Report in a few lines at the end.

## 1. Look before touching anything

- Run `git status --short`, `git branch --show-current`, and `git fetch origin`. If the branch exists on the remote, list what is ahead and behind (`git log --oneline origin/<branch>..HEAD` and the reverse).
- Other sessions may be working in this checkout. Split the changed files into the ones you edited in this conversation and everything else. Name the second group to the user and leave it alone unless told otherwise.
- Local-only files are never committed: local script tweaks in `package.json`, `.husky/*`, `.lintstagedrc*`, `.direnv`, `flake.nix`, `DESIGN.md`, `PRODUCT.md`, `.impeccable`, and mock or dev-only code. If one is in your group, say so and skip it.

## 2. Commit

- Stage by path. Never `git add -A` or `git add .`.
- One commit per logical change, in the repo's existing message style (`git log --oneline -10`). No AI attribution.
- Before offering to amend, squash, or rebase, check which commits are already on the remote and say so.

## 3. Review before the PR

Skip this for commit-only requests and for changes under about 30 lines.

- Run the repo's review skill if it has one (`reviewing-branches`, `reviewing-prs`), otherwise `/code-review`, on the branch diff against the base.
- Show the findings as a numbered list split into "worth fixing" and "not worth fixing", one line of reasoning each. Fix only what the user picks.
- Fixes land before the PR exists, not as commits on an open PR.

## 4. Push

- If the repo's instructions forbid pushing (tal-ai-work does), print the exact command (`git push -u origin <branch>`) for the user to run with `!`, and wait until they say it is pushed.
- Otherwise push only if the user asked for a push or a PR.

## 5. Open the PR

- **Base branch.** Use what the user said. Otherwise: `staging` for tal-ai-agent and tal-web-app, `main` for tamatar. For tal-boss-web and sputnik, use the branch this one was cut from and say which. Before creating, run `git rev-list --count origin/<base>..origin/main`; if the base is behind main, say so and ask.
- **Title.** Plain words, no ticket prefix.
- **Body.** Short bullets under one to three bold headings, one bullet per user-visible change. Then `## Why` in one or two sentences. Then `## Verified`: what was actually run or looked at, and what was not. Never leave the body empty. Do not use the repo's PR template unless asked.
- **UI changes.** `## Verified` names the states you looked at in the browser: after a reload, after leaving the screen and coming back, and as each role the change touches. If you did not look, write "not viewed in a browser".
- If the branch name has no `tam-<id>` and a Tamatar task is known, link the PR to it.

## 6. Report

Say what was committed (hash and files), what was left uncommitted and why, whether it is pushed, and the PR link with its base branch.
