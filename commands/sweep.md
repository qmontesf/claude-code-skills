# /sweep — Apply one change across many repos with parallel agents

Apply the same change across several repos, with one sub-agent per repo, and get back one table.

## Usage

The user provides:
- the change to make, as a description, a fix, or a file to apply
- the list of repos

Example: `/sweep bump the Node base image to 22 in the Dockerfile — repos: api, web, worker`

## Steps

1. **Fan out.** Spawn one sub-agent per repo. Each agent:
   - makes the change on a new branch
   - runs the repo's tests
   - checks that the CI secrets the change depends on exist (for example a deploy key such as `GCP_SA_KEY`)
   - reports back its branch name, test status, whether the secrets are present, and any blockers

2. **Collect.** Wait for every agent to finish, then present one summary table:

   | Repo | Branch | Tests | Secrets | Blockers |
   |------|--------|-------|---------|----------|

3. **Don't merge.** Wait for the user's approval before merging anything.

## Rules

- Never use `cd`. Use absolute paths or `git -C`.
- Each agent works on its own. One agent's failure must not block the others.
- If a repo doesn't have the file or pattern being changed, report "N/A" instead of failing.

See [`examples/sweep-output.md`](../examples/sweep-output.md) for what the final report looks like.
