# autodrive-handoff, for Mistral Vibe and agy

The native port of the autodrive-handoff plugin for Mistral Vibe and agy
(Google Antigravity CLI). Same boundaries, same frame files, one narrower
mechanism: nothing a plugin ships can run a transition on either host, so it
is prepared on disk and the user types the `/clear` or pastes the `/compact`
line themselves. The project's AGENTS.md is what puts the frame in the fresh
session.

## What the hosts share

- **No driven transitions.** Nothing here can type `/clear`. Vibe parses a
  plugin's hooks but never runs them, and its hook surface
  (`post_agent`/`pre_tool`/`post_tool`) has no SessionStart, Stop or
  PreCompact. Under agy a `/compact` injected by a hook arrives as literal
  text, and no way to submit a prompt into the running TUI was found. So the
  mod, the sentinel in `.claude/autodrive`, the write guard and the hold
  predicate have no counterpart, and the payload carries no transition flag
  (`clear`, `compact`, `continue`). The skills' closing lines name the command
  for the user instead.
- **The frame comes through AGENTS.md.** Both hosts read it and neither reads
  CLAUDE.md. The lines differ per host, below.
- **One manifest, one write path.** `checkpoint.py` and its three modules
  live in `scripts/` of the installed plugin and a copy ships inside each
  caller skill directory, invoked through the base directory: the directory
  holding the SKILL.md just loaded. `TASK.md` and `TODO.md` keep the Claude
  plugin's templates and cap (1000 characters of prose).
- **Nothing drives the compaction.** `precompact` flushes memory and
  writes `TASK.md` and `TODO.md`, as `handoff` does, then ends on a
  `/compact` line for you to paste. Its text guides the summary to state the
  current task and next action and to point at the two files instead of
  reproducing them. Add a focus to the line yourself if you want one.
- **`autoname` runs from any directory**; it needs no project root.
- **Memory** rides [gitlore](https://github.com/ddaanet/gitlore), which
  publishes memory through git. The boundaries write durable facts through
  `gitlore:memory-writing`, and when the repo's `gitlore-memory` submodule is
  dirty, the boundary's memory directive sends the agent to `gitlore:commit`,
  which shows you a summary and commits on your approval; under with-commit
  the commit carries the memory pointer. The `/clear` or `/compact` line comes
  only after that commit, so type it when it is shown. Where gitlore's helper
  commands are not found, the agent tells you the memory changes stay
  uncommitted and goes on to the commit you asked for, without the memory
  pointer, and to that line.

## Mistral Vibe

### Install

1. **Copy the plugin into a plugins directory.**

   ```
   rm -rf ~/.vibe/plugins/autodrive-handoff
   mkdir -p ~/.vibe/plugins
   cp -R agent-plugin ~/.vibe/plugins/autodrive-handoff
   ```

   The `rm -rf` makes the same three lines the update: without it, a
   second `cp -R` nests `agent-plugin/` inside the old install. The frame
   files in your project are kept as they are.

   (`.vibe/plugins/` in a trusted project works too; there it wins over the
   user scope on name collisions.) Run `/reload-plugins` in a running
   session, or restart.

2. **Add the loader line to the project's `AGENTS.md`.** Vibe splices
   AGENTS.md verbatim and reads no CLAUDE.md, and the line is what
   injects the frame into the fresh session:

   ```
   Before answering the first prompt of a session, read TASK.md and TODO.md
   in the project root; they are the current task frame and the only thing
   that survives the /clear.
   ```

   A headless run (`vibe -p`) in a folder Vibe does not trust ignores the
   project's AGENTS.md, so there the line, and with it the frame, is
   skipped without a word. Trust the folder before driving it headless —
   an interactive session, or `--trust` on the headless invocation (it
   trusts the working directory for that run only).

### Memory

Vibe has no native memory system. gitlore installs natively under Vibe, its
`scripts/vibe/install.sh` run in each repository that uses it, since it also
wires that repository's `AGENTS.md` memory-store block and hooks (see its own
README).

### Skills

Vibe registers a skill as `{namespace}:{name}`, the namespace being the manifest
name with `-` turned to `_`.

| skill | use it |
|---|---|
| `/autodrive_handoff:handoff` | before a `/clear` |
| `/autodrive_handoff:precompact` | before a `/compact` |
| `/autodrive_handoff:autoname` | to decide a session title — the user runs `/rename` with it |
| `/autodrive_handoff:pending` | to list the open decisions and remaining todos already loaded |

## agy

### Install

From the root of this repository:

```
agy plugin install ./agent-plugin
```

It installs the four skills to `~/.gemini/config/plugins/autodrive-handoff`.
Running the same command again replaces the installation and drops stale
files, so it is also the update. The frame files in your project are kept as
they are.

### The frame

Add the two include lines to the project's `AGENTS.md`, each a paragraph of
its own:

```
@[Task frame](TASK.md)

@[Todo list](TODO.md)
```

agy expands each include into the rules every turn, so the fresh session
after a `/clear` has the frame with nothing for the agent to do, and an edit
on disk shows in the next turn. Two documented limits can cut the frame: a
rule file is truncated at 24,000 bytes after includes, and when all rules
together pass 20,000 tokens the largest files are demoted to pointers.

An include whose file is absent stays in the prompt as the literal
`@[...](...)` text, with no error. After a handoff with nothing to carry,
that line means no file exists, not a failed read.

### Memory

agy reads no CLAUDE.md. gitlore's skills surface under their exact names, but
the bare `gitlore-*` helpers they call live in the plugin's `bin/`, which was not
found on PATH under agy, so `gitlore:commit` is not expected to complete there.
The memory changes then stay uncommitted in the memory store, and the boundary
goes on without them. Commit them from a host where gitlore's helpers run, such
as Claude Code.

### Skills

agy registers a skill as `{manifest name}:{name}`.

| skill | use it |
|---|---|
| `/autodrive-handoff:handoff` | before a `/clear` |
| `/autodrive-handoff:precompact` | before a `/compact` |
| `/autodrive-handoff:autoname` | to decide a session title — the user runs `/rename` with it |
| `/autodrive-handoff:pending` | to list the open decisions and remaining todos already loaded |

## One project, both hosts

A project used with both hosts carries both: the Vibe read line and the agy
include lines in the same `AGENTS.md`. Vibe does not expand the includes: it
shows them as literal text and takes the frame from the read line.
