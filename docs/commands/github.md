# C2 github

GitHub commands, through the [GitHub CLI](https://cli.github.com) (`gh`). Built so
far: **auth** and **pull-request**. Not built yet: repository, issues, actions,
releases. Alias: `c2 gh`.

They contact GitHub when you run them. Without `gh` they exit 3 and say how to
install it; when nobody is logged in they exit 6. `GITHUB_ENABLED=false` turns
them all off.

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

Exit: 0, 2 (usage, or login without a terminal), 3, 6, 7 (declined).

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

## Tests

`tests/github/test_github.sh`, with a fake `gh` and local remotes. It does not
contact GitHub.
