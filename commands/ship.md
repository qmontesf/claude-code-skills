# /ship — Test, PR, merge, watch the deploy, verify production

Ship the current branch to production in one pass, and stop at the first thing that fails.

## Before you use it

Edit the **Production domains** list below with your own apps. The verify step checks
the domain from that list, not the one the agent remembers.

## Steps

1. **Test.** Run the repo's test suite (`npm test`, `pnpm test`, `vitest run`, or whatever the repo uses). If anything fails, stop and report it.

2. **PR.** Push the branch and open a pull request:
   ```
   git push -u origin HEAD
   gh pr create --fill
   ```

3. **Merge.** Squash-merge and delete the branch:
   ```
   gh pr merge --squash --delete-branch
   ```
   If the merge is blocked (branch protection, failing checks, a permission prompt), say so right away, print the exact command for the user, and wait.

4. **Watch the deploy.** Follow the CI deploy run until it finishes:
   ```
   gh run watch
   ```

5. **Verify production.** Run `curl -sIL` on the final production domain. Always follow redirects, because domains move. Confirm HTTP 200 on the last hop. If the app has a sign-in flow, check that the auth provider allows the production origin.

   **Production domains** (edit these):
   - App one: `app-one.example.com`
   - App two: `app-two.example.com`

6. **Post-deploy hook (optional).** If the repo needs an extra step after a deploy, such as syncing a package into a monorepo or running a migration job, put it here, then report what it changed.

7. **Summary.** Report:
   - the PR number and URL
   - the deploy run ID and its status
   - the production check (the `curl` status lines)
   - the result of the post-deploy hook, if any

## Rules

- Never use `cd`. Use `git -C`, `npm --prefix`, absolute paths or subshells, so every command shows which repo it touches.
- Never invent API keys, tokens or secrets. Look them up or ask.
- If a merge is blocked, say so right away and give the exact command.
- Always follow redirects when verifying production URLs.
