# C2 github

GitHub commands, through the [GitHub CLI](https://cli.github.com) (`gh`):
**auth**, **repo**, **pr**, **issues**, **actions** and **releases**. Alias:
`c2 gh`.

They contact GitHub when you run them. Without `gh` they exit 3 and say how to
install it; when nobody is logged in they exit 6. `GITHUB_ENABLED=false` turns
them all off.

Everything that changes something on GitHub asks first. Without a terminal, pass
`--yes` before the command, or it exits 2. `--dry-run` changes nothing. Shared exit
codes: 0; 2 (usage); 3 (`gh` missing); 6 (not logged in, or GitHub refused); 7
(declined); 8 (not a repository, or in the wrong state).

## c2 github auth

```bash
c2 github auth [status | login | logout | setup-git]
```

- **status** (default) — who is logged in. Exit 6 when nobody is.
- **login** — starts gh's own login. Needs a terminal; C2 never sees or asks for a
  token. In CI, set `GH_TOKEN` instead.
- **logout** — asks first.
- **setup-git** — lets `git` use your gh login. Asks first, because it changes your
  global Git configuration.

Exit: 0; 2 (usage, login without a terminal, or logout / setup-git without a
terminal and without `--yes`); 3; 6; 7 (declined).

## c2 pr

```bash
c2 pr [list | status]
c2 pr create [--base B] [--title T] [--body TEXT] [--draft] [--fill]
c2 pr view [N]
c2 pr checkout <N>
```

The same as `c2 github pr` and `c2 github pull-request`.

**create** opens a pull request from the current branch into `--base` (default
`DEFAULT_BASE_BRANCH`):

1. Checks that the branch has commits the base lacks, as of your last fetch.
2. Settles the title and description: from the options, from the commits with
   `--fill`, or by asking.
3. If the latest commits are not on the remote, pushes the branch with
   [`c2 push -u`](push.md), which asks first and never forces.
4. Asks again, then opens the pull request.

Without a terminal it needs `--yes` before the command, and `--title` or `--fill`.
`--dry-run` pushes and opens nothing.

**checkout** switches to the pull request's branch; Git refuses if that would
overwrite uncommitted changes.

Exit: 0; 2 (usage, or no terminal and no `--yes`); 3; 5 (push failed); 6 (not
logged in, or GitHub refused); 7 (declined); 8 (not a repository, detached HEAD, on
the base branch, nothing to merge, no such remote).

## c2 github repo

```bash
c2 github repo [view [OWNER/REPO]]
c2 github repo create [NAME] [--public | --private] [--push]
c2 github repo clone <OWNER/REPO> [dir]
c2 github repo browse
```

- **create** makes a repository for the current project and adds it as
  `DEFAULT_REMOTE`; refused when that remote exists. The name defaults to the folder
  name. **Private unless you pass `--public`**, which adds a warning. `--push` also
  publishes the current branch.
- **clone** only clones. [`c2 clone`](../../lib/clone/README.md) also sets the
  project up.
- **browse** opens the repository in the browser.

## c2 github issues

```bash
c2 github issues [list]
c2 github issues create [--title T] [--body TEXT]
c2 github issues view <N>
c2 github issues close <N>
```

create asks for a missing title on a terminal, and needs `--title` without one.

## c2 github actions

```bash
c2 github actions [list [--limit N]]     # default 10
c2 github actions view <RUN-ID> [--log]
c2 github actions watch <RUN-ID>
c2 github actions rerun <RUN-ID>
c2 github actions workflows
```

Only rerun changes anything.

## c2 github releases

```bash
c2 github releases [list]
c2 github releases view <TAG>
c2 github releases create <TAG> [--notes TEXT] [--generate-notes] [--draft] [--prerelease]
```

The tag must already be on GitHub (`c2 tag push <TAG>`); otherwise create fails
instead of letting GitHub make a tag on the default branch. To tag and release in
one go, use [`c2 release`](../workflows.md#c2-release).

## Tests

`tests/github/test_github.sh`, with a fake `gh` and local remotes. It does not
contact GitHub.
