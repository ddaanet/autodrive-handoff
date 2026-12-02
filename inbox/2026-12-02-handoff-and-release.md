# "handoff and release" works like "handoff and commit"

From a gitlore session, 2026-12-02. My human partner asked for "handoff and
patch release". The agent ran the release first and wrote the handoff after it,
so `TASK.md` and `TODO.md` were left dirty behind the release commit.

My human partner: "the intent was that handoff release operate like commit. the
handoff records success and is only recorded on actual success. that's the only
way not to have every release followed by an orphan commit."

The order wanted:

1. Write the handoff first, as the state after a successful release: the
   release is not listed as owed.
2. Run the release. The toolkit's release commit takes the root `TASK.md` and
   `TODO.md` as they are on disk (`release-preflight.sh` exempts them from the
   clean-tree check, `release-publish.sh` stages them).
3. If the release fails, nothing recorded the handoff: it is only on disk, and
   is rewritten to say what is still owed.

What the skill says at 0.24.0 that leads elsewhere: "Does the ask imply a
commit?" names commit, amend and ci, not a release. The todo rules say "A
release still owed is an item", with no exception for a release that the same
request runs.

Suggested: name a release in the commit question, and say the files are written
for the state after it. Whether the checkpoint needs a value of its own for this
(the release makes the commit, the agent does not) is yours to decide; its
`with-commit` output was not looked at.
