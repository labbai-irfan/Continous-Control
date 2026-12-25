# Test C2 yourself

Try every feature of C2 with your own hands. Each step has a command, what to press, and what
should happen. Tick the box when it is right.

Everything happens in a practice folder, `~/c2-test`, with a pretend server inside it. Your real
projects and your real Git settings are not touched. You can stop after any part and
go on later.

For what each command means, see [the complete guide](complete-guide.md).

## How to read a step

- [ ] `the command you type`
  - **Do:** what to press, if C2 asks something
  - **Expect:** what should happen. Words in **bold quotes**, such as **"nothing to save"**, appear on your screen

Times, dates and commit numbers such as `3f2a9c1` are different for you. That is fine.
When a step says that C2 stops or refuses, stopping **is** the right result.

## Before you start

Copy this into a terminal. **Do it again in every new terminal** that you use for these tests,
because it keeps your real settings safe:

```bash
mkdir -p ~/c2-test
cd ~/c2-test
export GIT_CONFIG_GLOBAL=~/c2-test/gitconfig
export XDG_CONFIG_HOME=~/c2-test/settings
```

Make the pretend server, once:

```bash
git init -q --bare -b main server.git
```

**Do parts 1 and 2 first.** After that, you can do the other parts in any order. Each one makes its
own project, and starts by going to the practice folder.

To do a part again, delete its folder first, for example `rm -rf ~/c2-test/save-test`. For part 5,
delete `team`, `friend` and `server.git` in that folder, and make the server again.

## Contents

1. [First look](#1-first-look)
2. [Your name and Git settings](#2-your-name-and-git-settings)
3. [Start a project](#3-start-a-project)
4. [Save, look and undo](#4-save-look-and-undo)
5. [Send and get work](#5-send-and-get-work)
6. [Branches](#6-branches)
7. [Conflicts and rebase](#7-conflicts-and-rebase)
8. [Fix mistakes](#8-fix-mistakes)
9. [Set work aside](#9-set-work-aside)
10. [Look at the past](#10-look-at-the-past)
11. [Tags, releases and workflows](#11-tags-releases-and-workflows)
12. [Safety checks and hooks](#12-safety-checks-and-hooks)
13. [Extra folders, submodules and large files](#13-extra-folders-submodules-and-large-files)
14. [Maintenance, settings and options](#14-maintenance-settings-and-options)
15. [GitHub](#15-github)
16. [Clean up](#16-clean-up)
17. [What this list covers](#17-what-this-list-covers)

---

## 1. First look

No project is needed yet.

- [ ] `c2 --version`
  - **Expect:** The version: **"C2 0.1.0"**.
- [ ] `c2 --help`
  - **Expect:** The everyday commands, the options and all groups. It starts with **"Everyday commands:"**.
- [ ] `c2 help branches`
  - **Expect:** Every action of one group, for example **"Create a branch and switch to it"**.
- [ ] `c2 save --help`
  - **Expect:** The full help of one command, with examples.
- [ ] `c2 statsu`
  - **Expect:** A typing mistake. Nothing runs, and C2 suggests **"Did you mean: c2 status"**.
- [ ] `c2 status`
  - **Expect:** You are not in a project, so C2 stops: **"This command needs a Git repository."** It tells you about `c2 clone` and `c2 git-init`.
- [ ] `c2 completion bash | head -n 3`
  - **Expect:** The first lines of the script for the Tab key.

---

## 2. Your name and Git settings

These go into the practice settings file, not into your real ones.

- [ ] `c2 git-config set --global user.name "Test Person"`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 explains what will change and asks. Then: **"Set user.name = Test Person"**.
- [ ] `c2 git-config set --global user.email test@example.com`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The same for the email: **"Set user.email = test@example.com"**.
- [ ] `c2 git-config get user.name`
  - **Expect:** Only the value: **"Test Person"**.
- [ ] `c2 git-config`
  - **Expect:** The common Git settings and where each one comes from, such as **"[global]"**.
- [ ] `c2 git-config list --global`
  - **Expect:** Every setting in the practice file, one on each line.

---

## 3. Start a project

```bash
cd ~/c2-test
```

- [ ] `c2 git-init my-app --branch main --gitignore nodejs`
  - **Expect:** A new folder with a `.gitignore`: **"Repository initialized at my-app (branch: main)"**.

Then prepare the next step:

```bash
cd my-app
echo '{"name":"my-app"}' > package.json
```

- [ ] `c2 git-init`
  - **Expect:** C2 refuses to do it twice: **"Already a Git repository"**.
- [ ] `c2 init --yes --no-setup`
  - **Expect:** C2 finds out that this is a JavaScript project and writes `.c2/config`: **"C2 INIT COMPLETE"**.
- [ ] `c2 config`
  - **Expect:** What C2 knows about the project, for example **"JavaScript"**.
- [ ] `c2 config get languages`
  - **Expect:** One value: **"JavaScript"**.
- [ ] `c2 config set package_managers pnpm`
  - **Expect:** **"Updated package_managers"**.
- [ ] `c2 config validate`
  - **Expect:** **"Configuration is valid"**.
- [ ] `c2 git-config set core.editor nano`
  - **Expect:** A Git setting for this project only: **"[local]"**. No question this time.
- [ ] `c2 git-config unset core.editor`
  - **Expect:** **"Removed core.editor"**.
- [ ] `c2 info`
  - **Expect:** What this repository is. No commits yet: **"(no commit yet)"**.
- [ ] `c2 doctor`
  - **Expect:** A health report. A warning about **"no origin"** is normal here, because the project has no server yet.
- [ ] `c2`
  - **Do:** Look at the menu, then press `0` and Enter.
  - **Expect:** The menu opens with **"What do you want to do?"**. It closes again without changing anything.

---

## 4. Save, look and undo

Prepare:

```bash
cd ~/c2-test
c2 git-init save-test --branch main
cd save-test
echo "hello" > notes.txt
```

- [ ] `c2 status`
  - **Expect:** **"1 change to save"**, and what to do next.
- [ ] `c2 diff --stat`
  - **Expect:** **"No changes to show"**. A file that Git has never seen is not shown by `c2 diff` until you stage it.
- [ ] `c2 save`
  - **Do:** Press `1` and Enter. Type `Add notes` and press Enter.
  - **Expect:** C2 lists the files, asks for a message and saves: **"Add notes"**.
- [ ] `c2 status`
  - **Expect:** **"nothing to save"**.
- [ ] `c2 show --stat`
  - **Expect:** Your commit and the file in it: **"notes.txt"**.

Then prepare the next step:

```bash
echo "more" >> notes.txt
echo "milk" > todo.txt
```

- [ ] `c2 status --short`
  - **Expect:** One short line per file.
- [ ] `c2 status --long`
  - **Expect:** The long report, with **"CHANGES"** and **"FILES"**.
- [ ] `c2 status --json`
  - **Expect:** The same facts for scripts, starting with `{`.
- [ ] `c2 stage notes.txt`
  - **Expect:** Only this file is chosen: **"Prepared 1 file for the next save"**.
- [ ] `c2 diff --staged`
  - **Expect:** The new line: **"+more"**.
- [ ] `c2 unstage notes.txt`
  - **Expect:** **"Your edits were kept"**.
- [ ] `c2 stage`
  - **Do:** Press `1` for everything, then Enter.
  - **Expect:** A guide lists the files: **"Prepared all changes (2 files)"**.
- [ ] `c2 commit -m "Add todo"`
  - **Expect:** **"Add todo"** is saved. `c2 commit` does not ask which files, because you already staged them.
- [ ] `c2 commit -m "Nothing here"`
  - **Expect:** C2 stops: **"Nothing is staged, so there is nothing to commit."**
- [ ] `c2 amend -m "Add a to-do list"`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The last commit gets a better message: **"Amended"**.

Then prepare the next step:

```bash
echo "mistake" >> notes.txt
```

- [ ] `c2 restore notes.txt`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 shows what will be lost and warns you. Then: **"Discarded unstaged changes in 1 file"**. The word "mistake" is gone from the file.

Then prepare the next step:

```bash
echo "eggs" >> todo.txt
```

- [ ] `c2 --dry-run save -m "Only a test"`
  - **Do:** Press `1` for everything, then Enter.
  - **Expect:** A preview. C2 only says what it would run: **"[dry-run]"**.
- [ ] `c2 status`
  - **Expect:** Still **"1 change to save"**, so the preview really changed nothing.
- [ ] `c2 save -m "Add eggs"`
  - **Do:** Press `1` for everything, then Enter.
  - **Expect:** **"Add eggs"** is saved. With `-m` C2 asks only for the files.
- [ ] `c2 undo`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The save is taken back: **"Undone"**.
- [ ] `c2 status`
  - **Expect:** The file is still changed: **"1 change to save"**. Nothing was lost.
- [ ] `c2 undo`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The save comes back. Undo twice means "never mind".
- [ ] `c2 today`
  - **Expect:** Everything you saved today, with **"Add eggs"** in the list.

### The password check

Then prepare the next step:

```bash
echo "password = \"Sup3rS3cretValue99\"" > secret.txt
```

- [ ] `c2 save -m "Oops"`
  - **Do:** Press `1` and Enter, then type `n` and press Enter.
  - **Expect:** C2 finds something that looks like a password, shows only the file and line, and asks **"Save anyway?"**. You say no: **"Nothing was saved."**
- [ ] `c2 log`
  - **Expect:** "Oops" is **not** in the list.

Then prepare the next step:

```bash
c2 unstage --all
rm secret.txt
```

---

## 5. Send and get work

You play two people: yourself, and a friend with a second copy.

Prepare:

```bash
cd ~/c2-test
c2 git-init team --branch main
cd team
echo "one" > list.txt
c2 --yes save -m "First"
```

- [ ] `c2 remote add origin ~/c2-test/server.git`
  - **Expect:** The project is connected to the practice server.
- [ ] `c2 remote list`
  - **Expect:** **"origin"** and its address.
- [ ] `c2 remote health`
  - **Expect:** C2 checks that the server answers: **"origin"**.
- [ ] `c2 status`
  - **Expect:** C2 says that the branch is not on the server yet.
- [ ] `c2 push -u origin main`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks before it uses the network, then sends your commit.
- [ ] `c2 clone ~/c2-test/server.git ../friend --no-setup`
  - **Do:** Type `y` and press Enter. Then press `1` (Yes, continue) and Enter.
  - **Expect:** A second copy of the project, in the folder `friend`. C2 checks the address, asks, copies, and shows what kind of project it is: **"Project analysis complete"**.

Now your friend sends a commit:

```bash
cd ../friend
echo "two" >> list.txt
c2 --yes save -m "Friend adds two"
c2 --yes push
cd ../team
```

- [ ] `c2 fetch`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 looks for news. Your files do not change yet.
- [ ] `c2 status`
  - **Expect:** C2 now knows about **"1 commit to get"**.
- [ ] `c2 pull`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Your friend's commit arrives.

Now `list.txt` has two lines, `one` and `two`:

```bash
cat list.txt
```

Then prepare the next step:

```bash
echo "three" >> list.txt
c2 --yes save -m "I add three"
```

- [ ] `c2 log`
  - **Expect:** **"I add three"** has a mark, because it is not sent yet.
- [ ] `c2 sync`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Get and send in one step.

### Both of you have new work

Then prepare the next step:

```bash
cd ../friend
c2 --yes sync
echo "friend" > friend.txt
c2 --yes save -m "Friend file"
c2 --yes push
cd ../team
echo "mine" > mine.txt
c2 --yes save -m "My file"
```

- [ ] `c2 push`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The server refuses, because your friend was first. C2 tells you to get the new commits first. Nothing is lost.
- [ ] `c2 sync`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 stops, because both sides have new commits, and explains the choices: **"have diverged"**.
- [ ] `c2 sync --rebase`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Your commit goes on top of your friend's, and both are on the server.
- [ ] `c2 log --graph`
  - **Expect:** One straight line with **"Friend file"** and **"My file"**.
- [ ] `c2 remote add backup ~/c2-test/other.git`
  - **Expect:** A second remote.
- [ ] `c2 remote update backup ~/c2-test/server.git`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then changes the address.
- [ ] `c2 remote remove backup`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then removes it.

---

## 6. Branches

Prepare:

```bash
cd ~/c2-test
c2 git-init branch-test --branch main
cd branch-test
echo "start" > app.txt
c2 --yes save -m "Start"
```

- [ ] `c2 feature "Login Page"`
  - **Expect:** C2 makes a tidy name and takes you there: **"feature/login-page"**.

Then prepare the next step:

```bash
echo "login" > login.txt
c2 --yes save -m "Add login"
```

- [ ] `c2 branch`
  - **Expect:** A list of your branches. The current one has a `*`.
- [ ] `c2 branch compare main`
  - **Expect:** What is different: **"Add login"**.
- [ ] `c2 switch main`
  - **Expect:** You are on `main`, and `login.txt` is gone from the folder. It is safe in the other branch.
- [ ] `c2 merge feature/login-page`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 shows the commit that comes in and asks. Then `login.txt` is on `main` too.
- [ ] `c2 branch create idea --no-switch`
  - **Expect:** A new branch, but you stay on `main`.
- [ ] `c2 branch rename idea good-idea`
  - **Expect:** The branch has a new name: **"good-idea"**.
- [ ] `c2 switch`
  - **Do:** Press `1` and Enter.
  - **Expect:** A menu with your branches. You go to the one you choose.
- [ ] `c2 switch main`
  - **Expect:** Back on **"main"**.
- [ ] `c2 branch delete good-idea`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then deletes it.

Then prepare the next step:

```bash
c2 branch create not-merged
echo "x" > x.txt
c2 --yes save -m "Only here"
c2 switch main
```

- [ ] `c2 branch delete not-merged`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 refuses, because this work exists nowhere else: **"nothing was deleted"**.
- [ ] `c2 branch delete not-merged --force`
  - **Do:** Type `not-merged` and press Enter.
  - **Expect:** You must type the name. Only then is it deleted.
- [ ] `c2 branch cleanup`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 finds **"feature/login-page"**, which is merged, and deletes it after you agree.

---

## 7. Conflicts and rebase

Prepare:

```bash
cd ~/c2-test
c2 git-init conflict-test --branch main
cd conflict-test
echo "color: red" > style.txt
c2 --yes save -m "Red"
c2 branch create blue
echo "color: blue" > style.txt
c2 --yes save -m "Blue"
c2 switch main
echo "color: green" > style.txt
c2 --yes save -m "Green"
```

- [ ] `c2 merge blue`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Both branches changed the same line, so C2 stops, names `style.txt` and tells you what to do next: **"Merge stopped on conflicts"**.
- [ ] `c2 status`
  - **Expect:** C2 says that a merge is not finished.
- [ ] `c2 merge conflicts --list`
  - **Expect:** **"style.txt"**.
- [ ] `c2 merge abort`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Everything is as it was before the merge.
- [ ] `c2 merge blue`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The same conflict again, this time to solve it.
- [ ] `c2 merge conflicts`
  - **Do:** Press `1` (Keep mine) and Enter. When C2 offers to finish, type `n` and press Enter, so you can test the next command.
  - **Expect:** A menu for the file: keep mine, keep theirs, edit, or look at both. Then: **"All conflicts are solved."**
- [ ] `c2 merge continue --no-edit`
  - **Expect:** **"Merge completed."**

The file has your version, `color: green`:

```bash
cat style.txt
```

### Rebase

Then prepare the next step:

```bash
c2 branch create topic
echo "a" > a.txt
c2 --yes save -m "Topic A"
echo "b" > b.txt
c2 --yes save -m "Topic B"
c2 switch main
echo "m" > m.txt
c2 --yes save -m "Main moves on"
c2 switch topic
```

- [ ] `c2 rebase main`
  - **Do:** Type `y` and press Enter.
  - **Expect:** Your two commits are put on top of the newest `main`.
- [ ] `c2 log --graph -n 4`
  - **Expect:** A straight line: **"Topic B"**, **"Topic A"**, **"Main moves on"**.
- [ ] `GIT_SEQUENCE_EDITOR="sed -i.bak '2s/pick/fixup/'" c2 rebase interactive -n 2`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The two topic commits become one. The first part of the line does the editing for you; without it, your text editor opens.
- [ ] `c2 log -n 3`
  - **Expect:** **"Topic A"** is there, and "Topic B" is no longer a separate commit. The file `b.txt` still exists.

Then prepare the next step:

```bash
echo "color: pink" > style.txt
c2 --yes save -m "Pink"
c2 switch main
echo "color: black" > style.txt
c2 --yes save -m "Black"
c2 switch topic
```

- [ ] `c2 rebase main`
  - **Do:** Type `y` and press Enter.
  - **Expect:** A conflict in `style.txt`. C2 stops and tells you how to go on: **"Rebase stopped on conflicts"**.
- [ ] `c2 rebase abort`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The branch is exactly as before.
- [ ] `c2 rebase main`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The same conflict again.
- [ ] `c2 rebase skip`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 leaves out the "Pink" commit and finishes: **"rebase completed"**.

Then prepare the next step:

```bash
echo "color: orange" > style.txt
c2 --yes save -m "Orange"
c2 switch main
echo "color: grey" > style.txt
c2 --yes save -m "Grey"
c2 switch topic
```

- [ ] `c2 rebase main`
  - **Do:** Type `y` and press Enter.
  - **Expect:** One more conflict, this time to solve it.
- [ ] `c2 merge conflicts`
  - **Do:** Press `1` (Keep mine) and Enter. When C2 offers to go on, type `n` and press Enter, so you can test the next command.
  - **Expect:** The same helper works in a rebase: **"All conflicts are solved."**
- [ ] `c2 rebase continue --no-edit`
  - **Expect:** The rebase is finished.

The file has your version, `color: orange`:

```bash
cat style.txt
```

---

## 8. Fix mistakes

Prepare:

```bash
cd ~/c2-test
c2 git-init fix-test --branch main
cd fix-test
for n in 1 2 3 4; do echo "$n" > "file$n.txt"; c2 --yes save -m "Commit $n"; done
```

- [ ] `c2 revert HEAD`
  - **Do:** Type `y` and press Enter.
  - **Expect:** A new commit that cancels **"Commit 4"**. `file4.txt` is gone, but the history keeps both commits.
- [ ] `c2 reset --soft HEAD~1`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The cancelling commit is removed, and its change is still staged. C2 prints a command to go back.

Then prepare the next step:

```bash
c2 unstage --all
c2 --yes restore --all
```

- [ ] `c2 reset --hard HEAD~1`
  - **Do:** Type `yes` and press Enter.
  - **Expect:** The strong one: the commit **and** the file `file4.txt` are gone. C2 wants the whole word.
- [ ] `c2 log`
  - **Expect:** **"Commit 3"** is now the newest.
- [ ] `c2 recover`
  - **Expect:** A list of old places and lost commits. **"Commit 4"** is there.
- [ ] `c2 recover ORIG_HEAD saved-work`
  - **Expect:** The lost commit is back, as the branch **"saved-work"**.
- [ ] `c2 cherry-pick saved-work`
  - **Do:** Type `y` and press Enter.
  - **Expect:** **"Commit 4"** is copied to your branch, and `file4.txt` is back.
- [ ] `c2 reflog`
  - **Expect:** A diary of every step you just made.

---

## 9. Set work aside

Prepare:

```bash
cd ~/c2-test
c2 git-init stash-test --branch main
cd stash-test
echo "a" > a.txt
c2 --yes save -m "Start"
echo "half done" >> a.txt
```

- [ ] `c2 stash create -m "half-done work"`
  - **Expect:** Your change is put away.
- [ ] `c2 status`
  - **Expect:** **"nothing to save"**.
- [ ] `c2 stash list`
  - **Expect:** **"half-done work"**.
- [ ] `c2 stash apply`
  - **Expect:** The change is back, and the stash is kept too.

Then prepare the next step:

```bash
c2 --yes restore --all
```

- [ ] `c2 stash pop`
  - **Expect:** The change is back, and the stash is gone from the list.

Then prepare the next step:

```bash
c2 stash create -m "not needed"
```

- [ ] `c2 stash cleanup --clear`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then deletes all stashes.

---

## 10. Look at the past

Prepare:

```bash
cd ~/c2-test
c2 git-init history-test --branch main
cd history-test
echo "ok" > app.txt
c2 --yes save -m "Working version"
for n in 1 2 3; do echo "$n" > "n$n.txt"; c2 --yes save -m "Step $n"; done
echo "failed" > app.txt
c2 --yes save -m "Change the app"
echo "5" > n5.txt
c2 --yes save -m "Step 5"
```

- [ ] `c2 log -n 3`
  - **Expect:** The three newest commits, starting with **"Step 5"**.
- [ ] `c2 log -- app.txt`
  - **Expect:** Only the two commits that changed `app.txt`: **"Change the app"** and **"Working version"**.
- [ ] `c2 commits history --graph`
  - **Expect:** One short line for each commit.
- [ ] `c2 show HEAD~1`
  - **Expect:** The commit **"Change the app"** with its lines **"-ok"** and **"+failed"**.
- [ ] `c2 search message "Step"`
  - **Expect:** The commits with "Step" in the message, such as **"Step 2"**.
- [ ] `c2 search code "failed"`
  - **Expect:** The commit that brought this word: **"Change the app"**.
- [ ] `c2 search content "failed"`
  - **Expect:** The file that has it now: **"app.txt"**.
- [ ] `c2 search file app.txt`
  - **Expect:** The history of one file.
- [ ] `c2 search author "Test"`
  - **Expect:** Your commits.

### Find the commit that brought a bug

- [ ] `c2 bisect start HEAD HEAD~5`
  - **Expect:** The newest is bad, the oldest is good. C2 takes you to one in the middle: **"Now test this commit"**.
- [ ] `c2 bisect run grep -q ok app.txt`
  - **Expect:** C2 tests the commits by itself. The answer is **"Change the app"**, after the words **"Found it"**.
- [ ] `c2 bisect reset`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 takes you back to `main`.

### Git options, files and patches

Still in the same project:

- [ ] `c2 log -2 --oneline`
  - **Expect:** Two short lines, starting with **"Step 5"**.
- [ ] `c2 blame app.txt`
  - **Expect:** Your name in front of the line **"failed"**.
- [ ] `c2 contributors`
  - **Expect:** Your name with the number of commits: **6**.
- [ ] `c2 switch -c try-things`
  - **Expect:** **"Created and switched to 'try-things'."**
- [ ] `c2 move n1.txt one.txt`
  - **Expect:** **"Moved to one.txt."**
- [ ] `c2 commit -am "Rename a file"`
  - **Expect:** **"Committed"** and your message.
- [ ] `c2 patch create -1 -o patches`
  - **Expect:** **"Made 1 patch file"** with its name.
- [ ] `c2 export project.zip`
  - **Expect:** **"Saved"** and the name of the zip file.
- [ ] `c2 clean -n -d`
  - **Expect:** A list with **"patches/"** and **"project.zip"**. Nothing is deleted.
- [ ] `c2 clean -d`
  - **Do:** Type `y` and press Enter.
  - **Expect:** The same list, a question, then **"Deleted 2 items."**
- [ ] `c2 remove n2.txt`
  - **Do:** Press Enter, which means no.
  - **Expect:** Nothing is deleted.
- [ ] `c2 note add -m "Tested"`
  - **Expect:** **"Added a note"**. `c2 note` shows it.
- [ ] `c2 git describe --all`
  - **Expect:** **"heads/try-things"**. This is Git's own answer.
- [ ] `c2 git reset --hard HEAD~1`
  - **Do:** Type `no` and press Enter.
  - **Expect:** A red warning, and nothing happens.
- [ ] `c2 switch -`
  - **Expect:** Back on `main`.
- [ ] `c2 branch -D try-things`
  - **Do:** Type `try-things` and press Enter.
  - **Expect:** The branch is deleted.

---

## 11. Tags, releases and workflows

Prepare:

```bash
cd ~/c2-test
c2 git-init release-test --branch main
cd release-test
echo "a" > a.txt
c2 --yes save -m "Ready"
c2 remote add origin ~/c2-test/releases.git
git init -q --bare ~/c2-test/releases.git
c2 --yes push -u origin main
```

- [ ] `c2 tag create v1.0.0 -m "First release"`
  - **Expect:** **"v1.0.0"** is made.
- [ ] `c2 tag list`
  - **Expect:** **"v1.0.0"** with date and message.
- [ ] `c2 tag push v1.0.0`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then sends the tag.

Then prepare the next step:

```bash
echo "b" > b.txt
c2 --yes save -m "More"
```

- [ ] `c2 release`
  - **Do:** Press Enter for the suggested version, then `y` and Enter to send it.
  - **Expect:** C2 suggests **"v1.0.1"**, makes the tag and asks whether to send it: **"Released v1.0.1"**.
- [ ] `c2 tag delete v1.0.1`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then deletes the tag on your computer.

### Your own workflow

Then prepare the next step:

```bash
mkdir -p .c2/workflows
printf 'status\nlog\n' > .c2/workflows/look
```

- [ ] `c2 run`
  - **Expect:** A list with your workflow **"look"**.
- [ ] `c2 run look`
  - **Expect:** Both steps run, one after the other.

Then prepare the next step:

```bash
printf 'push\n' > .c2/workflows/risky
```

- [ ] `c2 run risky`
  - **Expect:** C2 refuses, because sending is not allowed in a workflow: **"operation not allowed in a workflow"**.

Then prepare the next step:

```bash
c2 --yes save -m "Workflows"
c2 branch create old-work
c2 switch main
```

- [ ] `c2 workflow cleanup`
  - **Do:** Type `y` and press Enter, two times.
  - **Expect:** C2 tidies up. It asks before it uses the network and before it deletes the merged branch **"old-work"**.

---

## 12. Safety checks and hooks

Prepare:

```bash
cd ~/c2-test
c2 git-init safe-test --branch main
cd safe-test
echo "a" > a.txt
c2 --yes save -m "Start"
```

- [ ] `c2 security`
  - **Expect:** All checks run and find nothing.

Then prepare the next step:

```bash
echo "DB_PASSWORD=Sup3rS3cretValue99" > .env
```

- [ ] `c2 --yes save -m "Oops"`
  - **Expect:** Even with `--yes`, C2 stops, because the file looks secret. **"Nothing was saved."**
- [ ] `c2 --yes save -m "On purpose" --allow-secrets`
  - **Expect:** You said it is fine, so C2 saves it. This is only for the next tests.
- [ ] `c2 security sensitive-files`
  - **Expect:** It finds `.env`.
- [ ] `c2 security secrets`
  - **Expect:** It shows the file and line, never the password itself: **".env:1"**.
- [ ] `c2 security secrets --history`
  - **Expect:** The same, but also in old commits: **"On purpose"**.

### Hooks

- [ ] `c2 hooks install --all`
  - **Expect:** Three checks are installed: **"pre-commit"**, **"commit-msg"** and **"pre-push"**.
- [ ] `c2 hooks`
  - **Expect:** All three are shown as installed.

Then prepare the next step:

```bash
echo "TOKEN=1" > .env.local
git add -f .env.local
```

- [ ] `git commit -m "Try to sneak it in"`
  - **Expect:** The hook also protects plain Git. **"commit blocked"**.

Then prepare the next step:

```bash
git rm -q --cached .env.local
rm .env.local
```

- [ ] `c2 hooks manage show pre-push`
  - **Expect:** The text of the hook.
- [ ] `c2 hooks manage disable pre-push`
  - **Expect:** The hook is off: **"Disabled"**.
- [ ] `c2 hooks manage enable pre-push`
  - **Expect:** The hook is on again: **"Enabled"**.
- [ ] `c2 hooks manage remove pre-push`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then removes it.

---

## 13. Extra folders, submodules and large files

Prepare:

```bash
cd ~/c2-test
c2 git-init extra-test --branch main
cd extra-test
echo "a" > a.txt
c2 --yes save -m "Start"
```

- [ ] `c2 worktree create ../second --new-branch second`
  - **Expect:** A second folder with its own branch.
- [ ] `c2 worktree list`
  - **Expect:** Both folders are in the list.
- [ ] `c2 worktree remove ../second`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then deletes the second folder.

Then prepare the next step:

```bash
c2 worktree create ../third --new-branch third
rm -rf ../third
```

- [ ] `c2 worktree prune`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 finds the folder you deleted by hand and forgets it: **"Pruned"**.

### Submodules

A small second project, added as a submodule. The setting allows submodules from your own disk and is only in the practice settings:

```bash
git init -q -b main ../part
git -C ../part commit -q --allow-empty -m "Part"
c2 --yes git-config set --global protocol.file.allow always
git submodule --quiet add ~/c2-test/part part
c2 --yes save -m "Add part"
```

- [ ] `c2 submodule status`
  - **Expect:** **"part"** and its state.
- [ ] `c2 submodule init`
  - **Expect:** C2 registers it.
- [ ] `c2 submodule sync`
  - **Expect:** C2 refreshes its address.
- [ ] `c2 submodule update`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then gets the version your project expects.

### Large files

- [ ] `c2 lfs status`
  - **Expect:** Without the `git-lfs` program: **"Git LFS (git-lfs) is not installed."** With it, you see the LFS files and settings.

Only if `git-lfs` is installed:

- [ ] `c2 lfs install --local`
  - **Expect:** LFS is turned on for this project.
- [ ] `c2 lfs track "*.psd"`
  - **Do:** Type `y` and press Enter.
  - **Expect:** `.gitattributes` gets a line for these files, and C2 offers to stage it.
- [ ] `c2 lfs track`
  - **Expect:** The list now has **"*.psd"**.
- [ ] `c2 lfs status`
  - **Expect:** The LFS files and settings.
- [ ] `c2 lfs sync`
  - **Expect:** C2 stops, because this project has no server: **"There is no remote called 'origin'"**.

---

## 14. Maintenance, settings and options

Prepare:

```bash
cd ~/c2-test
c2 git-init care-test --branch main
cd care-test
echo "a" > a.txt
c2 --yes save -m "Start"
```

- [ ] `c2 maintenance`
  - **Expect:** How much space the project uses, and its largest files.
- [ ] `c2 maintenance fsck`
  - **Expect:** A check of Git's data. It finds no problems.
- [ ] `c2 maintenance gc`
  - **Expect:** Git's data is packed: **"Repository compacted"**.
- [ ] `c2 maintenance prune`
  - **Do:** Type `y` and press Enter.
  - **Expect:** C2 asks, then deletes data that nothing uses.
- [ ] `c2 update --check`
  - **Expect:** C2 looks for a newer version of itself and changes nothing. Your own copy of C2 is not online yet, so for now it says **"C2 does not know where to look for updates."** This is normal.
- [ ] `c2 doctor --full`
  - **Expect:** The long health report, with the slow checks too, such as **"Repository integrity"**.

### How C2 asks

- [ ] `c2 preferences`
  - **Do:** Press `0` and Enter to change nothing.
  - **Expect:** **"interaction.mode"** is `auto`, and a small menu to change it.
- [ ] `c2 preferences set interaction.mode direct`
  - **Expect:** From now on C2 does not ask.
- [ ] `c2 switch`
  - **Expect:** No menu this time. C2 stops and says that a name is needed.
- [ ] `c2 preferences set interaction.mode auto`
  - **Expect:** Back to normal.

Then prepare the next step:

```bash
echo "b" > b.txt
```

- [ ] `c2 --direct save`
  - **Expect:** No questions, so C2 tells you what is missing: **"Commit message required."**
- [ ] `c2 --yes save -m "No questions"`
  - **Expect:** It saves everything without asking. This is how scripts use C2.
- [ ] `c2 --no-color status`
  - **Expect:** The same text without colors.
- [ ] `c2 --verbose branch create demo`
  - **Expect:** The same work, with extra lines that show the Git commands C2 runs.

---

## 15. GitHub

This part is different: it uses your **real** GitHub account and the internet. Skip it if you do not
want that. You need GitHub's program, [`gh`](https://cli.github.com).

Open a **new terminal** and do **not** copy the practice settings into it, so that `gh` can find your
login. Go to a small project of your own that is on GitHub.

These only look, and change nothing:

- [ ] `c2 github auth`
  - **Expect:** Who is logged in. If nobody is, C2 says so; then use `c2 github auth login`
- [ ] `c2 github repo`
  - **Expect:** Your project's page as text
- [ ] `c2 github repo browse`
  - **Expect:** The project opens in your browser
- [ ] `c2 pr`
  - **Expect:** The open pull requests, or a message that there are none
- [ ] `c2 pr status`
  - **Expect:** The pull requests that concern you
- [ ] `c2 github issues`
  - **Expect:** The open issues
- [ ] `c2 github actions`
  - **Expect:** The latest automatic runs
- [ ] `c2 github actions view <run-id>`
  - **Expect:** The details of one run. Take the number from the list before
- [ ] `c2 github actions workflows`
  - **Expect:** The names of the automatic checks
- [ ] `c2 github releases`
  - **Expect:** The published releases
- [ ] `c2 github repo clone <owner/repo> ~/c2-test/from-github`
  - **Expect:** A copy of that project in the practice folder

These **really change something on GitHub**. C2 asks before each one. Answer `n` if you only want to
see the question:

- [ ] `c2 github repo create c2-practice --private`
  - **Expect:** C2 asks, then makes a private repository. Delete it later on the GitHub website
- [ ] `c2 github issues create --title "Test"`
  - **Expect:** C2 asks, then makes an issue and shows its address
- [ ] `c2 github issues close <number>`
  - **Expect:** C2 asks, then closes it
- [ ] `c2 pr create --fill`
  - **Expect:** On a branch with new commits, C2 offers to send the branch, asks, and then opens a pull request
- [ ] `c2 pr view`
  - **Expect:** The pull request of this branch
- [ ] `c2 github releases create <tag> --draft`
  - **Expect:** C2 asks, then saves a draft that only you can see. The tag must be on GitHub already

---

## 16. Clean up

When you are finished, close every terminal you used for the tests, or run this in it:

```bash
cd ~
unset GIT_CONFIG_GLOBAL XDG_CONFIG_HOME
rm -rf ~/c2-test
```

Check the path before you press Enter: `rm -rf` deletes the folder for good. Everything in
`~/c2-test` is practice material.

- [ ] `c2 git-config get --global user.name`
  - **Expect:** Your real name again, not "Test Person"

---

## 17. What this list covers

If something was different from what is written here, note these three things: the command, what you
expected and what you saw. `c2 doctor` and `c2 --verbose <command>` show more details.

| Part | Commands |
|------|----------|
| 1. First look | `--version`, `--help`, `help`, `save`, `status`, `completion` |
| 2. Your name and Git settings | `git-config set`, `git-config get`, `git-config`, `git-config list` |
| 3. Start a project | `git-init`, `init`, `config`, `config get`, `config set`, `config validate`, `git-config set`, `git-config unset`, `info`, `doctor`, `c2` |
| 4. Save, look and undo | `status`, `diff`, `save`, `show`, `stage`, `unstage`, `commit`, `amend`, `restore`, `undo`, `today`, `log` |
| 5. Send and get work | `remote add`, `remote list`, `remote health`, `status`, `push`, `clone`, `fetch`, `pull`, `log`, `sync`, `remote update`, `remote remove` |
| 6. Branches | `feature`, `branch`, `branch compare`, `switch`, `merge`, `branch create`, `branch rename`, `branch delete`, `branch cleanup` |
| 7. Conflicts and rebase | `merge`, `status`, `merge conflicts`, `merge abort`, `merge continue`, `rebase`, `log`, `rebase interactive`, `rebase abort`, `rebase skip`, `rebase continue` |
| 8. Fix mistakes | `revert`, `reset`, `log`, `recover`, `cherry-pick`, `reflog` |
| 9. Set work aside | `stash create`, `status`, `stash list`, `stash apply`, `stash pop`, `stash cleanup` |
| 10. Look at the past | `log`, `commits history`, `show`, `search`, `bisect start`, `bisect run`, `bisect reset`, `blame`, `contributors`, `switch`, `move`, `commit`, `patch create`, `export`, `clean`, `remove`, `note add`, `git`, `branch` |
| 11. Tags, releases and workflows | `tag create`, `tag list`, `tag push`, `release`, `tag delete`, `run`, `workflow cleanup` |
| 12. Safety checks and hooks | `security`, `save`, `security sensitive-files`, `security secrets`, `hooks install`, `hooks`, `hooks manage` |
| 13. Extra folders, submodules and large files | `worktree create`, `worktree list`, `worktree remove`, `worktree prune`, `submodule status`, `submodule init`, `submodule sync`, `submodule update`, `lfs status`, `lfs install`, `lfs track`, `lfs sync` |
| 14. Maintenance, settings and options | `maintenance`, `maintenance fsck`, `maintenance gc`, `maintenance prune`, `update`, `doctor`, `preferences`, `preferences set`, `switch`, `save`, `status`, `branch create` |
| 15. GitHub | `github auth`, `github repo`, `pr`, `github issues`, `github actions`, `github releases` |
