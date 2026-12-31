# Checks every repository gets

Whatever the stack, three checks run in `just check` next to the stack's own
lint. Each section says what the check is for first; the configuration under
it is an example of one repository's answer, not a value to copy. Keep the
purpose, then fit the settings to the repository in front of you.

## Workflow security: zizmor

**Purpose.** CI is code that runs with the repository's secrets and write
token, and it is the code nobody reviews as code. Two mistakes in it are both
easy to make and costly: a `${{ }}` expression spliced into a `run:` script,
which lets a branch name or PR title run commands (template injection), and a
`uses:` that follows a moving ref, which hands the job to whoever controls
that ref. actionlint (already in treefmt) checks that a workflow is valid;
zizmor checks that it is safe. An agent that adds a workflow step copies the
nearest example, so one unsafe step spreads unless a check stops it.

**How.** Put `zizmor` in the devShell and run it from the `lint` recipe, so it
runs locally and in CI through the same `just check`:

```just
lint-actions:
    zizmor --offline .
```

`--offline` keeps the check deterministic and free of a GitHub token; the
audits that need the network (looking up whether a pinned ref is a known
version) are worth adding as a separate CI-only job only when the repository
pins by SHA.

**Exceptions.** A finding is fixed, not silenced. When a rule does not fit the
repository, change it in `.github/zizmor.yml` with the reason beside the
entry; a policy that differs from zizmor's default (pinning by version tag
instead of SHA, because Renovate already bumps the tags) is a decision
and gets an ADR. Example from one repository:

```yaml
rules:
  unpinned-uses:
    config:
      policies:
        # Version tags, not SHAs: Renovate bumps them, and a SHA per line is
        # unreviewable without a version comment.
        "*": ref-pin
```

## Spelling: typos

**Purpose.** Identifiers, comments, messages and docs are read by people and
searched by agents. A misspelled name splits one concept in two — `recieve`
and `receive` are different strings to grep, to codegraph and to the next
agent that copies one of them — and a misspelled message ships to users.
typos has a low false-positive rate, so it can fail the build rather than
merely warn.

**How.** Put `typos` in the devShell and run it over the whole tree from the
`lint` recipe:

```just
lint-spelling:
    typos
```

**Exceptions.** A real word typos does not know (a product name, a domain
term) goes into `typos.toml` with a comment saying what it is; generated and
lock files are excluded by path. Example from one repository:

```toml
[files]
extend-exclude = ["*.lock", "pnpm-lock.yaml", "*.svg"]

[default.extend-words]
# Slite is a product name
Slite = "Slite"
```

## Comments on added lines: lint-comments

**Purpose.** A comment is the cheapest way to get past a problem: instead of
removing a trap, an agent writes a note that explains it, and the note reads
like care. The house rule (the global instructions' anchors) keeps an
`AIDEV-NOTE` for a constraint from outside the code or a rejected
alternative, keeps `HACK(` for debt an issue tracks, and has no place for a
bare `TODO`. Old comments are not the problem; the line a change adds is,
because that is where the question "would a type, a lint rule or another API
remove this?" can still be answered by changing the change.

**How.** One recipe, called once per stack with that stack's line-comment
marker and file globs, from the stack's lint recipe (each stack reference
shows the call; `noglob` keeps the shell from expanding the globs before git
sees them). It reads only the lines the change adds since `LINT_BASE`, the
same base the ratchets use, so it needs no ratchet of its own:

```just
# Warn about anchors and TODOs the change adds. Warn-only: see below
lint-comments marker +globs:
    #!/usr/bin/env bash
    set -euo pipefail -o noglob
    base="${LINT_BASE:-$(git merge-base HEAD origin/{{ default_branch }})}"
    git diff -U0 "$base" -- {{ globs }} | awk -v m='{{ marker }}' '
        /^\+\+\+ / { file = substr($0, 7); next }
        !/^\+/ { next }
        { line = substr($0, 2); i = index(line, m); why = "" }
        i == 0 { next }
        { c = substr(line, i + length(m)) }
        c ~ /AIDEV-NOTE/ { why = "new AIDEV-NOTE: would a type, a lint rule or another API remove what it explains? Keep it only for a constraint from outside the code or a rejected alternative" }
        c ~ /HACK\(/ && c !~ /HACK\(https?:\/\// { why = "HACK( without an issue URL: HACK(<issue URL>): <what to remove once it is fixed>" }
        c ~ /(^|[^A-Za-z])(TODO|FIXME)([^A-Za-z]|$)/ { why = "a TODO/FIXME is not an anchor: file an issue, or write HACK(<issue URL>)" }
        why != "" { printf "warn: %s: %s\n  %s\n", file, line, why > "/dev/stderr" }'
```

`default_branch` is the Go reference's variable, set once at the top of the
justfile. The marker is matched as plain text, so a `//` inside a string
literal can start a false "comment"; that is one reason the recipe only
warns.

**Exceptions.** None yet, because it does not fail: a new check goes in as a
warning and is made to fail only once it has run on real changes without a
false alarm. When that holds, end the recipe so it exits non-zero when it
printed anything, and from then on judge step 3 on it like any other rule.
Until then a repository without it is not `partial` on step 3 for that alone.

## Dependency updates: Renovate

**Purpose.** Pinned tools only stay safe while someone moves the pins. Without
updates, `flake.lock`, the language lock files and the action versions age
until one upgrade is too large to review. An update that waits for a person
ages the same way, so everything but a major merges itself once the same
`just check` is green in CI. This is why it needs step 4: an update nobody's CI
checks is a guess, and Renovate never merges where there is no CI at all.

**How.** `assets/renovate.json5` at the repository root extends
https://github.com/Xantibody/renovate-config, which holds the policy for every
repository: one PR per dependency, merged by Renovate when every check is
green, majors left to a person, three days between a release and its PR, and
`flake.lock` once a week. A change there reaches every repository with no PR of
its own, so a rule that is true everywhere goes there and never into a
repository's config. In a repository that is not the user's, write the rules
into its own config instead.

The one line that never goes there is `mode: "full"`. The hosted app keeps a
repository silent until its config says `mode: "full"`, and Renovate gives the
preset of a repository named `renovate-config` to every repository of the same
owner that has no config. With the line in the preset, all of them wake up: that
opened dashboards in sixteen repositories nobody had chosen. Each repository
that wants updates says so itself, as the asset does.

Then add what only this repository knows, each with a `description`:

- **Dependencies that only work at the same version** get one `groupName`.
  Nothing is grouped just to have fewer PRs: one failure in a group holds back
  the rest.
- **What CI does not build** must not merge itself. Look for it before adding
  the preset: a mobile app's Gradle and Swift side, a plugin whose npm package
  carries native code, an SDK that has to match a tool users already run. Set
  `automerge: false`, and `dependencyDashboardApproval: true` so that the
  waiting PRs do not use up the limit of open ones. Lock file maintenance can
  move the same package within its range, so it waits too.
- **A dependency Nix pins as well** (a browser revision, a hash in a Nix
  derivation) is held back with `enabled: false`, saying what to move together.
- **`platformAutomerge: true`** only where the CI job is a required check.
  GitHub waits for nothing else, so without one it merges before CI ends.

```json5
{
  description: "CI builds only the web side, so a green check says nothing about the Android app.",
  matchManagers: ["gradle", "gradle-wrapper"],
  dependencyDashboardApproval: true,
  automerge: false,
},
```

A git crate's package name is its repository URL, so match it with
`matchDepNames`; a rule on `matchPackageNames` silently matches nothing.
`renovate-config-validator` does not catch that, nor a misspelled preset, so
read the plan of a local run (`renovate --platform=local --dry-run=lookup`)
before trusting a rule. Installing the Mend Renovate app on the repository is
outside the repository and is the user's to do; the report names it.
