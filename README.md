# naat

Toolbox CLI to download, run and execute the scripts stored in the private
repository [`lnitaa/banyan`](https://github.com/lnitaa/banyan), similar in
concept to `aws configure` + `aws ...`.

The GitHub token that reads `banyan` is never stored in clear text. It lives
encrypted in this repository (`credentials/banyan-token.age`) and is decrypted
with a **master phrase** that stays on your own machine. Credentials for the
servers (AWS keys, git login, SSH keys) are organized per **group** and kept in
an S3 bucket; see "How it is organized".

## Install

    curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-banyan.sh | sudo bash

or download first, then install:

    curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-banyan.sh -O
    sudo bash install-banyan.sh

Installs `/usr/local/bin/naat` plus the bundled encryption binaries in
`/usr/local/lib/naat/`. Linux amd64 and arm64; only `bash` and `curl` are
required. Re-run to upgrade; `sudo bash install-banyan.sh --uninstall` removes it.

## How it is organized

- **Central**: your Linux/WSL machine. It holds the **master phrase** and a
  folder per **group** of servers (`~/.naat/envs/GROUP/`).
- **Group**: its servers, their SSH keys, its AWS keys, its git login, its
  code folders, and its own **group phrase**. All of it is also kept in the
  S3 **vault**, so a second central only needs the master
  phrase.
- **Servers** receive only the credentials of their own group. The master
  phrase never leaves central.

The full design, the AWS setup and the migration from 0.7 are in the private
`banyan` repository: `docs/naat-environments-spec.md`.

## Central: first time

    naat configure                        # the MASTER phrase
    naat vault configure                  # checks the S3 vault (needs the AWS CLI)
    naat env pull --all                   # get the groups that already exist
    naat env use acutus_group             # choose the one to work with

Creating a group:

    naat env new jupiter                  # asks for the group phrase; creates sample files
    $EDITOR ~/.naat/envs/jupiter/aws/credentials      # fill in what the group needs
    naat host add web1 ubuntu@10.0.0.5 --key ~/web1.pem
    naat env check
    naat env push                         # save it to S3

| Command | What it does |
|---|---|
| `naat env list` / `use NAME` / `show` / `check` | See the groups, switch, inspect, validate |
| `naat env status` / `push` / `pull` | Compare and sync with S3. Nothing is overwritten or removed without asking |
| `naat --env NAME ...` or `NAAT_ENV=NAME` | Another group for one command / for one terminal |
| `naat host add / list / remove / test` | The servers of the active group |
| `naat vault set-key` / `vault configure` | The key of the S3 bucket, locked with the master phrase |
| `naat update-banyan-token` / `change-phrase` | Replace the banyan token / the master phrase |

## Servers

Everything is done from central, over SSH; naat installs itself on the server.

    naat --host web1 configure            # enroll: AWS keys, git login, code folders of the group
    naat --host web1 list
    naat --host web1 execute s3_restore   # temporary download, run, remove
    naat --host web1 download s3_restore  # the editor opens on the server
    naat --host web1 run s3_restore
    naat --host web1 --sudo configure     # the same for root on the server
    naat --host web1 purge                # remove everything naat put there

- A server belongs to one group. `--host web1` is refused while another group
  is active.
- No phrase is sent to the server. Each command carries the banyan token for
  that command only, in a one-use file kept in memory.
- Questions ("Replace it? [y/N]") and the editor work through SSH. Without a
  terminal (UI, cron) nothing is asked and nothing is replaced.
- A long script stops if the SSH connection drops; for those, start it inside
  `tmux`/`screen` on the server.

### Working by hand on a server

Once a server has been enrolled, log into it and:

    naat configure          # type the phrase of its GROUP (not the master phrase)
    naat list
    naat execute s3_restore
    sudo naat run s3_restore

A server that central cannot reach can be set up from the server itself:

    naat enroll acutus_group       # asks the MASTER phrase, uses it once, does not store it

Use `enroll` only on servers you trust: while it runs, the master phrase is
in that server's memory.

### Purge

`naat --host web1 purge` (or `naat purge` on the server) removes naat's data,
the AWS keys and git login it installed, and the program, for both the login
account and root. It leaves other software, the code folders and central's
access alone. `--keep-credentials` leaves the AWS keys and git login in place.

## Tools

- **A tool = a `.sh` file in banyan**, addressed by its file name without `.sh`.
  If two tools share a name, use the path: `naat download backup_restore/server_to_s3/s3_restore`.
- The script is downloaded **together with everything in its folder**, so
  `SCRIPT_DIR`-relative files keep working. Scripts are made executable and
  CRLF line endings are fixed.
- `download` never overwrites your edits: use `--force` to fetch again (the old
  copy is kept as `<tool>.bak-<date>`). `--no-edit` skips the editor.
- **Which version?** `ref=auto` (default) takes the latest GitHub Release of
  banyan, or the default branch while there is no release. Pin with
  `naat configure set ref main` / `v1.2.0`, or per command with `--ref`.
- **sudo:** `sudo naat ...` reuses the configuration of the user who ran sudo
  when root has none.

## Automation / future UI

Everything works without a terminal:

    naat --host web1 execute s3_restore 2026/02/14-14-30
    naat --env mars --host m1 configure
    naat env push --yes

Exit codes: `0` ok, `1` error, `2` wrong usage; `run`/`execute` return the
script's own exit code; `255` with `--host` means SSH failed. Messages go to
stderr, data (`list`, `configure get`) to stdout. `NAAT_HOME` relocates `~/.naat`.

## Repository layout

    install-banyan.sh               installer (curl | sudo bash)
    bin/naat                        the CLI (bash)
    credentials/banyan-token.age    encrypted banyan token
    vendor/age/                     bundled age: binaries, source archive, checksums

Encryption is [age](https://age-encryption.org) v1.3.2 in passphrase mode; the
executables **and** their source are kept in `vendor/age/` (see its README) so
nothing has to be downloaded from elsewhere.
