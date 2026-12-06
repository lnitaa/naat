# NAAT functional architecture

Central is the Linux or WSL machine where you manage groups and servers. A tool runs on the machine that invokes it, or on the server selected with `--host`.

```mermaid
flowchart LR
    user(["Operator"]) -->|Types commands| cli["NAAT CLI on central"]
    user --> ui["Optional terminal UI"]
    ui -->|Searches menus with| fzf["fzf picker"]
    ui -->|Lists choices and invokes confirmed commands| cli

    release["NAAT repository<br/>Installers, CLI, UI, bundled helpers<br/>and encrypted Banyan token"] --> cli
    cli -->|Reads and writes| home["NAAT home<br/>Settings, group files, saved tools and history"]
    cli -->|Unlocks encrypted credentials with| age["Bundled age helper"]
    cli -->|Displays installed README via| pager["Glow, less or cat"]

    cli -->|Syncs group files via AWS CLI| vault["S3 vault"]
    cli -->|Dispatches via SSH| server["NAAT CLI on managed server"]
    cli -->|Fetches for local use| sources["Tool sources<br/>Banyan via GitHub API<br/>Named repositories via Git"]
    server -->|Fetches for remote use| sources
    cli -->|Runs chosen script locally| apps["Project tools and applications<br/>Script-specific install, setup or maintenance"]
    server -->|Runs chosen script on server| apps
```

The online NAAT installers provision the AWS CLI when needed for the S3 vault and server self-enrollment. Banyan can also publish shared repository registrations and vault settings. For private named repositories, Git access belongs to the account fetching the code. See [installation](../../README.md#install), [how NAAT is organized](../../README.md#how-it-is-organized) and [named Git repositories](../../README.md#named-git-repositories).
