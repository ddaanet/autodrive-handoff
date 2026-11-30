#!/usr/bin/env python3
"""Shared helpers for the Vibe checkpoint.

The gitlore memory directives, the commit act, the rename directive and the
closing directive, the last two written for a boundary the *user* carries out:
nothing under Vibe can type `/clear` or `/rename`.

Each directive function returns its directive text, or "" when silent; the
caller decides whether to print it. `err` is the one exit for a schema or write-
time error, shared by both callers.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path
from typing import NamedTuple, NoReturn


def _printf_lines(*args: str) -> str:
    r"""Mirror bash's `printf '%s\n' arg...`: each arg followed by a newline."""
    return "\n".join(args) + "\n"


def err(field: str, message: str) -> NoReturn:
    """Print a schema/write-time error naming field, then exit 2."""
    print(f"handoff-checkpoint: {field}: {message}", file=sys.stderr)
    raise SystemExit(2)


# Markdown's own ATX rule: up to three leading spaces, 1-6 `#`, then the line
# ends or whitespace separates the text. Read by validate_task_shape; matched
# against a right-stripped line.
ATX_HEADING = re.compile(r" {0,3}#{1,6}(\s.*)?")


class _Item(NamedTuple):
    """A top-level item of TODO.md: its line range and its section kind."""

    start: int
    end: int
    decision: bool


def _todo_items(lines: list[str]) -> list[_Item]:
    """Return the items of TODO.md, in file order.

    An item starts at a list marker at column 0 (`- `, `* `, `+ `, `1. `,
    `1) `) outside a code fence, and runs to its last non-blank line before the
    next such line or the next `##` heading. A fence's lines never start an item
    or a section: they extend the item they sit in.
    """
    items: list[_Item] = []
    decision = False
    current = False
    fence = ""
    for n, line in enumerate(lines):
        if fence:
            if _closes(line, fence):
                fence = ""
        elif m := _FENCE.match(line):
            fence = m.group(1)
        elif _SECTION_HEADING.match(line):
            heading = line[2:].strip().rstrip(":").strip().lower()
            decision = heading == "open decisions"
            current = False
            continue
        elif _ITEM_MARKER.match(line):
            items.append(_Item(n, n + 1, decision))
            current = True
            continue
        if current and line.strip():
            items[-1] = items[-1]._replace(end=n + 1)
    return items


def over_cap_todo_items(body: str, limit: int) -> list[tuple[int, str, int]]:
    """Return the top-level items of `body` longer than `limit`, in file order.

    Each is (the 1-based line number of its marker in `body`, its opening words
    as `_excerpt` cuts them, its length). An item is as `_todo_items` delimits
    it, its measure stopped where `_measured_end` says; its length is that of
    those lines joined with every whitespace run collapsed to one space,
    stripped.
    """
    lines = body.split("\n")
    over: list[tuple[int, str, int]] = []
    for item in _todo_items(lines):
        end = _measured_end(lines, item)
        text = " ".join("\n".join(lines[item.start : end]).split())
        if len(text) > limit:
            over.append((item.start + 1, _excerpt(text), len(text)))
    return over


def _measured_end(lines: list[str], item: _Item) -> int:
    """Return the line before which the measure of `item` stops.

    It stops at the first line past the item's start that is an ATX heading or
    a non-blank line at column 0 after a blank one: text that is not part of the
    entry, which `_todo_items` still runs into the item. A column-0 line straight
    after a non-blank one is a lazy continuation and counts; a code fence's lines
    extend the item as they do in `_todo_items`.
    """
    fence = ""
    for n in range(item.start + 1, item.end):
        line = lines[n]
        if fence:
            if _closes(line, fence):
                fence = ""
        elif m := _FENCE.match(line):
            fence = m.group(1)
        elif _ATX_HEADING.match(line) or (
            line[:1].strip() and not lines[n - 1].strip()
        ):
            return n
    return item.end


def _excerpt(text: str) -> str:
    """Return an item's opening words, its list marker stripped.

    They are cut at a word boundary to at most 40 characters, with an ellipsis
    when cut.
    """
    marker = _ITEM_MARKER.match(text)
    words = text[marker.end() :] if marker else text
    if len(words) <= 40:
        return words
    head = words[:41].rsplit(" ", 1)[0] if " " in words[:41] else words[:40]
    return head.rstrip() + "…"


# An ATX heading at column 0, of any level.
_ATX_HEADING = re.compile(r"#{1,6} ")


# A code fence's opening line: its run of backticks or tildes.
# A backtick fence's info string holds no backtick (CommonMark), so a line
# opening on an inline code span is not a fence.
_FENCE = re.compile(r"\s*(`{3,}(?=[^`]*$)|~{3,})")


def _closes(line: str, fence: str) -> bool:
    """Tell whether `line` closes the fence opened by `fence`."""
    m = _FENCE.match(line)
    return bool(
        m
        and m.group(1)[0] == fence[0]
        and len(m.group(1)) >= len(fence)
        and not line[m.end() :].strip()
    )


# A `##` heading line that is not a deeper one.
_SECTION_HEADING = re.compile(r"##(?!#)(\s|$)")

# A list item's marker at column 0: bullet or ordered.
_ITEM_MARKER = re.compile(r"([-*+]|\d+[.)]) ")


def _resolve_submodule_path(root: str) -> str:
    gitmodules = Path(root) / ".gitmodules"
    result = subprocess.run(
        ["git", "config", "--file", str(gitmodules), "submodule.gitlore-memory.path"],
        capture_output=True,
        text=True,
        check=False,
    )
    mempath = result.stdout.strip()
    return mempath if result.returncode == 0 else ""


def memory_directive(root: str) -> str:
    """Return the gitlore memory directive, or "" when nothing is owed.

    Owed when the `gitlore-memory` submodule is materialized and its worktree is
    dirty. The text names the dirty paths and points at the `gitlore:commit`
    skill, which owns the commit; it is the same under both commit modes.
    """
    mempath = _resolve_submodule_path(root)
    if not mempath:
        return ""
    mem = Path(root) / mempath
    if not (mem / ".git").exists():
        return ""

    status = subprocess.run(
        ["git", "-C", str(mem), "status", "--porcelain"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout.rstrip("\n")
    if not status.strip():
        return ""

    return _printf_lines(
        "gitlore memory has uncommitted changes:",
        "",
        status,
        "",
        "Commit them through the gitlore:commit skill: invoke it before drafting a "
        "summary, and follow it.",
    )


def commit_directive(*, memory: bool = False) -> str:
    """Return the commit act, printed under "with-commit".

    Names no git verb for the commit itself: the request may call for an amend
    or a fresh commit, and the checkpoint does not know which. Names the two
    files because nothing has staged what this call did to them. With `memory`
    owed, the act also names the memory gitlink that `gitlore:commit` staged.
    """
    if memory:
        sentence = (
            "Once everything above is done, make the commit the request called for, "
            "including any change to `TASK.md` and `TODO.md` and the memory gitlink "
            "`gitlore:commit` staged."
        )
    else:
        sentence = (
            "Once everything above is done, make the commit the request called for, "
            "including any change to `TASK.md` and `TODO.md`."
        )
    return _printf_lines(sentence)


def rename_directive(title: str) -> str:
    """Return the rename act for autoname.

    Vibe has no drive to submit `/rename` at turn end, so the title crosses only
    as a line the user acts on. Under handoff the title rides the closing line
    instead, after its `/clear`, so the order the user types in is the order
    printed.
    """
    return _printf_lines(
        f'Session title decided: "{title}".',
        "Nothing here can type /rename; the user runs it:",
        f"`/rename {title}`",
    )


def closing_directive(skill: str, title: str = "") -> str:
    """Return the instruction to end the reply on one named line.

    One line per skill, which the agent relays rather than paraphrases. Under
    precompact the line carries the `/compact` command, with its direction, for
    the user to paste: the code span holds the command alone, so it is copied
    paste-ready. Under handoff the line also carries the session title as
    `/rename`, after the `/clear`: that order titles the fresh session (Vibe's
    `/clear` starts a new conversation, and `/rename` titles whichever is
    current). The lead "Once everything above is done" anchors it, as it does
    the commit act, so the line is not appended to a reply still asking for the
    memory directive's approval: with no hold under Vibe, that anchor is what
    keeps the user from being shown the command before the memory commit is
    approved and made.
    """
    if skill not in ("handoff", "precompact"):
        raise ValueError(skill)
    if skill == "handoff":
        lead = "Once everything above is done, end on one line:"
        line = (
            "Written — type `/clear`, then `/rename "
            + title
            + "`, when you are ready; the fresh session reads"
            " TASK.md and TODO.md first."
        )
    else:
        lead = (
            "Once everything above is done, end on one line, the command the"
            " user pastes to compact:"
        )
        line = f"`/compact {COMPACT_DIRECTION}`"
    return _printf_lines(lead, line)


# The argument of the pasted /compact: Vibe appends it to its builtin summary
# request. One line, no backticks.
COMPACT_DIRECTION = (
    "TASK.md and TODO.md survive this compaction on disk and are the task"
    " frame: do not reproduce them. State the current task and its next action"
    " as the conversation now stands, and say the next turn first reads TASK.md"
    " and TODO.md from disk."
)


def ledger_path(root: str) -> str | None:
    """Return the live workflow-owned progress ledger under root, or None.

    Project-relative. Liveness, not presence: only a workspace whose first line
    is SDD's identity line counts; several live workspaces resolve by mtime,
    ties keeping the lexically-first (glob order).
    """
    root_path = Path(root)
    best: Path | None = None
    best_mtime = float("-inf")
    for f in sorted((root_path / ".superpowers" / "sdd").glob("*/progress.md")):
        if not f.is_file():
            continue
        try:
            first = f.read_text(encoding="utf-8").split("\n", 1)[0]
            mtime = f.stat().st_mtime
        except (OSError, UnicodeDecodeError):
            continue
        if not first.startswith("# SDD ledger — plan: "):
            continue
        if mtime > best_mtime:
            best, best_mtime = f, mtime
    if best is None:
        return None
    return str(best.relative_to(root_path))


def sdd_directive(root: str) -> str:
    """Return the durable-progress nudge (precompact only), or "".

    Silent when there is no live ledger.
    """
    ledger = ledger_path(root)
    if ledger is None:
        return ""
    return _printf_lines(
        "You are running superpowers SDD. Before compacting, bring the ledger "
        f"current at {ledger} — after compaction the SDD skill trusts the "
        "ledger over recollection. Ensure:",
        "",
        "  - every task whose review came back clean has its `Task N: complete "
        "(commits <base>..<head>, review clean)` line",
        "  - any Minor findings seen so far are recorded for the final "
        "whole-branch review",
        "",
        "A task that completed but is missing from the ledger can be "
        "re-dispatched after compaction — the most expensive SDD failure.",
        "",
        "That ledger holds this plan's tasks. Keep them out of TODO.md, which "
        "holds only work outstanding outside the plan.",
    )


def todo_boundary(root: str) -> str:
    """Return the ledger/todo-file boundary (handoff only), or "".

    Silent when there is no live ledger.
    """
    ledger = ledger_path(root)
    if ledger is None:
        return ""
    return _printf_lines(
        f"A workflow-owned progress ledger at {ledger} holds this plan's tasks, "
        "and it survives the /clear. Keep those tasks out of TODO.md, removing "
        "them if they are already there; that file holds only work outstanding "
        "outside the plan. Bring the ledger current if it has drifted."
    )
