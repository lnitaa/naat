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

For the CLI and searchable UI together, use the [one-command UI installation](#optional-terminal-interface). For the base CLI alone:

    curl -fsSL https://get.naatb.com/naat | sudo bash

or download first, then install:

    curl -fsSL https://raw.githubusercontent.com/lnitaa/naat/main/install-naat.sh -O
    sudo bash install-naat.sh

Installs `/usr/local/bin/naat` plus the bundled encryption binaries in
`/usr/local/lib/naat/` on Linux amd64 and arm64. Both online installers reuse a working `aws` command or install AWS CLI v2 using the [AWS installer](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html). If AWS setup needs `unzip`, NAAT installs it with APT, DNF or YUM when run as root. Checkout-based offline installs skip the AWS download. Install the AWS CLI separately if you need to enroll a server or use the S3 vault after an offline install.

Rerun the same online install command to upgrade or retry a failed dependency setup. Both online installers check AWS CLI support even when NAAT is already installed. `sudo bash install-naat.sh --uninstall` removes NAAT and leaves the AWS CLI available for other tools.

## Read the guide offline

Run `naat docs` in the terminal or select `docs` in `naat ui` to open the README shipped with your installation. Press `q` to leave the pager. For a quick syntax reminder, use `naat help` followed by the command name, such as `naat help repo set`.

In an interactive terminal, NAAT renders the guide with Glow when available, falls back to less, and finally prints it with cat. Redirecting `naat docs` writes the original Markdown. The installer reuses working system viewers and can install private copies from the NAAT checkout during an offline install.

Open this README in the GitHub repository to view the linked Mermaid diagrams. Start with the [command tree](docs/diagrams/command-tree.md) for an overview of the CLI.

## How it is organized

See the [functional architecture](docs/diagrams/functional-architecture.md) for how the CLI, terminal UI, repositories, vault and managed servers work together.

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

Follow the [central setup workflow](docs/diagrams/user-workflows.md#set-up-central-and-select-a-group) to restore an existing group or create a new one.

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

### Show the active group in Bash

On Central, run this line in Bash and add it at the end of `~/.bashrc` for future terminals.

    source /usr/local/lib/naat/prompt.bash on

The prompt shows the group before your usual prompt, for example
`(acutus-group) devops@central:~$`. It updates after `naat env use NAME` and
honors `export NAAT_ENV=NAME` for the current terminal. A one-command `--env`
override leaves the prompt selection intact. Use `off` in place of `on` to hide it.

## Servers

For an interactive shell, run `naat ssh web1` on Central. Type `exit` or press
Ctrl+D to return. NAAT opens SSH directly with the saved login, address, port
and key from the active group. Use `naat --env GROUP ssh web1` for one session.
Only a registered host and working SSH access are required.

For remote NAAT commands, Central installs the CLI on the server over SSH.
The [remote execution sequence](docs/diagrams/remote-execution.md) shows what central sends, where the script runs and where the result is recorded.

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

Use the [tool command decision tree](docs/diagrams/decision-trees.md#choose-a-tool-command) to choose between listing, downloading, running a saved copy and executing a temporary copy.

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

## Named Git repositories

NAAT 0.9 supports public HTTPS and private HTTPS or SSH Git repositories in addition to the existing Banyan toolbox. A local public repository registration needs only Git and the clone URL. To use a private source, configure Git access in the account that will fetch it. Use ordinary clone URLs without embedded credentials.

See the [named repository workflow](docs/diagrams/user-workflows.md#use-a-named-git-repository) and the [repository command decision tree](docs/diagrams/decision-trees.md#choose-a-repository-command).

```bash
naat repo add ops https://git.example.org/team/tools.git --ref stable
naat repo list                         # includes origin: builtin, local or shared
naat repo show ops
naat repo set ops git@git.example.org:team/tools.git --ref main
naat list --source ops
naat download --no-edit ops:install/setup.sh
naat run ops:install/setup.sh "test profile"
naat --env lab --host web1 execute ops:install/setup.sh "test profile"
```

Use the path from `list --source`. A qualified download saves a checkout under `$NAAT_HOME/checkouts/NAME`. The entry script runs from the root of that checkout. A repeated download keeps edits at the same revision. If the upstream revision or URL changes, an explicit `download --force` moves the old checkout, including local changes, under `$NAAT_HOME/repo-backups` before replacing it. `execute` uses a fresh temporary copy. `run` uses the saved copy without fetching. Unqualified tool names keep the familiar Banyan behavior.

### Define a repository once for the fleet

Banyan can publish a root-level `naat-repos.tsv`. Each non-comment row contains an alias, clone URL and optional branch or tag, separated by literal tabs. Configured clients fetch the file on first discovery and cache it for their configured Banyan source/ref. Publish shared changes through the normal Banyan release or branch workflow, then run `naat repo sync` on clients to refresh the cache. An authenticated central sends the selected non-secret source definition over its existing SSH session. Each target fetches private code using its own Git access.

- `repo set NAME URL [--ref REF]` overrides the shared definition locally.
- `repo remove NAME` unregisters the alias on this machine. A local removal survives a shared refresh. Its saved files, locally edited tools and installed application remain available. You can still use `naat run NAME:path.sh`.
- `repo reset NAME` discards a local override or removal and resumes following Banyan's definition, if present.

`repos.conf` still describes the existing work directories prepared by `naat configure github`. For a new project, register its Git URL and use the project's own install/configure scripts. A project can optionally supply `naat-tools.tsv` at its root with a relative script path, searchable description and usage hint per tab-separated line.

## Optional terminal interface

Install the CLI and its optional UI on the operator machine:

```bash
curl -fsSL https://get.naatb.com/ | sudo bash
naat ui
```

Run `naat ui` or `naat-ui` as your normal user. The default endpoint installs the base CLI when needed. For a fully offline installation from a checkout:

```bash
sudo bash ./install-naat-ui.sh
naat-ui
```

The installer reads the checkout directly, including the matching Linux amd64 or arm64 `fzf` executable. Its binaries, pinned upstream source, license and checksums ship in [vendor/fzf](vendor/fzf/README.md). For a custom prefix set `NAAT_PREFIX` as with the base installer. To install using source files in another location, set `NAAT_SOURCE_DIR`. The managed servers only need the base CLI.

Search normally to match names and descriptions. Start with a slash to search only full command and loaded script names. For example, `/repo set` includes the subcommand. Clear the slash to return to normal search. Select a result to see its syntax and execution context. Entries labeled **[Menu]** control the interface. Open **[Menu] Browse tools** to load scripts from the selected source, then search for an operation such as `remote desktop`. Choose the environment and host for the action, review the arguments and run the displayed command. Input, editors and live output use the same terminal as the CLI. Press Esc to return. `naat help execute` also gives command-specific help without the UI.

Follow the [terminal UI workflow](docs/diagrams/user-workflows.md#find-and-run-a-tool-in-the-terminal-ui) to find a script, choose a target and review the command before running it.

Rerun the UI installer to update it. Identical files are reused. Modified or unmanaged destinations are preserved and named in the diagnostic. To remove the UI, run `sudo bash ./install-naat-ui.sh --uninstall` with the same prefix. The installer owns its launcher and private picker and leaves base NAAT and user data in place.

### Review command history

Direct CLI invocations and confirmed UI commands append a single summary per command to one file on the machine where you invoked NAAT, `history.tsv` in `NAAT_HOME` (normally `$HOME/.naat`). Its tab-separated columns contain the server, UTC timestamp, exit status, and a command summary. `(local)` identifies commands executed on this machine. The command column uses Bash quoting for recognized arguments, including repository names, credential-free Git URLs and paths. Unknown tools retain their name only. For Banyan, reviewed arguments include the Ubuntu desktop choice and S3 restore timestamp. Prompt answers and token values are omitted. Menu navigation and reading history create no entries. Bash continues to record commands normally by default.

```bash
naat hst                # all recorded commands
naat hst --web1server   # only this server, matched exactly
naat hst -local         # only commands executed locally
```

Interactive terminals use less when available. Pipe or redirect the command to read the TSV directly.

### Optional Bash history controls

To omit lines beginning with `naat` or `sudo naat` from the current Bash history, run `source /usr/local/lib/naat/history.bash on`. Run the same command with `off` to disable the filter. For future interactive shells, add the `on` line to your own `$HOME/.bashrc`; remove it to restore the default. The filter applies to the entire input line, including any other commands on that line. NAAT continues writing its own command summaries either way.

For an install that removes its own command from the current interactive Bash history, copy **one complete line**. Choose the first for CLI and UI or the second for CLI only.

```bash
(set -o pipefail; curl -fsSL https://get.naatb.com/ | sudo bash) && source /usr/local/lib/naat/history.bash forget-naat-hst /
(set -o pipefail; curl -fsSL https://get.naatb.com/naat | sudo bash) && source /usr/local/lib/naat/history.bash forget-naat-hst /naat
```

Run `source /usr/local/lib/naat/history.bash forget-naat-hst` to clean the latest 30 entries in this interactive Bash session. It removes matching filter commands (`on` and `off`, including trailing comments), its own invocation and at most one exact NAAT installation line, newest first. The previous installation syntax with `forget-install` is still supported.

Both `naat update-token` and `naat update-banyan-token` accept `--token VALUE` or `--token=VALUE`. Positional tokens are rejected. Omit the flag to enter the token privately. Replaying the history entry prompts again. Typing a token inline can expose it in Bash history and process listings.

The original `forget-install` helper runs after both pipeline stages succeed. It checks the latest in-memory entry against the complete installation line and its URL before deleting that one entry. Other commands, open shells and existing history files remain untouched. Use the ordinary install commands to retain the installation line. Custom history hooks that immediately save commands to disk can retain a copy.

## Automation

Everything works without a terminal:

    naat --host web1 execute s3_restore 2026/02/14-14-30
    naat --env mars --host m1 configure
    naat env push --yes

Exit codes: `0` ok, `1` error, `2` wrong usage; `run`/`execute` return the
script's own exit code; `255` with `--host` means SSH failed. Messages go to
stderr, data (`list`, `configure get`) to stdout. `NAAT_HOME` relocates `~/.naat`.

## Repository layout

    install-naat.sh                 base CLI installer (/naat)
    install-naat-ui.sh              CLI and UI installer (/)
    bin/naat-ui                     searchable terminal interface
    bin/naat                        the CLI (bash)
    credentials/banyan-token.age    encrypted banyan token
    vendor/age/                     bundled age: binaries, source archive, checksums

Encryption is [age](https://age-encryption.org) v1.3.2 in passphrase mode; the
executables **and** their source are kept in `vendor/age/` (see its README) so
nothing has to be downloaded from elsewhere.

Update the relevant diagrams in `docs/diagrams/` when commands, workflows or the components users interact with change. Check the command tree against `bin/naat` and the terminal workflow against `bin/naat-ui`.
