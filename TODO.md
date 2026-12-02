## Remaining

- Release dev onto main through `/edify:release`, then `just release minor` per its cascade; bumps `handoff` (tag + GH release) and `claude-plugins` (marketplace entry).
- Build the Codex port (native tree, SessionStart frame hook, Codex marketplace file in claude-plugins) once a claude-plugin-dev release ships the dist build step requested in claude-plugin-dev/inbox/2026-12-01-dist-build-step.md; that release is the trigger. Its live check includes gitlore:commit through the by-path helper fallback, seen working under agy only.
- Probe Codex driving in a live TUI: a Stop hook queueing a continuation to its own thread (codex queue --thread), and whether an outside compact or rename shows in the TUI; trigger: the Codex port has landed. Evidence: codex report section 4.
