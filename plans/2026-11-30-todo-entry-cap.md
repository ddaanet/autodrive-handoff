# Plan: the checkpoint rejects a TODO.md entry over 800 characters

Promoted from a gitlore session's brief of 2026-11-23 (inbox, now deleted).
Decisions are my human partner's, 2026-11-30.

## The rule

The ddaanet tier's `shared-claude.md` caps a todo-file entry at 800
characters: one item in one paragraph, pointing at the `plans/` or `docs/`
file that holds its evidence. The checkpoint makes it a check, as FR13 does
for the task body.

Evidence for 800, from the brief: every version of `TODO.md` in 22 checkouts
under `~/code`, 1,819 entries, an entry being a top-level list item with its
continuation lines, whitespace collapsed: median 246, p75 413, p90 655, p95
948; 7% over 800. Entries over 1,000 have a median of 6 versions against 2:
they grow by accretion — a done-log, evidence restated beside its pointer,
several follow-ups in one entry, resume state, investigation narrative.

## Decisions

1. **Strict.** The check runs on the whole `TODO.md` the call leaves behind,
   untouched entries included: an over-cap entry already on disk blocks the
   call until it is fixed. It is a one-time transition, not a standing cost.
2. **The remedy is a new plan, not a split.** The error's first instruction
   is to move the entry's detail whole into a new `plans/` file and leave the
   entry as a pointer to it. Splitting is named only for an entry that holds
   several items; trimming only for verbiage.
3. **Direct edits are checked at the checkpoint.** No hook watches
   `Write`/`Edit` on `TODO.md`. Because the check reads the resulting file,
   `keep` checks the file as it stands, and an `edit` checks the edited
   whole, so a direct edit is caught at the next checkpoint.

## Contract

- **FR14** in `docs/design.md`, beside FR13: each top-level `TODO.md` item,
  measured as `_todo_items` delimits it with whitespace collapsed, is at most
  800 characters; a violation is an FR2 error, raised before anything is
  written.
- What is checked is the body the todo half has after the call: `write` its
  content, `edit` the edited body, `keep` the file on disk (none when absent),
  `clear` nothing. Open-decision items count like any other.
- The error names every over-cap item by its 1-based index and opening words,
  its length and the cap, then the remedy of decision 2. One error carries
  them all.
- Placement: the measure beside `_todo_items` in `scripts/_checkpoint_lib.py`;
  the check where the plan's resulting body is known (after `plan_todo`),
  under the `todo` field name.
- The Vibe fork (`vibe-plugin/scripts/`) gets the same check;
  `just sync-vibe` refreshes the skill copies.
- Prose: a "The todo entries are bounded" section in
  `docs/design/the-write-path.md`; the todo template guidance in
  `skills/handoff/SKILL.md` and `skills/precompact/SKILL.md` gains one bullet
  stating the cap and the remedy; `docs/design/the-skills.md` if it restates
  the todo shape.
- Tests (pytest): an item at 800 passes, at 801 fails; whitespace collapse is
  what is counted; `keep` over an oversized file fails; `edit` touching a
  different item fails while the oversized one stands; `clear` over one
  passes; the error names index, length, cap and the plans remedy; the Vibe
  fork's counterpart.
