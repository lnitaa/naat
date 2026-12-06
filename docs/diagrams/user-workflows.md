# NAAT user workflows

## Set up central and select a group

Start on central with NAAT installed and the AWS CLI available for vault operations.

```mermaid
flowchart TB
    central["naat configure<br/>Enter the central master phrase"] --> vault["naat vault configure<br/>Fetch settings and test the vault"]
    vault --> group{"Does the group already exist in the vault?"}
    group -->|Yes| pull["naat env pull --all<br/>Restore existing groups"]
    pull --> selectExisting["naat env use GROUP<br/>Select the group"]
    group -->|No| create["naat env new GROUP<br/>Set a group phrase and generate templates"]
    create --> edit["Fill in the group files you need"]
    edit --> selectNew["naat env use GROUP<br/>Select the new group"]
    selectNew --> register["naat host add NAME USER@ADDRESS<br/>Register each server you want to manage"]
    register --> check["naat env check<br/>Validate the group"]
    check --> push["naat env push<br/>Save the group to the vault"]
    selectExisting --> ready["Group selected on central"]
    push --> ready
```

For a registered server, use `naat host test NAME` to check SSH and `naat --host NAME configure` to set up the group's credentials on it. See [central setup](../../README.md#central-first-time) and [server usage](../../README.md#servers).

## Use a named Git repository

```mermaid
flowchart TB
    known{"Does naat repo list show the alias?"}
    known -->|Yes| discover["naat list --source NAME<br/>Find the script and its qualified path"]
    known -->|No| add["naat repo add NAME URL<br/>Register the Git clone URL"]
    add --> discover
    discover --> choose{"Keep a working copy?"}
    choose -->|Yes| save["naat download NAME:path.sh<br/>Save the checkout and open the script in an editor"]
    save --> run["naat run NAME:path.sh<br/>Run from the saved checkout"]
    choose -->|No| execute["naat execute NAME:path.sh<br/>Run from a fresh temporary checkout"]
```

See [named Git repositories](../../README.md#named-git-repositories) for private access, shared aliases and updating saved checkouts.

## Find and run a tool in the terminal UI

```mermaid
flowchart TB
    launch["naat ui"] --> context["Check the environment and target in the header<br/>Use Change environment or Change target as needed"]
    context --> copies{"Which copy do you want?"}
    copies -->|From a repository| source["Use Change repository if needed<br/>Open Browse tools and search"]
    source --> action["Select a script and choose execute, download or run"]
    copies -->|Already saved on the target| saved["Open Saved tools and select a script to run"]
    action --> review["Enter any arguments and review the displayed command"]
    saved --> review
    review --> confirm{"Run this command?"}
    confirm -->|Yes| output["Read the live output and exit status"]
    confirm -->|No| menu["Return to the menu"]
    output --> menu
```

See the [terminal UI guide](../../README.md#optional-terminal-interface) for installation and search options.
