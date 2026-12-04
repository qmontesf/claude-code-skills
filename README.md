# claude-code-skills

Slash commands and skills I use every day with [Claude Code](https://claude.com/claude-code) to ship across several products. Each one encodes a workflow I got tired of re-explaining, plus the guardrails I wish the agent had had the first time.

| | What it does | Why it exists |
|---|---|---|
| [`/ship`](commands/ship.md) | Runs the tests, opens the PR, squash-merges, watches the deploy, then verifies production with `curl -sIL` | "Merged" isn't "live". It checks the final domain after redirects, because domains move. |
| [`/sweep`](commands/sweep.md) | Applies one change to many repos, with one sub-agent per repo, and returns one table | Cross-repo chores (base image bumps, config changes) without letting one failure block the rest, and without merging anything you haven't approved. ([example output](examples/sweep-output.md)) |
| [`boamp-tenders`](skills/boamp-tenders/SKILL.md) | Searches open French public tenders (BOAMP) for software work and triages them for eligibility | The keyword search is the easy part. The skill encodes the triage that actually decides whether you can bid: turnover, references, site visits, deadlines. |
| [`free-disk-space`](skills/free-disk-space/SKILL.md) | Frees disk space on a dev Mac in approved batches, with a script that removes merged git worktrees | Dozens of worktrees each carry a ~1 GB `node_modules`. Nothing is deleted without a yes to that batch, files go to the Trash via Finder, and unique files are never removed just because a USB copy exists. |

## Install

Slash commands go in `~/.claude/commands/` (for every project) or in `.claude/commands/` inside one repo. Skills go in `~/.claude/skills/<name>/`.

```bash
git clone https://github.com/qmontesf/claude-code-skills.git
cp claude-code-skills/commands/*.md ~/.claude/commands/
cp -R claude-code-skills/skills/boamp-tenders ~/.claude/skills/
cp -R claude-code-skills/skills/free-disk-space ~/.claude/skills/
```

Then edit the **Production domains** list in `ship.md`, and the **Bidder profile** in `boamp-tenders/SKILL.md`.

## Principles these share

- **No `cd`.** Every command uses absolute paths or `git -C`, so a transcript shows which repo each step touched.
- **Stop at the first failure and say so,** with the exact command a human can run.
- **Never invent secrets.** Look them up, or ask.
- **Verify the result rather than the action.** The check after a deploy is an HTTP status on production, not a green CI run.
- **Nothing irreversible without a human yes.** Merges in `/sweep` wait for approval.

## License

MIT
