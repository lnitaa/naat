# Remote tool execution

Example from central: `naat --env GROUP --host SERVER execute TOOL`. The sequence assumes SSH access and a configured central. `--sudo` selects the root account on the server.

```mermaid
sequenceDiagram
    actor Operator
    participant Central as NAAT on central
    participant Server as Managed server
    participant Source as Tool repository

    Operator->>Central: Request execute for SERVER in GROUP
    Central->>Central: Resolve target, group and any named source
    Central->>Server: Open SSH and send a one-use session with the token and group bundle
    opt NAAT is missing or differs on the server
        Central->>Server: Install or update the server CLI
    end
    Central->>Server: Invoke NAAT execute with the session
    Server->>Server: Read and delete the session file
    alt Banyan tool
        Server->>Source: Fetch the tool folder with the session token
    else Named Git repository
        Server->>Source: Clone using the selected source definition and the server account's Git access
    end
    Source-->>Server: Supply the code for a temporary copy
    Server->>Server: Run the script and remove the temporary copy
    Server-->>Central: Return output and exit status over SSH
    Central->>Central: Record the target and exit status in local history
    Central-->>Operator: Return the exit status
```

For enrollment and operation without central, see the [server guide](../../README.md#servers). For recorded results, see [command history](../../README.md#review-command-history).
