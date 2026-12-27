---
name: commit
description: Enforces Conventional Commits 1.0.0 for all git commit messages, with a body that records why the change was made, and infers type and scope from the staged files.
when_to_use: Whenever the user asks to commit changes, create a commit, or save progress to git — "コミットして", "コミット切って", "commit して", "ここまで保存して" — and when another skill (implement, reconstruct, pull-request) reaches its commit step.
---

# Conventional Commits (commit)

All commit messages follow [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/). What this house adds to the specification is below: what the body is for, how the scope is chosen, what gets staged and who pushes.

## The body carries the why

The commit log is the only artifact that answers _why_ (code answers how, tests answer what). It is also what the `pull-request` skill lifts the PR's なぜやるか from, so a commit without a body pushes that work onto whoever writes the PR later, with less context than you have now.

Write a body whenever the subject alone would leave a future reader asking "but why?" — a one-line typo fix doesn't need one; a changed default, a removed feature, a workaround, or a rejected alternative does. Say what was wrong before, what is true now, and what you chose not to do. Don't narrate the diff; it's right there.

## Atomic Commits

Each commit represents a single logical change. Never combine unrelated features, fixes, or refactoring in one commit — recommend splitting instead. Atomic commits enable `git bisect`, clean reverts, and reviewable history.

## Scope Inference

Determine the scope from the staged changes:

1. Run `git log --oneline -20` to learn the repository's existing scope conventions.
2. Run `git diff --cached --name-only` and map staged files to a scope following those conventions (typically the top-level directory, module, or component name).
3. If the project's CLAUDE.md or AGENTS.md defines explicit scope rules, those take precedence over inference.

### Multi-Scope Resolution

- All files map to a **single scope**: use that scope
- One scope covers the **majority** (>70%) of changed files: use that scope
- Files map to **multiple unrelated scopes**: omit the scope and recommend splitting into atomic commits
- The user explicitly provides a scope: use it regardless of inference

## Staging and pushing

Run `git status --short`. If nothing is staged, stage the files this work changed, by name, without asking. A modified file this work did not touch stays out and is named in the report; ask only when it cannot be told whether a file belongs to this work. Never `git add -A` over a tree that holds such a file; unrelated files end up in the wrong commit.

On the default branch committing ends here: a push to main is denied and stays the user's, so report the commit and let the user push. On a branch that already has a PR, push the new commits yourself once the work they belong to is committed, naming the branch (`git push origin <branch>`): the reviewer and CI are waiting on them. Inside the `implement` skill's cycles that push is its Finishing step, not each commit. A branch with no PR yet is pushed by the `pull-request` skill.
