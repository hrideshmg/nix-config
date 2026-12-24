---
name: buildbox
description: Run builds, installs, and heavy test runs on the remote "buildbox" VM over SSH instead of the local machine. Use when the user mentions buildbox, asks to build or test on the remote VM, or when a build is too heavy to run locally. Covers finding the SSH command, starting the VM if it is stopped, per-project folders, and mise for dependencies.
---

# Buildbox

The buildbox is a remote VM for running builds. Work happens there over SSH; the local checkout stays the source of truth for editing.

## 1. Find the SSH command

Do not guess the host, user, or port. The SSH command is a fish abbreviation named `buildbox`:

```
fish -c 'abbr --show' | grep buildbox
```

Use the command it expands to, and always add SSH connection multiplexing so repeated calls reuse one connection instead of re-handshaking each time:

```
-o ControlMaster=auto -o ControlPath=~/.ssh/cm-%C -o ControlPersist=10m
```

Put these options on every ssh call (and on the `-e` option of rsync), including the reachability check in step 2, so they all share the same master connection. Close it when you are finished with `-O exit` using the same `ControlPath`, or let `ControlPersist` expire it.

Prefix remote commands with the full command, for example `<that ssh command> <control options> 'cd ~/projects/myproj && mise run build'`. Do not write the host or user into files, commits, or messages to the user beyond what they already see in their own terminal.

## 2. Check the VM is up

Before any real work, run a quick reachability check with the SSH command and a short timeout, e.g. `-o ConnectTimeout=10 -o BatchMode=yes 'true'`.

If it fails or times out, the VM is probably stopped. Check with the Azure CLI (`az`). Do not assume names; discover them:

1. `az account show` to confirm you are logged in. If not, stop and ask the user to run `az login`.
2. `az vm list -d -o table` to find the VM (match on "build" in the name) and read its resource group and power state.
3. If it is deallocated or stopped, start it: `az vm start --resource-group <rg> --name <vm>`. Starting costs money and takes a minute or two, so tell the user you are doing it.
4. Retry the SSH check until it succeeds (a few attempts, ~15s apart). The public IP can change after a deallocate; if SSH still fails, re-read the abbreviation and `az vm list -d` for the current IP and tell the user the abbreviation looks stale rather than editing it yourself.

Never stop or deallocate the VM unless the user asks. Never delete anything with `az`.

## 3. One folder per project

All work lives under `~/projects/<project>` on the VM, one directory per project, named after the repo. Never build in the home directory root or in another project's folder.

- Create it if missing: `mkdir -p ~/projects/<project>`.
- Sync the local source up with `rsync -az --delete --exclude .git --exclude node_modules --exclude target --exclude .venv <local>/ <user@host>:~/projects/<project>/`. Use the same SSH target as the abbreviation (`-e` with its options if it has any, such as a port). Keep `--delete` scoped to that one project folder.
- Pull build outputs back with rsync from that folder only when the user needs the artifacts locally.

## 4. Dependencies come from mise

Toolchains (node, python, go, rust, etc.) are managed with `mise` on the VM, never installed globally with apt, npm -g, or pip.

- If the project has `mise.toml` or `.mise.toml` (or `.tool-versions`), run `mise trust && mise install` in the project folder.
- If it has none, ask the user which tool versions to pin before creating one; do not invent versions.
- Non-interactive SSH does not load shell shims, so run everything through mise: `mise exec -- <cmd>` or `mise run <task>`.
- If `mise` itself is missing on the VM, tell the user instead of installing it.

## 5. Running builds

- Long builds: run inside `tmux new -d -s <project>-build '<cmd> 2>&1 | tee build.log'` so an SSH drop does not kill them, then poll `tail` on the log.
- Report the exit status and the relevant part of the output, not the whole log.
- Secrets stay local. Do not copy `.env` files, keys, or credentials to the VM unless the user says to.
