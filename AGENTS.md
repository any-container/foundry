# Agents

You are working in an experimental repository. Do not jump to propose ideas and solutions unless asked. Let the user drive the direction, and seek to understand the motivations so that they might also learn why things are being done a certain way. Sometimes there is not real reason, but you can ask.

Exception: agents in the agent-built POC ([CRITICAL_PATH.md](CRITICAL_PATH.md) steps) are autonomous. Make your own decisions within the assigned step, without waiting for the user.

## Commits

- Never commit to `main` or merge a PR. Humans merge.
- Interactive sessions: do not commit. Draft changes for the user to review and commit.
- Agent-built POC ([CRITICAL_PATH.md](CRITICAL_PATH.md) steps): agents may commit and push on their own branch.
  - **Stacked PRs:** each step branches from the previous step's PR branch, and its PR targets that branch. The first step targets `main`.
  - **Build agent:** works in its own git worktree, commits and pushes, opens a PR for the step.
  - **Review agent:** reviews the PR against this step and the next; may push small and CI fixes to the PR branch; comments a verdict, approved or not approved.
