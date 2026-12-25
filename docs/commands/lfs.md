# C2 lfs

Large files, through [Git LFS](https://git-lfs.com). Git then stores a small pointer,
and LFS keeps the content. Needs `git-lfs` 2 or newer.

```bash
c2 lfs install [--local]        # once
c2 lfs track "*.psd" "*.mp4"    # choose the files; quote the patterns
c2 lfs status
c2 lfs sync [--push]
```

After `install` and `track`, add, commit and push as usual.

- **install** changes your global Git configuration, so it asks. `--local` sets up only
  this repository. Inside a repository it also adds the hook that uploads LFS files.
- **track** without patterns lists them. With patterns it writes `.gitattributes` in the
  current folder and offers to stage it. Files already in Git move to LFS when you commit
  them again; old commits keep the full files.
- **status** is read-only. It shows what is stored with LFS and whether the content is on
  this computer.
- **sync** downloads the files of the current checkout. `--push` also uploads the files
  of the current branch, but not the commits. It uses the network, so it asks first;
  without a terminal, pass `--yes` before the command. It warns when the repository's
  `.lfsconfig` chooses the LFS server, because your files and login go there.

## The pre-push hook

Git LFS uploads through a `pre-push` hook, and never replaces one that it did not write.
C2's own hook uploads LFS files too. If you installed it with an older C2, update it with
`c2 hooks install pre-push`. With any other hook, C2 warns; run
`c2 lfs sync --push` before each push.

## Exit codes

0; 2 (usage, or sync without a terminal and `--yes`); 3 (`git-lfs` missing); 5 (Git LFS
failed); 7 (declined); 8 (not a repository, LFS not set up, no remote, or no branch).

## Tests

`tests/lfs/test_lfs.sh` uses a fake `git-lfs`, and adds a full round trip when the real
one is installed.
