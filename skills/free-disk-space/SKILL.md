---
name: free-disk-space
description: Free up disk space on a developer's Mac in approved batches without touching anything that cannot be regenerated. Use when the user says the disk is full, asks to free space, clean Downloads/Desktop/caches, remove old git worktrees or node_modules, or when free space drops below ~15 GB.
---

# Free disk space (macOS developer machine)

On a dev machine the same few things fill the disk again and again: **git worktrees with their own `node_modules`** (often ~1 GB each, dozens of them), a full Trash, package and browser caches that regrow, and Docker. Measure first, propose in batches, and let the user approve each batch.

## Rules that are not negotiable

- **Delete nothing without an explicit yes to that batch.** "Free space" authorizes measuring and proposing. The one exception is whatever the user has explicitly pre-approved (for example the worktree script below, which has its own safety criteria).
- **Files and folders go to the Trash through Finder, never `rm`.** Pass paths as arguments to osascript. The Trash folder (`~/.Trash`) is usually unreadable to the agent (macOS privacy), so you cannot measure or empty it: **the user empties the Trash**, and the space does not come back until they do.
- **Docker deletions and `git worktree remove` have no Trash.** Say so and confirm first.
- Anything unique (original media, scans, legal or financial documents) is **not** deleted just because a copy exists on an external drive: a single copy on a USB stick is not a backup. Ask for a second copy first.
- Never print the contents of `.env` files or key files.

```bash
printf '%s\0' /path/one /path/two | xargs -0 osascript \
  -e 'on run argv' -e 'tell application "Finder"' -e 'repeat with p in argv' \
  -e 'delete (POSIX file (p as text) as alias)' -e 'end repeat' -e 'end tell' -e 'end run'
```

## 1. Measure (free-space readings drift by 10 GB or more on their own)

```bash
df -h /System/Volumes/Data | tail -1
diskutil info / | grep "Container Free Space"
du -sh ~/Library/Caches ~/Downloads ~/Desktop ~/Documents/* 2>/dev/null | sort -rh | head
```

Report both numbers (`df` and `diskutil`) and say they are approximate. GB "freed" per batch are estimates by folder size; the figure that counts is the reading **after the user empties the Trash**.

## 2. Batches, biggest gain and lowest risk first

1. **Merged git worktrees.** Usually the biggest win. Simulate, then apply:
   ```bash
   scripts/prune-worktrees.sh --root ~/code            # simulate
   scripts/prune-worktrees.sh --root ~/code --apply    # remove
   ```
   (`scripts/` is next to this file; resolve the real path from where the skill is installed.) A worktree is removed only if its HEAD is already in the remote default branch (or is the last commit of a merged GitHub PR, so squash merges count), it has no changes (only `node_modules`/`.next` untracked), it has been quiet for 48 h (2 h when matched by a merged PR), no process has files open in it, and it is not locked. Ignored files that exist nowhere else (`.env` and friends) are copied to a backup folder first. Branches are never deleted. Squash/rebase merges are recognized through `gh` when the PR is merged and the worktree has nothing after it.
2. **Caches** (`~/Library/Caches`: browser, Spotify, pip, Yarn, pnpm, Homebrew, node-gyp). Trash them; they regenerate. The browser can stay open.
3. **`node_modules` and `.next`** in projects. Reinstall brings them back.
4. **Downloads, Desktop, Python `.venv`, unused apps.** Review one by one. Compare duplicates by **content** (`diff -r`, `cmp`), not by name.
5. **Docker.** Remove only unused anonymous volumes (`docker volume ls -f dangling=true`). Measure the Docker disk image before and after; declared and measured sizes can differ a lot.
6. **Move to an external drive.** Check the filesystem first: FAT32 has a 4 GiB per-file limit, no symlinks and no permissions, and macOS adds `._*` files that are not real differences. Copy with `rsync -rt`, verify with `rsync -rnc`, and only then offer to delete the original.

## 3. Close each round

- Remind the user to empty the Trash, then measure again.
- Say what you did NOT touch and the specific remaining risk.
- If free space is still under ~15 GB, name the next batch.

## 4. Keeping it from filling again

- Remove the worktree when its PR merges; the script can run on a schedule.
- **Do not schedule it with launchd or cron:** macOS denies `~/Documents`, `~/Desktop` and `~/Downloads` to those jobs unless you grant them Full Disk Access, which is a poor trade. Run it from an app that already has access (for example a scheduled task inside the agent app), or by hand.
- Unattended removal has no Trash. Keep the backup folder (it may contain secrets) and review the reports the script writes.
