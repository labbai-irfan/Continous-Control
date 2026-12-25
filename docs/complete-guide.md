# The complete C2 guide

Every C2 command, from your first day to the rare ones, in plain words.
You do not need to know Git to start.

**In a hurry?** Read parts 1 to 4. The rest is there for when you need it.
For a short table of all commands, see [commands.md](commands.md). If you know Git, see
[Git, GitHub and C2 side by side](git-comparison.md).

## Contents

1. [What C2 is, and the words it uses](#1-what-c2-is-and-the-words-it-uses)
2. [Install and set up](#2-install-and-set-up)
3. [Start a project](#3-start-a-project)
4. [Your everyday work](#4-your-everyday-work)
5. [Choose exactly what to save](#5-choose-exactly-what-to-save)
6. [Send and get commits](#6-send-and-get-commits)
7. [Branches](#7-branches)
8. [Bring branches together](#8-bring-branches-together)
9. [Fix mistakes and find lost work](#9-fix-mistakes-and-find-lost-work)
10. [Set work aside](#10-set-work-aside)
11. [Look at the past](#11-look-at-the-past)
12. [Versions and releases](#12-versions-and-releases)
13. [Remotes](#13-remotes)
14. [GitHub](#14-github)
15. [Your own workflows](#15-your-own-workflows)
16. [Safety: secrets and hooks](#16-safety-secrets-and-hooks)
17. [Several folders, submodules and large files](#17-several-folders-submodules-and-large-files)
18. [Keep everything healthy](#18-keep-everything-healthy)
19. [Settings](#19-settings)
20. [Options that work with every command](#20-options-that-work-with-every-command)
21. [When something goes wrong](#21-when-something-goes-wrong)
22. [Which command do I need?](#22-which-command-do-i-need)
23. [Files, patches and any Git command](#23-files-patches-and-any-git-command)

---

## 1. What C2 is, and the words it uses

C2 is a helper for Git. Git remembers every version of your project, but its commands
are hard to remember. C2 gives you a menu, plain words and a question before anything
risky. Underneath it runs ordinary Git, so you can use both side by side.

| Word | Meaning |
|------|---------|
| **Repository** | A project folder that Git keeps track of |
| **Commit** | One saved version of your project, with a message. "Saving" in C2 makes a commit |
| **Stage** | Choose which changes go into the next commit |
| **Branch** | A separate line of work, so you can try things without touching the main version |
| **Remote** | A copy of the project on a server, such as GitHub. The usual one is called `origin` |
| **Push** | Send your commits to the remote |
| **Pull** | Get other people's commits from the remote |
| **Merge** | Bring the work of one branch into another |
| **Conflict** | Two people changed the same lines, and you must choose what to keep |
| **Tag** | A name for one commit, usually a version such as `v1.0.0` |
| **HEAD** | The commit you are on now. `HEAD~1` is the one before it |

**How to read the examples.** `<name>` means you must put something there. `[name]`
means you may leave it out. `|` means "one of these".

---

## 2. Install and set up

You need Git 2.23 or newer and Bash 4.4 or newer.

```bash
git clone <this repository> ~/c2
mkdir -p ~/.local/bin
ln -s ~/c2/bin/c2 ~/.local/bin/c2
c2 --version
```

For macOS and Windows, see [installation.md](installation.md).

Then tell Git who you are. Your name and email are written into every commit:

```bash
c2 git-config set --global user.name "Your Name"
c2 git-config set --global user.email you@example.com
c2 doctor        # checks that everything is ready
```

### c2 help

Shows the everyday commands. Add a group to see its actions, or put `--help` after any
command for its full help.

```bash
c2 help
c2 help branches
c2 save --help
```

### c2 completion

Prints a script that lets the Tab key complete commands, options and branch names.

```bash
c2 completion bash
c2 completion zsh
```

Where to put the script: [Tab completion](installation.md#tab-completion).

---

## 3. Start a project

### c2 clone

Copies a project from a server to your computer. It checks the address, finds out what
kind of project it is and writes C2's project file. Without an address it asks you.

```bash
c2 clone
c2 clone https://github.com/owner/repo.git
c2 clone git@github.com:owner/repo.git my-app --branch develop --setup
```

| Option | What it does |
|--------|--------------|
| `--branch NAME` | Start on this branch |
| `--path DIR` | Folder to copy into (same as giving the folder after the address) |
| `--type ID` | Say what kind of project it is, such as `react`, `node` or `django` |
| `--setup` / `--no-setup` | Run the project's setup afterwards, or skip it |
| `--depth N` | Copy only the last N commits (faster for very big projects) |

### c2 git-init

Makes a new, empty repository in this folder or in a new one. The long name is
`c2 repository init`.

```bash
c2 git-init
c2 git-init my-app --gitignore nodejs
```

| Option | What it does |
|--------|--------------|
| `--branch NAME` | Name of the first branch (usually `main`) |
| `--gitignore TEMPLATE` | Add a list of files Git should ignore: `nodejs`, `python`, `react`, `flutter`, `java` or `generic` |

It refuses if the folder is already a repository.

### c2 init

Optional. Looks at an existing project, finds its languages and tools, and writes them
to `.c2/config`. This gives `c2 doctor` more to check. It does **not** create a Git
repository; that is `c2 git-init`.

```bash
c2 init
c2 init --yes --no-setup
```

| Option | What it does |
|--------|--------------|
| `--path DIR` | Use another folder |
| `--setup` / `--no-setup` | Also prepare the environment file and `.gitignore`, or skip that |
| `-y`, `--yes` | Save what was found without asking |
| `--redetect` | Replace an existing project file with a fresh look |
| `-v`, `--verbose` | Show everything it checked |

---

## 4. Your everyday work

Most days need only this:

```bash
c2 status     # what has changed?
c2 save       # save it
c2 sync       # get new commits and send yours
```

### c2

`c2` alone opens a menu. The most useful action comes first. Use the arrow keys or a
number, then Enter. **All commands** in the menu leads to everything in this guide.
`c2 menu` does the same.

### c2 status

Shows the branch you are on, what is not saved yet, what is not sent yet, and what to do
next. It changes nothing and does not use the network, so "to send" and "to get" are as
of your last sync or fetch.

```bash
c2 status
```

| Option | What it does |
|--------|--------------|
| `-s`, `--short` | One line per file |
| `--long` | Every detail, with all files and counts |
| `--json` | The same facts for scripts |

### c2 save

Saves your work in one step: choose the files, write a message, done. The commit stays on
your computer until you send it.

```bash
c2 save
c2 save -m "Fix the login button"
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message MSG` | The message, so C2 does not ask |
| `--allow-secrets` | Save even if something looks like a password or key |

Before saving, C2 looks for passwords and keys in what you added and asks first. It cannot
find every secret. Saved too early? Use `c2 undo`.

### c2 sync

Gets new commits from the remote, then sends yours. It asks once before using the network
and never overwrites other people's work.

```bash
c2 sync
c2 sync --rebase
```

| Option | What it does |
|--------|--------------|
| `--ff-only` | Stop if you and the remote both have new commits (the default) |
| `--rebase` | Put your commits on top of the new ones |
| `--merge` | Join both with a merge commit |
| `--no-push` | Only get, do not send |

You can also name a remote and branch: `c2 sync origin main`.

### c2 undo

Takes back your last step: a save, commit, amend, merge, pull, rebase, reset, cherry-pick,
revert or branch switch. It shows what will happen, asks first, and keeps your files. Run
it again to bring the step back.

```bash
c2 undo
c2 --dry-run undo     # only show what would happen
```

It does not undo a commit that is already on the remote; use `c2 revert`. It stops if you have
staged changes that could get lost; save or unstage them first. It does not cover
staging, stashes, tags or deleted branches.

### c2 today

Shows what you saved since midnight, what is not saved or sent yet, and what to do next.
It changes nothing.

```bash
c2 today
```

---

## 5. Choose exactly what to save

`c2 save` is enough for most work. Use these when you want more control.

### c2 stage

Chooses changes for the next commit. Without file names, a guide lists what has changed.
`c2 add` is the same command.

```bash
c2 stage
c2 stage src/app.js docs/
c2 stage --all
```

| Option | What it does |
|--------|--------------|
| `-a`, `-A`, `--all` | Take every change |
| `-u`, `--update` | Only files that Git already knows |
| `-N` | Show new files in `c2 diff` without choosing them yet |
| `-f` | Also take files that `.gitignore` leaves out |
| `-p`, `--select`, `--patch` | Choose parts inside a file |

### c2 unstage

Takes files off that list. Your edits stay in the files.

```bash
c2 unstage src/app.js
c2 unstage --all
```

| Option | What it does |
|--------|--------------|
| `-a`, `--all` | Clear the whole list |
| `-p`, `--select`, `--patch` | Take off parts of a file |

### c2 diff

Shows the changed lines. It changes nothing.

```bash
c2 diff                 # a guide asks what to show
c2 diff --staged        # only what is ready to commit
c2 diff --stat main     # short comparison with main
c2 diff v1.0.0 v1.1.0   # compare two versions
c2 diff -- src/         # only this folder
```

| Option | What it does |
|--------|--------------|
| `--staged`, `--cached` | Only the changes chosen for the next commit |
| `--stat` | A short summary for each file |
| `--name-only`, `--name-status` | Only the file names |
| `-w` | Ignore changes in spaces |
| `--word-diff` | Mark changed words instead of lines |

### c2 commit

Saves only what you staged. `c2 save` does both steps for you.

```bash
c2 commit -m "Fix login redirect"
c2 commit --all -m "Add search"
c2 commit -am "Add search"      # the same, shorter
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message MSG` | The message. A second `-m` adds a paragraph |
| `-F FILE` | Take the message from a file |
| `-a`, `--all` | Stage everything first |
| `--amend` | Change the last commit instead, like `c2 amend` |
| `--author`, `--date` | Record another person or date |
| `-s` | Add a "Signed-off-by" line |
| `-S` | Sign it with your key |
| `-n`, `--no-verify` | Skip the hooks |
| `--allow-empty` | Commit without any change |
| `--fixup REF` | Mark it as a correction of an older commit |
| `--allow-secrets` | Commit even if something looks like a password or key |

### c2 amend

Changes your **last** commit: a better message, or files you forgot (stage them first).

```bash
c2 amend -m "Better message"
c2 amend --no-edit
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message MSG` | New message |
| `--no-edit` | Keep the message, only add the staged changes |
| `-a`, `--all` | Stage everything first |
| `--reset-author` | Make yourself the author |
| `--allow-secrets` | Go on even if something looks like a password or key |

**Careful:** if the commit was already sent, you must type "yes", and then send it with
`c2 push --force`.

### c2 restore

**Throws away changes you have not saved.** They cannot be brought back. You always see a
list first and must confirm.

```bash
c2 restore src/app.js
c2 restore --all
c2 restore config.yml --source main     # copy main's version of the file
```

| Option | What it does |
|--------|--------------|
| `-a`, `--all` | The whole project |
| `-s`, `--source REF` | Take the file from a branch, tag or commit |
| `--include-staged` | Also throw away staged changes |
| `-u`, `--untracked` | Also delete new files |
| `-p`, `--patch` | Choose the pieces to throw away |

---

## 6. Send and get commits

`c2 sync` does both. These do one part each. They all use the network, so they ask first.

### c2 fetch

Downloads news from the remote without changing your files or your branch.

```bash
c2 fetch
c2 fetch --all --prune
```

| Option | What it does |
|--------|--------------|
| `--all` | From every remote |
| `-p`, `--prune` | Forget remote branches that were deleted there (on by default) |
| `-t`, `--tags` | Also get all tags |
| `--depth N`, `--unshallow` | Get only the last N commits, or the whole history after all |

### c2 pull

Gets the remote's commits into your current branch. If both sides have new commits, it
stops and explains your choices.

```bash
c2 pull
c2 pull --rebase
```

| Option | What it does |
|--------|--------------|
| `--ff-only` | Only when no joining is needed (the default) |
| `-r`, `--rebase` | Put your commits on top of the new ones |
| `--merge` | Join both with a merge commit |
| `--autostash` | Put unsaved changes aside meanwhile |

### c2 push

Sends your commits to the remote.

```bash
c2 push
c2 push -u origin my-branch     # the first time for a new branch
c2 push origin --delete old     # delete the branch "old" on the remote
```

| Option | What it does |
|--------|--------------|
| `-u`, `--set-upstream` | Connect your branch to the one on the remote |
| `-f`, `--force` | Replace the remote's version. You must type the branch name, and it refuses if someone else changed it |
| `--tags` | Also send tags |
| `--all` | Send every branch |
| `-d`, `--delete` | Delete a branch or tag on the remote. You must type its name |
| `--no-verify` | Skip the hook |

**Careful:** `--force` can remove commits that other people need.

---

## 7. Branches

A branch lets you work on one thing without disturbing the rest. A simple rhythm:
`c2 feature "Login page"`, save your work, send it, merge it, then clean up.

### c2 feature

Starts a branch for a new piece of work from the main branch. The name is tidied:
"Login Page" becomes `feature/login-page`.

```bash
c2 feature "Login Page"
c2 feature fix/crash --base develop
```

| Option | What it does |
|--------|--------------|
| `--base B` | Start from another branch |
| `--no-switch` | Create it but stay where you are |

### c2 switch

Goes to another branch. Without a name, you choose from a menu. Unsaved changes come with
you, and Git refuses if they would be overwritten. The long name is `c2 branch switch`.

```bash
c2 switch
c2 switch main
c2 switch -                 # back to the last branch
c2 switch -c new-branch     # make it and go there
```

| Option | What it does |
|--------|--------------|
| `-c`, `--create NAME` | Make a new branch |
| `-d`, `--detach` | Look at an old commit without a branch |

### c2 branch list

Shows your branches, newest first, with how many commits there are to send or get. The
current one has a `*`. `c2 branch` alone does the same.

```bash
c2 branch
c2 branch list --all
```

| Option | What it does |
|--------|--------------|
| `-a`, `--all` | Yours and the remote's |
| `-r`, `--remote` | Only the remote's |
| `-v` | Also the last commit of each |
| `--show-current` | Only the name of the current branch |
| `--merged`, `--no-merged` | Only branches that are, or are not, merged already |
| `--contains REF` | Only branches that have this commit |

Git's `c2 branch -d NAME`, `-D NAME`, `-m NEW` and `-u origin/main` work too.

### c2 branch create

Creates a branch with exactly the name you give and goes to it. You can start from a tag or
an older commit.

```bash
c2 branch create hotfix/crash v1.2.0
```

| Option | What it does |
|--------|--------------|
| `--no-switch` | Stay on the current branch |

### c2 branch rename

Gives a branch a new name on your computer. The one on the remote keeps its old name.

```bash
c2 branch rename better-name
c2 branch rename old-name new-name
```

### c2 branch compare

Shows which commits and files differ between two branches. It changes nothing.

```bash
c2 branch compare main
c2 branch compare main feature/login
```

### c2 branch delete

Deletes a branch on your computer, after asking. It refuses if the branch has work that is
not merged anywhere.

```bash
c2 branch delete feature/done
```

| Option | What it does |
|--------|--------------|
| `-f`, `--force` | Delete it even with unmerged work (you must type its name) |

### c2 branch upstream

Shows or sets the remote branch that belongs to yours. `c2 pull`, `push` and `sync` use it.

```bash
c2 branch upstream
c2 branch upstream origin/main
```

| Option | What it does |
|--------|--------------|
| `--unset` | Remove the connection |
| `--branch NAME` | Do it for another branch |

### c2 branch cleanup

Finds branches that are already merged and deletes them after one question. It never deletes
the current branch, the main branch or your protected branches.

```bash
c2 branch cleanup
```

| Option | What it does |
|--------|--------------|
| `--base B` | Compare with another branch |

### c2 workflow cleanup

A bigger tidy-up: forgets deleted remote branches, deletes merged branches, clears old
worktree records and runs maintenance. Each deletion asks first.

```bash
c2 --dry-run workflow cleanup     # look first
c2 workflow cleanup
```

| Option | What it does |
|--------|--------------|
| `--base B` | The branch that counts as "merged into" |

---

## 8. Bring branches together

### c2 merge

Brings another branch into the one you are on. It shows the incoming commits first.

```bash
c2 switch main
c2 merge feature/login-page
```

| Option | What it does |
|--------|--------------|
| `--no-ff` | Always make a merge commit |
| `--ff-only` | Only when no merge commit is needed |
| `--squash` | Turn everything into one change; then run `c2 commit` |

### c2 merge conflicts

Helps when two versions clash. It goes through the files one by one: keep mine, keep theirs,
or edit. "Mine" is always your own work. It also works for a rebase, cherry-pick, revert or
stash.

```bash
c2 merge conflicts
```

| Option | What it does |
|--------|--------------|
| `--list` | Only list the files |
| `--tool` | Open the merge program set in Git |

### c2 merge continue

Finishes the merge after every conflict is solved and staged.

```bash
c2 merge continue
```

| Option | What it does |
|--------|--------------|
| `--no-edit` | Keep the ready-made message |

### c2 merge abort

Cancels the merge and goes back to how it was. Conflicts you already solved are lost, so it
asks first.

```bash
c2 merge abort
```

### c2 rebase

Moves your commits on top of another branch, which gives a straight history. It **rewrites
commits**, so use it on work you have not shared.

```bash
c2 rebase main
```

| Option | What it does |
|--------|--------------|
| `--onto NEWBASE` | Move the commits onto a different place |
| `--autostash` | Set unsaved changes aside and bring them back afterwards |

If the commits were already sent, you must type "yes" and later use `c2 push --force`.

### c2 rebase interactive

Tidy your recent commits in your text editor: reorder, join, reword or drop them.

```bash
c2 rebase interactive -n 3
```

| Option | What it does |
|--------|--------------|
| `-n N` | The last N commits |

### c2 rebase continue

Goes on after you solved and staged a conflict. `--no-edit` keeps the messages.

```bash
c2 rebase continue
```

### c2 rebase skip

Leaves out the commit that is causing trouble. Its changes are removed, so it asks first.

```bash
c2 rebase skip
```

### c2 rebase abort

Cancels the rebase. Your branch is exactly as it was before.

```bash
c2 rebase abort
```

---

## 9. Fix mistakes and find lost work

Start with [`c2 undo`](#c2-undo). It solves most mistakes. These are for the other cases.

### c2 revert

Makes a **new** commit that cancels an older one. This is the safe way when the commit was
already sent.

```bash
c2 revert HEAD
c2 revert 3f2a9c1
```

| Option | What it does |
|--------|--------------|
| `--no-commit` | Make the change but do not commit it yet |
| `--mainline N` | Needed for a merge commit, usually `1` |
| `--continue`, `--abort`, `--skip` | After a conflict: go on, cancel, or leave this one out |

### c2 reset

Moves your branch back to another commit. An undo command is printed first.

```bash
c2 reset --soft HEAD~1     # remove the last commit, keep its changes staged
c2 reset HEAD~1            # the same, but not staged
```

| Option | What it does |
|--------|--------------|
| `--soft` | Keep the changes, staged |
| `--mixed` | Keep the changes, not staged (the default) |
| `--hard` | **Throw the changes away.** Unsaved work is lost. You must type "yes" |

### c2 recover

Lists commits that seem lost, for example after a reset. Give one of the numbers to bring it
back as a new branch.

```bash
c2 recover
c2 recover 3f2a9c1 restored-work
```

### c2 cherry-pick

Copies single commits from another branch to yours.

```bash
c2 cherry-pick 3f2a9c1
```

| Option | What it does |
|--------|--------------|
| `-x` | Note the original commit in the message |
| `--no-commit` | Make the changes but do not commit yet |
| `--continue`, `--abort`, `--skip` | After a conflict: go on, cancel, or leave this one out |

---

## 10. Set work aside

A stash is a drawer for unfinished work. Use it when you must do something else first.

### c2 stash create

Puts your unsaved changes in the drawer. The folder is then clean. `c2 stash save` and
`c2 stash push` are the same.

```bash
c2 stash create -m "half-done login"
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message MSG` | A note, so you know what it is |
| `-u`, `--include-untracked` | Also new files |
| `--keep-index` | Leave staged changes in place |

### c2 stash list

Shows what is in the drawer. `c2 stash` alone does the same.

```bash
c2 stash list
```

### c2 stash show

Shows the changes inside. Add `--stat` for only the file names.

```bash
c2 stash show 1
```

### c2 stash pop

Brings the newest one back and takes it out of the drawer. Give a number for an older one.
If there is a conflict, it stays in the drawer, so nothing is lost.

```bash
c2 stash pop
c2 stash pop 1
```

### c2 stash apply

Brings it back but also keeps a copy in the drawer.

```bash
c2 stash apply
```

### c2 stash branch

Makes a new branch and brings the stash back there. Useful when `c2 stash pop` gives conflicts.

```bash
c2 stash branch login-work
```

### c2 stash drop

Deletes one stash, after asking. Without a number: the newest.

```bash
c2 stash drop 2
```

### c2 stash clear

Deletes every stash, after asking.

```bash
c2 stash clear
```

### c2 stash cleanup

Deletes stashes. It asks first.

```bash
c2 stash cleanup --drop 1
c2 stash cleanup --clear
```

| Option | What it does |
|--------|--------------|
| `--drop REF` | Delete one |
| `--clear` | Delete all |

---

## 11. Look at the past

None of these change your work, except `c2 bisect`, which moves you between commits while
you search.

### c2 log

Recent commits with date and author. Commits you have not sent yet are marked.

```bash
c2 log
c2 log -10 --oneline
c2 log --author "Sam" --since "1 month ago"
c2 log main..feature/login    # what main does not have
c2 log -- src/app.js          # only this file
```

| Option | What it does |
|--------|--------------|
| `-10`, `-n 10`, `--number 10` | How many |
| `--oneline` | Only the number and the message |
| `--graph` | Draw the branches |
| `--all` | Every branch |
| `--stat`, `--name-only`, `--name-status` | Also the changed files |
| `-p`, `--patch` | Also the changed lines |
| `--author A` | Only this person |
| `--grep TEXT` | Only messages with this text |
| `--since DATE`, `--until DATE` | Only after or before this date |
| `--merges`, `--no-merges` | Only merges, or none |
| `--reverse` | Oldest first |
| `--follow` | Follow a file that was renamed |

### c2 blame

Shows who last changed each line of a file, and when.

```bash
c2 blame src/app.js
c2 blame src/app.js -L 40,60
```

| Option | What it does |
|--------|--------------|
| `-L FROM,TO` | Only these lines |
| `-w` | Ignore changes in spaces |
| `-C` | Also find lines that came from other files |

### c2 contributors

Counts the commits of each person.

```bash
c2 contributors
c2 contributors --since "3 months ago"
```

| Option | What it does |
|--------|--------------|
| `--since DATE` | Only after this date |
| `-e`, `--email` | Also show email addresses |
| `--all` | Every branch |
| `--no-merges` | Do not count merges |

### c2 commits history

The same idea, but one short line per commit.

```bash
c2 commits history -n 50 --graph
```

| Option | What it does |
|--------|--------------|
| `-n`, `--number N` | How many |
| `--graph` | Draw the branches |

### c2 show

Everything about one commit. Without a name, the latest.

```bash
c2 show
c2 show v1.0.0 --stat
```

| Option | What it does |
|--------|--------------|
| `--stat` | Only the list of files |

### c2 search

Finds something in the project or its past.

```bash
c2 search message "login"        # in commit messages
c2 search code "API_KEY"         # commits that added or removed this text
c2 search content "TODO"         # in the files as they are now
c2 search file src/app.js        # the history of one file
c2 search author "Sam"           # commits by a person
```

### c2 reflog

A diary of every place you have been, also commits that seem lost. Useful before
`c2 recover`.

```bash
c2 reflog
c2 reflog -n 50
```

| Option | What it does |
|--------|--------------|
| `-n`, `--number N` | How many |

### c2 bisect

Finds the commit that brought a bug. You name one bad and one good commit. C2 takes you to
one in the middle; you test it and say good or bad, until one is left.

```bash
c2 bisect start HEAD v1.0.0     # bad now, good in v1.0.0
c2 bisect good                  # this one works
c2 bisect bad                   # this one is broken
c2 bisect skip                  # cannot test this one
c2 bisect run ./test.sh         # or let a script test them
c2 bisect log                   # what was tested so far
c2 bisect reset                 # finish and go back
```

Save or stash your changes first.

---

## 12. Versions and releases

### c2 release

Makes a release step by step: checks, suggests a version, makes the tag, and offers to send
it and publish it on GitHub. Your work must be saved first. The long name is
`c2 workflow release`.

```bash
c2 release
c2 release v1.3.0
```

| Option | What it does |
|--------|--------------|
| `--draft` | Also make a draft release on GitHub (needs `gh`) |

### c2 tag create

Names a commit, usually with a version.

```bash
c2 tag create v1.2.0 -m "Release 1.2.0"
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message MSG` | A message |
| `-l`, `--lightweight` | Only a name, no message |
| `-s`, `--sign` | Sign it with your GPG key |

### c2 tag list

Lists tags, newest first. `c2 tag` alone does the same.

```bash
c2 tag list "v1.*"
```

### c2 tag push

Sends one tag, or all with `--all`. Published tags are hard to take back, so it asks first.

```bash
c2 tag push v1.2.0
```

### c2 tag delete

Deletes a tag on your computer, after asking.

```bash
c2 tag delete v1.2.0
```

| Option | What it does |
|--------|--------------|
| `--remote` | Also on the usual remote |
| `--remote=REMOTE` | Also on this remote |

---

## 13. Remotes

Most projects have one remote, `origin`, and you never need to change it.

### c2 remote list

Shows the remotes and their addresses, with passwords hidden. `c2 remote` alone does the
same.

```bash
c2 remote list
```

### c2 remote add

Connects the project to a server.

```bash
c2 remote add origin git@github.com:owner/repo.git
```

### c2 remote update

Changes the address of a remote, after asking. It does not download anything; that is
`c2 fetch`.

```bash
c2 remote update origin git@github.com:owner/new-repo.git
```

### c2 remote remove

Removes the connection, after asking. No commits are lost.

```bash
c2 remote remove upstream
```

### c2 remote rename

```bash
c2 remote rename origin upstream
```

### c2 remote prune

Forgets branches that were deleted on the server. Your own branches stay.

```bash
c2 remote prune
```

### c2 remote health

Checks that the remotes answer and that no password is stored in an address.

```bash
c2 remote health
```

---

## 14. GitHub

These need GitHub's own program, [`gh`](https://cli.github.com). `c2 gh` is a short form of
`c2 github`.

### c2 github auth

Your GitHub login. C2 never asks you to paste a token.

```bash
c2 github auth               # who is logged in?
c2 github auth login         # log in through the browser
c2 github auth setup-git     # let Git use this login
c2 github auth logout
```

### c2 pr

Pull requests: ask others to check your branch and merge it. The long name is
`c2 github pull-request`.

```bash
c2 pr                        # open ones
c2 pr status                 # the ones about you
c2 pr create --fill          # open one for this branch
c2 pr view 42
c2 pr checkout 42            # try it on your computer
```

| Option for `create` | What it does |
|---------------------|--------------|
| `--base B` | The branch to merge into |
| `--title T`, `--body TEXT` | Title and description |
| `--fill` | Use your commit messages for both |
| `--draft` | Not ready for review yet |

### c2 github repo

Repositories on GitHub. The long name is `c2 github repository`.

```bash
c2 github repo                              # about this one
c2 github repo create my-app --private --push
c2 github repo clone owner/repo
c2 github repo browse                       # open in the browser
```

| Option for `create` | What it does |
|---------------------|--------------|
| `--private` | Only you and people you invite (the default) |
| `--public` | Everyone can see it |
| `--push` | Send your current branch right away |

### c2 github issues

```bash
c2 github issues                            # open issues
c2 github issues create --title "Login fails" --body "On Safari"
c2 github issues view 17
c2 github issues close 17
```

`--title T` and `--body TEXT` fill in the new issue. Creating and closing ask first.

### c2 github actions

The automatic checks that run on GitHub.

```bash
c2 github actions                           # recent runs
c2 github actions view 123456 --log
c2 github actions watch 123456              # follow it live
c2 github actions rerun 123456
c2 github actions workflows                 # which ones exist
```

| Option | What it does |
|--------|--------------|
| `--limit N` | How many runs to list (default 10) |
| `--log` | The full log of a run |

### c2 github releases

Releases on GitHub. Send the tag first with `c2 tag push`.

```bash
c2 github releases
c2 github releases view v1.2.0
c2 github releases create v1.2.0 --generate-notes
```

| Option for `create` | What it does |
|---------------------|--------------|
| `--notes TEXT` | Your own notes |
| `--generate-notes` | Let GitHub write them |
| `--draft` | Save it without publishing |
| `--prerelease` | Mark it as a test version |

### c2 github cli

Runs any other command of GitHub's program `gh`, with any option. It asks before a change.

```bash
c2 github cli label list
c2 github cli pr merge 5 --squash
```

---

## 15. Your own workflows

### c2 run

Runs a list of C2 commands that you wrote in a file. Without a name, it lists the workflows
you have.

Put one command on each line in `.c2/workflows/<name>` in your project, or in
`~/.config/c2/workflows/<name>` for all projects. For example, `.c2/workflows/review`:

```text
# quick look before saving
status
diff --stat
```

```bash
c2 run
c2 run review
c2 --dry-run run review
```

- Allowed: `status`, `info`, `diff`, `doctor`, `log`, `reflog`, `search`, `stage`, `unstage`,
  `commit` and `save`. Risky and network commands are refused.
- If it changes something, it shows the steps and asks once.
- It stops at the first step that fails.
- Quotes do not work, so a message must be one word: `commit -m wip`.

---

## 16. Safety: secrets and hooks

The checks run on your computer and upload nothing. They cannot find everything.

### c2 security security-check

Runs every check: secrets, private files, very large files, and private files in the past.
`c2 security` alone does the same.

```bash
c2 security
```

### c2 security secrets

Looks for passwords, keys and tokens. It shows the file and line, never the secret itself.

```bash
c2 security secrets
```

| Option | What it does |
|--------|--------------|
| `--history` | Also look in old commits (slow) |

### c2 security sensitive-files

Finds files whose names suggest private data, such as `.env` or key files.

```bash
c2 security sensitive-files
```

### c2 hooks install

Hooks are small checks that Git runs by itself.

| Hook | What it does |
|------|--------------|
| `pre-commit` | Stops private files, secrets and unsolved conflicts |
| `commit-msg` | Stops empty messages |
| `pre-push` | Basic checks before sending |

```bash
c2 hooks install pre-commit
c2 hooks install --all
```

If you already have a different hook, it asks and keeps a copy.

### c2 hooks status

Shows which hooks are installed and working. `c2 hooks` alone does the same.

```bash
c2 hooks status
```

### c2 hooks manage

Turns a hook off or on, shows it, or removes it.

```bash
c2 hooks manage disable pre-push
c2 hooks manage enable pre-push
c2 hooks manage show pre-commit
c2 hooks manage remove pre-commit
```

---

## 17. Several folders, submodules and large files

You may never need this part.

### c2 worktree create

Opens another branch in a **second folder**, so you can work on two at once.

```bash
c2 worktree create ../hotfix hotfix/crash
c2 worktree create ../experiment --new-branch experiment main
```

| Option | What it does |
|--------|--------------|
| `--new-branch NAME` | Make a new branch for it |

### c2 worktree list

Lists those folders. `c2 worktree` alone does the same.

```bash
c2 worktree list
```

### c2 worktree remove

Deletes such a folder, after asking. It refuses if there is unsaved work in it.

```bash
c2 worktree remove ../hotfix
```

| Option | What it does |
|--------|--------------|
| `-f`, `--force` | Delete it even with unsaved work (you must type "yes") |

### c2 worktree prune

Forgets folders that you deleted by hand. It asks first.

```bash
c2 worktree prune
```

### c2 submodule add

Puts another repository inside this one.

```bash
c2 submodule add https://github.com/me/library.git libs/library
```

| Option | What it does |
|--------|--------------|
| `-b`, `--branch BRANCH` | Follow this branch of the other repository |

### c2 submodule status

A submodule is another repository inside yours. This shows the state of each one.
`c2 submodule` alone does the same.

```bash
c2 submodule status
```

### c2 submodule init

Prepares the submodules that the project lists. Then run `c2 submodule update`.

```bash
c2 submodule init
```

### c2 submodule update

Downloads them in the version your project expects.

```bash
c2 submodule update
```

| Option | What it does |
|--------|--------------|
| `--remote` | Take the newest version instead; commit the result |
| `--no-recursive` | Leave out submodules inside submodules |

### c2 submodule sync

Use it when the address of a submodule changed. Then run `c2 submodule update`.

```bash
c2 submodule sync
```

### c2 lfs install

Git LFS keeps big files, such as videos, out of the normal history. It needs the `git-lfs`
program. This turns it on.

```bash
c2 lfs install
```

| Option | What it does |
|--------|--------------|
| `--local` | Only for this project |

### c2 lfs track

Chooses which files LFS keeps. Without a pattern, it lists them. Keep the quotes, and commit
`.gitattributes` afterwards.

```bash
c2 lfs track "*.psd" "*.mp4"
```

### c2 lfs status

Shows the LFS files and settings.

```bash
c2 lfs status
```

### c2 lfs sync

Downloads the big files, after asking.

```bash
c2 lfs sync
```

| Option | What it does |
|--------|--------------|
| `--push` | Also send yours |

---

## 18. Keep everything healthy

### c2 doctor

Checks C2, Git and your project, and says what to do about each problem. It changes nothing.
**Not sure what is wrong? Start here.**

```bash
c2 doctor
```

| Option | What it does |
|--------|--------------|
| `--full` | Also the slow checks, and contact the remotes |
| `-v`, `--verbose` | Explain every check |
| `--json` | The report for scripts |

### c2 info

What this repository is: folder, branch, latest commit, remotes and counts. It changes
nothing.

```bash
c2 info
```

| Option | What it does |
|--------|--------------|
| `-v`, `--verbose` | More details |
| `--json` | For scripts |

### c2 update

Gets the newest version of C2 itself. It shows what is new and asks first. For new commits in
your project, use `c2 sync`.

```bash
c2 update
```

| Option | What it does |
|--------|--------------|
| `--check` | Only say whether there is a new version |

### c2 maintenance repository-size

Shows how much space the project uses and its largest files. `c2 maintenance` alone does the
same, and `c2 maint` is a short form.

```bash
c2 maintenance repository-size -n 25
```

| Option | What it does |
|--------|--------------|
| `-n`, `--number N` | How many files (default 10) |

### c2 maintenance gc

Packs Git's data to save space.

```bash
c2 maintenance gc
```

| Option | What it does |
|--------|--------------|
| `--aggressive` | Stronger and slower |
| `--prune-now` | Delete lost commits right away |

**Careful:** after either option, `c2 recover` can no longer find lost commits. Both ask first.

### c2 maintenance fsck

Checks that Git's data is not damaged. It changes nothing.

```bash
c2 maintenance fsck
```

| Option | What it does |
|--------|--------------|
| `--full` | Check every object |

### c2 maintenance prune

**Deletes data that nothing uses any more**, such as lost commits. It asks first.

```bash
c2 maintenance prune
```

| Option | What it does |
|--------|--------------|
| `--reflog` | Also clear the diary that `c2 recover` needs (you must type "yes") |

---

## 19. Settings

There are three kinds, and they never mix:

| Command | About | Stored in |
|---------|-------|-----------|
| `c2 preferences` | How C2 behaves on this computer | `~/.config/c2/config` |
| `c2 config` | What this project is | `.c2/config` in the project |
| `c2 git-config` | Git's own settings, such as your name | Git's files |

### c2 preferences

One setting, `interaction.mode`:

- `auto`: ask only when something is needed (the default)
- `interactive`: offer menus and questions
- `direct`: never ask; you must give every option

```bash
c2 preferences
c2 preferences get interaction.mode
c2 preferences set interaction.mode interactive
```

There are more settings, such as the main branch and protected branches, which you change by
editing the file. See [configuration.md](configuration.md).

### c2 config

Shows or changes what `c2 init` found out about this project.

```bash
c2 config
c2 config get languages
c2 config set package_managers pnpm
c2 config validate          # is the file correct?
```

`--path DIR` looks at another folder.

### c2 git-config show

Shows the common Git settings and where each one comes from. `c2 git-config` alone does the
same.

```bash
c2 git-config
```

The five `c2 git-config` commands share these options:

| Option | What it does |
|--------|--------------|
| `--local` | This project only (the default when you change something) |
| `--global` | All your projects |
| `--system` | Everyone on this computer |
| `--path DIR` | Another project folder |
| `--origin` | Also show the file it comes from (`show`, `get`, `list`) |

### c2 git-config get

Shows one setting. `--all` shows every value if there are several.

```bash
c2 git-config get user.email
```

### c2 git-config set

Changes one setting. With `--global` or `--system` it asks first; `--yes` (`-y`) answers in
advance.

```bash
c2 git-config set --global user.name "Ada Lovelace"
```

### c2 git-config unset

Removes one setting. `--all` removes every value, and `--yes` (`-y`) answers in advance.

```bash
c2 git-config unset user.signingKey
```

### c2 git-config list

Lists every Git setting, with secrets hidden.

```bash
c2 git-config list --global
```

---

## 20. Options that work with every command

Put these **before** the command: `c2 --dry-run save -m "test"`.

| Option | What it does |
|--------|--------------|
| `-n`, `--dry-run` | Show what would happen, change nothing. The best way to try something |
| `-y`, `--yes` | Answer yes to every question. Use it with care |
| `-v`, `--verbose` | Show more details |
| `-q`, `--quiet` | Show only errors |
| `--interactive` | Use menus and questions this time |
| `--direct`, `--no-interactive` | No menus or questions this time |
| `--no-color` | No colors |
| `-h`, `--help` | Help |
| `-V`, `--version` | The version of C2 |

**In a script** nobody can answer questions. Give every option, and add `--yes` where C2 needs
a yes, for example `c2 --yes sync`.

---

## 21. When something goes wrong

1. Read the message. C2 usually says what to do next.
2. Run `c2 status`, then `c2 doctor`.
3. Did your last step cause it? Run `c2 undo`.

| What happened | What to do |
|---------------|------------|
| "Did you mean ...?" | You mistyped a command. Nothing was run |
| Not a Git repository | Go to your project folder, or use `c2 clone` or `c2 git-init` |
| Nothing to commit | Choose files with `c2 stage`, or use `c2 save` |
| The push was refused | Get the new commits first: `c2 sync` |
| You and the remote both have new commits | `c2 sync --rebase` or `c2 sync --merge` |
| A conflict | `c2 merge conflicts`, then `c2 merge continue`, or `c2 merge abort` to cancel |
| A conflict in a rebase | `c2 merge conflicts`, then `c2 rebase continue`, or `c2 rebase abort` |
| A commit is gone | `c2 recover` |
| A password was saved | If you have not sent it: `c2 undo`, then take it out of the file. If you have: change the password now |

More answers: [troubleshooting.md](troubleshooting.md).

For scripts, every command ends with a number:

| Number | Meaning |
|--------|---------|
| 0 | It worked |
| 1 | Something unexpected went wrong |
| 2 | Wrong or missing option |
| 3 | A program is missing |
| 4 | Something you gave is not valid, or a security check found something |
| 5 | A Git command failed |
| 6 | A GitHub command failed |
| 7 | You cancelled |
| 8 | The repository is not in the right state for this |

---

## 22. Which command do I need?

| I want to... | Command |
|--------------|---------|
| see what has changed | `c2 status` |
| save my work | `c2 save` |
| send it and get new work | `c2 sync` |
| take back my last step | `c2 undo` |
| start something new | `c2 feature "Name"` |
| go to another branch | `c2 switch` |
| bring a branch into this one | `c2 merge <branch>` |
| solve a conflict | `c2 merge conflicts` |
| put unfinished work aside | `c2 stash create` |
| get it back | `c2 stash pop` |
| change my last commit message | `c2 amend -m "New message"` |
| cancel a commit I already sent | `c2 revert <commit>` |
| throw away changes in a file | `c2 restore <file>` |
| find a lost commit | `c2 recover` |
| see what I did today | `c2 today` |
| see old commits | `c2 log` |
| find a text or a file | `c2 search` |
| open a pull request | `c2 pr create` |
| make a release | `c2 release` |
| delete old branches | `c2 branch cleanup` |
| check for passwords | `c2 security` |
| check that all is well | `c2 doctor` |
| get the newest C2 | `c2 update` |

---

## 23. Files, patches and any Git command

### c2 move

Renames or moves files, ready for the next commit. `c2 mv` is the same.

```bash
c2 move old.txt new.txt
c2 move a.js b.js src/
```

| Option | What it does |
|--------|--------------|
| `-f`, `--force` | Overwrite a file with that name, after asking |
| `-k` | Skip files that cannot be moved |

### c2 remove

Deletes files, ready for the next commit. It asks first. `c2 rm` is the same.

```bash
c2 remove old.txt
c2 remove --keep .env     # Git forgets it, the file stays
```

| Option | What it does |
|--------|--------------|
| `--keep`, `--cached` | Keep the file on your computer |
| `-r`, `--recursive` | Needed for a folder |
| `-f`, `--force` | Also when it has unsaved changes |

### c2 clean

Deletes new files that were never saved. It shows the list and asks.

```bash
c2 clean -n      # only look
c2 clean -d      # folders too
```

| Option | What it does |
|--------|--------------|
| `-n`, `--preview` | Only show the list |
| `-d` | Folders too |
| `-x` | Ignored files too, such as `.env` |
| `-X` | Only ignored files |
| `-e PATTERN` | Keep these |

**Careful:** these files cannot be brought back.

### c2 patch

Turns commits into files that you can send, and uses files that you got.

```bash
c2 patch create -3 -o patches
c2 patch apply patches/*.patch
c2 patch apply fix.diff --check
```

| Option | What it does |
|--------|--------------|
| `-3`, `-n 3` | The last 3 commits |
| `-o`, `--output DIR` | Where to put the files |
| `--check` | Only test if it fits |
| `--continue`, `--skip`, `--abort` | After a conflict: go on, leave this one out, or stop |

### c2 export

Saves one version as a zip or tar file, without the history.

```bash
c2 export project.zip
c2 export app-1.0.zip v1.0.0 --prefix app-1.0
```

| Option | What it does |
|--------|--------------|
| `--prefix NAME` | Put everything in a folder with this name |

### c2 note

Adds text to a commit without changing the commit.

```bash
c2 note add -m "Tested on Linux"
c2 note
c2 note list
c2 note remove
```

| Option | What it does |
|--------|--------------|
| `-m`, `--message TEXT` | The text |
| `-f`, `--force` | Replace the note that is there |

### c2 git

Runs **any** Git command with **any** option, for everything that has no C2 command.
C2 asks first when it can lose work. It does not look for passwords here.

```bash
c2 git describe --tags
c2 git log --graph --all -10
c2 --dry-run git reset --hard HEAD~1     # only show it
```

[Git, GitHub and C2 side by side](git-comparison.md) lists every Git command and option.
