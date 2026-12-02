# OpenAI Codex CLI platform findings for an autodrive-handoff port

Gathered 2026-12-01 against `codex-cli 0.163.0` (`/usr/local/bin/codex`).
These are platform facts only. The port is not designed here.

Evidence tags:

- **[src]**: the `openai/codex` source at tag `rust-v0.163.0` (commit
  `83086188ae06`, 2026-10-15), shallow-cloned into `$TMPDIR/codexsrc/codex`.
  Paths below are relative to its `codex-rs/`. The in-repo `docs/*.md` only
  link out to `developers.openai.com`, which was not fetched.
- **[help]**: `codex … --help` output.
- **[cache]**: the installed OpenAI plugins under `~/.codex/plugins/cache/`,
  read only.
- **[live]**: probes on 2026-12-01 with isolated homes
  `CODEX_HOME=/tmp/claude-1000/probe/home{A,B}` (a copy of `auth.json` was
  used and deleted afterwards) and a scratch git repo
  `/tmp/claude-1000/probe/scratch`. Two local marketplaces served
  rsync copies of this repo's Claude tree (`mktA/plugins/ahc`), of
  `vibe-plugin/` (`mktB/plugins/ahv`), and a probe plugin `hprobe` whose
  hooks log their stdin and env. Model calls: one `codex exec` turn, then over
  `codex app-server --stdio` three turns and one compaction. `~/.codex` was
  only read.

## 1. Plugin format and install

- **Manifests recognised.** At the plugin root, `plugin.json` counts only if
  its `$schema` is `https://agent-plugins.org/schemas/1.0.0/plugin.schema.json`
  (the Agent Plugins 1.0 format). Otherwise the loader tries, in order,
  `.codex-plugin/plugin.json`, `.claude-plugin/plugin.json` and
  `.cursor-plugin/plugin.json`. [src `utils/plugins/src/plugin_namespace.rs`,
  `exec-server-protocol/src/protocol.rs` `DISCOVERABLE_PLUGIN_MANIFEST_PATHS`]
- **Legacy manifest fields** (`.codex-plugin`/`.claude-plugin`): `name`,
  `version`, `description`, `keywords`, `skills` (a path or a list), `mcpServers`,
  `apps`, `hooks` (a path, a list of paths, or inline objects), `interface`
  (marketplace display) and `extensions`. Unknown keys such as `author` and
  `license` are ignored. [src `core-plugins/src/manifest.rs`; cache:
  `sites/1.1.7/.codex-plugin/plugin.json`]
- **Agent Plugins root manifest.** It keeps only `$schema`, `name`, `version`,
  `description`, `author`, `homepage`, `repository`, `license`, `keywords` and
  `extensions`, with a warning for anything else. `name` must be lowercase
  letters, digits, `.` or `-`. Skills come from `./skills` (direct children
  only) and MCP from `./mcp.json`. `extensions."com.openai"` can carry `hooks`,
  `apps` and `interface`. [src `core-plugins/src/agent_plugin_manifest.rs`,
  `loader.rs:912`]
- **Defaults** when a manifest names nothing: `skills/`, `hooks/hooks.json`,
  `.mcp.json`, `.app.json`. Plugin `commands/` are converted into skills at
  install (`command_migration`, each capped at 4000 bytes). Plugins cannot
  add slash commands: the TUI's command list is the built-in enum plus
  service tiers. [src `core-plugins/src/loader.rs:71-75,1202-1260`,
  `core-plugins/src/command_migration/plugin.rs`,
  `tui/src/bottom_pane/slash_commands.rs`]
- **Install.** First `codex plugin marketplace add <local path | owner/repo[@ref]
  | git URL> [--sparse PATH]`, then `codex plugin add PLUGIN@MARKETPLACE`. Other
  subcommands: `list` and `remove`. The marketplace file may be
  `.agents/plugins/marketplace.json` or `.claude-plugin/marketplace.json`.
  Entry sources are a path string, or `{source: local|url|git-subdir|npm}`.
  The install copies to `$CODEX_HOME/plugins/cache/<marketplace>/<plugin>/<version>/`
  and writes `[marketplaces.X]` and `[plugins."P@X"] enabled = true` into
  `config.toml`. [help; src `core-plugins/src/marketplace.rs:21-24,1037-1070`;
  live]
- **This repo's trees install unchanged, skills and all.** A Claude-format
  marketplace listing a copy of the Claude tree installed under homeA. A copy
  of `vibe-plugin/` (root Agent Plugins `plugin.json`) installed under homeB.
  Both exposed all four skills. [live]
- **The Claude tree's hooks do not load.** `hooks/hooks.json` is parsed with
  `deny_unknown_fields`. The `"modules": ["./handoff.ts"]` key fails the whole
  file: `failed to parse plugin hooks config …/hooks/hooks.json: unknown field
  'modules', expected 'description' or 'hooks'`. No hook from that file
  registers. Codex has no JS/TS mod mechanism. [src
  `config/src/hook_config.rs:10-17`; live, in `exec` and in `hooks/list`]
- **Plugins feature** `plugins` is stable and on by default. `plugin_hooks` is
  "Removed": plugin hooks are unconditional. [src `features/src/lib.rs:1612-1641`]

## 2. Skills

- **Discovery roots**, as listed in the model's `### Skill roots` table:
  `$CODEX_HOME/skills` (deprecated user location), `~/.agents/skills`, the
  system cache `$CODEX_HOME/skills/.system`, `/etc/codex/skills` (admin), each
  enabled plugin's skill paths, the project layer `.codex/skills`, and
  `.agents/skills` in the cwd's ancestors. [src
  `ext/skills/src/host_roots.rs`; live `codex debug prompt-input`]
- **Frontmatter**: `name` (at most 64 characters; defaults to the directory
  name), `description` (required, folded to a single line), and
  `metadata.short-description`. Other keys (`allowed-tools`,
  `argument-hint` …) are ignored, and unparseable `key: a: b` scalars get
  repaired. Optional `agents/openai.yaml` holds UI metadata. [src
  `skills/src/parser.rs`, `skills/src/interface.rs`; cache: openai-templates
  skills ship `agents/openai.yaml`]
- **Namespacing**: a plugin skill is `<manifest name>:<skill name>`, hyphens kept:
  `autodrive-handoff:handoff`, `autodrive-handoff:precompact`,
  `autodrive-handoff:autoname`, `autodrive-handoff:pending` (for both trees).
  This differs from Vibe's `autodrive_handoff:`. [src
  `ext/skills/src/loader/environment.rs:257`; live]
- **Invocation**: no slash spelling. The user types `$autodrive-handoff:handoff`
  (the core mention grammar accepts `[A-Za-z0-9_:-]`), names it in plain text,
  or the model matches the description. The catalog says: "If the user names
  a skill (with `$SkillName` or plain text) OR the task clearly matches …, you
  must use that skill for that turn". An explicit mention injects the body as
  `<skill><name>…</name><path>…/SKILL.md</path>…</skill>`. [src
  `skills/src/mentions.rs:226`, `ext/skills/src/catalog_prompt.rs`,
  `fragments.rs`]
- **How a skill locates its scripts.** The model gets the absolute skill
  root (`r1 = …/plugins/cache/probemkt/autodrive-handoff/0.24.0/skills`) and a
  short path per skill (`file: r1/handoff/SKILL.md`). The catalog tells the
  model to resolve relative paths such as `scripts/foo.py` against the
  directory of the expanded `SKILL.md`. In the probe the model `cat`ed the
  absolute SKILL.md path and then ran `sh scripts/dump.sh` successfully.
  The model's shell has **no** `PLUGIN_ROOT`/`CLAUDE_PLUGIN_ROOT`, and the
  plugin's `bin/` is **not** on PATH (`which hprobe-bin` found nothing). [src
  `catalog_prompt.rs`; live]
- **Budget**: the catalog is bounded. Over budget, descriptions are truncated
  or dropped, and further skills are counted as omitted. [src
  `ext/skills/src/render.rs`]

## 3. Hooks

- **Events**: `PreToolUse`, `PermissionRequest`, `PostToolUse`, `PreCompact`,
  `PostCompact`, `SessionStart`, `SessionEnd`, `UserPromptSubmit`,
  `SubagentStart`, `SubagentStop`, `Stop`, `Interrupt`. Handler types:
  `command`, `mcp_tool`, `prompt`, `agent`. Each handler has an optional
  `async`. [src `protocol/src/protocol.rs:1688-1717`, `hooks/src/schema.rs`]
- **SessionStart sources**: `startup`, `resume`, `clear`, `compact`, `fork`,
  and the matcher is applied to the source. A start or a clear fires at the
  start of the session's **first turn**, not when the session opens. After a
  compaction the `compact` source is queued, and its SessionStart fires at the
  start of the next turn, or after a mid-turn auto-compaction. In the live log
  the order was PreCompact, PostCompact, then SessionStart `compact` followed
  by that turn's UserPromptSubmit. `source: "clear"` was observed for a thread
  started with `sessionStartSource: "clear"`, which is what the TUI's `/clear`
  does (`ThreadStartSource::Clear`). [src
  `hooks/src/events/session_start.rs`, `core/src/session/session.rs:1952-1965`,
  `core/src/session/mod.rs:4343`, `core/src/session/turn.rs:333,689`,
  `tui/src/app/event_dispatch.rs:444-475`; live]
- **Common stdin fields**: `session_id` (= thread id), `transcript_path`,
  `cwd`, `hook_event_name`, `model`, `permission_mode`. Per event:
  - SessionStart adds `source`.
  - Tool, prompt, stop and compact events add `turn_id`.
  - UserPromptSubmit adds `prompt`.
  - Pre/PostToolUse add `tool_name`, `tool_input`, `tool_use_id`
    (PostToolUse also `tool_response`).
  - Stop adds `stop_hook_active` and `last_assistant_message`.
  - Pre/PostCompact add `trigger` (`manual`/`auto`).
  - SessionEnd adds `reason`.
  [src `hooks/src/schema.rs:277-640`; live payloads]
- **Output that reaches the model**:
  - SessionStart, UserPromptSubmit, SubagentStart and PreToolUse take
    `hookSpecificOutput.additionalContext`, recorded as a developer message.
    For SessionStart, plain non-JSON stdout is context too. The live probe's
    SessionStart context ("…the secret word is pomegranate") was quoted back
    by the model.
  - PostToolUse also has `additionalContext`.
  - Each context is capped at 2500 tokens by default (per-handler
    `additionalContextLimit`). Beyond the cap the full text is spilled to
    `$TMPDIR/hook_outputs/<thread>/` and the model sees a head/tail preview
    plus that path.
  [src `hooks/src/output_spill.rs`, `core/src/hook_runtime.rs:849-873`,
  `hooks/src/events/session_start.rs:82-84`; live]
- **Control outputs**:
  - PreToolUse: `permissionDecision: "deny"` plus a reason blocks the call;
    `allow` plus `updatedInput` rewrites the tool input. `ask`, and `allow`
    without `updatedInput`, are rejected as unsupported.
  - Stop: `decision: "block"` plus `reason` continues with the reason as the
    continuation prompt.
  - PreCompact: `continue: false` stops the compaction. It takes no context.
  - UserPromptSubmit: `decision: block`.
  [src `hooks/src/engine/output_parser.rs:120-180,441-470`,
  `hooks/src/events/stop.rs:312-320`, `hooks/src/events/compact.rs`]
- **Tool names for matchers**: the shell tools (`exec_command`/unified exec)
  report `tool_name: "Bash"` with `tool_input.command`. File edits are
  `apply_patch` (the patch text is in `tool_input.command`), and the matcher
  aliases `Write` and `Edit` select it. A matcher `Write|Edit` therefore fires
  on every `apply_patch`, but the target path must be parsed out of the patch.
  `spawn_agent` is aliased `Agent`. [src `core/src/tools/hook_names.rs`,
  `core/src/hook_runtime.rs:216-226`; live `tool_name":"Bash"`]
- **Where hooks come from**:
  - `hooks.json` or `[hooks]` TOML in each config layer: `$CODEX_HOME`,
    project `.codex/`, `/etc/codex`.
  - Plugins: `hooks/hooks.json` by default. The same Claude-shaped
    `{"hooks":{"Event":[{"matcher":…,"hooks":[{"type":"command",…}]}]}}`
    format, with only `description` and `hooks` allowed at the top level.
  - Plugin hook commands get `PLUGIN_ROOT`, `CLAUDE_PLUGIN_ROOT`,
    `PLUGIN_DATA` and `CLAUDE_PLUGIN_DATA` in their environment, and their
    cwd is the session cwd.
  [src `hooks/src/engine/discovery.rs:120-200,245-270`; live]
- **Trust gate.** A non-managed hook, plugin hooks included, runs only after
  the user reviews it. Its hash is persisted as
  `[hooks.state."<plugin>@<mkt>:hooks/hooks.json:<event>:<group>:<idx>"]
  trusted_hash = "sha256:…"` in `config.toml`, and an edit makes it
  `Modified` (untrusted again). The TUI says "N hooks need review before they
  can run" (`/hooks`). `--dangerously-bypass-hook-trust` exists on `codex` and
  `codex exec` but not on `codex app-server`. Every probe hook was listed
  `untrusted` until its hash was written. [src
  `hooks/src/engine/discovery.rs:666-821`,
  `tui/src/bottom_pane/hooks_browser_view.rs:686-702`; help; live]
- **Feature flag** `hooks` is stable and on by default. [src
  `features/src/lib.rs:1346`]

## 4. Driving

- **No in-process mod.** Nothing like `$.command.run` or `$.prompt.submit`
  exists: no JS/TS host, no hook output that runs a slash command. The
  plan-mode "implement in fresh context" path (`ClearUiAndSubmitUserMessage`)
  clears the context and submits a message, but only the TUI's
  `plan_implementation.rs` triggers it. [src
  `tui/src/chatwidget/plan_implementation.rs:61`]
- **External driving goes through the app-server.** The TUI is a client of a
  shared local app-server daemon by default. It runs without the daemon under
  `--no-daemon`, `--oss`, `-p`, `-c`/`--enable` overrides other than a short
  allow-list, `--strict-config` or `--dangerously-bypass-hook-trust`. Any
  client of the daemon can call:
  - `thread/compact/start {threadId}`: no instructions parameter.
  - `thread/name/set {threadId, name}`.
  - `thread/queue/add {threadId, input, clientUserMessageId}` (experimental).
    The queue dispatches a new turn as soon as the thread is idle.
  - `turn/start` and `turn/steer`.
  - `thread/start {sessionStartSource: "clear"}`.
  `codex queue --thread <uuid|name> --message TEXT` wraps `thread/queue/add`,
  and `codex app-server proxy` pipes stdio JSON-RPC to the daemon's control
  socket. [help; src `tui/src/daemon_startup.rs:65-115`,
  `app-server-protocol/src/protocol/common.rs:552-1075`,
  `ext/queue/src/service.rs:265-480`, `cli/src/queue_cmd.rs`]
- **Live, over `app-server --stdio` (no TUI, no daemon):**
  - `thread/name/set` gave `thread/name/updated` and
    `session_index.jsonl` gained `"thread_name":"probe-renamed"`.
  - `thread/compact/start` ran PreCompact and PostCompact (`trigger:
    "manual"`).
  - `thread/queue/add` on the idle thread started a turn by itself. That
    turn's SessionStart had `source: "compact"`, and its reply quoted the
    hook's context and "QUEUED-OK".
  - A new thread with `sessionStartSource: "clear"` plus a queued message
    fired SessionStart `clear`.
  [live]
- **What external driving cannot do.** A thread started by another client does
  not replace the thread a running TUI displays. So `/clear` (a new thread in
  that TUI) can only be typed; it is not driven. `/compact`, a rename and a
  queued continuation target the existing thread id, which `session_id` in
  every hook payload provides. Whether a TUI attached to the daemon redraws
  for an externally issued compact, rename or queued turn was not probed. [src
  inference; see the closing list]
- **TUI commands** [src `tui/src/slash_command.rs`, `slash_dispatch.rs`]:
  - `/compact` takes no arguments. The summarization prompt is set globally
    with `compact_prompt` or `experimental_compact_prompt_file`
    [src `config/src/config_toml.rs:278,562`].
  - `/rename <name>` renames the current thread.
  - `/clear [name]` clears the screen and starts a new thread, named when
    given.
  - `/new [name]` opens the worktree/checkout picker first.
  - `/title` configures the terminal title. It is not a session rename.

## 5. Context files and memory

- **AGENTS.md**:
  - `$CODEX_HOME/AGENTS.md` (user), then every `AGENTS.md` from the project
    root (found by `project_root_markers`, default `.git`) down to the cwd.
    `AGENTS.override.md` takes precedence over `AGENTS.md`.
  - The files are concatenated within `project_doc_max_bytes` (32 KiB) and
    sent as a user-role `<INSTRUCTIONS>` block.
  - There is no `@` import; the files are spliced verbatim.
  - AGENTS.md is skipped entirely when the project is untrusted.
  [src `core/src/agents_md.rs`, `config/src/config_toml.rs:75`; live: the
  scratch AGENTS.md codeword reached the model]
- **CLAUDE.md is not read** unless listed in `project_doc_fallback_filenames`.
  `prompt-input` for the scratch repo held no trace of its CLAUDE.md. The
  `/import` command (external-agent migration) can rewrite Claude config into
  AGENTS.md, skills and memory once. [src `core/src/agents_md.rs:4`,
  `external-agent-migration/`; live]
- **Native memory** (`[features] memories`, stable, default **off**; this
  machine sets `memories = true`): a background two-phase pipeline. At root
  session start, a model distils recent idle rollouts into the state DB. A
  consolidation sub-agent then maintains `~/.codex/memories/` (`MEMORY.md`,
  `memory_summary.md`, `raw_memories.md`, `rollout_summaries/`, under its own
  git baseline). The read path injects a truncated `memory_summary.md` as
  developer instructions, with guidance to grep `MEMORY.md`. It is fed only by
  that pipeline, from transcripts; there is no write API for a plugin or a
  skill. [src `memories/README.md`, `ext/memories/src/prompts.rs:33-61`,
  `features/src/lib.rs:1280`]

## 6. Execution sandbox

- **Defaults.** A trusted project under `codex exec` ran with `approval_policy:
  never` and `sandbox_policy: workspace-write, network_access: false`; the
  values come from the rollout's `turn_context`. `python3` ran and wrote a
  file in the cwd. `curl` failed DNS (`Could not resolve host`). [live]
  - Caveat: the scratch repo sat under `/tmp`, which workspace-write also
    allows (`exclude_slash_tmp: false`). The probe proves python3 and a
    write, but not that the cwd rather than `/tmp` granted it. By source the
    workspace roots include the cwd. [src `core/src/config/mod.rs:515`]
- **Hooks run outside the sandbox**, on the host. Their environment is the
  session's environment snapshot plus the plugin variables, and their cwd is
  the session cwd. The probe hooks appended to a log outside the workspace.
  [src `hooks/src/engine/command_runner.rs:385-435`; live]
- **Hook timeouts**: per-handler `timeout`. SessionEnd is clamped to 3 s, with
  a warning. [live]

## Not verified

- Whether a TUI on the shared daemon reflects a `thread/compact/start`,
  `thread/name/set` or a `codex queue` message issued by another process
  (for example a Stop hook) for the thread it shows. Only `app-server
  --stdio` was probed, without a TUI.
- Whether `codex queue` or a daemon-socket connection works from the agent's
  sandboxed shell (workspace-write, network off) as opposed to from a hook.
- Whether a Stop hook calling `codex queue` for its own thread
  dispatches after the turn ends, as the idle-dispatch code implies.
- Whether the post-compact model saw the marker through the `compact`
  SessionStart injection or through the compaction summary of the first
  turn's injection. The hook fired with `source: "compact"` and returned
  context, but the probe does not separate the two.
- `SessionStart` with `source: "clear"` from the TUI's own `/clear` was read
  in source only. Live, it came from `thread/start` with
  `sessionStartSource: "clear"`.
- The public docs at `developers.openai.com/codex/*` were not fetched.

## 7. gitlore under Codex (follow-up probe)

The probe copied gitlore 0.15.0 from
`~/.claude/plugins/cache/ddaanet/gitlore/0.15.0` to
`/tmp/claude-1000/probe/gl/mkt/plugins/gitlore` and served it from a
Claude-format marketplace (`glmkt`). It was installed into
`CODEX_HOME=/tmp/claude-1000/probe/gl/home`, which had no auth copied. Only
the install, `codex debug prompt-input` and `hooks/list` ran. No model call
was made.

- **Install succeeded, as an Agent Plugins plugin.** gitlore ships both a root
  `plugin.json` with the Agent Plugins `$schema` (carrying
  `extensions."ai.mistral.vibe"`) and `.claude-plugin/plugin.json`. The root
  manifest wins. It has no `version`, so the install went to
  `…/plugins/cache/glmkt/gitlore/1.0.0`. [live; src
  `utils/plugins/src/plugin_namespace.rs`]
- **Skill names**:
  - `gitlore:commit`
  - `gitlore:memory-writing`
  - `gitlore:merge`
  - `gitlore:push`
  - `gitlore:recall`
  - `gitlore:resolve`

  The skill root is
  `/tmp/claude-1000/probe/gl/home/plugins/cache/glmkt/gitlore/1.0.0/skills`.
  [live, prompt-input]
- **Commands are missing.** `commands/add-tier.md`, `index-audit.md` and
  `install.md` do not surface. Command-to-skill migration is skipped for an
  Agent Plugins plugin (`if !is_agent_plugin && … migrate_plugin_commands`).
  [src `core-plugins/src/store.rs:639-644`; live]
- **No hooks load, and there was no error.** `hooks/list` reported zero
  gitlore hooks, no warnings and no errors. Its `hooks/hooks.json`
  (SessionStart, SubagentStart, …) is ignored. [live; src
  `core-plugins/src/loader.rs:966-976`]

> **Corrected, 2026-12-01.** Section 1 said: "`extensions."com.openai"` can
> carry `hooks`, `apps` and `interface`" and listed `hooks/hooks.json` among
> the defaults "when a manifest names nothing", without excluding Agent
> Plugins manifests. That was wrong for hooks. The manifest parser accepts
> `extensions."com.openai".hooks`, but the loader drops every hook source of an
> Agent Plugins plugin:
> `if loaded_manifest.format == PluginManifestFormat::AgentPlugin {
> (Vec::new(), Vec::new()) } else { load_plugin_hooks(…) }`
> [src `core-plugins/src/loader.rs:966-976`]. The gitlore listing confirms it.
> What still stands: hooks load from a legacy `.codex-plugin` or
> `.claude-plugin` manifest, by default from `hooks/hooks.json`. The
> `vibe-plugin/` tree, being an Agent Plugins plugin, could not ship hooks to
> Codex either.

- **How the skills find their scripts.** The skill bodies call the bin
  entries by bare name (`gitlore-commit`, `gitlore-merge`,
  `gitlore-resolve`, …). The fallback is Vibe's: "the base directory line
  naming this skill's directory … `$<base>/../../bin/gitlore-commit`". No
  `SKILL.md` uses `${CLAUDE_PLUGIN_ROOT}`. Each `bin/` entry resolves its root
  from its own location (`cd "$(dirname "${BASH_SOURCE[0]}")/.."`).
  - Under Codex the plugin `bin/` is not on PATH (section 2, live), so the
    bare name fails.
  - Codex prints no "Base directory" line. It does give the skill's absolute
    `SKILL.md` path in the catalog and in `<skill><path>`, so
    `<skill dir>/../../bin/gitlore-commit` resolves to an existing file.
  - Whether the model maps the Vibe-worded fallback onto Codex's path was not
    tested.
  [src reading of the copied SKILL.md files; live listing]

Unverified:

- Whether a model under Codex runs `gitlore-commit` through the
  `../../bin` fallback.
- Whether gitlore's scripts work in the workspace-write sandbox. They write
  into the memory submodule, inside the project, and push needs network,
  which is off by default.
- That the `.claude-plugin`-only form of gitlore (no root `plugin.json`)
  would load its hooks and commands. Source implies yes; it was not probed.

Scratch on disk:

- `/tmp/claude-1000/probe/` (`gl/`, `mktA`, `mktB`, `homeA`, `homeB`,
  `tools`; all auth copies deleted).
- `/tmp/claude-1000/cs` (sparse Codex source).

## 8. Hook placement for an Agent Plugins tree

Source reading only, tag `rust-v0.163.0`, no model call. Paths are under
`codex-rs/`. The goal: a tree that keeps a root Agent Plugins `plugin.json`
(for Mistral Vibe and agy) and still delivers one SessionStart hook to Codex.

**Manifest detection order** (`utils/plugins/src/plugin_namespace.rs`)

- The root `plugin.json` is checked first (`:43-60`). It is taken when it is a
  regular file, not a symlink (`:46-48`), and `agent_plugin_schema_status`
  (`:27-40`) is not `Unrelated`. That status is `Supported` for the exact URI
  `https://agent-plugins.org/schemas/1.0.0/plugin.schema.json`, `Unsupported`
  for any other `$schema` starting `https://agent-plugins.org/schemas/`, and
  `Unrelated` for a missing `$schema`, other prefixes, or unparsable JSON.
  Supported and Unsupported both stop the search at the root file.
- Only then `.codex-plugin/plugin.json`, `.claude-plugin/plugin.json`,
  `.cursor-plugin/plugin.json`, in that order
  (`exec-server-protocol/src/protocol.rs:51-55`, looped at
  `plugin_namespace.rs:63-77`). A root `plugin.json` without the schema falls
  through to them (test `:225-236`).
- `.codex-plugin` is never checked before the root file. With a root file
  carrying the Agent Plugins `$schema`, the format is `AgentPlugin`
  (`core-plugins/src/manifest/manifest_cache.rs:59-62`, `:82-87`). A sibling
  `.codex-plugin/plugin.json` is then read as an overlay for `apps`, `hooks`
  and the onboarding skill (`manifest_cache.rs:63-66`;
  `agent_plugin_manifest.rs:183-196`). The overlay is pointless for hooks,
  because `core-plugins/src/loader.rs:966-976` still drops every hook source
  of an AgentPlugin-format plugin.
- So the only way for the plugin to load as a `.codex-plugin` plugin is a root
  `plugin.json` whose `$schema` is absent or not under
  `https://agent-plugins.org/schemas/`. Whether Vibe and agy accept such a
  root file was not checked here.

**Hooks outside plugins** (`hooks/src/engine/discovery.rs`)

- Per config layer, low to high (`:122-206`): `<folder>/hooks.json` is read
  (`load_hooks_json`, `:339-380`), plus the `[hooks]` table of the layer's
  `config.toml` (`load_toml_hooks_from_layer`, `:382-400`). The JSON shape is
  the Claude-style `{"hooks":{Event:[{matcher,hooks:[{type:"command",…}]}]}}`
  (`config/src/hook_config.rs:10-17`). A layer with both gets a warning
  (`:155-169`).
- User level: `$CODEX_HOME/hooks.json` or `$CODEX_HOME/config.toml` `[hooks]`
  (layer order, `config/src/loader/mod.rs:127-137`). Project level:
  `.codex/hooks.json` or `.codex/config.toml` `[hooks]` in the cwd, any parent
  up to the root, and the repo root (`loader/mod.rs:132-134`, `:1700-1720`). A
  linked worktree takes its hooks from the root checkout's `.codex`
  (`config/src/state.rs:239-243`; `loader/mod.rs:1133-1142`).
- Project trust is required. An untrusted project's `.codex` layer is loaded
  but disabled, with the reason "To load project-local config, hooks, and exec
  policies, add <dir> as a trusted project in <config.toml>"
  (`loader/mod.rs:1113-1129`; trusted only when `trust_level` is `Trusted`,
  `:1062-1064`). User-level hooks need no project trust.
- Per-hook approval, `/hooks` (`discovery.rs:796-813`): every non-managed
  hook, user, project and plugin alike, is `Untrusted` until
  `[hooks.state."<key>"].trusted_hash` equals its current hash; a changed hash
  is `Modified`. A hook is registered to run only if enabled and (`Managed` or
  `Trusted`, or the run uses `--dangerously-bypass-hook-trust`)
  (`:714-721`). `enabled = false` in that state disables it (`:815-817`). User
  and project hooks get the same gate; only managed layers (system, MDM,
  cloud) skip it (`:825-841`).

**Where installed plugins live**

- `$CODEX_HOME/plugins/cache/<marketplace>/<plugin>/<version>/`
  (`core-plugin-common/src/installed.rs:11`;
  `core-plugins/src/store.rs:112-120`). The version is in the path: the
  manifest `version`, else `local` for a legacy plugin
  (`installed.rs:10`) or a default for an Agent Plugins one
  (`store.rs:425-445`). The Agent Plugins gitlore probe landed under
  `…/1.0.0` (section 7).
- Not stable across updates when the manifest version changes: a new version
  is a new directory. The active one is `local` if present, else the highest
  version directory (`installed.rs:47-68`), so older directories can linger.
  A path that holds while the manifest has no `version` is the same string
  for each install of that default, but that was not tested across an update.
- Stable form: a hook command that globs
  `"$CODEX_HOME"/plugins/cache/<marketplace>/<plugin>/*/…` and takes the last
  by version order. `$CODEX_HOME` may be unset in the hook's shell
  (default `~/.codex`); not verified.

**Env for a non-plugin hook**

- Plugin hooks get `PLUGIN_ROOT`, `CLAUDE_PLUGIN_ROOT`, `PLUGIN_DATA`,
  `CLAUDE_PLUGIN_DATA` (`discovery.rs:257-264`). User and project hooks are
  built with `env: HashMap::new()` (`:135`, `:177`), so none of these is set.
  The command gets only the session's environment snapshot plus those
  overrides (`hooks/src/engine/command_runner.rs:424-435`). Nothing locates a
  plugin.

**Viable placements for an Agent Plugins tree**

1. Drop the root `$schema`, or move the Agent Plugins manifest elsewhere:
   the tree loads as `.codex-plugin`/`.claude-plugin` with `hooks/hooks.json`.
   Conflicts with Vibe and agy needing the schema (unverified).
2. A user-level `$CODEX_HOME/hooks.json` entry calling a script in the cache
   path by glob. No project trust, but `/hooks` review is needed once and
   again after every edit. The install step must write it.
3. A project-level `.codex/hooks.json`: needs project trust plus `/hooks`
   review.
4. A second Codex-only plugin with a `.codex-plugin` manifest carrying the
   hook: loads, but is a separate install.
Not viable: hooks in the Agent Plugins plugin itself (`loader.rs:966-976`),
including via `extensions."com.openai"` or a `.codex-plugin` overlay.
