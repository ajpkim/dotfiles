---
name: address-pr-comments
description: Fetch the review feedback on a GitHub pull request (review summaries, conversation comments, unresolved inline threads) and work through it - plan, fix, verify, and optionally commit per item. Use when asked to read, pull down, address, or fix PR comments or review feedback.
---

# Address PR comments

`scripts/pr-feedback.sh [--all] [<pr>]`, next to this file, prints the PR's
feedback as JSON. It needs `gh` authenticated and takes a PR number, URL, or
branch. The output has `reviews` (summaries with a body), `comments`
(conversation), and `threads` (inline review threads; unresolved only unless
`--all`). Each thread has its `path`, `line`, the `diffHunk` the reviewer saw,
`isOutdated`, and its `comments` in order.

Don't post replies or resolve threads on the PR; the user handles that.

## Finding the PR

With no argument, `gh` resolves the PR from the current branch. In a fork
workflow that fails ("no pull requests found for branch") unless:

- the repo's gh default is the upstream repo (`gh repo set-default <owner>/<repo>`), and
- the branch tracks its fork remote (`git branch --set-upstream-to=origin/<branch>`).

If lookup fails, use `gh pr list` to find the number and pass it explicitly
rather than changing the user's git config unasked.

## Workflow

1. **Fetch.** Run `pr-feedback.sh`. Confirm the PR's head branch matches the
   checked-out branch. Note any changes already in the working tree so they
   don't get mixed into the fixes.
2. **Triage.** Read each thread against the current code. `line` and
   `diffHunk` refer to the commit the reviewer saw; when `isOutdated` is
   true, find the code by content, not line number. Sort every item into:
   - **change**: an actionable request,
   - **decide**: optional suggestions ("feel free to…"), questions, or
     requests that conflict with the repo's documented conventions,
   - **skip**: approvals, jokes, FYIs. Nothing to do.
3. **Plan, then stop.** Show the user a short list: each item, its bucket,
   and what you intend to change. Ask for their call on the **decide** items,
   and ask how to handle commits:
   - **leave uncommitted** (default): make the changes and leave them in the
     working tree for the user to review and commit,
   - **commit as you go**: one commit per item or isolated part, each made
     right after that piece is fixed and verified.

   Wait for the answers before editing.
4. **Fix.** Make the changes, matching the surrounding code. When
   committing as you go, finish one item at a time, running steps 5 and 6
   for it before moving on to the next. Update the repo's agent docs
   (AGENTS.md / CLAUDE.md) if a fix changes a convention they describe.
5. **Verify.** Run the repo's lint and the tests covering the touched
   packages, using the commands its docs give. Report failures; don't paper
   over them.
6. **Commit (only if the user chose commit as you go).** Never commit
   otherwise. Stage only the files for that item (no `git add -A`), and
   follow the repo's commit-message conventions. One commit per logical fix
   is easier for the reviewer to follow than one big commit.
7. **Summarize.** List each item with what was done (or why not), plus its
   commit SHA, or the changed files if it's uncommitted. If commits were
   made, ask before `git push`, since it's visible to the team.
