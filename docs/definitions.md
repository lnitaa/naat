Toolbox CLI to download, run and execute the scripts stored in the private repository lnitaa/banyan

The GitHub token lives encrypted in this repository (credentials/banyan-token.age) and is decrypted with a master phrase that stays on your own machine. 

Credentials for the servers 
- AWS keys 
- git login
- SSH keys 
are organized per group and kept in an S3 bucket; see "How it is organized"..PENDING

DEFINITIONS:
master-phrase: a secret phrase with access to all groups.
group-phrase: a secret phrase with access to a specific group.
master-bucket: aws-s3 bucket that contains multiple group-access
group-access: 	AWS-S3. It holds a set of secrets {credentials, certificates, keys, etc}  
		Multiple groups can co-exist.
central-server: Linux or WSL. It holds naat, master-phrase
branch-server:  Linux or WSL. It holds naat, group-phrase


LOCATIONS{this is not clear, please correct if need}:
master-phrase: ~/.naat/envs/GROUP/ & naat-repo(master-phrase encrypted)
group-phrase:~/.naat/envs/GROUP/   & aws-s3/master-bucket/group-access
Should exists a folder per group of servers

INSTALL(central & branches):
curl -fsSL https://get.naatb.com/naat | sudo bash
command is idempotent. Installs on /usr/local/bin/naat

[naat docs] open the Quick_Readme
Mermaid diagrams in GitHub website






OVERVIEW STRUCTURE:
The full design, the AWS setup and the migration from 0.7 are in the private banyan repository: docs/naat-environments-spec.md.

