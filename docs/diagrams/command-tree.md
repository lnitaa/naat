# NAAT command tree

Each branch starts at `naat`. Use `naat help COMMAND [SUBCOMMAND]` for exact syntax and options. Return to the [NAAT guide](../../README.md).

## Scripts and repositories

```mermaid
flowchart LR
    naat["naat"] --> list["list"]
    naat --> download["download · Save a tool for editing and reuse"]
    naat --> execute["execute · Fetch, run and remove a temporary copy"]
    naat --> run["run · Run a saved copy"]
    naat --> repo["repo"]

    list --> discovery["list · Browse available scripts<br/>list local · Show saved scripts on the target"]
    repo --> lookup["repo list · Show registrations<br/>repo show · Inspect one registration"]
    repo --> registration["repo add · Register a Git source<br/>repo set · Change or override a registration<br/>repo remove · Unregister and keep saved files"]
    repo --> shared["repo sync · Refresh shared definitions<br/>repo reset · Clear a local override or removal"]
```

`ls` aliases `list`, `exec` aliases `execute`, and `repo inspect` aliases `repo show`. `list --local` also selects saved scripts.

## Machine setup, groups and hosts

```mermaid
flowchart LR
    naat["naat"] --> configure["configure"]
    naat --> machine["enroll · Set up this server for a group<br/>purge · Remove managed NAAT data and setup"]
    naat --> env["env"]
    naat --> host["host"]
    naat --> ssh["ssh NAME · Open a shell on a registered host"]

    configure --> setup["configure · Enter the machine’s phrase<br/>configure aws · Install group AWS credentials<br/>configure github · Set up Git and code folders"]
    configure --> settings["configure list · Review configuration<br/>configure get · Read a non-secret setting<br/>configure set · Change a non-secret setting"]

    env --> groups["env list · List local groups<br/>env new · Create a group and templates<br/>env use · Select the active group"]
    env --> review["env show · Inspect group settings<br/>env check · Validate group setup<br/>env status · Compare with the S3 vault"]
    env --> sync["env push · Upload group changes<br/>env pull · Download group changes"]
    env --> remove["env remove · Remove a local group<br/>env remove-remote · Remove a group from S3"]

    host --> inventory["host list · List registered servers<br/>host add · Register or update a server<br/>host remove · Remove a server from inventory<br/>host test · Check SSH access"]
```

`envs` and `group` alias `env`, `hosts` aliases `host`, and `configure git` aliases `configure github`. Both `env` and `host` accept `ls` and `rm` for `list` and `remove`.

Scope a supported command with `--env GROUP` and target a server with `--host SERVER`. Add `--sudo` to run as root on that server. See [central setup](../../README.md#central-first-time) and [server usage](../../README.md#servers).

## Vault, access and help

```mermaid
flowchart LR
    naat["naat"] --> vault["vault"]
    naat --> access["update-banyan-token · Encrypt a replacement token<br/>sync-token · Refresh the encrypted token<br/>change-phrase · Change the central master phrase"]
    naat --> interface["ui · Open the optional terminal interface<br/>hst · Review CLI and UI command history"]
    naat --> guide["help · Get command help<br/>docs · Read the installed guide<br/>version · Show the installed version"]

    vault --> actions["vault configure · Fetch and test vault settings<br/>vault set-key · Encrypt the S3 vault key"]
```

`update-token` aliases `update-banyan-token`. The CLI also accepts `--ui`, `-h` and `--help`, and `-V` and `--version`. `naat-ui` is the optional standalone launcher.
