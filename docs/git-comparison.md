# Git, GitHub and C2 side by side

This page lists every command of Git (2.56.1) and of the GitHub command line `gh`
(2.106.0), with the options of the main ones, and shows what to type in C2.
The last part lists what only C2 has.

**In short**

- Git lists 154 commands. 50 have an easier C2 command, and `c2 git <command>` runs
  the others. (Five in the list are separate programs or script parts; part 3 says which.)
- Part 4 lists 827 options. 188 of them have a C2 form. The others work through
  `c2 git`, written exactly as you would write them in Git. `c2 git commit` does not look
  for passwords; `c2 commit` does.
- Every `gh` command works through `c2 github cli <command>`.
- `c2 git` and `c2 github cli` ask before a command that can lose work or change
  something on GitHub. `c2 --dry-run` in front only shows such a command.

## Contents

1. [The commands you use most](#1-the-commands-you-use-most)
2. [Where C2 is different on purpose](#2-where-c2-is-different-on-purpose)
3. [Every Git command](#3-every-git-command)
4. [Every option of the main commands](#4-every-option-of-the-main-commands)
5. [GitHub: every gh command](#5-github-every-gh-command)
6. [Only in C2](#6-only-in-c2)

## 1. The commands you use most

| What you want | Git | C2 |
|---|---|---|
| See what changed | `git status` | `c2 status` |
| Choose one file to save | `git add file.txt` | `c2 stage file.txt` |
| Choose everything | `git add -A` | `c2 stage --all` or `c2 stage -A` |
| Choose only files Git knows | `git add -u` | `c2 stage -u` |
| Take a file out again | `git restore --staged file.txt` | `c2 unstage file.txt` |
| Save with a message | `git commit -m "text"` | `c2 commit -m "text"` |
| Choose everything and save | `git add -A && git commit -m "text"` | `c2 save -m "text"` |
| Change the last commit | `git commit --amend -m "text"` | `c2 amend -m "text"` |
| Commit without the hooks | `git commit -n -m "text"` | `c2 commit -n -m "text"` |
| Last 10 commits | `git log -10` | `c2 log -10` |
| Last 10, one line each | `git log --oneline -10` | `c2 log --oneline -10` |
| All branches as a drawing | `git log --graph --all` | `c2 log --graph --all` |
| Changes not staged yet | `git diff` | `c2 diff` |
| Changes that are staged | `git diff --cached` | `c2 diff --staged` |
| Compare two versions | `git diff v1.0 v1.1` | `c2 diff v1.0 v1.1` |
| Look at one commit | `git show abc123` | `c2 show abc123` |
| New branch, and go there | `git switch -c new` | `c2 switch -c new` |
| Go to a branch | `git switch main` | `c2 switch main` |
| Back to the last branch | `git switch -` | `c2 switch -` |
| List all branches | `git branch -a` | `c2 branch -a` |
| Rename this branch | `git branch -m new` | `c2 branch -m new` |
| Delete a branch | `git branch -d old` | `c2 branch -d old` |
| First push of a branch | `git push -u origin main` | `c2 push -u origin main` |
| Push | `git push` | `c2 push` |
| Pull | `git pull` | `c2 pull` |
| Pull, then push | `git pull && git push` | `c2 sync` |
| Delete a branch on GitHub | `git push origin --delete old` | `c2 push origin --delete old` |
| Connect the branch to a remote one | `git branch -u origin/main` | `c2 branch -u origin/main` |
| Merge | `git merge feature` | `c2 merge feature` |
| Rebase | `git rebase main` | `c2 rebase main` |
| Edit the last 3 commits | `git rebase -i HEAD~3` | `c2 rebase -i -n 3` |
| Set work aside | `git stash -u` | `c2 stash -u` |
| Bring it back | `git stash pop` | `c2 stash pop` |
| Undo the last commit, keep files | `git reset --soft HEAD~1` | `c2 undo` |
| Undo a commit that is pushed | `git revert abc123` | `c2 revert abc123` |
| Throw away edits | `git restore file.txt` | `c2 restore file.txt` |
| Make a version tag | `git tag -a v1.0 -m "text"` | `c2 tag -a v1.0 -m "text"` |
| Who changed this line | `git blame file.txt` | `c2 blame file.txt` |
| Who made the commits | `git shortlog -sn` | `c2 contributors` |
| Rename a file | `git mv a.txt b.txt` | `c2 move a.txt b.txt` |
| Delete a file | `git rm a.txt` | `c2 remove a.txt` |
| Stop tracking a file, keep it | `git rm --cached .env` | `c2 remove --keep .env` |
| Delete untracked files | `git clean -fd` | `c2 clean -d` |
| Save a version as a zip | `git archive -o app.zip HEAD` | `c2 export app.zip` |
| Set your name | `git config --global user.name "Me"` | `c2 git-config set --global user.name "Me"` |

## 2. Where C2 is different on purpose

| Command | Git | C2 |
|---|---|---|
| `commit -a` | Only files that Git already knows | New files too. For Git's way: `c2 stage -u`, then `c2 commit` |
| `commit` | Saves without looking | Looks for passwords and keys first |
| `commit` without `-m` | Opens an editor | Asks for the message in one line |
| `push --force` | Overwrites, whatever is there | Stops if somebody else pushed meanwhile, and you type the branch name |
| `push`, `pull`, `fetch` | Start at once | Ask first, because they use the network |
| `pull` | Merges, or stops and asks for a setting | Only a plain update; it stops and explains when both sides have new commits |
| `reset --hard` | Deletes at once | You type "yes", and C2 prints how to go back |
| `clean`, `restore`, `rm`, `stash drop` | Delete at once | Show what will go, then ask |
| `clean` | Refuses without `-f` | Needs no `-f`, because it always asks |
| `log` | Everything, in a pager | The last 20, straight on the screen |
| `tag v1` | Makes a tag | `c2 tag v1` looks for it; `c2 tag create v1` makes it |
| `branch new` | Makes a branch and stays | `c2 branch create new` makes it and goes there |

## 3. Every Git command

All 154 commands that `git help -a` lists. "any" means `c2 git <command>`: the Git
command itself, with a question before the ones that can lose work.

### Main Porcelain Commands

| Git | What it does | In C2 |
|---|---|---|
| `git add` | Add file contents to the index | `c2 stage` |
| `git am` | Apply a series of patches from a mailbox | `c2 patch apply` |
| `git archive` | Create an archive of files from a named tree | `c2 export` |
| `git backfill` | Download missing objects in a partial clone | any: `c2 git backfill` |
| `git bisect` | Use binary search to find the commit that introduced a bug | `c2 bisect` |
| `git branch` | List, create, or delete branches | `c2 branch` |
| `git bundle` | Move objects and refs by archive | any: `c2 git bundle` |
| `git checkout` | Switch branches or restore working tree files | `c2 switch` (branches), `c2 restore` (files) |
| `git cherry-pick` | Apply the changes introduced by some existing commits | `c2 cherry-pick` |
| `git citool` | Graphical alternative to git-commit | any: `c2 git citool` |
| `git clean` | Remove untracked files from the working tree | `c2 clean` |
| `git clone` | Clone a repository into a new directory | `c2 clone` |
| `git commit` | Record changes to the repository | `c2 commit`, or `c2 save` in one step |
| `git describe` | Give an object a human readable name based on an available ref | any: `c2 git describe` |
| `git diff` | Show changes between commits, commit and working tree, etc | `c2 diff` |
| `git fetch` | Download objects and refs from another repository | `c2 fetch` |
| `git format-patch` | Prepare patches for e-mail submission | `c2 patch create` |
| `git gc` | Cleanup unnecessary files and optimize the local repository | `c2 maintenance gc` |
| `git gitk` | The Git repository browser | `gitk`, a program of its own |
| `git grep` | Print lines matching a pattern | `c2 search content` |
| `git gui` | A portable graphical interface to Git | any: `c2 git gui` |
| `git history` | EXPERIMENTAL: Rewrite history | any: `c2 git history` |
| `git init` | Create an empty Git repository or reinitialize an existing one | `c2 git-init` |
| `git log` | Show commit logs | `c2 log`, `c2 commits history` |
| `git maintenance` | Run tasks to optimize Git repository data | `c2 maintenance gc`; any: `c2 git maintenance` |
| `git merge` | Join two or more development histories together | `c2 merge` |
| `git mv` | Move or rename a file, a directory, or a symlink | `c2 move` |
| `git notes` | Add or inspect object notes | `c2 note` |
| `git pull` | Fetch from and integrate with another repository or a local branch | `c2 pull` |
| `git push` | Update remote refs along with associated objects | `c2 push` |
| `git range-diff` | Compare two commit ranges (e.g. two versions of a branch) | any: `c2 git range-diff` |
| `git rebase` | Reapply commits on top of another base tip | `c2 rebase` |
| `git reset` | Set `HEAD` or the index to a known state | `c2 reset`, or `c2 undo` |
| `git restore` | Restore working tree files | `c2 restore`, `c2 unstage` |
| `git revert` | Revert some existing commits | `c2 revert` |
| `git rm` | Remove files from the working tree and from the index | `c2 remove` |
| `git scalar` | A tool for managing large Git repositories | `scalar`, a program of its own |
| `git shortlog` | Summarize `git log` output | `c2 contributors` |
| `git show` | Show various types of objects | `c2 show` |
| `git sparse-checkout` | Reduce your working tree to a subset of tracked files | any: `c2 git sparse-checkout` |
| `git stash` | Stash the changes in a dirty working directory away | `c2 stash` |
| `git status` | Show the working tree status | `c2 status` |
| `git submodule` | Initialize, update or inspect submodules | `c2 submodule` |
| `git switch` | Switch branches | `c2 switch` |
| `git tag` | Create, list, delete or verify tags | `c2 tag` |
| `git worktree` | Manage multiple working trees | `c2 worktree` |

### Ancillary Commands: Manipulators

| Git | What it does | In C2 |
|---|---|---|
| `git config` | Get and set repository or global options | `c2 git-config` |
| `git fast-export` | Git data exporter | any: `c2 git fast-export` |
| `git fast-import` | Backend for fast Git data importers | any: `c2 git fast-import` |
| `git filter-branch` | Rewrite branches | any: `c2 git filter-branch` |
| `git mergetool` | Run merge conflict resolution tools to resolve merge conflicts | `c2 merge conflicts` |
| `git pack-refs` | Pack heads and tags for efficient repository access | any: `c2 git pack-refs` |
| `git prune` | Prune all unreachable objects from the object database | `c2 maintenance prune` |
| `git reflog` | Manage reflog information | `c2 reflog` |
| `git refs` | Low-level access to refs | any: `c2 git refs` |
| `git remote` | Manage set of tracked repositories | `c2 remote` |
| `git repack` | Pack unpacked objects in a repository | any: `c2 git repack` |
| `git replace` | Create, list, delete refs to replace objects | any: `c2 git replace` |

### Ancillary Commands: Interrogators

| Git | What it does | In C2 |
|---|---|---|
| `git annotate` | Annotate file lines with commit information | `c2 blame` |
| `git blame` | Show what revision and author last modified each line of a file | `c2 blame` |
| `git bugreport` | Collect information for user to file a bug report | any: `c2 git bugreport` |
| `git count-objects` | Count unpacked number of objects and their disk consumption | `c2 maintenance repository-size` |
| `git diagnose` | Generate a zip archive of diagnostic information | any: `c2 git diagnose` |
| `git difftool` | Show changes using common diff tools | any: `c2 git difftool` |
| `git fsck` | Verifies the connectivity and validity of the objects in the database | `c2 maintenance fsck` |
| `git gitweb` | Git web interface (web frontend to Git repositories) | Not a command: a page for a web server |
| `git help` | Display help information about Git | `c2 help` |
| `git instaweb` | Instantly browse your working repository in gitweb | any: `c2 git instaweb` |
| `git merge-tree` | Perform merge without touching index or working tree | any: `c2 git merge-tree` |
| `git rerere` | Reuse recorded resolution of conflicted merges | any: `c2 git rerere` |
| `git show-branch` | Show branches and their commits | any: `c2 git show-branch` |
| `git verify-commit` | Check the GPG signature of commits | any: `c2 git verify-commit` |
| `git verify-tag` | Check the GPG signature of tags | any: `c2 git verify-tag` |
| `git version` | Display version information about Git | `c2 --version` (C2), `c2 git version` (Git) |
| `git whatchanged` | Show logs with differences each commit introduces | `c2 log --name-status` |

### Interacting with Others

| Git | What it does | In C2 |
|---|---|---|
| `git archimport` | Import a GNU Arch repository into Git | any: `c2 git archimport` |
| `git cvsexportcommit` | Export a single commit to a CVS checkout | any: `c2 git cvsexportcommit` |
| `git cvsimport` | Salvage your data out of another SCM people love to hate | any: `c2 git cvsimport` |
| `git cvsserver` | A CVS server emulator for Git | any: `c2 git cvsserver` |
| `git imap-send` | Send a collection of patches from stdin to an IMAP folder | any: `c2 git imap-send` |
| `git p4` | Import from and submit to Perforce repositories | any: `c2 git p4` |
| `git quiltimport` | Applies a quilt patchset onto the current branch | any: `c2 git quiltimport` |
| `git request-pull` | Generates a summary of pending changes | any: `c2 git request-pull` |
| `git send-email` | Send a collection of patches as emails | any: `c2 git send-email` |
| `git svn` | Bidirectional operation between a Subversion repository and Git | any: `c2 git svn` |

### Low-level Commands: Manipulators

| Git | What it does | In C2 |
|---|---|---|
| `git apply` | Apply a patch to files and/or to the index | `c2 patch apply` |
| `git checkout-index` | Copy files from the index to the working tree | any: `c2 git checkout-index` |
| `git commit-graph` | Write and verify Git commit-graph files | any: `c2 git commit-graph` |
| `git commit-tree` | Create a new commit object | any: `c2 git commit-tree` |
| `git hash-object` | Compute object ID and optionally create an object from a file | any: `c2 git hash-object` |
| `git index-pack` | Build pack index file for an existing packed archive | any: `c2 git index-pack` |
| `git merge-file` | Run a three-way file merge | any: `c2 git merge-file` |
| `git merge-index` | Run a merge for files needing merging | any: `c2 git merge-index` |
| `git mktag` | Creates a tag object with extra validation | any: `c2 git mktag` |
| `git mktree` | Build a tree-object from ls-tree formatted text | any: `c2 git mktree` |
| `git multi-pack-index` | Write and verify multi-pack-indexes | any: `c2 git multi-pack-index` |
| `git pack-objects` | Create a packed archive of objects | any: `c2 git pack-objects` |
| `git prune-packed` | Remove extra objects that are already in pack files | any: `c2 git prune-packed` |
| `git read-tree` | Reads tree information into the index | any: `c2 git read-tree` |
| `git replay` | EXPERIMENTAL: Replay commits on a new base, works with bare repos too | any: `c2 git replay` |
| `git symbolic-ref` | Read, modify and delete symbolic refs | any: `c2 git symbolic-ref` |
| `git unpack-objects` | Unpack objects from a packed archive | any: `c2 git unpack-objects` |
| `git update-index` | Register file contents in the working tree to the index | any: `c2 git update-index` |
| `git update-ref` | Update the object name stored in a ref safely | any: `c2 git update-ref` |
| `git write-tree` | Create a tree object from the current index | any: `c2 git write-tree` |

### Low-level Commands: Interrogators

| Git | What it does | In C2 |
|---|---|---|
| `git cat-file` | Provide contents or details of repository objects | any: `c2 git cat-file` |
| `git cherry` | Find commits yet to be applied to upstream | any: `c2 git cherry` |
| `git diff-files` | Compares files in the working tree and the index | any: `c2 git diff-files` |
| `git diff-index` | Compare a tree to the working tree or index | any: `c2 git diff-index` |
| `git diff-pairs` | Compare the content and mode of provided blob pairs | any: `c2 git diff-pairs` |
| `git diff-tree` | Compares the content and mode of blobs found via two tree objects | any: `c2 git diff-tree` |
| `git for-each-ref` | Output information on each ref | any: `c2 git for-each-ref` |
| `git for-each-repo` | Run a Git command on a list of repositories | any: `c2 git for-each-repo` |
| `git format-rev` | EXPERIMENTAL: Pretty format revisions on demand | any: `c2 git format-rev` |
| `git get-tar-commit-id` | Extract commit ID from an archive created using git-archive | any: `c2 git get-tar-commit-id` |
| `git last-modified` | EXPERIMENTAL: Show when files were last modified | any: `c2 git last-modified` |
| `git ls-files` | Show information about files in the index and the working tree | any: `c2 git ls-files` |
| `git ls-remote` | List references in a remote repository | `c2 remote health`; any: `c2 git ls-remote` |
| `git ls-tree` | List the contents of a tree object | any: `c2 git ls-tree` |
| `git merge-base` | Find as good common ancestors as possible for a merge | any: `c2 git merge-base` |
| `git name-rev` | Find symbolic names for given revs | any: `c2 git name-rev` |
| `git pack-redundant` | Find redundant pack files | any: `c2 git pack-redundant` |
| `git repo` | Retrieve information about the repository | any: `c2 git repo` |
| `git rev-list` | Lists commit objects in reverse chronological order | any: `c2 git rev-list` |
| `git rev-parse` | Pick out and massage parameters | any: `c2 git rev-parse` |
| `git show-index` | Show packed archive index | any: `c2 git show-index` |
| `git show-ref` | List references in a local repository | any: `c2 git show-ref` |
| `git unpack-file` | Creates a temporary file with a blob's contents | any: `c2 git unpack-file` |
| `git var` | Show a Git logical variable | any: `c2 git var` |
| `git verify-pack` | Validate packed Git archive files | any: `c2 git verify-pack` |

### Low-level Commands: Syncing Repositories

| Git | What it does | In C2 |
|---|---|---|
| `git daemon` | A really simple server for Git repositories | any: `c2 git daemon` |
| `git fetch-pack` | Receive missing objects from another repository | any: `c2 git fetch-pack` |
| `git http-backend` | Server side implementation of Git over HTTP | any: `c2 git http-backend` |
| `git send-pack` | Push objects over Git protocol to another repository | any: `c2 git send-pack` |
| `git update-server-info` | Update auxiliary info file to help dumb servers | any: `c2 git update-server-info` |

### Low-level Commands: Internal Helpers

| Git | What it does | In C2 |
|---|---|---|
| `git check-attr` | Display gitattributes information | any: `c2 git check-attr` |
| `git check-ignore` | Debug gitignore / exclude files | any: `c2 git check-ignore` |
| `git check-mailmap` | Show canonical names and email addresses of contacts | any: `c2 git check-mailmap` |
| `git check-ref-format` | Ensures that a reference name is well formed | any: `c2 git check-ref-format` |
| `git column` | Display data in columns | any: `c2 git column` |
| `git credential` | Retrieve and store user credentials | any: `c2 git credential` |
| `git credential-cache` | Helper to temporarily store passwords in memory | any: `c2 git credential-cache` |
| `git credential-store` | Helper to store credentials on disk | any: `c2 git credential-store` |
| `git fmt-merge-msg` | Produce a merge commit message | any: `c2 git fmt-merge-msg` |
| `git hook` | Run Git hooks | any: `c2 git hook` |
| `git interpret-trailers` | Add or parse metadata in commit messages | any: `c2 git interpret-trailers` |
| `git mailinfo` | Extracts patch and authorship from a single e-mail message | any: `c2 git mailinfo` |
| `git mailsplit` | Simple UNIX mbox splitter program | any: `c2 git mailsplit` |
| `git merge-one-file` | The standard helper program to use with git-merge-index | any: `c2 git merge-one-file` |
| `git patch-id` | Compute unique IDs for patches | any: `c2 git patch-id` |
| `git sh-i18n` | Git's i18n setup code for shell scripts | Not a command: a part for shell scripts |
| `git sh-setup` | Common Git shell script setup code | Not a command: a part for shell scripts |
| `git stripspace` | Remove unnecessary whitespace | any: `c2 git stripspace` |
| `git url-parse` | Parse and extract git URL components | any: `c2 git url-parse` |

## 4. Every option of the main commands

The options that `git <command> -h` prints, plus the usual ones of `git log` and
`git show`. `[no-]` means that Git also has the opposite, for example `--no-edit`.
Where the last column says `c2 git ...`, the option works through `c2 git`.

### git add

In C2: `c2 stage`. Git says: Add file contents to the index.

| Git option | What it does | In C2 |
|---|---|---|
| `-n, --[no-]dry-run` | dry run | `c2 --dry-run stage` |
| `-v, --[no-]verbose` | be verbose | `c2 git add -v` |
| `-i, --[no-]interactive` | interactive picking | `c2 stage` (guided) |
| `-p, --[no-]patch` | select hunks interactively | `c2 stage -p` |
| `--[no-]auto-advance` | auto advance to the next file when selecting hunks interactively | `c2 git add --auto-advance` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git add -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git add --inter-hunk-context` |
| `-e, --[no-]edit` | edit current diff and apply | `c2 git add -e` |
| `-f, --[no-]force` | allow adding otherwise ignored files | `c2 stage -f` |
| `-u, --[no-]update` | update tracked files | `c2 stage -u` |
| `--[no-]renormalize` | renormalize EOL of tracked files (implies -u) | `c2 git add --renormalize` |
| `--[no-]resolved` | add conflict-resolved tracked files | `c2 git add --resolved` |
| `-N, --[no-]intent-to-add` | record only the fact that the path will be added later | `c2 stage -N` |
| `-A, --[no-]all` | add changes from all tracked and untracked files | `c2 stage -A` |
| `--[no-]ignore-removal` | ignore paths removed in the working tree (same as --no-all) | `c2 git add --ignore-removal` |
| `--[no-]refresh` | don't add, only refresh the index | `c2 git add --refresh` |
| `--[no-]ignore-errors` | just skip files which cannot be added because of errors | `c2 git add --ignore-errors` |
| `--[no-]ignore-missing` | check if - even missing - files are ignored in dry run | `c2 git add --ignore-missing` |
| `--[no-]sparse` | allow updating entries outside of the sparse-checkout cone | `c2 git add --sparse` |
| `--[no-]chmod (+\|-)x` | override the executable bit of the listed files | `c2 git add --chmod` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git add --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git add --pathspec-file-nul` |

### git commit

In C2: `c2 commit`. Git says: Record changes to the repository.

| Git option | What it does | In C2 |
|---|---|---|
| `--no-edit` | keep the message (with --amend) | `c2 amend --no-edit` |
| `-q, --[no-]quiet` | suppress summary after successful commit | `c2 git commit -q` |
| `-v, --[no-]verbose` | show diff in commit message template | `c2 git commit -v` |
| `-F, --[no-]file <file>` | read message from file | `c2 commit -F` |
| `--[no-]author <author>` | override author for commit | `c2 commit --author` |
| `--[no-]date <date>` | override date for commit | `c2 commit --date` |
| `-m, --[no-]message <message>` | commit message | `c2 commit -m` |
| `-c, --[no-]reedit-message <commit>` | reuse and edit message from specified commit | `c2 git commit -c` |
| `-C, --[no-]reuse-message <commit>` | reuse message from specified commit | `c2 git commit -C` |
| `--[no-]fixup [(amend\|reword):]commit` | use autosquash formatted message to fixup or amend/reword specified commit | `c2 commit --fixup` |
| `--[no-]squash <commit>` | use autosquash formatted message to squash specified commit | `c2 git commit --squash` |
| `--[no-]reset-author` | the commit is authored by me now (used with -C/-c/--amend) | `c2 amend --reset-author` |
| `--[no-]trailer <trailer>` | add custom trailer(s) | `c2 git commit --trailer` |
| `-s, --[no-]signoff` | add a Signed-off-by trailer | `c2 commit -s` |
| `-t, --[no-]template <file>` | use specified template file | `c2 git commit -t` |
| `-e, --[no-]edit` | force edit of commit | `c2 git commit -e` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git commit --cleanup` |
| `--[no-]status` | include status in commit message template | `c2 git commit --status` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG sign commit | `c2 commit -S` |
| `-a, --[no-]all` | commit all changed files | `c2 commit -a` (also takes new files) |
| `-i, --[no-]include` | add specified files to index for commit | `c2 git commit -i` |
| `--[no-]interactive` | interactively add files | `c2 stage` (guided), then `c2 commit` |
| `-p, --[no-]patch` | interactively add changes | `c2 stage --select`, then `c2 commit` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git commit -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git commit --inter-hunk-context` |
| `-o, --[no-]only` | commit only specified files | `c2 git commit -o` |
| `-n, --no-verify` | bypass pre-commit and commit-msg hooks | `c2 commit -n` |
| `--verify` | opposite of --no-verify | `c2 git commit --verify` |
| `--[no-]dry-run` | show what would be committed | `c2 --dry-run commit` |
| `--[no-]short` | show status concisely | `c2 status --short` |
| `--[no-]branch` | show branch information | `c2 git commit --branch` |
| `--[no-]ahead-behind` | compute full ahead/behind values | `c2 git commit --ahead-behind` |
| `--[no-]porcelain` | machine-readable output | `c2 status --json` |
| `--[no-]long` | show status in long format (default) | `c2 status --long` |
| `-z, --[no-]null` | terminate entries with NUL | `c2 git commit -z` |
| `--[no-]amend` | amend previous commit | `c2 commit --amend` |
| `--no-post-rewrite` | bypass post-rewrite hook | `c2 git commit --no-post-rewrite` |
| `--post-rewrite` | opposite of --no-post-rewrite | `c2 git commit --post-rewrite` |
| `-u, --[no-]untracked-files[=<mode>]` | show untracked files, optional modes: all, normal, no. (Default: all) | `c2 git commit -u` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git commit --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git commit --pathspec-file-nul` |

### git status

In C2: `c2 status`. Git says: Show the working tree status.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be verbose | `c2 diff --staged` |
| `-s, --[no-]short` | show status concisely | `c2 status -s` |
| `-b, --[no-]branch` | show branch information | `c2 status` (always shown) |
| `--[no-]show-stash` | show stash information | `c2 stash list` |
| `--[no-]ahead-behind` | compute full ahead/behind values | `c2 status` (always shown) |
| `--[no-]porcelain[=<version>]` | machine-readable output | `c2 status --json` |
| `--[no-]long` | show status in long format (default) | `c2 status --long` |
| `-z, --[no-]null` | terminate entries with NUL | `c2 git status -z` |
| `-u, --[no-]untracked-files[=<mode>]` | show untracked files, optional modes: all, normal, no. (Default: all) | `c2 git status -u` |
| `--[no-]ignored[=<mode>]` | show ignored files, optional modes: traditional, matching, no. (Default: traditional) | `c2 git status --ignored` |
| `--[no-]ignore-submodules[=<when>]` | ignore changes to submodules, optional when: all, dirty, untracked. (Default: all) | `c2 git status --ignore-submodules` |
| `--[no-]column[=<style>]` | list untracked files in columns | `c2 git status --column` |
| `--no-renames` | do not detect renames | `c2 git status --no-renames` |
| `--renames` | opposite of --no-renames | `c2 git status --renames` |
| `-M, --find-renames[=<n>]` | detect renames, optionally set similarity index | `c2 git status -M` |

### git diff

In C2: `c2 diff`. Git says: Show changes between commits, commit and working tree, etc.

| Git option | What it does | In C2 |
|---|---|---|
| `--cached, --staged` | what is prepared for the next commit | `c2 diff --cached` |
| `-w, --ignore-all-space` | ignore changes in spaces | `c2 diff -w` |
| `--word-diff` | mark changed words instead of lines | `c2 diff --word-diff` |
| `-z` | output diff-raw with lines terminated with NUL. | `c2 git diff -z` |
| `-p` | output patch format. | `c2 diff` (the default) |
| `-u` | synonym for -p. | `c2 diff` (the default) |
| `--patch-with-raw` | output both a patch and the diff-raw format. | `c2 git diff --patch-with-raw` |
| `--stat` | show diffstat instead of patch. | `c2 diff --stat` |
| `--numstat` | show numeric diffstat instead of patch. | `c2 git diff --numstat` |
| `--patch-with-stat` | output a patch and prepend its diffstat. | `c2 git diff --patch-with-stat` |
| `--name-only` | show only names of changed files. | `c2 diff --name-only` |
| `--name-status` | show names and status of changed files. | `c2 diff --name-status` |
| `--full-index` | show full object name on index lines. | `c2 git diff --full-index` |
| `--abbrev=<n>` | abbreviate object names in diff-tree header and diff-raw. | `c2 git diff --abbrev` |
| `-R` | swap input file pairs. | `c2 git diff -R` |
| `-B` | detect complete rewrites. | `c2 git diff -B` |
| `-M` | detect renames. | `c2 git diff -M` |
| `-C` | detect copies. | `c2 git diff -C` |
| `--find-copies-harder` | try unchanged files as candidate for copy detection. | `c2 git diff --find-copies-harder` |
| `-l<n>` | limit rename attempts up to &lt;n> paths. | `c2 git diff -l` |
| `-O<file>` | reorder diffs according to the &lt;file>. | `c2 git diff -O` |
| `-S<string>` | find filepair whose only one side contains the string. | `c2 search code TEXT` |
| `--pickaxe-all` | show all files diff when -S is used and hit is found. | `c2 git diff --pickaxe-all` |
| `-a` | --text    treat all files as text. | `c2 git diff -a` |

### git log

In C2: `c2 log`. Git says: Show commit logs.

| Git option | What it does | In C2 |
|---|---|---|
| `-10, -n 10, --max-count=10` | only the last 10 commits | `c2 log -10` |
| `--oneline` | the ID and the message on one line | `c2 log --oneline` |
| `--graph` | draw the branch lines | `c2 log --graph` |
| `--stat` | list the changed files | `c2 log --stat` |
| `-p, --patch` | show the changes line by line | `c2 log -p` |
| `--name-only` | only the names of the changed files | `c2 log --name-only` |
| `--name-status` | names with A, M or D | `c2 log --name-status` |
| `--author=<name>` | only commits by this person | `c2 log --author` |
| `--grep=<text>` | only commits with this text in the message | `c2 log --grep` |
| `--since=<date>, --after=<date>` | only commits after this date | `c2 log --since` |
| `--until=<date>, --before=<date>` | only commits before this date | `c2 log --until` |
| `--all` | every branch | `c2 log --all` |
| `--merges` | only merge commits | `c2 log --merges` |
| `--no-merges` | no merge commits | `c2 log --no-merges` |
| `--reverse` | oldest first | `c2 log --reverse` |
| `--follow` | follow a file that was renamed | `c2 log --follow` |
| `-S<text>` | commits that added or removed this text | `c2 search code TEXT` |
| `--first-parent` | only the main line of merges | `c2 git log --first-parent` |
| `--format=<format>, --pretty=<format>` | your own layout | `c2 git log --format` |
| `--decorate` | show branch and tag names | `c2 git log --decorate` |
| `-q, --[no-]quiet` | suppress diff output | `c2 git log -q` |
| `--[no-]source` | show source | `c2 git log --source` |
| `--[no-]use-mailmap` | use mail map file | `c2 git log --use-mailmap` |
| `--[no-]mailmap` | alias of --use-mailmap | `c2 git log --mailmap` |
| `--clear-decorations` | clear all previously-defined decoration filters | `c2 git log --clear-decorations` |
| `--[no-]decorate-refs <pattern>` | only decorate refs that match &lt;pattern> | `c2 git log --decorate-refs` |
| `--[no-]decorate-refs-exclude <pattern>` | do not decorate refs that match &lt;pattern> | `c2 git log --decorate-refs-exclude` |
| `--[no-]decorate[=...]` | decorate options | `c2 git log --decorate` |
| `-L <range:file>` | trace the evolution of line range &lt;start>,&lt;end> or function :&lt;funcname> in &lt;file> | `c2 git log -L` |

### git show

In C2: `c2 show`. Git says: Show various types of objects.

| Git option | What it does | In C2 |
|---|---|---|
| `--stat` | list the changed files | `c2 show --stat` |
| `--name-only` | only the names of the changed files | `c2 show --name-only` |
| `--name-status` | names with A, M or D | `c2 show --name-status` |
| `--format=<format>` | your own layout | `c2 git show --format` |
| `-q, --[no-]quiet` | suppress diff output | `c2 git show -q` |
| `--[no-]source` | show source | `c2 git show --source` |
| `--[no-]use-mailmap` | use mail map file | `c2 git show --use-mailmap` |
| `--[no-]mailmap` | alias of --use-mailmap | `c2 git show --mailmap` |
| `--clear-decorations` | clear all previously-defined decoration filters | `c2 git show --clear-decorations` |
| `--[no-]decorate-refs <pattern>` | only decorate refs that match &lt;pattern> | `c2 git show --decorate-refs` |
| `--[no-]decorate-refs-exclude <pattern>` | do not decorate refs that match &lt;pattern> | `c2 git show --decorate-refs-exclude` |
| `--[no-]decorate[=...]` | decorate options | `c2 git show --decorate` |
| `-L <range:file>` | trace the evolution of line range &lt;start>,&lt;end> or function :&lt;funcname> in &lt;file> | `c2 git show -L` |

### git branch

In C2: `c2 branch`. Git says: List, create, or delete branches.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | show hash and subject, give twice for upstream branch | `c2 branch -v` |
| `-q, --[no-]quiet` | suppress informational messages | `c2 git branch -q` |
| `-t, --[no-]track[=(direct\|inherit)]` | set branch tracking configuration | `c2 git branch -t` |
| `-u, --[no-]set-upstream-to <upstream>` | change the upstream info | `c2 branch -u` |
| `--[no-]unset-upstream` | unset the upstream info | `c2 branch --unset-upstream` |
| `--[no-]color[=<when>]` | use colored output | `c2 git branch --color` |
| `-r, --remotes` | act on remote-tracking branches | `c2 branch -r` |
| `--contains <commit>` | print only branches that contain the commit | `c2 branch --contains` |
| `--no-contains <commit>` | print only branches that don't contain the commit | `c2 git branch --no-contains` |
| `--[no-]abbrev[=<n>]` | use &lt;n> digits to display object names | `c2 git branch --abbrev` |
| `-a, --all` | list both remote-tracking and local branches | `c2 branch -a` |
| `-d, --[no-]delete` | delete fully merged branch | `c2 branch -d` |
| `-D` | delete branch (even if not merged) | `c2 branch -D` |
| `-m, --[no-]move` | move/rename a branch and its reflog | `c2 branch -m` |
| `-M` | move/rename a branch, even if target exists | `c2 git branch -M` |
| `--[no-]omit-empty` | do not output a newline after empty formatted refs | `c2 git branch --omit-empty` |
| `-c, --[no-]copy` | copy a branch and its reflog | `c2 git branch -c` |
| `-C` | copy a branch, even if target exists | `c2 git branch -C` (asks first) |
| `-l, --[no-]list` | list branch names | `c2 branch -l` |
| `--[no-]show-current` | show current branch name | `c2 branch --show-current` |
| `--[no-]create-reflog` | create the branch's reflog | `c2 git branch --create-reflog` |
| `--[no-]edit-description` | edit the description for the branch | `c2 git branch --edit-description` |
| `--delete-merged <pattern>` | delete merged branches whose upstream matches &lt;pattern> (repeatable) | `c2 git branch --delete-merged` |
| `--[no-]dry-run` | with --delete-merged, only print which branches would be deleted | `c2 --dry-run branch` |
| `-f, --[no-]force` | force creation, move/rename, deletion | `c2 git branch -f` (asks first) |
| `--merged <commit>` | print only branches that are merged | `c2 branch --merged` |
| `--no-merged <commit>` | print only branches that are not merged | `c2 branch --no-merged` |
| `--forked <branch>` | print only branches whose upstream matches &lt;branch> (repeatable) | `c2 git branch --forked` |
| `--[no-]column[=<style>]` | list branches in columns | `c2 git branch --column` |
| `--[no-]sort <key>` | field name to sort on | `c2 git branch --sort` |
| `--[no-]points-at <object>` | print only branches of the object | `c2 git branch --points-at` |
| `-i, --[no-]ignore-case` | sorting and filtering are case insensitive | `c2 git branch -i` |
| `--[no-]recurse-submodules` | recurse through submodules | `c2 git branch --recurse-submodules` |
| `--[no-]format <format>` | format to use for the output | `c2 git branch --format` |

### git switch

In C2: `c2 switch`. Git says: Switch branches.

| Git option | What it does | In C2 |
|---|---|---|
| `-c, --[no-]create <branch>` | create and switch to a new branch | `c2 switch -c` |
| `-C, --[no-]force-create <branch>` | create/reset and switch to a branch | `c2 git switch -C` (asks first) |
| `--[no-]guess` | second guess 'git switch &lt;no-such-branch>' | `c2 git switch --guess` |
| `--[no-]discard-changes` | throw away local modifications | `c2 restore --all`, then `c2 switch` |
| `-q, --[no-]quiet` | suppress progress reporting | `c2 git switch -q` |
| `--[no-]recurse-submodules[=<checkout>]` | control recursive updating of submodules | `c2 git switch --recurse-submodules` |
| `--[no-]progress` | force progress reporting | `c2 git switch --progress` |
| `-m, --[no-]merge` | perform a 3-way merge with the new branch | `c2 git switch -m` |
| `--[no-]conflict <style>` | conflict style (merge, diff3, or zdiff3) | `c2 git switch --conflict` |
| `-d, --[no-]detach` | detach HEAD at named commit | `c2 switch -d` |
| `-t, --[no-]track[=(direct\|inherit)]` | set branch tracking configuration | `c2 git switch -t` |
| `-f, --[no-]force` | force checkout (throw away local modifications) | `c2 git switch -f` |
| `--[no-]orphan <new-branch>` | new unborn branch | `c2 git switch --orphan` |
| `--[no-]overwrite-ignore` | update ignored files (default) | `c2 git switch --overwrite-ignore` |
| `--[no-]ignore-other-worktrees` | do not check if another worktree is using this branch | `c2 git switch --ignore-other-worktrees` |

### git checkout

In C2: `c2 switch`. Git says: Switch branches or restore working tree files.

| Git option | What it does | In C2 |
|---|---|---|
| `-b <branch>` | create and checkout a new branch | `c2 switch -c` |
| `-B <branch>` | create/reset and checkout a branch | `c2 git checkout -B` (asks first) |
| `-l` | create reflog for new branch | `c2 git checkout -l` |
| `--[no-]guess` | second guess 'git checkout &lt;no-such-branch>' (default) | `c2 git checkout --guess` |
| `--[no-]overlay` | use overlay mode (default) | `c2 git checkout --overlay` |
| `--[no-]auto-advance` | auto advance to the next file when selecting hunks interactively | `c2 git checkout --auto-advance` |
| `-q, --[no-]quiet` | suppress progress reporting | `c2 git checkout -q` |
| `--[no-]recurse-submodules[=<checkout>]` | control recursive updating of submodules | `c2 git checkout --recurse-submodules` |
| `--[no-]progress` | force progress reporting | `c2 git checkout --progress` |
| `-m, --[no-]merge` | perform a 3-way merge with the new branch | `c2 git checkout -m` |
| `--[no-]conflict <style>` | conflict style (merge, diff3, or zdiff3) | `c2 git checkout --conflict` |
| `-d, --[no-]detach` | detach HEAD at named commit | `c2 switch --detach` |
| `-t, --[no-]track[=(direct\|inherit)]` | set branch tracking configuration | `c2 git checkout -t` |
| `-f, --[no-]force` | force checkout (throw away local modifications) | `c2 git checkout -f` (asks first) |
| `--[no-]orphan <new-branch>` | new unborn branch | `c2 git checkout --orphan` |
| `--[no-]overwrite-ignore` | update ignored files (default) | `c2 git checkout --overwrite-ignore` |
| `--[no-]ignore-other-worktrees` | do not check if another worktree is using this branch | `c2 git checkout --ignore-other-worktrees` |
| `-2, --ours` | checkout our version for unmerged files | `c2 git checkout -2` |
| `-3, --theirs` | checkout their version for unmerged files | `c2 git checkout -3` |
| `-p, --[no-]patch` | select hunks interactively | `c2 restore --patch` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git checkout -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git checkout --inter-hunk-context` |
| `--[no-]ignore-skip-worktree-bits` | do not limit pathspecs to sparse entries only | `c2 git checkout --ignore-skip-worktree-bits` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git checkout --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git checkout --pathspec-file-nul` |

### git restore

In C2: `c2 restore`. Git says: Restore working tree files.

| Git option | What it does | In C2 |
|---|---|---|
| `-s, --[no-]source <tree-ish>` | which tree-ish to checkout from | `c2 restore -s` |
| `-S, --[no-]staged` | restore the index | `c2 restore -S` |
| `-W, --[no-]worktree` | restore the working tree (default) | `c2 restore` (the default) |
| `--[no-]ignore-unmerged` | ignore unmerged entries | `c2 git restore --ignore-unmerged` |
| `--[no-]overlay` | use overlay mode | `c2 git restore --overlay` |
| `-q, --[no-]quiet` | suppress progress reporting | `c2 git restore -q` |
| `--[no-]recurse-submodules[=<checkout>]` | control recursive updating of submodules | `c2 git restore --recurse-submodules` |
| `--[no-]progress` | force progress reporting | `c2 git restore --progress` |
| `-m, --[no-]merge` | perform a 3-way merge with the new branch | `c2 git restore -m` |
| `--[no-]conflict <style>` | conflict style (merge, diff3, or zdiff3) | `c2 git restore --conflict` |
| `-2, --ours` | checkout our version for unmerged files | `c2 git restore -2` |
| `-3, --theirs` | checkout their version for unmerged files | `c2 git restore -3` |
| `-p, --[no-]patch` | select hunks interactively | `c2 restore -p` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git restore -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git restore --inter-hunk-context` |
| `--[no-]ignore-skip-worktree-bits` | do not limit pathspecs to sparse entries only | `c2 git restore --ignore-skip-worktree-bits` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git restore --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git restore --pathspec-file-nul` |

### git merge

In C2: `c2 merge`. Git says: Join two or more development histories together.

| Git option | What it does | In C2 |
|---|---|---|
| `--no-ff` | always make a merge commit | `c2 merge --no-ff` |
| `-n` | do not show a diffstat at the end of the merge | `c2 git merge -n` |
| `--[no-]stat` | show a diffstat at the end of the merge | `c2 git merge --stat` |
| `--[no-]summary` | (synonym to --stat) | `c2 git merge --summary` |
| `--[no-]compact-summary` | show a compact-summary at the end of the merge | `c2 git merge --compact-summary` |
| `--[no-]log[=<n>]` | add (at most &lt;n>) entries from shortlog to merge commit message | `c2 git merge --log` |
| `--[no-]squash` | create a single commit instead of doing a merge | `c2 merge --squash` |
| `--[no-]commit` | perform a commit if the merge succeeds (default) | `c2 merge` (the default) |
| `-e, --[no-]edit` | edit message before committing | `c2 git merge -e` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git merge --cleanup` |
| `--[no-]ff` | allow fast-forward (default) | `c2 merge` (the default) |
| `--ff-only` | abort if fast-forward is not possible | `c2 merge --ff-only` |
| `--[no-]rerere-autoupdate` | update the index with reused conflict resolution if possible | `c2 git merge --rerere-autoupdate` |
| `--[no-]verify-signatures` | verify that the named commit has a valid GPG signature | `c2 git merge --verify-signatures` |
| `-s, --[no-]strategy <strategy>` | merge strategy to use | `c2 git merge -s` |
| `-X, --[no-]strategy-option <option=value>` | option for selected merge strategy | `c2 git merge -X` |
| `-m, --[no-]message <message>` | merge commit message (for a non-fast-forward merge) | `c2 merge -m` |
| `-F, --file <path>` | read message from file | `c2 git merge -F` |
| `--[no-]into-name <name>` | use &lt;name> instead of the real target | `c2 git merge --into-name` |
| `-v, --[no-]verbose` | be more verbose | `c2 git merge -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git merge -q` |
| `--[no-]abort` | abort the current in-progress merge | `c2 merge --abort` |
| `--[no-]quit` | --abort but leave index and working tree alone | `c2 git merge --quit` |
| `--[no-]continue` | continue the current in-progress merge | `c2 merge --continue` |
| `--[no-]allow-unrelated-histories` | allow merging unrelated histories | `c2 merge --allow-unrelated-histories` |
| `--[no-]progress` | force progress reporting | `c2 git merge --progress` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG sign commit | `c2 git merge -S` |
| `--[no-]autostash` | automatically stash/stash pop before and after | `c2 git merge --autostash` |
| `--[no-]overwrite-ignore` | update ignored files (default) | `c2 git merge --overwrite-ignore` |
| `--[no-]signoff` | add a Signed-off-by trailer | `c2 git merge --signoff` |
| `--no-verify` | bypass pre-merge-commit and commit-msg hooks | `c2 git merge --no-verify` |
| `--verify` | opposite of --no-verify | `c2 git merge --verify` |

### git rebase

In C2: `c2 rebase`. Git says: Reapply commits on top of another base tip.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]onto <revision>` | rebase onto given branch instead of upstream | `c2 rebase --onto` |
| `--[no-]keep-base` | use the merge-base of upstream and branch as the current base | `c2 git rebase --keep-base` |
| `--no-verify` | allow pre-rebase hook to run | `c2 git rebase --no-verify` |
| `--verify` | opposite of --no-verify | `c2 git rebase --verify` |
| `-q, --[no-]quiet` | be quiet. implies --no-stat | `c2 git rebase -q` |
| `-v, --[no-]verbose` | display a diffstat of what changed upstream | `c2 git rebase -v` |
| `-n, --no-stat` | do not show diffstat of what changed upstream | `c2 git rebase -n` |
| `--stat` | opposite of --no-stat | `c2 git rebase --stat` |
| `--[no-]trailer <trailer>` | add custom trailer(s) | `c2 git rebase --trailer` |
| `--[no-]signoff` | add a Signed-off-by trailer to each commit | `c2 git rebase --signoff` |
| `--[no-]committer-date-is-author-date` | make committer date match author date | `c2 git rebase --committer-date-is-author-date` |
| `--[no-]reset-author-date` | ignore author date and use current date | `c2 git rebase --reset-author-date` |
| `-C <n>` | passed to 'git apply' | `c2 git rebase -C` |
| `--[no-]ignore-whitespace` | ignore changes in whitespace | `c2 git rebase --ignore-whitespace` |
| `--[no-]whitespace <action>` | passed to 'git apply' | `c2 git rebase --whitespace` |
| `-f, --[no-]force-rebase` | cherry-pick all commits, even if unchanged | `c2 git rebase -f` |
| `--no-ff` | cherry-pick all commits, even if unchanged | `c2 git rebase --no-ff` |
| `--ff` | opposite of --no-ff | `c2 git rebase --ff` |
| `--continue` | continue | `c2 rebase --continue` |
| `--skip` | skip current patch and continue | `c2 rebase --skip` |
| `--abort` | abort and check out the original branch | `c2 rebase --abort` |
| `--quit` | abort but keep HEAD where it is | `c2 git rebase --quit` |
| `--edit-todo` | edit the todo list during an interactive rebase | `c2 git rebase --edit-todo` |
| `--show-current-patch` | show the patch file being applied or merged | `c2 git rebase --show-current-patch` |
| `--apply` | use apply strategies to rebase | `c2 git rebase --apply` |
| `-m, --merge` | use merging strategies to rebase | `c2 git rebase -m` |
| `-i, --interactive` | let the user edit the list of commits to rebase | `c2 rebase -i` |
| `--[no-]rerere-autoupdate` | update the index with reused conflict resolution if possible | `c2 git rebase --rerere-autoupdate` |
| `--empty (drop\|keep\|stop)` | how to handle commits that become empty | `c2 git rebase --empty` |
| `--[no-]autosquash` | move commits that begin with squash!/fixup! under -i | `c2 rebase -i --autosquash` |
| `--[no-]update-refs` | update branches that point to commits that are being rebased | `c2 git rebase --update-refs` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG-sign commits | `c2 git rebase -S` |
| `--[no-]autostash` | automatically stash/stash pop before and after | `c2 rebase --autostash` |
| `-x, --[no-]exec <exec>` | add exec lines after each commit of the editable list | `c2 git rebase -x` |
| `-r, --[no-]rebase-merges[=<mode>]` | try to rebase merges instead of skipping them | `c2 git rebase -r` |
| `--[no-]fork-point` | use 'merge-base --fork-point' to refine upstream | `c2 git rebase --fork-point` |
| `-s, --[no-]strategy <strategy>` | use the given merge strategy | `c2 git rebase -s` |
| `-X, --[no-]strategy-option <option>` | pass the argument through to the merge strategy | `c2 git rebase -X` |
| `--[no-]root` | rebase all reachable commits up to the root(s) | `c2 git rebase --root` |
| `--[no-]reschedule-failed-exec` | automatically re-schedule any `exec` that fails | `c2 git rebase --reschedule-failed-exec` |
| `--[no-]reapply-cherry-picks` | apply all changes, even those already present upstream | `c2 git rebase --reapply-cherry-picks` |

### git reset

In C2: `c2 reset`. Git says: Set `HEAD` or the index to a known state.

| Git option | What it does | In C2 |
|---|---|---|
| `-q, --[no-]quiet` | be quiet, only report errors | `c2 git reset -q` |
| `--no-refresh` | skip refreshing the index after reset | `c2 git reset --no-refresh` |
| `--refresh` | opposite of --no-refresh | `c2 git reset --refresh` |
| `--mixed` | reset HEAD and index | `c2 reset --mixed` |
| `--soft` | reset only HEAD | `c2 reset --soft` |
| `--hard` | reset HEAD, index and working tree | `c2 reset --hard` |
| `--merge` | reset HEAD, index and working tree | `c2 git reset --merge` |
| `--keep` | reset HEAD but keep local changes | `c2 reset --keep` |
| `--[no-]recurse-submodules[=<reset>]` | control recursive updating of submodules | `c2 git reset --recurse-submodules` |
| `-p, --[no-]patch` | select hunks interactively | `c2 unstage --select` |
| `--[no-]auto-advance` | auto advance to the next file when selecting hunks interactively | `c2 git reset --auto-advance` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git reset -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git reset --inter-hunk-context` |
| `-N, --[no-]intent-to-add` | record only the fact that removed paths will be added later | `c2 git reset -N` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git reset --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git reset --pathspec-file-nul` |

### git revert

In C2: `c2 revert`. Git says: Revert some existing commits.

| Git option | What it does | In C2 |
|---|---|---|
| `--quit` | end revert or cherry-pick sequence | `c2 git revert --quit` |
| `--continue` | resume revert or cherry-pick sequence | `c2 revert --continue` |
| `--abort` | cancel revert or cherry-pick sequence | `c2 revert --abort` |
| `--skip` | skip current commit and continue | `c2 revert --skip` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git revert --cleanup` |
| `-n, --no-commit` | don't automatically commit | `c2 revert -n` |
| `--commit` | opposite of --no-commit | `c2 git revert --commit` |
| `-e, --[no-]edit` | edit the commit message | `c2 git revert -e` |
| `-s, --[no-]signoff` | add a Signed-off-by trailer | `c2 git revert -s` |
| `-m, --[no-]mainline <parent-number>` | select mainline parent | `c2 revert -m` |
| `--[no-]rerere-autoupdate` | update the index with reused conflict resolution if possible | `c2 git revert --rerere-autoupdate` |
| `--[no-]strategy <strategy>` | merge strategy | `c2 git revert --strategy` |
| `-X, --[no-]strategy-option <option>` | option for merge strategy | `c2 git revert -X` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG sign commit | `c2 git revert -S` |
| `--[no-]reference` | use the 'reference' format to refer to commits | `c2 git revert --reference` |

### git cherry-pick

In C2: `c2 cherry-pick`. Git says: Apply the changes introduced by some existing commits.

| Git option | What it does | In C2 |
|---|---|---|
| `--quit` | end revert or cherry-pick sequence | `c2 git cherry-pick --quit` |
| `--continue` | resume revert or cherry-pick sequence | `c2 cherry-pick --continue` |
| `--abort` | cancel revert or cherry-pick sequence | `c2 cherry-pick --abort` |
| `--skip` | skip current commit and continue | `c2 cherry-pick --skip` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git cherry-pick --cleanup` |
| `-n, --no-commit` | don't automatically commit | `c2 cherry-pick -n` |
| `--commit` | opposite of --no-commit | `c2 git cherry-pick --commit` |
| `-e, --[no-]edit` | edit the commit message | `c2 git cherry-pick -e` |
| `-s, --[no-]signoff` | add a Signed-off-by trailer | `c2 git cherry-pick -s` |
| `-m, --[no-]mainline <parent-number>` | select mainline parent | `c2 cherry-pick -m` |
| `--[no-]rerere-autoupdate` | update the index with reused conflict resolution if possible | `c2 git cherry-pick --rerere-autoupdate` |
| `--[no-]strategy <strategy>` | merge strategy | `c2 git cherry-pick --strategy` |
| `-X, --[no-]strategy-option <option>` | option for merge strategy | `c2 git cherry-pick -X` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG sign commit | `c2 git cherry-pick -S` |
| `-x` | append commit name | `c2 cherry-pick -x` |
| `--[no-]ff` | allow fast-forward | `c2 git cherry-pick --ff` |
| `--[no-]allow-empty` | preserve initially empty commits | `c2 git cherry-pick --allow-empty` |
| `--[no-]allow-empty-message` | allow commits with empty messages | `c2 git cherry-pick --allow-empty-message` |
| `--[no-]keep-redundant-commits` | deprecated: use --empty=keep instead | `c2 git cherry-pick --keep-redundant-commits` |
| `--empty (stop\|drop\|keep)` | how to handle commits that become empty | `c2 git cherry-pick --empty` |

### git stash

In C2: `c2 stash create`. Git says: Stash the changes in a dirty working directory away.

| Git option | What it does | In C2 |
|---|---|---|
| `-k, --[no-]keep-index` | keep index | `c2 stash create -k` |
| `-S, --[no-]staged` | stash staged changes only | `c2 git stash -S` |
| `-p, --[no-]patch` | stash in patch mode | `c2 git stash -p` |
| `--[no-]auto-advance` | auto advance to the next file when selecting hunks interactively | `c2 git stash --auto-advance` |
| `-U, --unified <n>` | generate diffs with &lt;n> lines context | `c2 git stash -U` |
| `--inter-hunk-context <n>` | show context between diff hunks up to the specified number of lines | `c2 git stash --inter-hunk-context` |
| `-q, --[no-]quiet` | quiet mode | `c2 git stash -q` |
| `-u, --[no-]include-untracked` | include untracked files in stash | `c2 stash create -u` |
| `-a, --[no-]all` | include ignore files | `c2 git stash -a` |
| `-m, --[no-]message <message>` | stash message | `c2 stash create -m` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git stash --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git stash --pathspec-file-nul` |

### git tag

In C2: `c2 tag`. Git says: Create, list, delete or verify tags.

| Git option | What it does | In C2 |
|---|---|---|
| `-l, --list` | list tag names | `c2 tag -l` |
| `-n[<n>]` | print &lt;n> lines of each tag message | `c2 git tag -n` |
| `-d, --delete` | delete tags | `c2 tag -d` |
| `-v, --verify` | verify tags | `c2 git tag -v` |
| `-a, --[no-]annotate` | annotated tag, needs a message | `c2 tag -a` |
| `-m, --message <message>` | tag message | `c2 tag -m` |
| `-F, --[no-]file <file>` | read message from file | `c2 git tag -F` |
| `--[no-]trailer <trailer>` | add custom trailer(s) | `c2 git tag --trailer` |
| `-e, --[no-]edit` | force edit of tag message | `c2 git tag -e` |
| `-s, --[no-]sign` | annotated and GPG-signed tag | `c2 tag -s` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git tag --cleanup` |
| `-u, --[no-]local-user <key-id>` | use another key to sign the tag | `c2 git tag -u` |
| `-f, --[no-]force` | replace the tag if exists | `c2 git tag -f` (asks first) |
| `--[no-]create-reflog` | create a reflog | `c2 git tag --create-reflog` |
| `--[no-]column[=<style>]` | show tag list in columns | `c2 git tag --column` |
| `--contains <commit>` | print only tags that contain the commit | `c2 tag --contains` |
| `--no-contains <commit>` | print only tags that don't contain the commit | `c2 git tag --no-contains` |
| `--merged <commit>` | print only tags that are merged | `c2 git tag --merged` |
| `--no-merged <commit>` | print only tags that are not merged | `c2 git tag --no-merged` |
| `--[no-]omit-empty` | do not output a newline after empty formatted refs | `c2 git tag --omit-empty` |
| `--[no-]sort <key>` | field name to sort on | `c2 git tag --sort` |
| `--[no-]points-at <object>` | print only tags of the object | `c2 git tag --points-at` |
| `--[no-]format <format>` | format to use for the output | `c2 git tag --format` |
| `--[no-]color[=<when>]` | respect format colors | `c2 git tag --color` |
| `-i, --[no-]ignore-case` | sorting and filtering are case insensitive | `c2 git tag -i` |

### git fetch

In C2: `c2 fetch`. Git says: Download objects and refs from another repository.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be more verbose | `c2 git fetch -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git fetch -q` |
| `--[no-]all` | fetch from all remotes | `c2 fetch --all` |
| `--[no-]set-upstream` | set upstream for git pull/fetch | `c2 branch upstream` |
| `-a, --[no-]append` | append to .git/FETCH\_HEAD instead of overwriting | `c2 git fetch -a` |
| `--[no-]atomic` | use atomic transaction to update references | `c2 git fetch --atomic` |
| `--[no-]upload-pack <path>` | path to upload pack on remote end | `c2 git fetch --upload-pack` |
| `-f, --[no-]force` | force overwrite of local reference | `c2 git fetch -f` (asks first) |
| `-m, --[no-]multiple` | fetch from multiple remotes | `c2 git fetch -m` |
| `-t, --[no-]tags` | fetch all tags and associated objects | `c2 fetch -t` |
| `-n` | do not fetch all tags (--no-tags) | `c2 git fetch -n` |
| `-j, --[no-]jobs <n>` | number of submodules fetched in parallel | `c2 git fetch -j` |
| `--[no-]prefetch` | modify the refspec to place all refs within refs/prefetch/ | `c2 git fetch --prefetch` |
| `-p, --[no-]prune` | prune remote-tracking branches no longer on remote | `c2 fetch -p` |
| `-P, --[no-]prune-tags` | prune local tags no longer on remote and clobber changed tags | `c2 git fetch -P` |
| `--[no-]recurse-submodules[=<on-demand>]` | control recursive fetching of submodules | `c2 git fetch --recurse-submodules` |
| `--[no-]dry-run` | dry run | `c2 --dry-run fetch` |
| `--[no-]porcelain` | machine-readable output | `c2 git fetch --porcelain` |
| `--[no-]write-fetch-head` | write fetched references to the FETCH\_HEAD file | `c2 git fetch --write-fetch-head` |
| `-k, --[no-]keep` | keep downloaded pack | `c2 git fetch -k` |
| `-u, --[no-]update-head-ok` | allow updating of HEAD ref | `c2 git fetch -u` |
| `--[no-]progress` | force progress reporting | `c2 git fetch --progress` |
| `--[no-]depth <depth>` | deepen history of shallow clone | `c2 fetch --depth` |
| `--[no-]shallow-since <time>` | deepen history of shallow repository based on time | `c2 git fetch --shallow-since` |
| `--[no-]shallow-exclude <ref>` | deepen history of shallow clone, excluding ref | `c2 git fetch --shallow-exclude` |
| `--[no-]deepen <n>` | deepen history of shallow clone | `c2 git fetch --deepen` |
| `--unshallow` | convert to a complete repository | `c2 fetch --unshallow` |
| `--refetch` | re-fetch without negotiating common commits | `c2 git fetch --refetch` |
| `--[no-]update-shallow` | accept refs that update .git/shallow | `c2 git fetch --update-shallow` |
| `--refmap <refmap>` | specify fetch refmap | `c2 git fetch --refmap` |
| `-o, --[no-]server-option <server-specific>` | option to transmit | `c2 git fetch -o` |
| `-4, --ipv4` | use IPv4 addresses only | `c2 git fetch -4` |
| `-6, --ipv6` | use IPv6 addresses only | `c2 git fetch -6` |
| `--[no-]negotiation-restrict <revision>` | report that we have only objects reachable from this object | `c2 git fetch --negotiation-restrict` |
| `--[no-]negotiation-tip <revision>` | alias of --negotiation-restrict | `c2 git fetch --negotiation-tip` |
| `--[no-]negotiation-include <revision>` | ensure this ref is always sent as a negotiation have | `c2 git fetch --negotiation-include` |
| `--[no-]negotiate-only` | do not fetch a packfile; instead, print ancestors of negotiation tips | `c2 git fetch --negotiate-only` |
| `--[no-]filter <args>` | object filtering | `c2 git fetch --filter` |
| `--[no-]auto-maintenance` | run 'maintenance --auto' after fetching | `c2 git fetch --auto-maintenance` |
| `--[no-]auto-gc` | run 'maintenance --auto' after fetching | `c2 git fetch --auto-gc` |
| `--[no-]show-forced-updates` | check for forced-updates on all updated branches | `c2 git fetch --show-forced-updates` |
| `--[no-]write-commit-graph` | write the commit-graph after fetching | `c2 git fetch --write-commit-graph` |
| `--[no-]stdin` | accept refspecs from stdin | `c2 git fetch --stdin` |

### git pull

In C2: `c2 pull`. Git says: Fetch from and integrate with another repository or a local branch.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be more verbose | `c2 git pull -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git pull -q` |
| `--[no-]progress` | force progress reporting | `c2 git pull --progress` |
| `--[no-]recurse-submodules[=<on-demand>]` | control for recursive fetching of submodules | `c2 git pull --recurse-submodules` |
| `-r, --[no-]rebase[=(false\|true\|merges\|interactive)]` | incorporate changes by rebasing rather than merging | `c2 pull -r` |
| `-n` | do not show a diffstat at the end of the merge | `c2 git pull -n` |
| `--[no-]stat` | show a diffstat at the end of the merge | `c2 git pull --stat` |
| `--[no-]compact-summary` | show a compact-summary at the end of the merge | `c2 git pull --compact-summary` |
| `--[no-]log[=<n>]` | add (at most &lt;n>) entries from shortlog to merge commit message | `c2 git pull --log` |
| `--[no-]signoff[=...]` | add a Signed-off-by trailer | `c2 git pull --signoff` |
| `--[no-]squash` | create a single commit instead of doing a merge | `c2 git pull --squash` |
| `--[no-]commit` | perform a commit if the merge succeeds (default) | `c2 git pull --commit` |
| `--[no-]edit` | edit message before committing | `c2 git pull --edit` |
| `--[no-]cleanup <mode>` | how to strip spaces and #comments from message | `c2 git pull --cleanup` |
| `--[no-]ff` | allow fast-forward | `c2 git pull --ff` |
| `--ff-only` | abort if fast-forward is not possible | `c2 pull --ff-only` |
| `--[no-]verify` | control use of pre-merge-commit and commit-msg hooks | `c2 git pull --verify` |
| `--[no-]verify-signatures` | verify that the named commit has a valid GPG signature | `c2 git pull --verify-signatures` |
| `--[no-]autostash` | automatically stash/stash pop before and after | `c2 pull --autostash` |
| `-s, --[no-]strategy <strategy>` | merge strategy to use | `c2 git pull -s` |
| `-X, --[no-]strategy-option <option=value>` | option for selected merge strategy | `c2 git pull -X` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG sign commit | `c2 git pull -S` |
| `--[no-]allow-unrelated-histories` | allow merging unrelated histories | `c2 git pull --allow-unrelated-histories` |
| `--[no-]all` | fetch from all remotes | `c2 git pull --all` |
| `-a, --[no-]append` | append to .git/FETCH\_HEAD instead of overwriting | `c2 git pull -a` |
| `--[no-]upload-pack <path>` | path to upload pack on remote end | `c2 git pull --upload-pack` |
| `-f, --[no-]force` | force overwrite of local branch | `c2 git pull -f` |
| `-t, --[no-]tags` | fetch all tags and associated objects | `c2 fetch --tags`, then `c2 pull` |
| `-p, --[no-]prune` | prune remote-tracking branches no longer on remote | `c2 fetch --prune`, then `c2 pull` |
| `-j, --[no-]jobs[=<n>]` | number of submodules pulled in parallel | `c2 git pull -j` |
| `--[no-]dry-run` | dry run | `c2 --dry-run pull` |
| `-k, --[no-]keep` | keep downloaded pack | `c2 git pull -k` |
| `--[no-]depth <depth>` | deepen history of shallow clone | `c2 fetch --depth N` |
| `--[no-]shallow-since <time>` | deepen history of shallow repository based on time | `c2 git pull --shallow-since` |
| `--[no-]shallow-exclude <ref>` | deepen history of shallow clone, excluding ref | `c2 git pull --shallow-exclude` |
| `--[no-]deepen <n>` | deepen history of shallow clone | `c2 git pull --deepen` |
| `--unshallow` | convert to a complete repository | `c2 fetch --unshallow` |
| `--[no-]update-shallow` | accept refs that update .git/shallow | `c2 git pull --update-shallow` |
| `--refmap <refmap>` | specify fetch refmap | `c2 git pull --refmap` |
| `-o, --[no-]server-option <server-specific>` | option to transmit | `c2 git pull -o` |
| `-4, --[no-]ipv4` | use IPv4 addresses only | `c2 git pull -4` |
| `-6, --[no-]ipv6` | use IPv6 addresses only | `c2 git pull -6` |
| `--[no-]negotiation-restrict <revision>` | report that we have only objects reachable from this object | `c2 git pull --negotiation-restrict` |
| `--[no-]negotiation-tip <revision>` | alias of --negotiation-restrict | `c2 git pull --negotiation-tip` |
| `--[no-]negotiation-include <revision>` | ensure this ref is always sent as a negotiation have | `c2 git pull --negotiation-include` |
| `--[no-]show-forced-updates` | check for forced-updates on all updated branches | `c2 git pull --show-forced-updates` |
| `--[no-]set-upstream` | set upstream for git pull/fetch | `c2 branch upstream` |

### git push

In C2: `c2 push`. Git says: Update remote refs along with associated objects.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be more verbose | `c2 git push -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git push -q` |
| `--[no-]repo <repository>` | repository | `c2 git push --repo` |
| `--[no-]all` | push all branches | `c2 push --all` |
| `--[no-]branches` | alias of --all | `c2 git push --branches` |
| `--[no-]mirror` | mirror all refs | `c2 git push --mirror` (asks first) |
| `-d, --[no-]delete` | delete refs | `c2 push -d` |
| `--[no-]tags` | push tags (can't be used with --all or --branches or --mirror) | `c2 push --tags` |
| `-n, --[no-]dry-run` | dry run | `c2 push -n` |
| `--[no-]porcelain` | machine-readable output | `c2 git push --porcelain` |
| `-f, --[no-]force` | force updates | `c2 push --force` (the safer --force-with-lease) |
| `--[no-]force-with-lease[=<refname>:<expect>]` | require old value of ref to be at this value | `c2 push --force-with-lease` |
| `--[no-]force-if-includes` | require remote updates to be integrated locally | `c2 git push --force-if-includes` |
| `--[no-]recurse-submodules (check\|on-demand\|no)` | control recursive pushing of submodules | `c2 git push --recurse-submodules` |
| `--[no-]thin` | use thin pack | `c2 git push --thin` |
| `--[no-]receive-pack <receive-pack>` | receive pack program | `c2 git push --receive-pack` |
| `--[no-]exec <receive-pack>` | receive pack program | `c2 git push --exec` |
| `-u, --[no-]set-upstream` | set upstream for git pull/status | `c2 push -u` |
| `--[no-]progress` | force progress reporting | `c2 git push --progress` |
| `--[no-]prune` | prune locally removed refs | `c2 git push --prune` (asks first) |
| `--no-verify` | bypass pre-push hook | `c2 push --no-verify` |
| `--verify` | opposite of --no-verify | `c2 git push --verify` |
| `--[no-]follow-tags` | push missing but relevant tags | `c2 push --follow-tags` |
| `--[no-]signed[=(yes\|no\|if-asked)]` | GPG sign the push | `c2 git push --signed` |
| `--[no-]atomic` | request atomic transaction on remote side | `c2 git push --atomic` |
| `-o, --[no-]push-option <server-specific>` | option to transmit | `c2 git push -o` |
| `-4, --ipv4` | use IPv4 addresses only | `c2 git push -4` |
| `-6, --ipv6` | use IPv6 addresses only | `c2 git push -6` |

### git clone

In C2: `c2 clone`. Git says: Clone a repository into a new directory.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be more verbose | `c2 git clone -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git clone -q` |
| `--[no-]progress` | force progress reporting | `c2 git clone --progress` |
| `--[no-]reject-shallow` | don't clone shallow repository | `c2 git clone --reject-shallow` |
| `-n, --no-checkout` | don't create a checkout | `c2 git clone -n` |
| `--checkout` | opposite of --no-checkout | `c2 git clone --checkout` |
| `--[no-]bare` | create a bare repository | `c2 git clone --bare` |
| `--[no-]mirror` | create a mirror repository (implies --bare) | `c2 git clone --mirror` |
| `-l, --[no-]local` | to clone from a local repository | `c2 git clone -l` |
| `--no-hardlinks` | don't use local hardlinks, always copy | `c2 git clone --no-hardlinks` |
| `--hardlinks` | opposite of --no-hardlinks | `c2 git clone --hardlinks` |
| `-s, --[no-]shared` | setup as shared repository | `c2 git clone -s` |
| `--[no-]recurse-submodules[=<pathspec>]` | initialize submodules in the clone | `c2 clone --recurse-submodules` |
| `--[no-]recursive[=<pathspec>]` | alias of --recurse-submodules | `c2 git clone --recursive` |
| `-j, --[no-]jobs <n>` | number of submodules cloned in parallel | `c2 git clone -j` |
| `--[no-]template <template-directory>` | directory from which templates will be used | `c2 git clone --template` |
| `--[no-]reference <repo>` | reference repository | `c2 git clone --reference` |
| `--[no-]reference-if-able <repo>` | reference repository | `c2 git clone --reference-if-able` |
| `--[no-]dissociate` | use --reference only while cloning | `c2 git clone --dissociate` |
| `-o, --[no-]origin <name>` | use &lt;name> instead of 'origin' to track upstream | `c2 git clone -o` |
| `-b, --[no-]branch <branch>` | checkout &lt;branch> instead of the remote's HEAD | `c2 clone -b` |
| `--[no-]revision <rev>` | clone single revision &lt;rev> and check out | `c2 git clone --revision` |
| `-u, --[no-]upload-pack <path>` | path to git-upload-pack on the remote | `c2 git clone -u` |
| `--[no-]depth <depth>` | create a shallow clone of that depth | `c2 clone --depth` |
| `--[no-]shallow-since <time>` | create a shallow clone since a specific time | `c2 git clone --shallow-since` |
| `--[no-]shallow-exclude <ref>` | deepen history of shallow clone, excluding ref | `c2 git clone --shallow-exclude` |
| `--[no-]single-branch` | clone only one branch, HEAD or --branch | `c2 clone --single-branch` |
| `--[no-]tags` | clone tags, and make later fetches not to follow them | `c2 git clone --tags` |
| `--[no-]shallow-submodules` | any cloned submodules will be shallow | `c2 git clone --shallow-submodules` |
| `--[no-]separate-git-dir <gitdir>` | separate git dir from working tree | `c2 git clone --separate-git-dir` |
| `--[no-]ref-format <format>` | specify the reference format to use | `c2 git clone --ref-format` |
| `-c, --[no-]config <key=value>` | set config inside the new repository | `c2 git clone -c` |
| `--[no-]server-option <server-specific>` | option to transmit | `c2 git clone --server-option` |
| `-4, --ipv4` | use IPv4 addresses only | `c2 git clone -4` |
| `-6, --ipv6` | use IPv6 addresses only | `c2 git clone -6` |
| `--[no-]filter <args>` | object filtering | `c2 git clone --filter` |
| `--[no-]also-filter-submodules` | apply partial clone filters to submodules | `c2 git clone --also-filter-submodules` |
| `--[no-]remote-submodules` | any cloned submodules will use their remote-tracking branch | `c2 git clone --remote-submodules` |
| `--[no-]sparse` | initialize sparse-checkout file to include only files at root | `c2 git clone --sparse` |
| `--[no-]bundle-uri <uri>` | a URI for downloading bundles before fetching from origin remote | `c2 git clone --bundle-uri` |

### git init

In C2: `c2 git-init`. Git says: Create an empty Git repository or reinitialize an existing one.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]template <template-directory>` | directory from which templates will be used | `c2 git init --template` |
| `--[no-]bare` | create a bare repository | `c2 git init --bare` |
| `--shared[=<permissions>]` | specify that the git repository is to be shared amongst several users | `c2 git init --shared` |
| `-q, --[no-]quiet` | be quiet | `c2 git init -q` |
| `--[no-]separate-git-dir <gitdir>` | separate git dir from working tree | `c2 git init --separate-git-dir` |
| `-b, --[no-]initial-branch <name>` | override the name of the initial branch | `c2 git-init -b` |
| `--[no-]object-format <hash>` | specify the hash algorithm to use | `c2 git init --object-format` |
| `--[no-]ref-format <format>` | specify the reference format to use | `c2 git init --ref-format` |

### git mv

In C2: `c2 move`. Git says: Move or rename a file, a directory, or a symlink.

| Git option | What it does | In C2 |
|---|---|---|
| `-v, --[no-]verbose` | be verbose | `c2 git mv -v` |
| `-n, --[no-]dry-run` | dry run | `c2 --dry-run move` |
| `-f, --[no-]force` | force move/rename even if target exists | `c2 move -f` |
| `-k` | skip move/rename errors | `c2 move -k` |
| `--[no-]sparse` | allow updating entries outside of the sparse-checkout cone | `c2 git mv --sparse` |

### git rm

In C2: `c2 remove`. Git says: Remove files from the working tree and from the index.

| Git option | What it does | In C2 |
|---|---|---|
| `-n, --[no-]dry-run` | dry run | `c2 --dry-run remove` |
| `-q, --[no-]quiet` | do not list removed files | `c2 git rm -q` |
| `--[no-]cached` | only remove from the index | `c2 remove --cached` |
| `-f, --[no-]force` | override the up-to-date check | `c2 remove -f` |
| `-r` | allow recursive removal | `c2 remove -r` |
| `--[no-]ignore-unmatch` | exit with a zero status even if nothing matched | `c2 git rm --ignore-unmatch` |
| `--[no-]sparse` | allow updating entries outside of the sparse-checkout cone | `c2 git rm --sparse` |
| `--[no-]pathspec-from-file <file>` | read pathspec from file | `c2 git rm --pathspec-from-file` |
| `--[no-]pathspec-file-nul` | with --pathspec-from-file, pathspec elements are separated with NUL character | `c2 git rm --pathspec-file-nul` |

### git clean

In C2: `c2 clean`. Git says: Remove untracked files from the working tree.

| Git option | What it does | In C2 |
|---|---|---|
| `-q, --[no-]quiet` | do not print names of files removed | `c2 git clean -q` |
| `-n, --[no-]dry-run` | dry run | `c2 clean -n` |
| `-f, --[no-]force` | force | `c2 clean -f` |
| `-i, --[no-]interactive` | interactive cleaning | `c2 clean` (shows the list and asks) |
| `-d` | remove whole directories | `c2 clean -d` |
| `-e, --exclude <pattern>` | add &lt;pattern> to ignore rules | `c2 clean -e` |
| `-x` | remove ignored files, too | `c2 clean -x` |
| `-X` | remove only ignored files | `c2 clean -X` |

### git blame

In C2: `c2 blame`. Git says: Show what revision and author last modified each line of a file.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]incremental` | show blame entries as we find them, incrementally | `c2 git blame --incremental` |
| `-b` | do not show object names of boundary commits (Default: off) | `c2 git blame -b` |
| `--[no-]root` | do not treat root commits as boundaries (Default: off) | `c2 git blame --root` |
| `--[no-]show-stats` | show work cost statistics | `c2 git blame --show-stats` |
| `--[no-]progress` | force progress reporting | `c2 git blame --progress` |
| `--[no-]score-debug` | show output score for blame entries | `c2 git blame --score-debug` |
| `-f, --[no-]show-name` | show original filename (Default: auto) | `c2 git blame -f` |
| `-n, --[no-]show-number` | show original linenumber (Default: off) | `c2 git blame -n` |
| `-p, --[no-]porcelain` | show in a format designed for machine consumption | `c2 git blame -p` |
| `--[no-]line-porcelain` | show porcelain format with per-line commit information | `c2 git blame --line-porcelain` |
| `-c` | use the same output mode as git-annotate (Default: off) | `c2 git blame -c` |
| `-t` | show raw timestamp (Default: off) | `c2 git blame -t` |
| `-l` | show long commit SHA1 (Default: off) | `c2 git blame -l` |
| `-s` | suppress author name and timestamp (Default: off) | `c2 git blame -s` |
| `-e, --[no-]show-email` | show author email instead of name (Default: off) | `c2 git blame -e` |
| `-w` | ignore whitespace differences | `c2 blame -w` |
| `--diff-algorithm <algorithm>` | choose a diff algorithm | `c2 git blame --diff-algorithm` |
| `--[no-]ignore-rev <rev>` | ignore &lt;rev> when blaming | `c2 git blame --ignore-rev` |
| `--[no-]ignore-revs-file <file>` | ignore revisions from &lt;file> | `c2 git blame --ignore-revs-file` |
| `--[no-]color-lines` | color redundant metadata from previous line differently | `c2 git blame --color-lines` |
| `--[no-]color-by-age` | color lines by age | `c2 git blame --color-by-age` |
| `-S <file>` | use revisions from &lt;file> instead of calling git-rev-list | `c2 git blame -S` |
| `--[no-]contents <file>` | use &lt;file>'s contents as the final image | `c2 git blame --contents` |
| `-C[<score>]` | find line copies within and across files | `c2 blame -C` |
| `-M[<score>]` | find line movements within and across files | `c2 git blame -M` |
| `-L <range>` | process only line range &lt;start>,&lt;end> or function :&lt;funcname> | `c2 blame -L` |
| `--[no-]abbrev[=<n>]` | use &lt;n> digits to display object names | `c2 git blame --abbrev` |

### git shortlog

In C2: `c2 contributors`. Git says: Summarize `git log` output.

| Git option | What it does | In C2 |
|---|---|---|
| `-c, --[no-]committer` | group by committer rather than author | `c2 git shortlog -c` |
| `-n, --[no-]numbered` | sort output according to the number of commits per author | `c2 contributors -n` |
| `-s, --[no-]summary` | suppress commit descriptions, only provides commit count | `c2 contributors -s` |
| `-e, --[no-]email` | show the email address of each author | `c2 contributors -e` |
| `-w[<w>[,<i1>[,<i2>]]]` | linewrap output | `c2 git shortlog -w` |
| `--[no-]group <field>` | group by field | `c2 git shortlog --group` |

### git notes

In C2: `c2 note`. Git says: Add or inspect object notes.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]ref <notes-ref>` | use notes from &lt;notes-ref> | `c2 git notes --ref` |

### git format-patch

In C2: `c2 patch create`. Git says: Prepare patches for e-mail submission.

| Git option | What it does | In C2 |
|---|---|---|
| `-3` | files for the last 3 commits | `c2 patch create -3` |
| `-n, --[no-]numbered` | use [PATCH n/m] even with a single patch | `c2 git format-patch -n` |
| `-N, --no-numbered` | use [PATCH] even with multiple patches | `c2 git format-patch -N` |
| `-s, --[no-]signoff` | add a Signed-off-by trailer | `c2 git format-patch -s` |
| `--[no-]stdout` | print patches to standard out | `c2 git format-patch --stdout` |
| `--[no-]cover-letter` | generate a cover letter | `c2 git format-patch --cover-letter` |
| `--[no-]commit-list-format <format-spec>` | format spec used for the commit list in the cover letter | `c2 git format-patch --commit-list-format` |
| `--[no-]numbered-files` | use simple number sequence for output file names | `c2 git format-patch --numbered-files` |
| `--[no-]suffix <sfx>` | use &lt;sfx> instead of '.patch' | `c2 git format-patch --suffix` |
| `--[no-]start-number <n>` | start numbering patches at &lt;n> instead of 1 | `c2 git format-patch --start-number` |
| `-v, --[no-]reroll-count <reroll-count>` | mark the series as Nth re-roll | `c2 git format-patch -v` |
| `--[no-]filename-max-length <n>` | max length of output filename | `c2 git format-patch --filename-max-length` |
| `--[no-]rfc[=<rfc>]` | add &lt;rfc> (default 'RFC') before 'PATCH' | `c2 git format-patch --rfc` |
| `--[no-]cover-from-description <cover-from-description-mode>` | generate parts of a cover letter based on a branch's description | `c2 git format-patch --cover-from-description` |
| `--[no-]description-file <file>` | use branch description from file | `c2 git format-patch --description-file` |
| `--subject-prefix <prefix>` | use [&lt;prefix>] instead of [PATCH] | `c2 git format-patch --subject-prefix` |
| `-o, --output-directory <dir>` | store resulting files in &lt;dir> | `c2 patch create -o` |
| `-k, --keep-subject` | don't strip/add [PATCH] | `c2 git format-patch -k` |
| `--no-binary` | don't output binary diffs | `c2 git format-patch --no-binary` |
| `--binary` | opposite of --no-binary | `c2 git format-patch --binary` |
| `--[no-]zero-commit` | output all-zero hash in From header | `c2 git format-patch --zero-commit` |
| `--[no-]ignore-if-in-upstream` | don't include a patch matching a commit upstream | `c2 git format-patch --ignore-if-in-upstream` |
| `-p, --no-stat` | show patch format instead of default (patch + stat) | `c2 git format-patch -p` |
| `--[no-]add-header <header>` | add email header | `c2 git format-patch --add-header` |
| `--[no-]to <email>` | add To: header | `c2 git format-patch --to` |
| `--[no-]cc <email>` | add Cc: header | `c2 git format-patch --cc` |
| `--[no-]from[=<ident>]` | set From address to &lt;ident> (or committer ident if absent) | `c2 git format-patch --from` |
| `--[no-]in-reply-to <message-id>` | make first mail a reply to &lt;message-id> | `c2 git format-patch --in-reply-to` |
| `--[no-]attach[=<boundary>]` | attach the patch | `c2 git format-patch --attach` |
| `--inline[=<boundary>]` | inline the patch | `c2 git format-patch --inline` |
| `--[no-]thread[=<style>]` | enable message threading, styles: shallow, deep | `c2 git format-patch --thread` |
| `--[no-]signature <signature>` | add a signature | `c2 git format-patch --signature` |
| `--[no-]base <base-commit>` | add prerequisite tree info to the patch series | `c2 git format-patch --base` |
| `--[no-]signature-file <file>` | add a signature from a file | `c2 git format-patch --signature-file` |
| `-q, --[no-]quiet` | don't print the patch filenames | `c2 git format-patch -q` |
| `--[no-]progress` | show progress while generating patches | `c2 git format-patch --progress` |
| `--[no-]interdiff <rev>` | show changes against &lt;rev> in cover letter or single patch | `c2 git format-patch --interdiff` |
| `--[no-]range-diff <refspec>` | show changes against &lt;refspec> in cover letter or single patch | `c2 git format-patch --range-diff` |
| `--[no-]creation-factor <n>` | percentage by which creation is weighted | `c2 git format-patch --creation-factor` |
| `--[no-]force-in-body-from` | show in-body From: even if identical to the e-mail header | `c2 git format-patch --force-in-body-from` |

### git am

In C2: `c2 patch apply`. Git says: Apply a series of patches from a mailbox.

| Git option | What it does | In C2 |
|---|---|---|
| `-i, --[no-]interactive` | run interactively | `c2 git am -i` |
| `-n, --no-verify` | bypass pre-applypatch and applypatch-msg hooks | `c2 git am -n` |
| `--verify` | opposite of --no-verify | `c2 git am --verify` |
| `-3, --[no-]3way` | allow fall back on 3way merging if needed | `c2 patch apply` (always on) |
| `-q, --[no-]quiet` | be quiet | `c2 git am -q` |
| `-s, --[no-]signoff` | add a Signed-off-by trailer to the commit message | `c2 git am -s` |
| `-u, --[no-]utf8` | recode into utf8 (default) | `c2 git am -u` |
| `-k, --[no-]keep` | pass -k flag to git-mailinfo | `c2 git am -k` |
| `--[no-]keep-non-patch` | pass -b flag to git-mailinfo | `c2 git am --keep-non-patch` |
| `-m, --[no-]message-id` | pass -m flag to git-mailinfo | `c2 git am -m` |
| `--[no-]keep-cr` | pass --keep-cr flag to git-mailsplit for mbox format | `c2 git am --keep-cr` |
| `-c, --[no-]scissors` | strip everything before a scissors line | `c2 git am -c` |
| `--quoted-cr <action>` | pass it through git-mailinfo | `c2 git am --quoted-cr` |
| `--[no-]whitespace <action>` | pass it through git-apply | `c2 git am --whitespace` |
| `--[no-]ignore-space-change` | pass it through git-apply | `c2 git am --ignore-space-change` |
| `--[no-]ignore-whitespace` | pass it through git-apply | `c2 git am --ignore-whitespace` |
| `--[no-]directory <root>` | pass it through git-apply | `c2 git am --directory` |
| `--[no-]exclude <path>` | pass it through git-apply | `c2 git am --exclude` |
| `--[no-]include <path>` | pass it through git-apply | `c2 git am --include` |
| `-C <n>` | pass it through git-apply | `c2 git am -C` |
| `-p <num>` | pass it through git-apply | `c2 git am -p` |
| `--[no-]patch-format <format>` | format the patch(es) are in | `c2 git am --patch-format` |
| `--[no-]reject` | pass it through git-apply | `c2 git am --reject` |
| `--[no-]resolvemsg ...` | override error message when patch failure occurs | `c2 git am --resolvemsg` |
| `--continue` | continue applying patches after resolving a conflict | `c2 patch --continue` |
| `-r, --resolved` | synonyms for --continue | `c2 git am -r` |
| `--skip` | skip the current patch | `c2 patch --skip` |
| `--abort` | restore the original branch and abort the patching operation | `c2 patch --abort` |
| `--quit` | abort the patching operation but keep HEAD where it is | `c2 git am --quit` |
| `--show-current-patch[=(diff\|raw)]` | show the patch being applied | `c2 git am --show-current-patch` |
| `--retry` | try to apply current patch again | `c2 git am --retry` |
| `--allow-empty` | record the empty patch as an empty commit | `c2 git am --allow-empty` |
| `--[no-]committer-date-is-author-date` | lie about committer date | `c2 git am --committer-date-is-author-date` |
| `--[no-]ignore-date` | use current timestamp for author date | `c2 git am --ignore-date` |
| `--[no-]rerere-autoupdate` | update the index with reused conflict resolution if possible | `c2 git am --rerere-autoupdate` |
| `-S, --[no-]gpg-sign[=<key-id>]` | GPG-sign commits | `c2 git am -S` |
| `--empty (stop\|drop\|keep)` | how to handle empty patches | `c2 git am --empty` |

### git apply

In C2: `c2 patch apply`. Git says: Apply a patch to files and/or to the index.

| Git option | What it does | In C2 |
|---|---|---|
| `--exclude <path>` | don't apply changes matching the given path | `c2 git apply --exclude` |
| `--include <path>` | apply changes matching the given path | `c2 git apply --include` |
| `-p <num>` | remove &lt;num> leading slashes from traditional diff paths | `c2 git apply -p` |
| `--no-add` | ignore additions made by the patch | `c2 git apply --no-add` |
| `--add` | opposite of --no-add | `c2 git apply --add` |
| `--[no-]stat` | instead of applying the patch, output diffstat for the input | `c2 patch apply` (always shown first) |
| `--[no-]numstat` | show number of added and deleted lines in decimal notation | `c2 git apply --numstat` |
| `--[no-]summary` | instead of applying the patch, output a summary for the input | `c2 git apply --summary` |
| `--[no-]check` | instead of applying the patch, see if the patch is applicable | `c2 patch apply --check` |
| `--[no-]index` | make sure the patch is applicable to the current index | `c2 git apply --index` |
| `-N, --[no-]intent-to-add` | mark new files with `git add --intent-to-add` | `c2 git apply -N` |
| `--[no-]cached` | apply a patch without touching the working tree | `c2 git apply --cached` |
| `--[no-]unsafe-paths` | accept a patch that touches outside the working area | `c2 git apply --unsafe-paths` |
| `--[no-]apply` | also apply the patch (use with --stat/--summary/--check) | `c2 git apply --apply` |
| `-3, --[no-]3way` | attempt three-way merge, fall back on normal patch if that fails | `c2 git apply -3` |
| `--ours` | for conflicts, use our version | `c2 git apply --ours` |
| `--theirs` | for conflicts, use their version | `c2 git apply --theirs` |
| `--union` | for conflicts, use a union version | `c2 git apply --union` |
| `--[no-]build-fake-ancestor <file>` | build a temporary index based on embedded index information | `c2 git apply --build-fake-ancestor` |
| `-z` | paths are separated with NUL character | `c2 git apply -z` |
| `-C <n>` | ensure at least &lt;n> lines of context match | `c2 git apply -C` |
| `--[no-]whitespace <action>` | detect new or modified lines that have whitespace errors | `c2 git apply --whitespace` |
| `--[no-]ignore-space-change` | ignore changes in whitespace when finding context | `c2 git apply --ignore-space-change` |
| `--[no-]ignore-whitespace` | ignore changes in whitespace when finding context | `c2 git apply --ignore-whitespace` |
| `-R, --[no-]reverse` | apply the patch in reverse | `c2 git apply -R` |
| `--[no-]unidiff-zero` | don't expect at least one line of context | `c2 git apply --unidiff-zero` |
| `--[no-]reject` | leave the rejected hunks in corresponding \*.rej files | `c2 git apply --reject` |
| `--[no-]allow-overlap` | allow overlapping hunks | `c2 git apply --allow-overlap` |
| `-v, --[no-]verbose` | be more verbose | `c2 git apply -v` |
| `-q, --[no-]quiet` | be more quiet | `c2 git apply -q` |
| `--[no-]inaccurate-eof` | tolerate incorrectly detected missing new-line at the end of file | `c2 git apply --inaccurate-eof` |
| `--[no-]recount` | do not trust the line counts in the hunk headers | `c2 git apply --recount` |
| `--[no-]directory <root>` | prepend &lt;root> to all filenames | `c2 git apply --directory` |
| `--[no-]allow-empty` | don't return error for empty patches | `c2 git apply --allow-empty` |

### git archive

In C2: `c2 export`. Git says: Create an archive of files from a named tree.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]format <fmt>` | archive format | `c2 export NAME.zip` (from the name) |
| `--[no-]prefix <prefix>` | prepend prefix to each pathname in the archive | `c2 export --prefix` |
| `--[no-]add-file <file>` | add untracked file to archive | `c2 git archive --add-file` |
| `--[no-]add-virtual-file <path:content>` | add untracked file to archive | `c2 git archive --add-virtual-file` |
| `-o, --[no-]output <file>` | write the archive to this file | `c2 export NAME` |
| `--[no-]worktree-attributes` | read .gitattributes in working directory | `c2 git archive --worktree-attributes` |
| `-v, --[no-]verbose` | report archived files on stderr | `c2 git archive -v` |
| `--mtime <time>` | set modification time of archive entries | `c2 git archive --mtime` |
| `-NUM` | set compression level | `c2 git archive -NUM` |
| `-l, --[no-]list` | list supported archive formats | `c2 git archive -l` |
| `--[no-]remote <repo>` | retrieve the archive from remote repository &lt;repo> | `c2 git archive --remote` |
| `--[no-]exec <command>` | path to the remote git-upload-archive command | `c2 git archive --exec` |

### git reflog

In C2: `c2 reflog`. Git says: Manage reflog information.

| Git option | What it does | In C2 |
|---|---|---|

### git gc

In C2: `c2 maintenance gc`. Git says: Cleanup unnecessary files and optimize the local repository.

| Git option | What it does | In C2 |
|---|---|---|
| `-q, --[no-]quiet` | suppress progress reporting | `c2 git gc -q` |
| `--[no-]prune[=<date>]` | prune unreferenced objects | `c2 git gc --prune` |
| `--[no-]cruft` | pack unreferenced objects separately | `c2 git gc --cruft` |
| `--max-cruft-size <n>` | with --cruft, limit the size of new cruft packs | `c2 git gc --max-cruft-size` |
| `--[no-]aggressive` | be more thorough (increased runtime) | `c2 maintenance gc --aggressive` |
| `--[no-]auto` | enable auto-gc mode | `c2 git gc --auto` |
| `--[no-]detach` | perform garbage collection in the background | `c2 git gc --detach` |
| `--[no-]force` | force running gc even if there may be another gc running | `c2 git gc --force` |
| `--[no-]keep-largest-pack` | repack all other packs except the largest pack | `c2 git gc --keep-largest-pack` |
| `--[no-]expire-to <dir>` | pack prefix to store a pack containing pruned objects | `c2 git gc --expire-to` |

### git grep

In C2: `c2 search content`. Git says: Print lines matching a pattern.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]cached` | search in index instead of in the work tree | `c2 git grep --cached` |
| `--no-index` | find in contents not managed by git | `c2 git grep --no-index` |
| `--index` | opposite of --no-index | `c2 git grep --index` |
| `--[no-]untracked` | search in both tracked and untracked files | `c2 git grep --untracked` |
| `--[no-]exclude-standard` | ignore files specified via '.gitignore' | `c2 git grep --exclude-standard` |
| `--[no-]recurse-submodules` | recursively search in each submodule | `c2 git grep --recurse-submodules` |
| `-v, --[no-]invert-match` | show non-matching lines | `c2 git grep -v` |
| `-i, --[no-]ignore-case` | case insensitive matching | `c2 git grep -i` |
| `-w, --[no-]word-regexp` | match patterns only at word boundaries | `c2 git grep -w` |
| `-a, --[no-]text` | process binary files as text | `c2 git grep -a` |
| `-I` | don't match patterns in binary files | `c2 git grep -I` |
| `--[no-]textconv` | process binary files with textconv filters | `c2 git grep --textconv` |
| `-r, --[no-]recursive` | search in subdirectories (default) | `c2 git grep -r` |
| `--max-depth <n>` | descend at most &lt;n> levels | `c2 git grep --max-depth` |
| `-E, --[no-]extended-regexp` | use extended POSIX regular expressions | `c2 git grep -E` |
| `-G, --[no-]basic-regexp` | use basic POSIX regular expressions (default) | `c2 git grep -G` |
| `-F, --[no-]fixed-strings` | interpret patterns as fixed strings | `c2 git grep -F` |
| `-P, --[no-]perl-regexp` | use Perl-compatible regular expressions | `c2 git grep -P` |
| `-n, --[no-]line-number` | show line numbers | `c2 git grep -n` |
| `--[no-]column` | show column number of first match | `c2 git grep --column` |
| `-h` | don't show filenames | `c2 git grep -h` |
| `-H` | show filenames | `c2 git grep -H` |
| `--[no-]full-name` | show filenames relative to top directory | `c2 git grep --full-name` |
| `-l, --[no-]files-with-matches` | show only filenames instead of matching lines | `c2 git grep -l` |
| `--[no-]name-only` | synonym for --files-with-matches | `c2 git grep --name-only` |
| `-L, --[no-]files-without-match` | show only the names of files without match | `c2 git grep -L` |
| `-z, --[no-]null` | print NUL after filenames | `c2 git grep -z` |
| `-o, --[no-]only-matching` | show only matching parts of a line | `c2 git grep -o` |
| `-c, --[no-]count` | show the number of matches instead of matching lines | `c2 git grep -c` |
| `--[no-]color[=<when>]` | highlight matches | `c2 git grep --color` |
| `--[no-]break` | print empty line between matches from different files | `c2 git grep --break` |
| `--[no-]heading` | show filename only once above matches from same file | `c2 git grep --heading` |
| `-C, --[no-]context <n>` | show &lt;n> context lines before and after matches | `c2 git grep -C` |
| `-B, --before-context <n>` | show &lt;n> context lines before matches | `c2 git grep -B` |
| `-A, --after-context <n>` | show &lt;n> context lines after matches | `c2 git grep -A` |
| `--[no-]threads <n>` | use &lt;n> worker threads | `c2 git grep --threads` |
| `-NUM` | shortcut for -C NUM | `c2 git grep -NUM` |
| `-p, --[no-]show-function` | show a line with the function name before matches | `c2 git grep -p` |
| `-W, --[no-]function-context` | show the surrounding function | `c2 git grep -W` |
| `-f <file>` | read patterns from file | `c2 git grep -f` |
| `-e <pattern>` | match &lt;pattern> | `c2 git grep -e` |
| `--and` | combine patterns specified with -e | `c2 git grep --and` |
| `--or` |  | `c2 git grep --or` |
| `--not` |  | `c2 git grep --not` |
| `-q, --[no-]quiet` | indicate hit with exit status without output | `c2 git grep -q` |
| `--[no-]all-match` | show only matches from files that match all patterns | `c2 git grep --all-match` |
| `-O, --[no-]open-files-in-pager[=<pager>]` | show matching files in the pager | `c2 git grep -O` |
| `--[no-]ext-grep` | allow calling of grep(1) (ignored by this build) | `c2 git grep --ext-grep` |
| `-m, --[no-]max-count <n>` | maximum number of results per file | `c2 git grep -m` |

### git describe

In C2: `c2 git describe`. Git says: Give an object a human readable name based on an available ref.

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]contains` | find the tag that comes after the commit | `c2 git describe --contains` |
| `--[no-]debug` | debug search strategy on stderr | `c2 git describe --debug` |
| `--[no-]all` | use any ref | `c2 git describe --all` |
| `--[no-]tags` | use any tag, even unannotated | `c2 git describe --tags` |
| `--[no-]long` | always use long format | `c2 git describe --long` |
| `--[no-]first-parent` | only follow first parent | `c2 git describe --first-parent` |
| `--[no-]abbrev[=<n>]` | use &lt;n> digits to display object names | `c2 git describe --abbrev` |
| `--[no-]exact-match` | only output exact matches | `c2 git describe --exact-match` |
| `--[no-]candidates <n>` | consider &lt;n> most recent tags (default: 10) | `c2 git describe --candidates` |
| `--[no-]match <pattern>` | only consider tags matching &lt;pattern> | `c2 git describe --match` |
| `--[no-]exclude <pattern>` | do not consider tags matching &lt;pattern> | `c2 git describe --exclude` |
| `--[no-]always` | show abbreviated commit object as fallback | `c2 git describe --always` |
| `--[no-]dirty[=<mark>]` | append &lt;mark> on dirty working tree (default: "-dirty") | `c2 git describe --dirty` |
| `--[no-]broken[=<mark>]` | append &lt;mark> on broken working tree (default: "-broken") | `c2 git describe --broken` |

### git range-diff

In C2: `c2 git range-diff`. Git says: Compare two commit ranges (e.g. two versions of a branch).

| Git option | What it does | In C2 |
|---|---|---|
| `--[no-]creation-factor <n>` | percentage by which creation is weighted | `c2 git range-diff --creation-factor` |
| `--no-dual-color` | use simple diff colors | `c2 git range-diff --no-dual-color` |
| `--dual-color` | opposite of --no-dual-color | `c2 git range-diff --dual-color` |
| `--[no-]notes[=<notes>]` | passed to 'git log' | `c2 git range-diff --notes` |
| `--[no-]diff-merges <style>` | passed to 'git log' | `c2 git range-diff --diff-merges` |
| `--[no-]max-memory <size>` | maximum memory for cost matrix (default 4G) | `c2 git range-diff --max-memory` |
| `--[no-]remerge-diff` | passed to 'git log' | `c2 git range-diff --remerge-diff` |
| `--[no-]left-only` | only emit output related to the first range | `c2 git range-diff --left-only` |
| `--[no-]right-only` | only emit output related to the second range | `c2 git range-diff --right-only` |
| `-p, --patch` | generate patch | `c2 git range-diff -p` |
| `-s, --no-patch` | suppress diff output | `c2 git range-diff -s` |
| `-u` | generate patch | `c2 git range-diff -u` |

### Commands with sub-commands

#### git stash

| Git | In C2 |
|---|---|
| `git stash push [-m TEXT] [-u] [-k] [-- PATH]` | `c2 stash create` |
| `git stash list` | `c2 stash list` |
| `git stash show [STASH]` | `c2 stash show` |
| `git stash pop` | `c2 stash pop` |
| `git stash apply` | `c2 stash apply` |
| `git stash drop [STASH]` | `c2 stash drop` |
| `git stash clear` | `c2 stash clear` |
| `git stash branch NAME [STASH]` | `c2 stash branch` |
| `git stash create` | `c2 git stash create` |
| `git stash store` | `c2 git stash store` |
| `git stash export` | `c2 git stash export` |
| `git stash import` | `c2 git stash import` |

#### git remote

| Git | In C2 |
|---|---|
| `git remote -v` | `c2 remote -v` |
| `git remote add NAME URL` | `c2 remote add` |
| `git remote rename OLD NEW` | `c2 remote rename` |
| `git remote remove NAME` | `c2 remote remove` |
| `git remote set-url NAME URL` | `c2 remote update` |
| `git remote get-url NAME` | `c2 remote list` |
| `git remote prune NAME` | `c2 remote prune` |
| `git remote show NAME` | `c2 git remote show` |
| `git remote update` | `c2 fetch --all` |
| `git remote set-head NAME` | `c2 git remote set-head` |
| `git remote set-branches NAME` | `c2 git remote set-branches` |

#### git worktree

| Git | In C2 |
|---|---|
| `git worktree add PATH BRANCH` | `c2 worktree create` |
| `git worktree add -b NEW PATH` | `c2 worktree create PATH -b NEW` |
| `git worktree list` | `c2 worktree list` |
| `git worktree remove PATH` | `c2 worktree remove` |
| `git worktree prune` | `c2 worktree prune` |
| `git worktree lock` | `c2 git worktree lock` |
| `git worktree unlock` | `c2 git worktree unlock` |
| `git worktree move` | `c2 git worktree move` |
| `git worktree repair` | `c2 git worktree repair` |

#### git submodule

| Git | In C2 |
|---|---|
| `git submodule add URL [PATH] [-b BRANCH]` | `c2 submodule add` |
| `git submodule status` | `c2 submodule status` |
| `git submodule init` | `c2 submodule init` |
| `git submodule update [--init] [--recursive]` | `c2 submodule update` |
| `git submodule update --remote` | `c2 submodule update --remote` |
| `git submodule sync` | `c2 submodule sync` |
| `git submodule deinit` | `c2 git submodule deinit` |
| `git submodule set-branch` | `c2 git submodule set-branch` |
| `git submodule set-url` | `c2 git submodule set-url` |
| `git submodule summary` | `c2 git submodule summary` |
| `git submodule foreach COMMAND` | `c2 git submodule foreach` |
| `git submodule absorbgitdirs` | `c2 git submodule absorbgitdirs` |

#### git bisect

| Git | In C2 |
|---|---|
| `git bisect start BAD GOOD` | `c2 bisect start` |
| `git bisect good [REV]` | `c2 bisect good` |
| `git bisect bad [REV]` | `c2 bisect bad` |
| `git bisect skip [REV]` | `c2 bisect skip` |
| `git bisect run COMMAND` | `c2 bisect run` |
| `git bisect log` | `c2 bisect log` |
| `git bisect reset` | `c2 bisect reset` |
| `git bisect terms` | `c2 git bisect terms` |
| `git bisect next` | `c2 git bisect next` |
| `git bisect visualize` | `c2 git bisect visualize` |
| `git bisect replay FILE` | `c2 git bisect replay` |

#### git notes

| Git | In C2 |
|---|---|
| `git notes list` | `c2 note list` |
| `git notes add -m TEXT [-f]` | `c2 note add` |
| `git notes show` | `c2 note show` |
| `git notes remove` | `c2 note remove` |
| `git notes append` | `c2 git notes append` |
| `git notes copy` | `c2 git notes copy` |
| `git notes edit` | `c2 git notes edit` |
| `git notes merge` | `c2 git notes merge` |
| `git notes prune` | `c2 git notes prune` |
| `git notes get-ref` | `c2 git notes get-ref` |

#### git config

| Git | In C2 |
|---|---|
| `git config list` | `c2 git-config list` |
| `git config get NAME` | `c2 git-config get` |
| `git config set NAME VALUE` | `c2 git-config set` |
| `git config unset NAME` | `c2 git-config unset` |
| `git config edit` | `c2 git config edit` |
| `git config rename-section` | `c2 git config rename-section` |
| `git config remove-section` | `c2 git config remove-section` |

#### git reflog

| Git | In C2 |
|---|---|
| `git reflog show [REF]` | `c2 reflog` |
| `git reflog expire` | `c2 git reflog expire` (asks first) |
| `git reflog delete` | `c2 git reflog delete` (asks first) |
| `git reflog list` | `c2 git reflog list` |
| `git reflog exists` | `c2 git reflog exists` |

#### git bundle

| Git | In C2 |
|---|---|
| `git bundle create FILE` | `c2 git bundle create` |
| `git bundle verify FILE` | `c2 git bundle verify` |
| `git bundle list-heads FILE` | `c2 git bundle list-heads` |
| `git bundle unbundle FILE` | `c2 git bundle unbundle` |

#### git sparse-checkout

| Git | In C2 |
|---|---|
| `git sparse-checkout set FOLDER` | `c2 git sparse-checkout set` |
| `git sparse-checkout add FOLDER` | `c2 git sparse-checkout add` |
| `git sparse-checkout list` | `c2 git sparse-checkout list` |
| `git sparse-checkout reapply` | `c2 git sparse-checkout reapply` |
| `git sparse-checkout disable` | `c2 git sparse-checkout disable` |

#### git maintenance

| Git | In C2 |
|---|---|
| `git maintenance run` | `c2 maintenance gc` |
| `git maintenance start` | `c2 git maintenance start` |
| `git maintenance stop` | `c2 git maintenance stop` |
| `git maintenance register` | `c2 git maintenance register` |
| `git maintenance unregister` | `c2 git maintenance unregister` |

## 5. GitHub: every gh command

`c2 github cli <command>` runs any gh command with any option, and asks before it
changes something. The commands with an easier C2 form:

| What you want | gh | C2 |
|---|---|---|
| Log in | `gh auth login` | `c2 github auth login` |
| Am I logged in? | `gh auth status` | `c2 github auth status` |
| Log out | `gh auth logout` | `c2 github auth logout` |
| Let Git use this login | `gh auth setup-git` | `c2 github auth setup-git` |
| Make a repository | `gh repo create app --private` | `c2 github repo create app --private` |
| Look at a repository | `gh repo view` | `c2 github repo view` |
| Copy it to this computer | `gh repo clone me/app` | `c2 github repo clone me/app` |
| Open it in the browser | `gh browse` | `c2 github repo browse` |
| List pull requests | `gh pr list` | `c2 pr list` |
| Your pull requests | `gh pr status` | `c2 pr status` |
| Open a pull request | `gh pr create --title "text"` | `c2 pr create --title "text"` |
| Look at one | `gh pr view 5` | `c2 pr view 5` |
| Try one on your computer | `gh pr checkout 5` | `c2 pr checkout 5` |
| List issues | `gh issue list` | `c2 github issues` |
| Open an issue | `gh issue create --title "text"` | `c2 github issues create --title "text"` |
| Look at one | `gh issue view 7` | `c2 github issues view 7` |
| Close one | `gh issue close 7` | `c2 github issues close 7` |
| List releases | `gh release list` | `c2 github releases` |
| Make a release | `gh release create v1.0` | `c2 github releases create v1.0` |
| Look at a release | `gh release view v1.0` | `c2 github releases view v1.0` |
| List automatic runs | `gh run list --limit 5` | `c2 github actions list --limit 5` |
| Look at a run | `gh run view 123 --log` | `c2 github actions view 123 --log` |
| Follow a run | `gh run watch 123` | `c2 github actions watch 123` |
| Run it again | `gh run rerun 123` | `c2 github actions rerun 123` |
| List workflows | `gh workflow list` | `c2 github actions workflows` |
| Merge a pull request | `gh pr merge 5 --squash` | `c2 github cli pr merge 5 --squash` |
| Search repositories | `gh search repos bash` | `c2 github cli search repos bash` |
| Save a secret | `gh secret set KEY` | `c2 github cli secret set KEY` |


### Every gh command

| gh | What it does | Its sub-commands | In C2 |
|---|---|---|---|
| `gh auth` | Authenticate gh and git with GitHub | login, logout, refresh, setup-git, status, switch, token | `c2 github auth` |
| `gh browse` | Open repositories, issues, pull requests, and more in the browser | - | `c2 github repo browse` |
| `gh codespace` | Connect to and manage codespaces | code, cp, create, delete, edit, jupyter, list, logs, ports, rebuild, ssh, stop, view | `c2 github cli codespace` |
| `gh discussion` | Work with GitHub Discussions (preview) | create, list, comment, edit, view | `c2 github cli discussion` |
| `gh gist` | Manage gists | clone, create, delete, edit, list, rename, view | `c2 github cli gist` |
| `gh issue` | Manage issues | create, list, status, artifact, close, comment, delete, develop, edit, lock, pin, reopen, transfer, unlock, unpin, view | `c2 github issues` |
| `gh org` | Manage organizations | list | `c2 github cli org` |
| `gh pr` | Manage pull requests | create, list, status, checkout, checks, close, comment, diff, edit, lock, merge, ready, reopen, revert, review, unlock, update-branch, view | `c2 pr` |
| `gh project` | Work with GitHub Projects. | close, copy, create, delete, edit, field-create, field-delete, field-list, item-add, item-archive, item-create, item-delete, item-edit, item-list, link, list, mark-template, unlink, view | `c2 github cli project` |
| `gh release` | Manage releases | create, list, delete, delete-asset, download, edit, upload, verify, verify-asset, view | `c2 github releases`, `c2 release` |
| `gh repo` | Manage repositories | create, list, archive, autolink, clone, delete, deploy-key, edit, fork, gitignore, license, read-dir, read-file, rename, set-default, sync, unarchive, view | `c2 github repo` |
| `gh skill` | Install and manage agent skills (preview) | install, list, preview, publish, search, update | `c2 github cli skill` |
| `gh cache` | Manage GitHub Actions caches | delete, list | `c2 github cli cache` |
| `gh run` | View details about workflow runs | cancel, delete, download, list, rerun, view, watch | `c2 github actions` |
| `gh workflow` | View details about GitHub Actions workflows | disable, enable, list, run, view | `c2 github actions workflows` |
| `gh co` | Alias for "pr checkout" | - | `c2 pr checkout` |
| `gh agent-task` | Work with agent tasks (preview) | create, list, view | `c2 github cli agent-task` |
| `gh alias` | Create command shortcuts | delete, import, list, set | `c2 github cli alias` |
| `gh api` | Make an authenticated GitHub API request | - | `c2 github cli api` |
| `gh attestation` | Work with artifact attestations | download, trusted-root, verify | `c2 github cli attestation` |
| `gh completion` | Generate shell completion scripts | - | `c2 completion` (for C2 itself) |
| `gh config` | Manage configuration for gh | clear-cache, get, list, set | `c2 github cli config` |
| `gh copilot` | Run the GitHub Copilot CLI (preview) | - | `c2 github cli copilot` |
| `gh event` | Listen to GitHub events (preview) | listen, subscription | `c2 github cli event` |
| `gh extension` | Manage gh extensions | browse, create, exec, install, list, remove, search, upgrade | `c2 github cli extension` |
| `gh gpg-key` | Manage GPG keys | add, delete, list | `c2 github cli gpg-key` |
| `gh label` | Manage labels | clone, create, delete, edit, list | `c2 github cli label` |
| `gh licenses` | View third-party license information | - | `c2 github cli licenses` |
| `gh preview` | Execute previews for gh features | prompter | `c2 github cli preview` |
| `gh ruleset` | View info about repo rulesets | check, list, view | `c2 github cli ruleset` |
| `gh search` | Search for repositories, issues, and pull requests | code, commits, issues, prs, repos | `c2 github cli search` |
| `gh secret` | Manage GitHub secrets | delete, list, set | `c2 github cli secret` |
| `gh ssh-key` | Manage SSH keys | add, delete, list | `c2 github cli ssh-key` |
| `gh status` | Print information about relevant issues, pull requests, and notifications across repositories | - | `c2 github cli status` |
| `gh variable` | Manage GitHub Actions variables | delete, get, list, set | `c2 github cli variable` |

### Options of the gh commands that C2 has too

#### gh pr create

| Option | What it does | In C2 |
|---|---|---|
| `-a, --assignee login` | Assign people by their login. Use "@me" to self-assign. | `c2 github cli pr create --assignee` |
| `--attach file` | Attach an image or video file, in '&lt;file>#&lt;image alt text>' format | `c2 github cli pr create --attach` |
| `-B, --base branch` | The branch into which you want your code merged | `c2 pr create --base` |
| `-b, --body string` | Body for the pull request | `c2 pr create --body` |
| `-F, --body-file file` | Read body text from file (use "-" to read from standard input) | `c2 github cli pr create --body-file` |
| `-d, --draft[=true\|false]` | Mark pull request as a draft | `c2 pr create --draft` |
| `--dry-run[=true\|false]` | Print details instead of creating the PR. May still push git changes. | `c2 github cli pr create --dry-run` |
| `-e, --editor[=true\|false]` | Skip prompts and open the text editor to write the title and body in. The first line is the title and the remaining text is the body. | `c2 github cli pr create --editor` |
| `-f, --fill[=true\|false]` | Use commit info for title and body | `c2 pr create --fill` |
| `--fill-first[=true\|false]` | Use first commit info for title and body | `c2 github cli pr create --fill-first` |
| `--fill-verbose[=true\|false]` | Use commits msg+body for description | `c2 github cli pr create --fill-verbose` |
| `-H, --head branch` | The branch that contains commits for your pull request (default [current branch]) | `c2 github cli pr create --head` |
| `-l, --label name` | Add labels by name | `c2 github cli pr create --label` |
| `-m, --milestone name` | Add the pull request to a milestone by name | `c2 github cli pr create --milestone` |
| `--no-maintainer-edit[=true\|false]` | Disable maintainer's ability to modify pull request | `c2 github cli pr create --no-maintainer-edit` |
| `-p, --project title` | Add the pull request to projects by title | `c2 github cli pr create --project` |
| `--recover string` | Recover input from a failed run of create | `c2 github cli pr create --recover` |
| `-r, --reviewer handle` | Request reviews from people or teams by their handle | `c2 github cli pr create --reviewer` |
| `-T, --template file` | Template file to use as starting body text | `c2 github cli pr create --template` |
| `-t, --title string` | Title for the pull request | `c2 pr create --title` |
| `-w, --web[=true\|false]` | Open the web browser to create a pull request | `c2 github cli pr create --web` |

#### gh pr list

| Option | What it does | In C2 |
|---|---|---|
| `--app string` | Filter by GitHub App author | `c2 github cli pr list --app` |
| `-a, --assignee string` | Filter by assignee | `c2 github cli pr list --assignee` |
| `-A, --author string` | Filter by author (use --app to filter by a GitHub App) | `c2 github cli pr list --author` |
| `-B, --base string` | Filter by base branch | `c2 github cli pr list --base` |
| `-d, --draft[=true\|false]` | Filter by draft state | `c2 github cli pr list --draft` |
| `-H, --head string` | Filter by head branch ("&lt;owner>:&lt;branch>" syntax not supported) | `c2 github cli pr list --head` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli pr list --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli pr list --json` |
| `-l, --label strings` | Filter by label | `c2 github cli pr list --label` |
| `-L, --limit int` | Maximum number of items to fetch (default 30) | `c2 github cli pr list --limit` |
| `-S, --search query` | Search pull requests with query | `c2 github cli pr list --search` |
| `-s, --state string` | Filter by state: {open\|closed\|merged\|all} (default "open") | `c2 github cli pr list --state` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli pr list --template` |
| `-w, --web[=true\|false]` | List pull requests in the web browser | `c2 github cli pr list --web` |

#### gh pr view

| Option | What it does | In C2 |
|---|---|---|
| `-c, --comments[=true\|false]` | View pull request comments | `c2 github cli pr view --comments` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli pr view --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli pr view --json` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli pr view --template` |
| `-w, --web[=true\|false]` | Open a pull request in the browser | `c2 github cli pr view --web` |

#### gh pr checkout

| Option | What it does | In C2 |
|---|---|---|
| `-b, --branch string` | Local branch name to use (default [the name of the head branch]) | `c2 github cli pr checkout --branch` |
| `--detach[=true\|false]` | Checkout PR with a detached HEAD | `c2 github cli pr checkout --detach` |
| `-f, --force[=true\|false]` | Reset the existing local branch to the latest state of the pull request | `c2 github cli pr checkout --force` |
| `--recurse-submodules[=true\|false]` | Update all submodules after checkout | `c2 github cli pr checkout --recurse-submodules` |
| `--worktree path` | Check out the pull request into a worktree at the given path | `c2 github cli pr checkout --worktree` |

#### gh issue list

| Option | What it does | In C2 |
|---|---|---|
| `--app string` | Filter by GitHub App author | `c2 github cli issue list --app` |
| `-a, --assignee string` | Filter by assignee | `c2 github cli issue list --assignee` |
| `-A, --author string` | Filter by author (use --app to filter by a GitHub App) | `c2 github cli issue list --author` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli issue list --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli issue list --json` |
| `-l, --label strings` | Filter by label | `c2 github cli issue list --label` |
| `-L, --limit int` | Maximum number of issues to fetch (default 30) | `c2 github cli issue list --limit` |
| `--mention string` | Filter by mention | `c2 github cli issue list --mention` |
| `-m, --milestone string` | Filter by milestone number or title | `c2 github cli issue list --milestone` |
| `-S, --search query` | Search issues with query | `c2 github cli issue list --search` |
| `-s, --state string` | Filter by state: {open\|closed\|all} (default "open") | `c2 github cli issue list --state` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli issue list --template` |
| `--type name` | Filter by issue type name | `c2 github cli issue list --type` |
| `-w, --web[=true\|false]` | List issues in the web browser | `c2 github cli issue list --web` |

#### gh issue create

| Option | What it does | In C2 |
|---|---|---|
| `-a, --assignee login` | Assign people by their login. Use "@me" to self-assign. | `c2 github cli issue create --assignee` |
| `--attach file` | Attach an image or video file, in '&lt;file>#&lt;image alt text>' format | `c2 github cli issue create --attach` |
| `--blocked-by numbers` | Mark the new issue as blocked by these issue numbers or URLs | `c2 github cli issue create --blocked-by` |
| `--blocking numbers` | Mark the new issue as blocking these issue numbers or URLs | `c2 github cli issue create --blocking` |
| `-b, --body string` | Supply a body. Will prompt for one otherwise. | `c2 github issues create --body` |
| `-F, --body-file file` | Read body text from file (use "-" to read from standard input) | `c2 github cli issue create --body-file` |
| `-e, --editor[=true\|false]` | Skip prompts and open the text editor to write the title and body in. The first line is the title and the remaining text is the body. | `c2 github cli issue create --editor` |
| `-l, --label name` | Add labels by name | `c2 github cli issue create --label` |
| `-m, --milestone name` | Add the issue to a milestone by name | `c2 github cli issue create --milestone` |
| `--parent number` | Add the new issue as a sub-issue of the specified parent number or URL | `c2 github cli issue create --parent` |
| `-p, --project title` | Add the issue to projects by title | `c2 github cli issue create --project` |
| `--recover string` | Recover input from a failed run of create | `c2 github cli issue create --recover` |
| `-T, --template name` | Template name to use as starting body text | `c2 github cli issue create --template` |
| `-t, --title string` | Supply a title. Will prompt for one otherwise. | `c2 github issues create --title` |
| `--type name` | Set the issue type by name | `c2 github cli issue create --type` |
| `-w, --web[=true\|false]` | Open the browser to create an issue | `c2 github cli issue create --web` |

#### gh issue view

| Option | What it does | In C2 |
|---|---|---|
| `-c, --comments[=true\|false]` | View issue comments | `c2 github cli issue view --comments` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli issue view --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli issue view --json` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli issue view --template` |
| `-w, --web[=true\|false]` | Open an issue in the browser | `c2 github cli issue view --web` |

#### gh issue close

| Option | What it does | In C2 |
|---|---|---|
| `-c, --comment string` | Leave a closing comment | `c2 github cli issue close --comment` |
| `--duplicate-of string` | Mark as duplicate of another issue by number or URL | `c2 github cli issue close --duplicate-of` |
| `-r, --reason string` | Reason for closing: {completed\|not planned\|duplicate} | `c2 github cli issue close --reason` |

#### gh repo create

| Option | What it does | In C2 |
|---|---|---|
| `--add-readme[=true\|false]` | Add a README file to the new repository | `c2 github cli repo create --add-readme` |
| `-c, --clone[=true\|false]` | Clone the new repository to the current directory | `c2 github cli repo create --clone` |
| `-d, --description string` | Description of the repository | `c2 github cli repo create --description` |
| `--disable-issues[=true\|false]` | Disable issues in the new repository | `c2 github cli repo create --disable-issues` |
| `--disable-wiki[=true\|false]` | Disable wiki in the new repository | `c2 github cli repo create --disable-wiki` |
| `-g, --gitignore string` | Specify a gitignore template for the repository | `c2 github cli repo create --gitignore` |
| `-h, --homepage URL` | Repository home page URL | `c2 github repo create -h` |
| `--include-all-branches[=true\|false]` | Include all branches from template repository | `c2 github cli repo create --include-all-branches` |
| `--internal[=true\|false]` | Make the new repository internal | `c2 github cli repo create --internal` |
| `-l, --license string` | Specify an Open Source License for the repository | `c2 github cli repo create --license` |
| `--private[=true\|false]` | Make the new repository private | `c2 github repo create --private` |
| `--public[=true\|false]` | Make the new repository public | `c2 github repo create --public` |
| `--push[=true\|false]` | Push local commits to the new repository | `c2 github repo create --push` |
| `-r, --remote string` | Specify remote name for the new repository | `c2 github cli repo create --remote` |
| `-s, --source string` | Specify path to local repository to use as source | `c2 github cli repo create --source` |
| `-t, --team name` | The name of the organization team to be granted access | `c2 github cli repo create --team` |
| `-p, --template repository` | Make the new repository based on a template repository | `c2 github cli repo create --template` |

#### gh repo clone

| Option | What it does | In C2 |
|---|---|---|
| `--no-upstream[=true\|false]` | Do not add an upstream remote when cloning a fork | `c2 github cli repo clone --no-upstream` |
| `-u, --upstream-remote-name string` | Upstream remote name when cloning a fork (default "upstream") | `c2 github cli repo clone --upstream-remote-name` |

#### gh repo view

| Option | What it does | In C2 |
|---|---|---|
| `-b, --branch string` | View a specific branch of the repository | `c2 github cli repo view --branch` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli repo view --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli repo view --json` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli repo view --template` |
| `-w, --web[=true\|false]` | Open a repository in the browser | `c2 github cli repo view --web` |

#### gh release create

| Option | What it does | In C2 |
|---|---|---|
| `--discussion-category string` | Start a discussion in the specified category | `c2 github cli release create --discussion-category` |
| `-d, --draft[=true\|false]` | Save the release as a draft instead of publishing it | `c2 github releases create --draft` |
| `--fail-on-no-commits[=true\|false]` | Fail if there are no commits since the last release (no impact on the first release) | `c2 github cli release create --fail-on-no-commits` |
| `--generate-notes[=true\|false]` | Automatically generate title and notes for the release via GitHub Release Notes API | `c2 github releases create --generate-notes` |
| `--latest[=true\|false]` | Mark this release as "Latest" (default [automatic based on date and version]). --latest=false to explicitly NOT set as latest | `c2 github cli release create --latest` |
| `-n, --notes string` | Release notes | `c2 github releases create --notes` |
| `-F, --notes-file file` | Read release notes from file (use "-" to read from standard input) | `c2 github cli release create --notes-file` |
| `--notes-from-tag[=true\|false]` | Fetch notes from the tag annotation or message of commit associated with tag | `c2 github cli release create --notes-from-tag` |
| `--notes-start-tag string` | Tag to use as the starting point for generating release notes | `c2 github cli release create --notes-start-tag` |
| `-p, --prerelease[=true\|false]` | Mark the release as a prerelease | `c2 github releases create --prerelease` |
| `--target branch` | Target branch or full commit SHA (default [main branch]) | `c2 github cli release create --target` |
| `-t, --title string` | Release title | `c2 github cli release create --title` |
| `--verify-tag[=true\|false]` | Abort in case the git tag doesn't already exist in the remote repository | `c2 github cli release create --verify-tag` |

#### gh release list

| Option | What it does | In C2 |
|---|---|---|
| `--exclude-drafts[=true\|false]` | Exclude draft releases | `c2 github cli release list --exclude-drafts` |
| `--exclude-pre-releases[=true\|false]` | Exclude pre-releases | `c2 github cli release list --exclude-pre-releases` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli release list --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli release list --json` |
| `-L, --limit int` | Maximum number of items to fetch (default 30) | `c2 github cli release list --limit` |
| `-O, --order string` | Order of releases returned: {asc\|desc} (default "desc") | `c2 github cli release list --order` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli release list --template` |

#### gh release view

| Option | What it does | In C2 |
|---|---|---|
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli release view --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli release view --json` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli release view --template` |
| `-w, --web[=true\|false]` | Open the release in the browser | `c2 github cli release view --web` |

#### gh run list

| Option | What it does | In C2 |
|---|---|---|
| `-a, --all[=true\|false]` | Include disabled workflows | `c2 github cli run list --all` |
| `-b, --branch string` | Filter runs by branch | `c2 github cli run list --branch` |
| `-c, --commit SHA` | Filter runs by the SHA of the commit | `c2 github cli run list --commit` |
| `--created date` | Filter runs by the date it was created | `c2 github cli run list --created` |
| `-e, --event event` | Filter runs by which event triggered the run | `c2 github cli run list --event` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli run list --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli run list --json` |
| `-L, --limit int` | Maximum number of runs to fetch (default 20) | `c2 github actions list --limit` |
| `-s, --status string` | Filter runs by status: {queued\|completed\|in\_progress\|requested\|waiting\|pending\|action\_required\|cancelled\|failure\|neutral\|skipped\|stale\|startup\_failure\|success\|timed\_out} | `c2 github cli run list --status` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli run list --template` |
| `-u, --user string` | Filter runs by user who triggered the run | `c2 github cli run list --user` |
| `-w, --workflow string` | Filter runs by workflow | `c2 github cli run list --workflow` |

#### gh run view

| Option | What it does | In C2 |
|---|---|---|
| `-a, --attempt uint` | The attempt number of the workflow run | `c2 github cli run view --attempt` |
| `--exit-status[=true\|false]` | Exit with non-zero status if run failed | `c2 github cli run view --exit-status` |
| `-j, --job string` | View a specific job ID from a run | `c2 github cli run view --job` |
| `-q, --jq expression` | Filter JSON output using a jq expression | `c2 github cli run view --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli run view --json` |
| `--log[=true\|false]` | View full log for either a run or specific job | `c2 github actions view --log` |
| `--log-failed[=true\|false]` | View the log for any failed steps in a run or specific job | `c2 github cli run view --log-failed` |
| `-t, --template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli run view --template` |
| `-v, --verbose[=true\|false]` | Show job steps | `c2 github cli run view --verbose` |
| `-w, --web[=true\|false]` | Open run in the browser | `c2 github cli run view --web` |

#### gh run watch

| Option | What it does | In C2 |
|---|---|---|
| `--compact[=true\|false]` | Show only relevant/failed steps | `c2 github cli run watch --compact` |
| `--exit-status[=true\|false]` | Exit with non-zero status if run fails | `c2 github cli run watch --exit-status` |
| `-i, --interval int` | Refresh interval in seconds (default 3) | `c2 github cli run watch --interval` |

#### gh run rerun

| Option | What it does | In C2 |
|---|---|---|
| `-d, --debug[=true\|false]` | Rerun with debug logging | `c2 github cli run rerun --debug` |
| `--failed[=true\|false]` | Rerun only failed jobs, including dependencies | `c2 github cli run rerun --failed` |
| `-j, --job string` | Rerun a specific job ID from a run, including dependencies | `c2 github cli run rerun --job` |

#### gh auth login

| Option | What it does | In C2 |
|---|---|---|
| `-c, --clipboard[=true\|false]` | Copy one-time OAuth device code to clipboard | `c2 github cli auth login --clipboard` |
| `--expiring[=true\|false]` | Prefer expiring credentials that gh refreshes automatically, if the host supports them | `c2 github cli auth login --expiring` |
| `-p, --git-protocol string` | The protocol to use for git operations on this host: {ssh\|https} | `c2 github cli auth login --git-protocol` |
| `-h, --hostname string` | The hostname of the GitHub instance to authenticate with | `c2 github cli auth login --hostname` |
| `--insecure-storage[=true\|false]` | Save authentication credentials in plain text instead of credential store | `c2 github cli auth login --insecure-storage` |
| `-s, --scopes strings` | Additional authentication scopes to request | `c2 github cli auth login --scopes` |
| `--skip-ssh-key[=true\|false]` | Skip generate/upload SSH key prompt | `c2 github cli auth login --skip-ssh-key` |
| `-w, --web[=true\|false]` | Open a browser to authenticate | `c2 github cli auth login --web` |
| `--with-token[=true\|false]` | Read token from standard input | `c2 github cli auth login --with-token` |

#### gh auth status

| Option | What it does | In C2 |
|---|---|---|
| `-a, --active[=true\|false]` | Display the active account only | `c2 github cli auth status --active` |
| `-h, --hostname string` | Check only a specific hostname's auth status | `c2 github cli auth status --hostname` |
| `--jq expression` | Filter JSON output using a jq expression | `c2 github cli auth status --jq` |
| `--json fields` | Output JSON with the specified fields | `c2 github cli auth status --json` |
| `--no-refresh[=true\|false]` | Do not automatically refresh expired tokens | `c2 github cli auth status --no-refresh` |
| `-t, --show-token[=true\|false]` | Display the auth token | `c2 github cli auth status --show-token` |
| `--template string` | Format JSON output using a Go template; see "gh help formatting" | `c2 github cli auth status --template` |

## 6. Only in C2

Git and `gh` have no command for these.

### Everyday work

| C2 | What it does | With Git you would need |
|---|---|---|
| `c2` | A menu for everything; no command to remember | - |
| `c2 save` | Choose files, check for passwords and commit, in one step | `git add`, a check of your own, `git commit` |
| `c2 sync` | Get the new commits, then send yours | `git pull` and `git push` |
| `c2 undo` | Take back the last step; a second time brings it back | The right `git reset`, `git revert` or `git reflog` for each case |
| `c2 today` | What you did today and what is not sent yet | `git log` with several options |
| `c2 merge conflicts` | Goes through the conflicts file by file: mine, theirs or edit | An editor, or a merge tool |
| `c2 recover` | Lists lost commits and brings one back as a branch | `git reflog`, `git fsck`, `git branch` |
| `c2 branch compare` | What each of two branches has that the other does not | Two `git log` commands |
| `c2 branch cleanup` | Deletes the branches that are merged already | A script |

### Guided steps

| C2 | What it does |
|---|---|
| `c2 feature` | Starts a feature branch from the newest main branch |
| `c2 release` | Makes the version tag, and if you want sends it and makes a GitHub release |
| `c2 workflow cleanup` | Tidies branches and the repository in one go |
| `c2 run` | Runs your own list of steps from `.c2/workflows` |

### Safety

| C2 | What it does |
|---|---|
| `c2 security security-check` | Every safety check together |
| `c2 security secrets` | Looks for passwords and keys in your files |
| `c2 security sensitive-files` | Looks for file names such as `.env` or `id_rsa` |
| `c2 hooks install` | Adds ready-made checks before a commit or push |
| `c2 hooks status` | Which checks are active |
| `c2 hooks manage` | Turns a check on or off, or shows it |
| `c2 --dry-run <command>` | Shows what any command would do, without doing it |

### Setup and health

| C2 | What it does |
|---|---|
| `c2 init` | Recognises your kind of project and writes its settings |
| `c2 clone --setup` | Clones, recognises the project and installs what it needs |
| `c2 git-init --gitignore nodejs` | A new repository with a ready-made `.gitignore` |
| `c2 doctor` | Checks that everything is set up, and says how to repair it |
| `c2 info` | What this repository is: place, version, remotes, numbers |
| `c2 remote health` | Can the servers be reached? |
| `c2 maintenance repository-size` | How big it is, and the largest files |
| `c2 config` | The settings of this project |
| `c2 preferences` | How C2 behaves on this computer |
| `c2 completion` | The Tab key for your shell |
| `c2 update` | Gets the newest C2 |

### From another program

| C2 | What it does | The program itself |
|---|---|---|
| `c2 lfs install`, `track`, `status`, `sync` | Large files, step by step | `git lfs`, a separate program; any: `c2 git lfs` |
