# free-disk-space: the script

## The script

`scripts/prune-worktrees.sh` removes git worktrees that are safe to lose. It simulates by default.

```bash
scripts/prune-worktrees.sh --root ~/code            # list what it would remove
scripts/prune-worktrees.sh --root ~/code --apply    # remove them
```

A worktree is removed only if its HEAD is already in the remote default branch (or is the last commit of a merged GitHub PR, so squash merges count), it has no changes (only `node_modules` or `.next` untracked), it has had no commit or checkout for 48 hours (`--min-age-hours`; 2 hours with `--pr-min-age-hours` when matched by a merged PR), no process has files open in it, and it is not locked. Ignored files that exist nowhere else, such as `.env`, are copied to `~/.prune-worktrees/backups` first, and that folder may hold secrets. Branches are never deleted. Reports go to `~/.prune-worktrees/reports`.

Limits: a squash or rebase merge is recognized only through a merged GitHub PR whose last commit is the worktree HEAD (needs `gh`); otherwise the worktree stays. Removal has no undo. Do not schedule it with launchd or cron on macOS: those jobs are denied `~/Documents` and similar folders unless you grant Full Disk Access.

Works on macOS; the script also runs on Linux (it uses `stat` and `lsof` and picks the right `stat` flags), but the skill's Trash and `diskutil` steps are macOS-only.
