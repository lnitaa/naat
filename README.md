# naat

Toolbox CLI to download, run and execute the scripts stored in the private
repository [`lnitaa/banyan`](https://github.com/lnitaa/banyan), similar in
concept to `aws configure` + `aws ...`.

The GitHub token that reads `banyan` is never stored in clear text. It lives
encrypted in this repository (`credentials/banyan-token.age`) and is decrypted
on the fly with a **secret phrase** you enter once per server.

## Install

    curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-banyan.sh | sudo bash

or download first, then install:

    curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-banyan.sh -O
    sudo bash install-banyan.sh

Installs `/usr/local/bin/naat` plus the bundled encryption binaries in
`/usr/local/lib/naat/`. Linux amd64 and arm64; only `bash` and `curl` are
required. Re-run to upgrade; `sudo bash install-banyan.sh --uninstall` removes it.

## First-time setup (once, by the owner)

1. On GitHub create a **fine-grained personal access token**: repository access
   = only `banyan`, permission = *Contents: Read-only*.
2. On any machine with naat installed, inside a clone of this repo:

       naat configure                 # choose the secret phrase (asked twice)
       naat update-banyan-token       # paste the token (hidden input)
       git add credentials/banyan-token.age && git commit -m "banyan token" && git push

Use a long phrase (5+ random words). This repo is public, so the phrase is
the only thing protecting the token.

## On every server

    naat configure
        Enter secret phrase: ********

The phrase is checked against the published token and saved in `~/.naat/config`
(mode 600). From then on:

| Command | What it does |
|---------|--------------|
| `naat list` | Tools available in banyan |
| `naat download s3_restore` | Downloads the tool into `~/.naat/scripts/s3_restore/` and opens it in an editor |
| `naat run s3_restore [args]` | Runs the copy that was already downloaded (with your edits) |
| `naat execute s3_restore [args]` | Temporary download, run, remove automatically |
| `naat configure list` | Review the configuration (phrase is masked) |
| `naat configure aws` | Installs the AWS CLI keys kept in banyan (`credentials/.aws/`) into `~/.aws/` |
| `naat configure github` | Installs the git/GitHub login kept in banyan (`credentials/github/`) as `~/.gitconfig` and `~/.git-credentials` |
| `naat configure set KEY VALUE` | Change `owner`, `naat_repo`, `naat_branch`, `tools_repo`, `ref`, `scripts_dir`, `editor` |
| `naat update-banyan-token [TOKEN]` | Encrypt a new token with the phrase (rotation) |
| `naat sync-token` | Re-download the encrypted token from this repo |
| `naat list local` | Tools already downloaded |

Details:

- **A tool = a `.sh` file in banyan**, addressed by its file name without `.sh`.
  If two tools share a name, use the path: `naat download backup_restore/server_to_s3/s3_restore`.
- The script is downloaded **together with everything in its folder** (for
  example `mask_emails/*.sql` next to `s3_restore.sh`), so `SCRIPT_DIR`-relative
  files keep working. Scripts are made executable and CRLF line endings are fixed.
- `download` never overwrites your edits: use `--force` to fetch again (the old
  copy is kept as `<tool>.bak-<date>`). `--no-edit` skips the editor.
- **Which version?** `ref=auto` (default) takes the latest GitHub Release of
  banyan, or the default branch while there is no release. Pin with
  `naat configure set ref main` / `v1.2.0`, or per command with `--ref`.
- **Token rotation:** run `naat update-banyan-token NEW-TOKEN` in a clone of this
  repo and push. Servers pick the new token up automatically the next time
  GitHub rejects the old one. Prefer omitting the token on the command line
  (it is asked with hidden input) so it does not end up in shell history.
- **AWS keys:** on a new server `naat configure` also copies banyan's
  `credentials/.aws/config` and `credentials/.aws/credentials` to `~/.aws/`, with
  nothing to type. If `~/.aws` already has a *different* file you are told
  (with both access key ids) and asked before it is replaced; the old file is
  kept as `.bak-<date>`. Without a terminal nothing is replaced unless you run
  `naat configure aws --force`.
- **git / GitHub login:** `naat configure` (or `naat configure github`) installs
  banyan's `credentials/github/.git-credentials` like the AWS keys (an existing
  different file is shown - user and host only - and you are asked before it is
  replaced). The settings in banyan's `.gitconfig` are merged into `~/.gitconfig`
  one by one, so what the server already has is kept; a setting with another
  value is shown and asked about.
- **Code folders:** every folder listed in banyan's `credentials/github/repos.conf`
  (`/folder | url | branch`) that exists on the server is registered as git
  `safe.directory` (fixes "detected dubious ownership"), gets `git init` if it is
  not a repository yet and the remote `origin`. A folder that already has files
  is attached to the remote branch without touching them. A folder that does
  not exist is created with `git clone` (only if its parent folder exists). Use
  `sudo naat configure github` when the folder belongs to another user: it is
  then registered for all users and the new `.git` is handed to the folder owner.
- **sudo:** configuration is per Linux user, and `sudo naat ...` runs as root.
  If root was never configured, naat reuses the configuration (phrase
  included) of the user who ran sudo, so `naat configure` once is enough.
  `sudo naat configure` gives root its own. Files are still installed for the
  user the command runs as: `sudo naat configure aws` writes root's `~/.aws`.

## Remote servers (`--host`)

Every command also runs on another Linux machine over SSH. You only install
and configure naat on your own machine (Linux or WSL):

    naat host add web1 ubuntu@10.0.0.5 --key ~/.ssh/web1.pem
    naat host test web1

    naat --host web1 configure            # new-server setup: AWS keys, git login, code folders
    naat --host web1 list
    naat --host web1 execute s3_restore
    naat --host web1 download s3_restore  # the editor opens on the server, through SSH
    naat --host web1 run s3_restore
    naat --host web1 --sudo configure github

| | |
|---|---|
| `naat host add NAME USER@ADDRESS [--key FILE] [--port N]` | Register a server. Only the *path* of the key is stored (`~/.naat/hosts`); the key stays in your `~/.ssh` |
| `naat host list` / `host remove NAME` / `host test NAME` | Manage and check the list |
| `--host NAME` | Run the command on that server instead of here |
| `--sudo` | Run it as root there (what `sudo naat ...` is locally) |
| `--host USER@ADDRESS --key FILE [--port N]` | Use a server without registering it |

How it works:

- **Nothing to install by hand.** On first use (and whenever your local version
  changes) naat copies itself to the server, into `/usr/local`, using `sudo`
  there. Both CPU types (amd64, arm64) are supported.
- **The phrase is not stored on the server.** It travels with each command in
  a one-use file kept in memory (`/dev/shm`) that the remote naat deletes as it
  starts. `naat --host web1 configure` therefore sets the server up without
  saving the phrase there. If you log into the server and run `naat configure`
  yourself, it behaves as always and saves it for that server.
- **What does stay on the server** is what the commands are meant to put
  there: the AWS keys, the git login, downloaded tools, and the encrypted
  token (the same file that is public in this repository).
- Your local settings (`ref`, `owner`, ...) apply to the remote command too.
- Questions ("Replace it? [y/N]") and the editor work through SSH when you are
  at a terminal. Without one (UI, cron) nothing is asked, as when run locally.
- The exit code is the one of the remote command; `255` means SSH failed.
- A long script (a restore) stops if the SSH connection drops. For those,
  start it inside `tmux`/`screen` on the server, or keep the session open.
- `--sudo` needs the SSH user to be allowed to use sudo. With a password-less
  sudo (the default `ubuntu` user on EC2) it works unattended.
- `update-banyan-token` and `host` only run on your own machine.

## Automation / future UI

Everything works without a terminal:

    NAAT_PHRASE='...' naat execute s3_restore 2026/02/14-14-30
    naat --host web1 execute s3_restore 2026/02/14-14-30
    echo "$PHRASE" | naat configure
    naat download s3_restore --no-edit

Exit codes: `0` ok, `1` error, `2` wrong usage; `run`/`execute` return the
script's own exit code. Messages go to stderr, data (`list`, `configure get`)
to stdout. `NAAT_HOME` relocates `~/.naat`.

## Repository layout

    install-banyan.sh               installer (curl | sudo bash)
    bin/naat                        the CLI (bash)
    credentials/banyan-token.age    encrypted banyan token
    vendor/age/                     bundled age: binaries, source archive, checksums

Encryption is [age](https://age-encryption.org) v1.3.2 in passphrase mode; the
executables **and** their source are kept in `vendor/age/` (see its README) so
nothing has to be downloaded from elsewhere.
