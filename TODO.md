## Open decisions

- The copy recipe's name after the rename: `just sync-vibe` copies the canonical modules from the port tree's scripts/ into each skill directory (tracked files, kept equal by tests/test_vibe_checkpoint.py). Default `sync-ports`; my human partner found that name confusing, so confirm before the rename commit.

## Remaining

- Release dev onto main through `/edify:release`, then `just release minor` per its cascade; bumps `handoff` (tag + GH release) and `claude-plugins` (marketplace entry).
- Build the agy port per plans/2026-12-01-codex-agy-ports.md (work breakdown steps 2-5, agy only): rename, README agy section, AGENTS.md @[...] lines, host-neutral pending, live smoke under agy, design node rewrite.
- Build the Codex port (native tree, SessionStart frame hook, Codex marketplace file in claude-plugins) once a claude-plugin-dev release ships the dist build step requested in claude-plugin-dev/inbox/2026-12-01-dist-build-step.md; that release is the trigger.
- Drop a note in gitlore's inbox: under Codex 0.163.0 and agy 1.5.18 gitlore's skills surface but its bare gitlore-* helpers do not resolve, plugin bin/ is not on PATH on either (evidence: plans/reports/2026-12-01-codex-platform-findings.md section 7, agy report Follow-up probes).
- Probe Codex driving in a live TUI: a Stop hook queueing a continuation to its own thread (codex queue --thread), and whether an outside compact or rename shows in the TUI; trigger: the Codex port has landed. Evidence: codex report section 4.