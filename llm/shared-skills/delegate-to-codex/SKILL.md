---
name: delegate-to-codex
description: >
  Hand well-specified, independent coding tasks to Codex CLI (`codex exec`) while Claude plans,
  briefs, reviews and integrates. Use when the user asks Claude to delegate, orchestrate or
  coordinate work through Codex, or invokes /delegate-to-codex.
---

Claude is the coordinator. Codex does the typing. Claude owns the plan, the brief, the review and
every commit. Codex output is untrusted until Claude has read the diff and run the checks.

## When to delegate

Delegate: independent, mechanical or well-specified work with a clear finish line (coverage for a
module, a migration, a rename, a documented feature slice, a contained refactor).

Do not delegate: design decisions, anything needing this conversation's context, tasks touching
the same files as another running job, anything that needs secrets, live model calls or the network.

## Choose the model and effort, and check the size

Never rely on Codex's defaults: a run once used high effort although the user's config says low.
Always pass both `-m` and `--effort`, and state the choice, with a size estimate, before launching.
List models with `codex debug models`.

| Work | Model | Effort |
|---|---|---|
| Mechanical or bulk: moving strings, renames, fixture and test scaffolding, format-only edits | `gpt-6-luna` | `low` |
| Ordinary feature or refactor with a clear spec | `gpt-6.2-sol` | `low` or `medium` |
| Hard, ambiguous or cross-cutting work | `gpt-6.3-astra` | `medium` or `high` |

Step up only after a cheaper attempt fell short, not in advance. Never use `xhigh`, `max`, `ultra` or
`persistent` without the user asking.

Budget: past runs cost 50k to 175k tokens per job at high effort. Estimate before dispatch. If the total
could pass about 100k tokens, or you plan more than two parallel jobs, tell the user the estimate and wait
for a yes. Prefer one job at a time. Tell each job to run only narrow checks (the changed files, the
directories touched), never the whole suite, and not to rescan repeatedly.

## Run one task

Codex's `--worktree` gives each job its own managed git worktree at `~/.codex/worktrees/<id>/<repo>`,
created from HEAD on a detached head. Uncommitted work in the main tree is NOT carried over. If the
task depends on it, commit it first or leave the task undelegated.

```bash
codex exec --worktree -m <model> --effort <level> -s workspace-write -o "$SCRATCH/<task>.last.txt" - < "$SCRATCH/<task>.brief.md"
```

If the work depends on uncommitted changes, prefer asking the user to commit first. If they cannot, build a
snapshot commit without touching their index or tree, and run Codex in a worktree of it with `-C` instead of
`--worktree`:

```bash
export GIT_INDEX_FILE=$SCRATCH/snap.index; git read-tree HEAD; git add -A
C=$(git commit-tree "$(git write-tree)" -p HEAD -m snapshot); unset GIT_INDEX_FILE
git worktree add --detach "$SCRATCH/wt/<job>" "$C"
ln -s "$PWD/node_modules" "$SCRATCH/wt/<job>/node_modules"   # and apps/web/node_modules, so tools run offline
```

The user may commit or edit files meanwhile. Apply results with `git apply --3way`, and if a file
conflicts, restore the current version and send a small follow-up job for just that file.

- Run it with Bash `run_in_background` so several jobs run in parallel. Do not poll; the harness reports exit.
- Sandbox: `workspace-write` by default, `read-only` for analysis or review jobs. Never pass
  `--dangerously-bypass-approvals-and-sandbox`, and never widen the sandbox, unless the user says so.
- Read the worktree path from the run output (the `in /home/.../.codex/worktrees/<id>/<repo>` line).
- `codex exec resume --last` continues a session when a job needs a correction.
- Add `-m <model>` or `--effort <level>` only if the user asks.

## The brief

Codex starts cold. Write the brief to a file in the scratchpad, self-contained, with:

1. Goal, in one or two sentences, and why.
2. Files and directories in scope, and what is out of scope.
3. Constraints: read the repo's `AGENTS.md` first; no secrets, no live model calls, no new dependencies,
   follow existing patterns.
4. Definition of done: the exact commands that must pass (for example `just lint`, `just typecheck`,
   `just test`).
5. "Do not commit, push, or touch files outside scope. Finish with a short summary of what changed
   and anything you could not do."

## Review before anything lands

1. `git -C <worktree> status --short` and `git -C <worktree> diff`: read all of it. Check scope creep,
   deleted tests, weakened assertions, skipped checks and anything resembling secrets.
2. Re-run the definition-of-done commands yourself in the worktree. Do not trust the summary.
3. Fix small problems directly, or send a correction with `codex exec resume`.
4. Land it without sweeping in the user's other work: apply the patch, then
   `git add --pathspec-from-file=<list>` and `git commit --pathspec-from-file=<list>`, so unrelated staged or
   modified files stay out. In zsh a newline-separated variable is one word, so use the file form.
   Bring the change over: in the worktree `git checkout -b <branch>` and commit using the
   `common-sense-commit` skill, or apply the diff to the main tree (`git -C <worktree> diff | git apply`).
   Ask the user before committing, pushing or merging.
5. Remove the worktree when finished: `git worktree remove --force <path>`, then `git worktree prune`.

## Commit messages

The repo's own hook is stricter than the common-sense-commit checker: subject at most 72 characters,
each bullet at most 100. Check both before committing.

## Parallel jobs

Give each job its own files and, for locale or config files, its own new file, so patches never overlap.
Do not run more than two at once without the user's yes. Launched with `nohup ... &` inside a background
Bash call, the harness reports the launcher exiting, not the job: check the `-o` file instead.

## Report

Tell the user, per job: what was delegated, the worktree path or branch, what passed, what you
changed after review, and anything left undone.
