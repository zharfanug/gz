# gz

Git housekeeping from one command: start a repo, commit and push, squash history, move tags, and manage submodules.

```
$ gz update -y "fix typo"
2026-12-04 15:30:01 +0700 - INFO : Changes:
 M README.md
2026-12-04 15:30:01 +0700 - INFO : Committed: 3f2a9c1 fix typo
2026-12-04 15:30:02 +0700 - INFO : Pushing 'main' to origin
```

## Install

System-wide (installs to `/opt/gz`, available to all users as `gz`):

```sh
curl -fsSL https://github.com/zharfanug/gz/releases/latest/download/install.sh | sudo sh
```

Current user only (installs to `~/.local/gz`, no root needed):

```sh
curl -fsSL https://github.com/zharfanug/gz/releases/latest/download/install.sh | sh
```

No curl? Use `wget -qO- <url> | sh` instead.

The installer uses the bash build when bash is available and the POSIX `sh` build otherwise, and verifies the download against its published SHA-256 checksum. Requires `git`.

## Usage

```
gz <command> [options] [args]
```

| Command | Description |
|---|---|
| `init` | Initialize a repo on `main` with the standard `.gitignore` entries |
| `update [-y] [-l] [MESSAGE]` | Commit all changes and push the current branch |
| `merge [-y] [-l] [MESSAGE]` | **Delete all history**: replace the branch with one commit and force-push |
| `tag [-y] TAG [MESSAGE]` | Create or move a tag and force-push it |
| `submodule ...` | Manage submodules (see below) |

| Option | Description |
|---|---|
| `-y` | Don't ask for confirmation (`update`, `merge`, `tag`, `submodule rm`) |
| `-l`, `--latest` | Also move the `latest` tag to the new commit and force-push it (`update`, `merge`) |
| `-U` | Update gz to the latest release |
| `-v`, `--version` | Show version |
| `-h`, `--help` | Show help (also per command: `gz update -h`) |

Without `-y`, gz asks before changing anything. If it can't ask (for example in a script or a pipe), the answer is "no": use `-y` for unattended runs.

Pushing is skipped with a note when the repo has no `origin` remote. If `origin` can't be reached, gz still commits and prints the command to push later.

### init

Runs `git init` on branch `main` if needed, then makes sure `.gitignore` starts with:

```
.*/
!.gitignore
!.gitmodules
.env
*.code-workspace
```

Missing entries are added at the top. Existing content is kept and nothing is duplicated. Makes no commit and no push.

### update

```sh
gz update                   # commit as "minor update", push
gz update "add parser"      # custom message
gz update -y -l "v2 ready"  # no question, also move tag 'latest'
```

### merge

```sh
gz merge -y "Initial commit"
```

Replaces the whole history of the current branch with a single commit of the current files, then force-pushes. **There is no undo once it's pushed.**

### tag

```sh
gz tag v1.2.0                  # lightweight tag
gz tag v1.2.0 "Release 1.2.0"  # annotated tag
```

If the tag already exists, it is moved to the current commit.

### submodule

```
gz submodule add URL PATH [BRANCH]   Add a submodule
gz submodule ls                      List submodules with their checked-out version
gz submodule rm [-y] PATH            Remove a submodule
gz submodule tags PATH [N]           Show the N newest tags (default 20)
gz submodule checkout PATH REF       Fetch and check out a tag, branch or commit
```

`add`, `rm` and `checkout` don't commit. Review the change, then commit it in the parent repo.

## Update

```sh
sudo gz -U   # system-wide install
gz -U        # current-user install
```

## Uninstall

```sh
sudo rm -rf /opt/gz /usr/local/bin/gz   # system-wide
rm -rf ~/.local/gz                      # current user
```

## License

[GPL-3.0-or-later](LICENSE)
