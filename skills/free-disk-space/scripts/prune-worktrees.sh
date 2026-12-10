#!/usr/bin/env bash
# prune-worktrees.sh — remove git worktrees whose branch is already merged.
#
# Every worktree carries its own node_modules/.next, so dozens of them can eat
# tens of GB. This removes the ones that are safe to lose and nothing else.
#
# Usage:
#   prune-worktrees.sh --root DIR            simulate: list what would be removed
#   prune-worktrees.sh --root DIR --apply    remove (git worktree remove, NO Trash)
#
# Options:
#   --root DIR            directory to scan for git repos (up to 3 levels deep).
#                         Also settable with WORKTREE_ROOT. Required.
#   --min-age-hours N     leave worktrees with HEAD activity newer than N hours
#                         (default 48)
#   --pr-min-age-hours N  same, for worktrees matched by a merged PR (default 2)
#   --apply               actually remove; without it nothing changes
#
# Environment:
#   PRUNE_WORKTREES_BACKUP   where ignored files are saved before removal
#                            (default ~/.prune-worktrees/backups)
#   PRUNE_WORKTREES_REPORTS  where run reports are written
#                            (default ~/.prune-worktrees/reports)
#
# A worktree is removed only if ALL of these hold:
#   1. its HEAD is contained in the remote default branch (origin/HEAD, else
#      origin/main, else origin/master), or its HEAD is exactly the last commit
#      of a MERGED GitHub pull request (catches squash and rebase merges; needs
#      the gh CLI, signed in)
#   2. it has no changes; the only untracked paths allowed are node_modules
#      and .next
#   3. no commit or checkout in its HEAD log for --min-age-hours
#   4. no process has files open inside it
#   5. it is not locked (git worktree lock)
# Before removal, ignored files (.env and similar) that are missing or different
# in the main checkout are copied to the backup dir, which may hold secrets.
# Branches are never deleted.
#
# Known limit: a squash or rebase merge with no GitHub PR, or with commits added
# after the merge, does not satisfy (1) and is kept. That errs on the safe side.
set -u

usage() { sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; }

ROOT="${WORKTREE_ROOT:-}"
MIN_AGE_HOURS=48
PR_MIN_AGE_HOURS=2
BACKUP_ROOT="${PRUNE_WORKTREES_BACKUP:-$HOME/.prune-worktrees/backups}"
REPORT_DIR="${PRUNE_WORKTREES_REPORTS:-$HOME/.prune-worktrees/reports}"
MAX_BACKUP_KB=51200   # an ignored item bigger than this keeps its worktree untouched
GENERATED='(^|/)(node_modules|\.next|\.turbo|\.vite|dist|build|coverage|\.vercel|__pycache__|\.cache)/?$|tsbuildinfo$|next-env\.d\.ts$|\.DS_Store$'
APPLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --root) shift; ROOT="${1:-}" ;;
    --min-age-hours) shift; MIN_AGE_HOURS="${1:-}" ;;
    --pr-min-age-hours) shift; PR_MIN_AGE_HOURS="${1:-}" ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

case "$MIN_AGE_HOURS$PR_MIN_AGE_HOURS" in ''|*[!0-9]*) echo "ERROR: age options must be whole numbers" >&2; exit 2 ;; esac
[ -n "$ROOT" ] || { echo "ERROR: --root DIR (or WORKTREE_ROOT) is required" >&2; usage >&2; exit 2; }
[ -d "$ROOT" ] || { echo "ERROR: $ROOT does not exist" >&2; exit 1; }
ROOT=$(cd "$ROOT" && pwd -P)
# macOS can deny folders like ~/Documents to background jobs: fail loudly instead of reporting "0".
ls "$ROOT" >/dev/null 2>&1 || { echo "ERROR: no permission to read $ROOT" >&2; exit 1; }

if [ "$(uname)" = Darwin ]; then
  mtime() { stat -f %m "$1" 2>/dev/null; }
else
  mtime() { stat -c %Y "$1" 2>/dev/null; }
fi

mkdir -p "$REPORT_DIR"
REPORT="$REPORT_DIR/worktrees-$(date +%Y-%m-%d-%H%M).txt"
BACKUP="$BACKUP_ROOT/$(date +%Y-%m-%d-%H%M)"
TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

log() { echo "$*" | tee -a "$REPORT"; }

log "Worktrees $(date '+%Y-%m-%d %H:%M') - mode: $([ $APPLY = 1 ] && echo REMOVE || echo SIMULATION)"
log "Free before: $(df -h "$ROOT" | awk 'NR==2 {print $4}')"

lsof +D "$ROOT" 2>/dev/null | awk 'NR>1' > "$TMP/open"
NOW=$(date +%s)
REMOVED=0; KEPT=0; FAILED=0

find "$ROOT" -maxdepth 3 \( -name node_modules -o -name .worktrees -o -name .claude \) -prune \
  -o -type d -name .git -print -prune | sed 's#/\.git$##' | sort > "$TMP/repos"

while IFS= read -r repo <&3; do
  git -C "$repo" worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' | tail -n +2 > "$TMP/wl"
  [ -s "$TMP/wl" ] || continue
  log ""
  log "== ${repo#$ROOT/}"
  git -C "$repo" fetch -q origin 2>/dev/null || log "   warning: git fetch failed; using what was last fetched"
  base=""
  for ref in "$(git -C "$repo" symbolic-ref -q --short refs/remotes/origin/HEAD)" origin/main origin/master; do
    [ -n "$ref" ] && git -C "$repo" rev-parse -q --verify "$ref" >/dev/null && { base=$ref; break; }
  done
  [ -n "$base" ] || { log "   no remote default branch: repo skipped"; continue; }
  # Merged PRs as "sha number" of each PR's last commit.
  slug=$(git -C "$repo" remote get-url origin 2>/dev/null | sed -nE 's#^.*github\.com[:/]([^/]+/[^/]+)$#\1#p' | sed 's#\.git$##')
  : > "$TMP/prs"
  if [ -n "$slug" ] && command -v gh >/dev/null; then
    gh pr list -R "$slug" --state merged --limit 500 --json headRefOid,number \
      --jq '.[] | "\(.headRefOid) \(.number)"' > "$TMP/prs" 2>/dev/null \
      || { : > "$TMP/prs"; log "   warning: gh failed; only $base counts as merged"; }
  fi

  while IFS= read -r w <&4; do
    n=${w#$ROOT/}
    keep() { log "   kept     $n - $1"; KEPT=$((KEPT+1)); }

    # Without its own .git, git would answer for the parent repo: do not evaluate.
    [ -e "$w/.git" ] || { keep "broken entry or missing folder (check by hand)"; continue; }
    hours=$MIN_AGE_HOURS; via=""
    sha=$(git -C "$w" rev-parse HEAD 2>/dev/null)
    pr=$(awk -v s="$sha" '$1==s {print $2; exit}' "$TMP/prs")
    if [ -n "$pr" ]; then
      hours=$PR_MIN_AGE_HOURS; via=" [PR #$pr merged]"
    elif ! git -C "$w" merge-base --is-ancestor HEAD "$base" 2>/dev/null; then
      keep "not merged into $base"; continue
    fi
    state=$(git -C "$w" status --porcelain) || { keep "git status failed"; continue; }
    [ -z "$(printf '%s\n' "$state" | grep -vE '^\?\? (.*/)?(node_modules|\.next)/?$' | grep -v '^$')" ] || { keep "has changes"; continue; }
    gd=$(git -C "$w" rev-parse --absolute-git-dir)
    [ ! -e "$gd/locked" ] || { keep "locked"; continue; }
    ts=$(mtime "$gd/logs/HEAD"); [ -n "$ts" ] || ts=$(mtime "$gd/HEAD")
    [ $((NOW - ${ts:-0})) -ge $((hours * 3600)) ] || { keep "activity in the last ${hours} h$via"; continue; }
    ! grep -qF -e "$w/" "$TMP/open" && ! awk -v w="$w" 'substr($0, length($0)-length(w)+1)==w {f=1} END {exit !f}' "$TMP/open" || { keep "in use by a process"; continue; }

    git -C "$w" status --porcelain --ignored -z | tr '\0' '\n' | sed -n 's/^!! //p' \
      | grep -vE "$GENERATED" | sed 's#/$##' > "$TMP/ignored"
    : > "$TMP/tosave"; big=""
    while IFS= read -r f <&5; do
      [ -e "$w/$f" ] || continue
      [ -e "$repo/$f" ] && diff -rq "$w/$f" "$repo/$f" >/dev/null 2>&1 && continue
      [ "$(du -sk "$w/$f" | awk '{print $1}')" -le "$MAX_BACKUP_KB" ] || { big=$f; break; }
      echo "$f" >> "$TMP/tosave"
    done 5< "$TMP/ignored"
    [ -z "$big" ] || { keep "large ignored item with no identical copy: $big"; continue; }
    ns=$(wc -l < "$TMP/tosave" | tr -d ' ')

    if [ $APPLY = 0 ]; then
      log "   would remove $n$via  (would back up $ns ignored items)"; REMOVED=$((REMOVED+1)); continue
    fi

    ok=1
    while IFS= read -r f <&5; do
      dest="$BACKUP/$n/$f"
      mkdir -p "$(dirname "$dest")" && cp -Rp "$w/$f" "$dest" || { ok=0; break; }
    done 5< "$TMP/tosave"
    [ -d "$BACKUP_ROOT" ] && chmod 700 "$BACKUP_ROOT"
    [ $ok = 1 ] || { keep "could not back up ignored files"; continue; }

    if git -C "$repo" worktree remove --force "$w" </dev/null 2>"$TMP/err"; then
      log "   removed  $n$via  (backed up $ns)"; REMOVED=$((REMOVED+1))
    else
      log "   FAILED   $n - $(head -1 "$TMP/err")"; FAILED=$((FAILED+1))
    fi
  done 4< "$TMP/wl"
done 3< "$TMP/repos"

log ""
log "$([ $APPLY = 1 ] && echo Removed || echo 'Would remove'): $REMOVED   kept: $KEPT   failed: $FAILED"
log "Free after: $(df -h "$ROOT" | awk 'NR==2 {print $4}')"
[ $APPLY = 0 ] && log "Nothing was deleted. To do it: $0 --root $ROOT --apply"
echo "Report: $REPORT"
[ $FAILED -eq 0 ]
