"""Tests for scripts/checkpoint.py (handoff-checkpoint) — the cap on a top-level
TODO.md item (FR14), checked on the body the call leaves behind.

The helpers shared with the other tests/test_checkpoint_*.py files are in
tests/conftest.py.
"""

import subprocess
from pathlib import Path

import pytest
from conftest import (
    frame_payload,
    make_repo,
    prose,
    run_checkpoint,
    task_clear,
    todo_clear,
    todo_edit,
    todo_keep,
)

pytestmark = pytest.mark.usefixtures("_session_id")

TODO_ENTRY_LIMIT = 800


def item(n: int, char: str = "a") -> str:
    return f"- {prose(n - 2, char)}"


def call(repo: Path, todo: object) -> subprocess.CompletedProcess[str]:
    return run_checkpoint(repo, frame_payload(task_clear(), todo))


def assert_cap_error(result: subprocess.CompletedProcess[str], *facts: str) -> None:
    """One `todo` error line naming `facts`, the cap and the plans remedy."""
    assert result.returncode == 2
    lines = result.stderr.splitlines()
    assert len(lines) == 1
    assert lines[0].startswith("handoff-checkpoint: todo: ")
    for fact in (f"the limit is {TODO_ENTRY_LIMIT}", "plans/", "pointer", *facts):
        assert fact in lines[0]


@pytest.mark.parametrize(
    ("count", "accepted"),
    [(TODO_ENTRY_LIMIT, True), (TODO_ENTRY_LIMIT + 1, False)],
    ids=["exactly_the_limit_accepted", "one_over_rejected"],
)
def test_entry_cap_boundary(tmp_path: Path, count: int, *, accepted: bool) -> None:
    repo = make_repo(tmp_path)
    content = f"## Remaining\n\n{item(count)}\n"
    result = call(repo, content)
    todo = repo / "TODO.md"
    if accepted:
        assert result.returncode == 0, result.stderr
        assert todo.read_text() == content
    else:
        assert_cap_error(result, "item 1", f"is {count} characters")
        assert not todo.exists()
        assert not (repo / "TASK.md").exists()


def test_whitespace_collapse_is_what_is_counted(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    words = " ".join(["a" * 9] * 79)  # 79 * 9 + 78 = 789 characters
    padded = "   \n    ".join(["a" * 9] * 79)  # over 800 raw, 789 collapsed
    content = f"## Remaining\n\n- {padded}\n"
    assert len(padded) > TODO_ENTRY_LIMIT
    assert len(words) <= TODO_ENTRY_LIMIT
    result = call(repo, content)
    assert result.returncode == 0, result.stderr
    assert (repo / "TODO.md").read_text() == content


def test_every_over_cap_item_is_named_by_index_in_one_error(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    content = (
        f"## Open decisions\n\n{item(850, 'd')}\n\n"
        f"## Remaining\n\n- short\n{item(900, 'r')}\n"
    )
    result = call(repo, content)
    assert_cap_error(
        result, "item 1", "is 850 characters", "item 3", "is 900 characters"
    )
    assert "item 2" not in result.stderr
    assert '("- dddd' in result.stderr  # the opening words


def test_keep_over_an_oversized_file_fails(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    existing = f"## Remaining\n\n{item(TODO_ENTRY_LIMIT + 1)}\n"
    (repo / "TODO.md").write_text(existing)
    result = call(repo, todo_keep())
    assert_cap_error(result, "item 1")
    assert (repo / "TODO.md").read_text() == existing


def test_keep_without_a_file_passes(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    assert call(repo, todo_keep()).returncode == 0


def test_edit_of_another_item_fails_while_the_oversized_one_stands(
    tmp_path: Path,
) -> None:
    repo = make_repo(tmp_path)
    existing = f"## Remaining\n\n- small\n{item(TODO_ENTRY_LIMIT + 1)}\n"
    (repo / "TODO.md").write_text(existing)
    result = call(repo, todo_edit("- small", "- smaller"))
    assert_cap_error(result, "item 2")
    assert (repo / "TODO.md").read_text() == existing


def test_edit_that_shrinks_the_oversized_item_passes(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    big = item(TODO_ENTRY_LIMIT + 1)
    (repo / "TODO.md").write_text(f"## Remaining\n\n{big}\n")
    result = call(repo, todo_edit(big, "- see plans/x.md"))
    assert result.returncode == 0, result.stderr
    assert (repo / "TODO.md").read_text() == "## Remaining\n\n- see plans/x.md\n"


def test_clear_over_an_oversized_file_passes(tmp_path: Path) -> None:
    repo = make_repo(tmp_path)
    (repo / "TODO.md").write_text(f"## Remaining\n\n{item(TODO_ENTRY_LIMIT + 1)}\n")
    result = call(repo, todo_clear())
    assert result.returncode == 0, result.stderr
    assert not (repo / "TODO.md").exists()
