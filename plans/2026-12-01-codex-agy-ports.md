# Proposal: Codex and agy ports, one shared port tree

2026-12-01. Status: proposal; the decisions below are my human partner's
(2026-12-01), the rest awaits approval. Sources: the platform findings
`plans/reports/2026-12-01-codex-platform-findings.md` (codex-cli 0.163.0)
and `plans/reports/2026-12-01-agy-platform-findings.md` (agy 1.5.18), and
`docs/design/vibe-port.md` for the port being generalised.

## Decided

**Vibe, Codex and agy share one port tree.** `vibe-plugin/` already installs
unchanged under both new hosts (live: Codex `codex plugin marketplace add` +
`codex plugin add`, all four skills listed; agy `plugin validate` and install,
four skills). The checkpoint, its payload schema and three of the four skill
bodies name no platform. What differs per host is install, the skill
spelling and how a fresh session gets `TASK.md` and `TODO.md`; each lives in
a file of its own, so one tree carries all three.

**Codex gets a native tree of its own beside the shared one**, with its
inventories and hooks; no add-on plugin. Codex drops every hook of a plugin
whose root `plugin.json` carries the Agent Plugins `$schema`
(`core-plugins/src/loader.rs:966-976`), and reads that root manifest before
`.codex-plugin/`, so the shared tree cannot carry the frame hook. The Codex
tree's skills are copies of the shared tree's.

**Codex installs through its own marketplace file.** Codex reads
`.agents/plugins/marketplace.json` before `.claude-plugin/marketplace.json`
and takes the first found (`core-plugins/src/marketplace.rs:20-24,328`), and
accepts `git-subdir` sources, so `claude-plugins` can carry a Codex catalog
naming the Codex tree. That file must list every plugin Codex should see.
Source-read only; no install through it has been probed.

**The Codex port waits for a dist build step in the toolkit.** The copies
should not be committed; the dist branch should generate them, and the
toolkit's `dist.sh` copies listed paths verbatim. The request is
`claude-plugin-dev/inbox/2026-12-01-dist-build-step.md`.

## What the hosts give

| | Vibe 3.0.1 | Codex 0.163.0 | agy 1.5.18 |
| --- | --- | --- | --- |
| Skill spelling | `autodrive_handoff:handoff` | `autodrive-handoff:handoff` (`$…` or by name) | `autodrive-handoff:handoff` |
| Script anchor | printed base directory | absolute skill root shown to the model | `SKILL.md` read by absolute path |
| Plugin hooks | parsed, never run | `hooks/hooks.json`; SessionStart with `startup`/`clear`/`compact`/`resume` source, Stop, UserPromptSubmit, Pre/PostCompact, Pre/PostToolUse; each hook needs a one-time `/hooks` approval, again after an edit | root `hooks.json`; SessionStart (no source; did not fire on resume or `/compact`), Stop, Pre/PostToolUse, Pre/PostInvocation |
| Frame carrier | `AGENTS.md` line telling the agent to read both files | SessionStart `additionalContext` (live after startup, clear, compact; capped at 2500 tokens by default, beyond it a preview plus a path) | `@[label](TASK.md)` in `AGENTS.md` inlines the file every turn (live, survived `/compact`) |
| Driving in-session | none | no `/clear`; compact, rename and a queued prompt through the app-server, not shown to reach a running TUI | none (`/compact` injected by a hook arrives as text) |
| `CLAUDE.md` read | no | no (unless configured as a fallback name) | no |

Both new hosts ran a skill's `python3` script writing in the project root
under default permissions.

## The shape

- **The tree is renamed** from `vibe-plugin/` to a host-neutral name
  (open question 1). `just sync-vibe`, `tests/test_vibe_checkpoint.py`,
  `check-versions`' second manifest and `docs/design/vibe-port.md` follow the
  rename; the design node becomes the ports node, one section per host.
- **The write path and payload are unchanged.** No transition flag, closing
  lines that hand the user the command to type. Only docstrings naming Vibe
  are generalised.
- **Transitions stay user-run on all three hosts.** Nothing found can type
  `/clear` in a live session on any of them.
- **Per-host frame carrier: hook injection where the host has it**, as under
  Claude (decided 2026-12-01: "by hook context injection, like for claude,
  if that's available on the platform"). Codex gets a SessionStart hook in
  `hooks/hooks.json`, which fires with a `startup`, `clear` and `compact`
  source. agy's SessionStart did not fire on `/compact`, so a hook would drop
  the frame at every compaction; agy gets two `@[…](TASK.md)`/`@[…](TODO.md)`
  lines in the consumer `AGENTS.md`, which inline both files every turn with
  nothing for the agent to do and survived `/compact` live. Vibe, with no
  hook that runs, keeps its read line.
- **The README gets a section per host**: install command, the frame line or
  hook approval, the skill table in that host's spelling.
- **`pending`** says the frame is in context "as loaded at session start or
  read from disk" instead of naming Vibe.
- **Memory rides gitlore** as under Vibe, conditional on gitlore's skills
  reaching each host (open question 3).

## Open questions

1. **The tree's name.** Default `agent-plugin/`, after the Agent Plugins 1.0
   manifest all three read; the recipe becomes `just sync-ports`.
2. **Codex's frame carrier.** Decided: the SessionStart hook, with its
   costs: a `/hooks` approval per install and per release that edits the
   hook, and the 2500-token cap (a frame over it degrades to a preview plus
   the path, which the agent can read).
3. **gitlore on Codex and agy.** The checkpoint sends the agent to
   `gitlore:commit` when the memory store is dirty. gitlore ships Claude and
   Vibe installs only; Codex reads Claude-format plugins and agy converts
   them, so gitlore's Claude tree may surface `gitlore:commit` on both.
   Default: probe that before the port ships; if it fails on a host, the
   README says memory commits on that host are manual, and a brief goes to
   gitlore's `inbox/`.

## Not in this iteration

**Driving on Codex.** A process outside the TUI can compact, rename and queue
the continuation over the app-server (`codex queue --thread <id>`), all live
over `app-server --stdio`; whether a running TUI reflects them is untested.
Trigger: a probe in a live Codex TUI where a Stop hook queues to its own
thread. That probe goes to `TODO.md` as its own item.

## Work breakdown

1. Settle questions 1 and 3; probe gitlore under Codex and agy (question 3).
2. The rename as a commit of its own (a file move with its forced reference
   updates, no content edit).
3. Generalise the docstrings, `pending` and the README; write the agy
   `AGENTS.md` lines and the Codex hook with its tests.
4. Live smoke per host: install from a copy, run `handoff` in a scratch
   repo, check the frame in the next session.
5. Rewrite the design node and `docs/design.md`'s entries in the commits
   that change the behaviour they describe.
