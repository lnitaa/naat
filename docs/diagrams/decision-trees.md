# NAAT command decisions

## Choose a tool command

```mermaid
flowchart LR
    goal{"What do you want to do with a tool?"}
    goal -->|Find one| where{"Where should NAAT look?"}
    where -->|Banyan| list["naat list"]
    where -->|Named Git repository| source["naat list --source NAME"]
    where -->|Saved on the target| saved["naat list local"]
    goal -->|Save it for editing or reuse| download["naat download TOOL"]
    goal -->|Run it| copy{"Which copy should run?"}
    copy -->|The saved copy, with local edits| run["naat run TOOL"]
    copy -->|A fresh temporary copy| execute["naat execute TOOL"]
```

`TOOL` is a Banyan name or path, or `NAME:path.sh` for a named Git repository. From central, add `--host SERVER` to work on a registered server in the selected group. See [tool behavior](../../README.md#tools).

## Choose a repository command

```mermaid
flowchart LR
    goal{"What do you need to do with the registration?"}
    goal -->|Look it up| inspect{"Do you know the alias?"}
    inspect -->|Yes| show["naat repo show NAME"]
    inspect -->|No| list["naat repo list"]
    goal -->|Register a new alias| add["naat repo add NAME URL"]
    goal -->|Change a URL or ref locally| set["naat repo set NAME URL"]
    goal -->|Hide the alias and keep saved files| remove["naat repo remove NAME"]
    goal -->|Clear a local override or removal| reset["naat repo reset NAME"]
    goal -->|Refresh definitions published by Banyan| sync["naat repo sync"]
```

See [shared repository definitions](../../README.md#define-a-repository-once-for-the-fleet) for how local registrations and shared entries interact.
