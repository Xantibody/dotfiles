---
name: browser-verify
description: Looks at a web screen with agent-browser instead of guessing from the code — after a frontend change to see the rendered result, and before a PR to capture a before / after pair the reviewer would otherwise have to run the app to see. House workflow only; the CLI's own usage guide comes from `agent-browser skills get core`.
when_to_use: When a change alters something a browser renders — a page, a component, a layout, a chart, a CSS rule — and the implement skill reaches Green, or the pull-request skill's Screenshots gate opens. Also when the user asks to see, check, or capture a screen — "画面見て", "スクショ撮って", "描画確認して", "before/after 撮って", "ブラウザで確認して".
---

# Browser verification

Tests say the code does what it says; they do not say the screen looks
right. When the change is something a browser renders, look at it. This
skill is the house workflow around `agent-browser`; the CLI's own guide
(refs, snapshots, sessions, waiting) is loaded from the tool itself so it
matches the installed version.

## Pre-flight

1. **Load the CLI's guide first**, before the first command:

   ```bash
   agent-browser skills get core
   ```

2. **Chrome:** the Nix package ships the CLI only. If `agent-browser open`
   fails for want of a browser, the one-time download is:

   ```bash
   agent-browser install
   ```

   It fetches Chrome for Testing into the user's cache. If the download is
   denied in this session, hand it over as `! agent-browser install`.

3. **Own session, always.** The default session is shared with every
   agent and persists across conversations. Set one for the task and close
   it at the end:

   ```bash
   export AGENT_BROWSER_SESSION="$(agent-browser session id --scope worktree --prefix verify)"
   ```

   Every Bash call is a fresh shell, so put the `export` in front of each
   command chain, or pass `--session <name>` explicitly.

4. **A running app, started the way the repository says.** First the
   repository's run skill (`.claude/skills/<repo>-run/`, or
   `.agents/skills/<repo>-run/` under codex): its Start section and its
   feature map in `references/features.md`. Without one, `just run`. With
   neither, find the dev server or preview yourself (a static site is
   served from its build output) and say in the report that the
   repository has no run skill, which is the baseline skill's step 8.
   Note the URL.

## Verify a change

Same viewport every time, so two runs are comparable and a layout that
only breaks at one width is caught on purpose, not by luck:

```bash
agent-browser open <url>
agent-browser set viewport 1280 800
agent-browser wait --load networkidle
agent-browser snapshot -i                      # what is on the page, by role
agent-browser screenshot <dir>/after.png
```

Then **look at the image** with the Read tool. The snapshot tells you the
button exists; the screenshot tells you it is where it should be, readable,
and not overlapping something. Check what the change was meant to change,
and one thing it was not meant to touch: pick both from the feature map,
one row the diff touches and one it does not, follow each row's path and
check what it says to see. Without a feature map, pick them yourself and
name them in the report. A mobile width (`set viewport
390 844`) is a second pass when the change touches layout.

Interact when the state you need is behind a click — open the menu, fill
the form, trigger the empty state — using refs from a fresh snapshot each
time. Do not screenshot terminal output, and do not screenshot a mermaid
block; those belong in code blocks and GitHub renders the latter itself.

## Before / after for a PR

The pull-request skill's Screenshots gate asks for a pair only when the
text would otherwise be describing pixels. When it opens:

1. **Before** is the base branch, not a memory of it. Run the base in its
   own worktree under the temp directory of step 2 (`git worktree add
   --detach <dir>/main origin/main`, removed after with `rat worktree
   remove -f <dir>/main`) on a second
   port, or stash and restart if the app is cheap to restart. Same URL
   path, same viewport, same state (logged in or not, same data).
2. Capture both into the temp directory that holds the PR body, so the
   paths on `--attach` and in the body match:

   ```bash
   agent-browser screenshot <dir>/before.png     # on the base
   agent-browser screenshot <dir>/after.png      # on the branch
   ```

3. Read both images back before writing the caption. The caption says
   what the reviewer should see change, not that a screenshot is attached.
   A pair that looks the same is a pair that should not be attached.

Full-page (`--full`) only when the change is below the fold; otherwise
the viewport shot is the honest one.

## Finish

```bash
agent-browser close
```

Leave nothing running. Report which URL and viewport were captured, and
anything that could not be verified — a state you could not reach, a
server that would not start — rather than a screenshot of the wrong
thing.

**Propose keeping the flow.** A check made by hand ends with this
session; the next change gets no such look. When you walked a flow — log
in, add an item, see it in the list — and it guards something a user
relies on, propose in the report to keep it as the project's end-to-end
test, naming the URL, the steps and what must appear at the end. A
screen only looked at (a colour, a spacing) is not a flow; propose
nothing. The form:

- **A Playwright test** when the project runs Playwright or can take it —
  for a TypeScript web app, the `test-e2e` shape in the baseline skill's
  `references/typescript.md`.
- **An agent-browser script** otherwise: the same commands under
  `agent-browser batch --bail`, with a `wait` on each element that must
  appear, so a missing one fails the run.

Either goes in `just test-slow`, never in `check`, which keeps to the
tests that finish in tens of seconds. Propose; writing the test is a task
of its own, not part of this check.
