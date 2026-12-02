# agy (Google Antigravity CLI) platform findings for an autodrive-handoff port

Gathered 2026-12-01 against `agy` 1.5.18 (`agy --version`; the language
server reports `ANTIGRAVITY_LS_VERSION=cli-1.5.21` in a tool's environment).
These are platform facts only. The port is not designed here.

Evidence tags:

- **[doc]**: the live public docs, fetched 2026-12-01 as markdown from
  `https://antigravity.google/docs/<page>.md`. The URLs come from the
  binary's strings and `https://antigravity.google/llms.txt`. The site
  documents the current release, not specifically 1.5.18.
- **[cl X.Y.Z]**: the `agy changelog` entry for that version. The local
  changelog ends at 1.5.17; the remote fetch was blocked by the sandbox.
- **[help]**: the output of `agy … --help` or `agy plugin …`.
- **[bin]**: `strings` on `/Users/david/.local/bin/agy`, a stripped x86-64
  Go ELF of 280 MB whose proto paths are under `google3/third_party/jetski`.
- **[live]**: a live probe on 2026-12-01. It ran in a scratch git repo under
  `/tmp/claude-1000/agy/scratch` with the real HOME and the per-session
  `--settings '{"trustedWorkspaces":[…]}'`. Workspace customizations lived in
  `.agents/` and were deleted afterwards. Three model calls (A, B, C) ran on
  one conversation, `31f3dd08-f5ca-4280-9a38-bc3538c31c9b`, which remains
  under `~/.gemini/antigravity-cli/{brain,conversations}/`.
- **[install]**: `agy plugin install` into an isolated `HOME=$TMPDIR/…`,
  deleted afterwards. The real `~/.gemini/config` was not touched.

## 1. Plugin format

- **Subcommands.** `agy plugin` takes `list [--json]`, `import [source]`
  (`gemini` or `claude`), `install <target>` (accepts `plugin[@marketplace]`),
  `uninstall`, `enable`, `disable`, `validate [target] [--strict] [--json]`
  and `link <mp> <target>`. Only `validate` has a real `--help`. The other
  subcommands read `--help` as their argument: `uninstall --help` tried to
  write `~/.gemini/config/import_manifest.json` and was stopped only by the
  sandbox. Do not probe them with `--help`. [help]
- **Install sources.** An install comes from a marketplace name (bare name
  means `antigravity-plugins-official`; `@antigravity-plugins-partners`), a
  GitHub URL, or a local directory. `validate` also takes a `.zip`, an https
  URL, or a `marketplace.json`. The marketplace catalogs are
  `https://www.gstatic.com/antigravity/plugins{,-partners}/marketplace.json`.
  [doc plugins.md, help, bin]
- **Install location.** An installed plugin lives in
  `~/.gemini/config/plugins/<name>/`, a read-only copy that an update
  replaces. A folder dropped in a workspace's `.agents/plugins/<name>/` loads
  for that workspace only, with no install step. [doc build-plugins.md;
  workspace load verified live: `/skills` and `/hooks` listed it]
- **Manifest.** The manifest is `plugin.json` at the plugin root, or
  `.antigravity-plugin/plugin.json`, which takes precedence; the validator
  also accepts `.gemini-plugin/`. Only `name` is required, kebab-case. The
  other fields are `displayName`, `description`, `version`, `logo`,
  `suggestedPrompts`, `skills`, `disabled`, `author`, `homepage`,
  `repository`, `license`, `keywords` and `extensions`.
  `additionalProperties: false`. [doc build-plugins.md, cl 1.3.2]
- **Components.** Paths are fixed relative to the plugin root:
  - `skills/<n>/SKILL.md`
  - `hooks.json`, at the root: `hooks/hooks.json` is not read [cl 1.4.3]
  - `mcp_config.json`; `.mcp.json` and `mcp.json` are ignored
  - `agents/<n>.md`
  - `rules/AGENTS.md` (always on) and `rules/<n>.md` (with frontmatter)
  - `bin/`, "command-line tools … that the agent can run by name" [cl 1.3.2]
  - sidecars, which are App-only [doc sidecars.md]
  - There is no `commands/`: `import` turns Claude commands into skills
    [cl 1.5.5].

  [doc build-plugins.md]
- **`bin/` on PATH: not observed for a workspace plugin.** The `PATH` in a
  tool's environment started with `~/.gemini/antigravity-cli/bin`, which
  looks like a shim directory, and the binary has
  `ANTIGRAVITY_PLUGIN_SHIM_DIR`. But `probe-bin`, shipped in the `bin/` of a
  plugin under `.agents/plugins/`, was `command not found` (exit 127).
  Whether an *installed* plugin's `bin/` gets shimmed is unverified. [live A,
  bin]
- **The Claude-format repo root does not load as is.** `agy plugin validate`
  on the repo says: "no plugin.json found … This looks like a Claude Code
  plugin: `plugin install` converts it, but it doesn't load as is". [help,
  live validate]
- **`agy plugin install <repo root>` converts the Claude plugin.** [install]
  - It reported `skills: 4 installed`, `hooks: 2 installed (PreToolUse,
    SessionStart)` and two warnings: `SessionStart hooks for "compact"
    skipped: SessionStart hooks run only when a conversation starts` and
    `UserPromptSubmit hooks skipped: there is no UserPromptSubmit event`.
  - It dropped `"modules": ["./handoff.ts"]` (the mod) **without any
    warning**.
  - It wrote a root `plugin.json` (name, version, description, author) and
    a root `hooks.json` with one group, `autodrive-handoff`.
  - It mapped the matchers: `Write|Edit` became
    `write_to_file|write_file|replace_file_content|edit_file` and `Bash`
    became `run_command`.
  - It rewrote `${CLAUDE_PLUGIN_ROOT}/scripts/x.sh` to `./scripts/x.sh` and
    flattened `startup|clear` into an unconditional SessionStart.
  - It copied **the whole repo tree** into the install directory: CLAUDE.md,
    memory/, plans/, tests/ and the rest.
  - It recorded `source: claude-code` in
    `~/.gemini/config/import_manifest.json`.
  - "Installs" is not "works". The converter does not touch the scripts'
    stdin/stdout contract, and the Claude scripts emit Claude hook JSON
    (`hookSpecificOutput`/`additionalContext`). agy reads `injectSteps` and
    `decision` instead (§3), so it would ignore that output. This is
    inferred from the two documented contracts; the converted hooks were not
    run.
- **The `vibe-plugin/` tree installs natively.** `validate` passes, with a
  note that the Agent Plugins 1.0.0 `$schema` "loads as an Agent Plugins
  plugin while the enable-agent-plugins-spec flag is on, and as a native
  plugin otherwise". The flag is `true` in the CLI's remote-config defaults
  [bin]. Install gives `skills: 4 installed`, `source: antigravity`.
  Under that spec agy reads `mcp.json` rather than `mcp_config.json`
  [cl 1.5.14]. [install]
- **Hook paths in a plugin.**
  - A plugin hook runs with cwd = plugin root. It gets `PLUGIN_ROOT` and
    `PLUGIN_DATA` in its environment [cl 1.5.3].
  - Live, `PLUGIN_ROOT` was set for a workspace-folder plugin's hook and
    `PLUGIN_DATA` was unset.
  - A workspace `.agents/hooks.json` hook ran with cwd `<repo>/.agents`.
  - The docs advise relative `./scripts/…` over `${PLUGIN_ROOT}` because
    older CLIs do not set it; this contradicts cl 1.5.3. MCP servers get
    `${PLUGIN_ROOT}` and `${PLUGIN_DATA}` expanded.

  [doc build-plugins.md, live A]

## 2. Skills

- **Discovery paths.** For the CLI:
  - `<ws>/.agents/skills/` and the same folder in each parent up to the
    repo root; the legacy `.agent/skills` is still read
  - `~/.gemini/config/skills/`
  - `~/.gemini/config/plugins/<p>/skills/`
  - `~/.gemini/antigravity-cli/skills/` and `~/.gemini/skills/`
  - `~/.agents/skills` [cl 1.5.16]

  [doc skills.md]
- **Frontmatter.** It takes `name` (must match the folder for plugins,
  kebab-case, 1–64 characters), `description` (1–1024 characters),
  `disable-model-invocation`, `license` and `compatibility`. [doc
  build-plugins.md]
- **Invocation spelling.** A plugin skill is namespaced
  `<plugin-name>:<skill-name>` with the hyphens kept: `/skills` listed
  `probe-plugin:probe`. So the port's skills would be
  `autodrive-handoff:handoff` and so on, unlike Vibe's `autodrive_handoff:`.
  The docs show bare `/<skill-name>`; the changelog mentions "a `plugin:`
  prefix" in `/` autocomplete [cl 1.5.17]. Each skill also becomes a slash
  command. [live `/skills`]
- **How the skill body arrives.** The agent loads it with `read_file` on the
  absolute `SKILL.md` path, so it knows the skill directory. In live A the
  agent ran `cd <skill dir> && bash scripts/run.sh` from SKILL.md's
  relative instruction. There is no printed "base directory" banner and no
  skill-root environment variable. The docs say to reference scripts
  "relative to the skill directory". [live A, doc build-plugins.md]

## 3. Hooks

- **Events.** The full event set is `SessionStart`, `PreToolUse`,
  `PostToolUse`, `PreInvocation` (before each model call), `PostInvocation`
  (after each model call) and `Stop`. There is **no UserPromptSubmit, no
  PreCompact/PostCompact, no SessionEnd and no Notification**. [doc
  hooks.md; bin: the `HookArgs` proto has exactly these six;
  install warnings]
  - The plugins doc lists only `PreToolUse`, `PostToolUse`, `SessionStart`
    and `Stop` as running from a plugin. build-plugins.md's table includes
    `PreInvocation` and `PostInvocation`, and a plugin-shipped SessionStart
    hook fired live.
  - `OnCompaction`, `PreTurn`, `PostTurn` and `OnToolError` exist in the
    binary only as the Python SDK's `CallHookRequest` surface, not as
    `hooks.json` events. [bin, doc sdk/lifecycle.md]
- **SessionStart has no source.** Its stdin is the common fields only; its
  args proto is empty. It fires once when a conversation starts. Live, it
  did **not** fire on `--conversation` resume, on `/compact`, or on a resumed
  turn. Whether it fires after an interactive `/clear` (which starts a new
  conversation) is unverified. [live A/B/C, bin, doc]
- **Common stdin fields** (camelCase): `conversationId`, `workspacePaths`,
  `transcriptPath` (`~/.gemini/antigravity-cli/brain/<id>/.system_generated/logs/transcript.jsonl`),
  `artifactDirectoryPath`, `modelName`, `lastUserInput`, `hookEventName` and
  `cwd`. The per-event fields are:
  - `PreToolUse` and `PostToolUse`: `toolCall{id,name,args}` and `stepIdx`,
    plus `error` for `PostToolUse`
  - `PreInvocation` and `PostInvocation`: `invocationNum` and
    `initialNumSteps`
  - `Stop`: `executionNum`, `terminationReason`, `error`, `fullyIdle` and
    `continuationActive`

  The hook's environment carries `ANTIGRAVITY_CONVERSATION_ID`.
  [live hook log, doc]
- **Outputs that reach the model.**
  - `SessionStart`, `PreInvocation` and `PostInvocation` return
    `injectSteps` entries: `systemMessage{systemMessage}`, `userMessage`,
    or `errorMessage{userMessage}`, which is shown to the user only.
    Injected steps persist in history.
  - `PreInvocation` can also return `terminationBehavior: "terminate"`;
    `PostInvocation` can return `"force_continue"` or `"terminate"`.
  - `PreToolUse` returns `decision` (`allow`, `auto_approve`, `deny`, `ask`,
    `force_ask` or `deny_unless_prior_grant`), `reason`, `overwrite` (args
    merge) and `permissionOverrides`.
  - `PostToolUse` returns `{}`: it cannot change or annotate the result.
  - `Stop` returns `decision: "continue"`, which re-enters the loop with
    `reason` injected as a system message. A cap on consecutive
    continuations applies [cl 1.1.9].
  - A non-zero exit fails open.

  [doc hooks.md]
- **Injected text reaches the model.** Live: SessionStart's
  `systemMessage` reached the model (it quoted `NONCE-SS-4711`, placed in a
  `<SYSTEM_MESSAGE>`). After `/compact` the original step was gone and the
  nonce survived only inside the compaction summary. [live A, B]
- **Tool names.** The hook matchers saw `read_file` and `run_command`
  live. The `init` event's tool list, however, names `view_file`,
  `write_to_file`, `replace_file_content`, `multi_replace_file_content` and
  `sed_file`, while the docs name `read_file`, `write_file` and
  `edit_file` and say matchers do not rewrite the legacy names. The
  converter hedges with all four write names. Which name a *write* hook
  sees was not observed. [live A, doc]
- **Where hooks are configured.**
  - `<ws>/.agents/hooks.json`, `~/.gemini/config/hooks.json`, or a plugin's
    root `hooks.json`.
  - The format is named groups: `{ "<group>": { "enabled"?, "<Event>": […] }
    }`. Tool events take `{matcher, hooks:[…]}`; the others take a flat
    array of `{type:"command", command, timeout}`, with a default timeout
    of 30 s.
  - **Hooks in `~/.gemini/antigravity-cli/settings.json` are not loaded**,
    so `--settings` cannot carry hooks.
  - `agy -p /hooks` lists the loaded hooks without a model turn
    [cl 1.1.12].

  [doc hooks.md, live]
- **settings.json keys seen.** `model`, `trustedWorkspaces` (the local
  file), `agentMode`, `toolPermission`, `enableTerminalSandbox`,
  `allowNonWorkspaceAccess`, `permissions.allow`, `disableSlashCommands`,
  `statusLine`, `title` and `pickerGrouping`. A schema is published at
  `/schemas/v1/settings.json`. [doc cli/reference.md, settings.md;
  `--settings` inline trust worked live]

## 4. Driving

- **The slash commands exist interactively:**
  - `/clear` (alias `/new`) starts a fresh conversation.
  - `/compact [message]`: bare means compact and stop; with text, the text
    steers the summary and is then answered in the same turn.
  - `/rename <name>` renames the current session.
  - The others are `/resume`, `/fork`, `/rewind`, `/goal`, `/schedule` and
    `/btw`.

  [doc cli/reference.md, commands/compact.md]
- **Headless.**
  - `agy --conversation <id> -p "/compact <text>"` works live: it produced
    a `checkpoint` step, then answered. No hook fires for the compaction
    itself; only PreInvocation, PostInvocation and Stop fired for the turn.
  - `-p "/rename x"` is refused: "/rename is not available in print mode
    (print mode has no conversation manager)".
  - `-p "/clear"` is refused: "every print-mode run already starts a new
    conversation".

  [live B, live]
- **A hook-injected `userMessage: "/compact"` is not slash-expanded.** It
  arrived as a literal second user message, with no checkpoint step. [live
  C]
- **No plugin-side programmatic prompt submission into the running TUI
  session was found.**
  - The only in-session channels are hook `injectSteps` (user or system
    messages consumed within the current loop) and Stop `continue`.
  - There is no JS/TS module surface: the converter dropped the mod
    silently.
  - Sidecars are App-only.
- **Out-of-process channels (unverified for this use):**
  - `agy acp`, a JSON-RPC stdio server for editors. It honours leading
    slash commands such as `/compact` [cl 1.5.14].
  - `--input-format stream-json`, an NDJSON multi-turn driver.
  - `/remote-control`.
  - The agent's `schedule` tool (`Prompt`, `DurationSeconds`), which wakes
    the agent with an instruction. Whether a scheduled `Prompt` of
    `/compact` is slash-expanded is unverified.

  [doc, help]
- **The session title is stored** in the `title` column of
  `~/.gemini/antigravity-cli/conversation_summaries.db` (table
  `conversation_summaries`, read for schema only). There is no documented
  way to write it outside `/rename`. [live schema]

## 5. Context files

- **Files read.**
  - `AGENTS.md` and `GEMINI.md` (also under `.agents/`) and
    `.agents/rules/*.md`, in the workspace folder and each parent up to the
    repo root, not in subfolders.
  - Global: `~/.gemini/{,config/}{AGENTS,GEMINI}.md` and
    `~/.gemini/config/rules/*.md`.
  - They are always on and injected into the system prompt every turn,
    with a 24,000-byte limit per file after includes and a 20,000-token
    aggregate (over it, the largest are demoted to pointers).

  [doc rules.md, customization-discovery.md]
- **CLAUDE.md is not read.** It appears in the binary only in the
  migrate-agent-settings skill's table and in protected-file prompts.
  [bin, doc]
- **`@` import.**
  - `@[label](path)` in a rule file **inlines the file's content**
    (frontmatter stripped, path relative to the rule file).
  - Bare `@path` only canonicalizes a path reference.
  - Live: `AGENTS.md` holding `@[Task frame](TASK.md)` put TASK.md's nonce
    in the model's `<user_rules>`. It survived `/compact`, since it is
    system prompt rather than history. After TASK.md was edited, the next
    (resumed) run saw the new content. Re-reading within one long-lived
    process between turns was not tested.

  [doc rules.md, live A/B/C]
- **Plugins can ship always-on rules** as `rules/AGENTS.md`. A plugin's
  root `AGENTS.md` is ignored. [doc build-plugins.md]
- **Native state.**
  - `brain/<conversationId>/` holds per-conversation artifacts:
    `.system_generated/{logs/transcript.jsonl,steps,messages}` and
    `scratch/`.
  - `conversations/<id>.db` holds the per-conversation store.
  - `conversation_summaries.db` holds the conversation index (title,
    preview, workspace, parent) and an FTS5 search index.
  - `implicit/*.pb` holds small protobufs, one written per conversation;
    their role is undetermined.
  - A "knowledge" subsystem exists (`delete_knowledge` tool,
    `cascade-knowledge-config` remote flag, default `enabled: false`).
  - There is no user-facing memory file system akin to gitlore. `/learn`
    proposes rules or skills instead.

  [live ls/schema, bin, doc cli/reference.md]

## 6. Execution

- **python3 and a project-root write work under the default settings.** In
  `-p` with no `--mode` and no skip flag, the run's `permission_mode` read
  `request-review` while `agentMode` defaults to `auto` since 1.5.7. The
  skill's script ran via `run_command` with no approval. It ran `python3`
  (3.13.5) and wrote `PROBE_WRITTEN.txt` in the repo root. [live A, doc
  cli/headless.md]
- **The terminal sandbox** is described as on by default in the docs
  (sandbox.md), while cli/reference.md gives `enableTerminalSandbox`
  default `false`. Under it, project folders are read-write and there is no
  network. [doc]

## Not verified

- Whether SessionStart fires after an interactive `/clear`, and in which
  conversation.
- Whether an installed plugin's `bin/` lands on PATH; a workspace-folder
  plugin's did not.
- The tool name a PreToolUse hook sees for file writes (`write_to_file`
  versus `write_file`).
- Whether `PLUGIN_DATA` is set for an installed plugin's hooks; it was
  unset for a workspace-folder plugin.
- Whether `schedule`, `acp` or `stream-json` input can carry `/compact`,
  `/clear` or `/rename` into a live interactive session.
- Whether an `@[…](TASK.md)` include is re-read per turn inside one
  long-lived interactive process.
- PreInvocation and PostInvocation hooks shipped from a plugin rather than
  from the workspace.
- The 1.5.18 changelog entry itself (the remote fetch was blocked).
- The role of `implicit/*.pb`.

## Follow-up probes (2026-12-01, partial)

The coordinator stopped this round before its live model call. Everything
below comes from install, validate, and slash commands that make no model
call.

### gitlore 0.15.0 under agy

I copied gitlore 0.15.0 from Claude Code's plugin cache
(`~/.claude/plugins/cache/ddaanet/gitlore/0.15.0`).

- **Install** into an isolated HOME succeeded. agy did **not** convert it
  as a Claude plugin. The copy has a root `plugin.json` (the Agent Plugins
  1.0.0 `$schema` with an `ai.mistral.vibe` extension), so agy loaded it as
  a native plugin. `plugin list` shows `source: antigravity`. [install]
  - Install summary: `skills: 6 installed (commit, memory-writing, merge,
    push, recall, resolve)` and `commands: 3 installed (converted to
    skills) (add-tier, index-audit, install)`. No hook line appeared.
  - `import_manifest.json` records the components `skills` and `commands`.
- **`agy plugin validate`** on the copy fails with one error and three
  warnings:
  - Error: `agents/memory-merger.md` has `tools: Read, W…` as a string, not
    a list, so the loader skips that agent.
  - Warning: `commands` is never loaded from a native plugin; only
    `install` converts them.
  - Warning: `hooks/hooks.json` is never loaded, because plugin hooks are
    read only from a root `hooks.json`. **gitlore's hooks therefore do not
    run under agy.**
  - Warning: the root `plugin.json` has no `version`.

  [help]
- **Skill names.** The copy was placed in a scratch repo's
  `.agents/plugins/gitlore`, and `agy -p /skills` listed `gitlore:commit`,
  `gitlore:memory-writing`, `gitlore:merge`, `gitlore:push`,
  `gitlore:recall` and `gitlore:resolve`. Those are the exact names the
  handoff checkpoint's memory directive uses. A workspace-folder copy did
  not show the converted commands. [live, no model call]
- **Script references.**
  - No gitlore `SKILL.md` uses `${CLAUDE_PLUGIN_ROOT}` (`grep -c` gave 0 in
    all six).
  - The skills call the bare helpers `gitlore-commit`, `gitlore-compose`,
    `gitlore-merge`, `gitlore-push` and `gitlore-resolve`, which ship in
    `bin/`. They resolve only if agy puts the plugin's `bin/` on the
    model's PATH.

    > **Corrected at review, 2026-12-02.** "They resolve only if agy puts the
    > plugin's `bin/` on the model's PATH" missed the fallback in gitlore's own
    > skills: 0.15.0's and 0.16.1's `commit` skill runs the helper at
    > `../../bin/gitlore-commit` from the skill's directory when the bare name
    > does not resolve. That worked live (part 4). That the bare names do not
    > resolve still stands.

  - Installing did not create a shim: `~/.gemini/antigravity-cli/bin` held
    only `agentapi`, and the isolated HOME got no `bin` either.
  - Earlier in this report (§1), a workspace-folder plugin's `bin/` was not
    on PATH.
  - Caution for any live check: on this machine the user's own PATH already
    contains Claude Code's `gitlore/0.15.0/bin`. A probe must strip it, or a
    pass proves nothing.

  [install, bin]

### `@[label](path)` with a missing or large file

The test fixtures were built but never run:

- an `AGENTS.md` with `Before missing.` / `@[Task frame](TASK.md)` /
  `After missing.`, where `TASK.md` was absent;
- `@[Big frame](BIG.md)`, a 6,077-byte file with nonces at its start,
  middle and end.

The model call was interrupted, and `/context` is refused in print mode.
The only applicable documented rule is from rules.md: a rule file is
truncated at 24,000 bytes *after* expanding includes, which suggests a
6 KB include fits whole. That is unverified.

### Left unverified

- Whether an installed plugin's `bin/` (gitlore's helpers) lands on the
  model's PATH. This needs a session that has the plugin installed and
  Claude Code's gitlore stripped from PATH.
- What a missing include target produces: an error, nothing, or literal
  text.
- Whether a 6 KB include is inlined whole.
- That `gitlore:commit` actually runs end to end under agy.

### Left on disk

- Nothing was installed into the real `~/.gemini/config`.
- The isolated HOMEs and both scratch repos are deleted.
- `/tmp/claude-1000/agy/gitlore`, the copied plugin, remains.
- Model calls A–C left conversation `31f3dd08-f5ca-4280-9a38-bc3538c31c9b`
  under `~/.gemini/antigravity-cli/`. The interrupted call D may have left
  another.

## Follow-up probes, part 2 (2026-12-01)

Two live `agy -p` runs in scratch git repos under `/tmp/claude-1000`
(agy printed language server 1.5.21 in its log). Both needed
`dangerouslyDisableSandbox`: inside the sandbox agy cannot write its log
and reports `You are not logged into Antigravity`, so that attempt made no
model call. Two model calls were used.

### A missing include target stays as literal text

- Fixture: `AGENTS.md` holding `Before missing.`, `@[Task frame](TASK.md)`,
  `@[Todo](TODO.md)`, `After missing. Nonce-rule N1-QUAIL.`; `TODO.md`
  present with `todo nonce TODO-HERON-77`; `TASK.md` absent.
- Command: `agy -p 'Without using any tools, quote verbatim everything in
  your system prompt/user rules that relates to AGENTS.md, a task frame,
  TASK.md or TODO.md, including any literal "@[" text, warnings, or nonces
  (N1-QUAIL, TODO-HERON-77). Say explicitly if TASK.md content is
  absent.'`
- The run exited normally, with no error and no warning in the output. The
  model's quote of the `<RULE[.../AGENTS.md]>` block showed
  `@[Task frame](TASK.md)` **unexpanded, as literal text**, while the
  present `TODO.md` line was replaced by its content (`todo nonce
  TODO-HERON-77`). It reported no warning text anywhere in the prompt.
- Consequence: an absent `TASK.md` leaves an `@[...]` line in the prompt.
  The next session sees the line, not a gap.

### A 5.7 KB include is inlined whole

- Fixture: `AGENTS.md` with `Rule nonce N2-OTTER.` and `@[Big frame](TASK.md)`;
  `TASK.md` of 5,731 bytes: `START-BODY`, 150 lines of `filler line of
  padding text for size.`, then `END-NONCE-LYNX-4421` as its last line.
- Command: `agy -p 'Without using any tools: do you see in your system
  prompt/user rules the text of a task frame (TASK.md)? Report the first
  line, the last line, the number of "filler line" lines you can see, and
  any token starting END-NONCE or N2-.'`
- The model reported 150 filler lines and `END-NONCE-LYNX-4421` as the last
  line, so nothing was cut. Its answer opened with "No" and said the
  TASK.md text was not in the prompt, which contradicts the detail that
  followed: it read the content as part of the `AGENTS.md` rule block,
  since the include is expanded in place. The checkable evidence is the
  nonce and the count. The size is below the 24,000-byte rule limit; larger
  files were not tested.

### Still unverified

- Includes of more than 24,000 bytes, and the aggregate 20,000-token demotion.
- Re-reading an include between turns inside one long-lived process.
- An include path that is a directory, or an unreadable file.

Scratch repos `/tmp/claude-1000/agyp1` and `agyp2` are deleted.

## Follow-up probes, part 3 (2026-12-02)

Observed live in an interactive agy 1.5.21 (Linux), in a scratch repo with
the shared port tree copied to `.agents/plugins/autodrive-handoff/` and an
`AGENTS.md` holding `@[Task frame](TASK.md)` and `@[Todo list](TODO.md)`,
each a paragraph of its own.

- **The includes carry the frame.** Both files were in the model's rules at
  startup. After an on-disk edit, the next turn of the same conversation saw
  the new content. After an interactive `/clear` in the same process the
  fresh conversation had the new frame.
- **`autodrive-handoff:handoff` ran.** The agent read `SKILL.md` by absolute
  path, ran `checkpoint.py` from that skill directory and ended on the
  `/clear` then `/rename <title>` line. Typing `/clear`, then `/rename
  <title>`, titled the fresh conversation.
- **`autodrive-handoff:precompact` ran.** Its `/compact <direction>` line,
  pasted, compacted the conversation. agy then answered in the same turn,
  reading both files from disk and restating the task.
- **`autodrive-handoff:pending` gave the right list** but read `TODO.md` from
  disk although the content was already in its rules: its text then knew only
  Vibe's first-prompt read.
- **Install, in an isolated HOME.** `agy plugin install ./agent-plugin`
  reported 4 skills installed to `~/.gemini/config/plugins/autodrive-handoff`.
  Running the same command again replaced the existing installation and
  dropped stale files, so the same command is the update.

Not tested: `autoname` live under agy; `gitlore:commit` end to end under agy;
a live run from the installed location (the live run used the workspace
copy).

## Follow-up probes, part 4 (2026-12-02)

`gitlore:commit` under agy 1.5.21, `agy -p` over three turns of one
conversation. The scratch repo had a dirty `gitlore-memory` submodule, the port
and gitlore 0.16.1 copied to `.agents/plugins/`, and every gitlore directory
stripped from PATH.

- **The boundary reached the approval.** `autodrive-handoff:handoff` ran the
  checkpoint, which printed the memory directive. The agent loaded
  `gitlore:commit`, showed its summary and ended the turn asking for approval.
- **The bare helper failed, the path form ran.** After "Approved.",
  `gitlore-commit` gave `command not found` (exit 127). The agent then ran
  `<plugin>/bin/gitlore-commit`.
- **agy's terminal sandbox refused the commit.** The path form exited 1:
  `.git/modules/gitlore-memory/index.lock`: Read-only file system. The agent
  repeated it with `BypassSandbox`, and it exited 0. The memory commit exists
  and the gitlink was staged in the parent.
- **Not observed:** the closing `/clear` line after that commit. The model API
  returned 503 (no capacity) until the run was cut off.

Not tested: gitlore installed with `agy plugin install`; with-commit under agy.
