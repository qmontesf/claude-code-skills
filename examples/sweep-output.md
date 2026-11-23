# Example: `/sweep` report

> Illustrative output: the repo names and results are made up to show the format.

**Request:** `/sweep bump the Node base image from 20 to 22 in each Dockerfile — repos: api, web, worker, docs`

| Repo   | Branch              | Tests            | Secrets          | Blockers |
|--------|---------------------|------------------|------------------|----------|
| api    | `chore/node-22`     | ✅ 214 passed     | ✅ `GCP_SA_KEY`   | none |
| web    | `chore/node-22`     | ❌ 2 failed       | ✅ `GCP_SA_KEY`   | `sharp` needs a rebuild for Node 22; the failing tests are image-resize snapshots |
| worker | `chore/node-22`     | ✅ 58 passed      | ⚠️ missing        | the deploy workflow reads `GCP_SA_KEY`, which isn't set in this repo |
| docs   | N/A                 | N/A              | N/A              | no Dockerfile (static site) |

Nothing is merged. Next decisions for the user:
1. Merge `api` now?
2. For `web`, update the snapshots, or pin `sharp` first?
3. For `worker`, add the secret in the repo settings before merging.
