## Current task

Releasing dev onto main, as my human partner asked: run `/edify:release` from its step 2 (simplify), none of its steps having been done, then `just release minor`, which bumps `handoff` (tag + GH release) and `claude-plugins` (marketplace entry). The delta is the agy port on the shared agent-plugin/ tree and "handoff and release" working like "handoff and commit"; its per-commit reviews are closed.

My human partner wants the sequence completed by a "handoff and release", its first real use: after the reviews, fixes and preflight, and right before `just release minor`, run the handoff checkpoint with `with-commit` and both files written as if the release had succeeded, its todo item dropped. The release commit then carries them. If it fails and is not retried, rewrite both files to say it is owed. The installed skill may predate this wording; skills/handoff/SKILL.md in the repo has it. First action: invoke `/edify:release`.
