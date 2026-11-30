#!/usr/bin/env bash
# Install or re-wire the claude-plugin-dev toolkit in the current
# Claude Code plugin repository.
#
# First-time install (toolkit not yet vendored). A dist- tag's root tree
# IS toolkit/, so the tag being vendored also serves this file:
#
#     repo=ddaanet/claude-plugin-dev
#     cd /path/to/plugin
#     tag=$(git ls-remote --tags --refs --sort=-v:refname \
#             "https://github.com/$repo.git" 'dist-v*' \
#             | head -1 | sed 's|.*/||')
#     curl -fsSL "https://raw.githubusercontent.com/$repo/$tag/install.sh" \
#         | bash -s -- "$tag"
#
# Passing the resolved tag pins fetched script and vendored tree to one
# release; with no ref, the newest dist- tag is resolved here instead.
# Only the DIST tag (dist-vX.Y.Z) is vendorable -- a subtree add of the
# SOURCE tag (vX.Y.Z) copies this repo's whole working environment into
# the plugin. See the toolkit repo's docs/references/distribution.md,
# "Consumers vendor a split dist ref".
#
# The script will:
#   1. git subtree add the toolkit at plugin-dev/ (skipped if present)
#   2. add 'import "plugin-dev/release.just"' to justfile
#   3. wire the version-guard and dogfood hooks into .claude/settings.json, and
#      add ./plugin-dev to its sandbox.filesystem.denyWrite
#
# Re-run (after the toolkit is already vendored):
#
#     bash plugin-dev/install.sh
#
# Idempotent: re-running with everything already in place is a no-op.
set -euo pipefail

# Env-overridable so tests can point it at a local fixture repo.
TOOLKIT_URL="${TOOLKIT_URL:-git@github.com:ddaanet/claude-plugin-dev.git}"
TOOLKIT_PREFIX="plugin-dev"

ref="${1:-}"

# Run-in-target safety guard.
if [ ! -f ".claude-plugin/plugin.json" ]; then
    echo "error: .claude-plugin/plugin.json not found in $PWD" >&2
    echo "hint: run this script from a Claude Code plugin's root directory." >&2
    exit 1
fi

changed=()
settings=".claude/settings.json"
# shellcheck disable=SC2016  # ${CLAUDE_PROJECT_DIR} is for Claude Code to expand at hook-fire time, not bash now.
hook_cmd='bash "${CLAUDE_PROJECT_DIR}/plugin-dev/version-guard.sh"'
# The spelling earlier releases wrote, unquoted: a project path holding a blank
# split into two words and the guard failed open. Kept only so add_hook can
# find it and migrate it; nothing writes it.
# shellcheck disable=SC2016  # same: matched literally, never expanded here.
legacy_hook_cmd='bash ${CLAUDE_PROJECT_DIR}/plugin-dev/version-guard.sh'

# Pre-flight: validate any existing settings.json BEFORE the slow subtree
# add, so a malformed file fails fast instead of leaving a half-installed
# state behind.
# jq's own parse error goes to stderr and names the line and column, which is
# the only actionable half of this report — so it is not redirected away.
if [ -f "$settings" ] && ! jq empty "$settings"; then
    echo "error: $settings exists but is not valid JSON. Fix it first." >&2
    exit 1
fi

# 1. Vendor the toolkit if missing.
if [ ! -d "$TOOLKIT_PREFIX" ]; then
    # The state of this repository is a local fact, so it is checked before the
    # network read below that resolves a missing ref: an unreachable remote must
    # not hide a refusal that needs no remote. Each of the three has its own
    # message, because `git rev-parse HEAD` fails outside a repository as well
    # as in one with no commits, and `git diff HEAD` fails in the second.
    git rev-parse --git-dir >/dev/null 2>&1 || {
        echo "error: not a git repository — run this from the plugin's repository root" >&2
        exit 1
    }
    # `subtree add` needs a commit to attach to; with none there is no HEAD to
    # diff against either.
    git rev-parse -q --verify HEAD >/dev/null || {
        echo "error: no commits yet — commit the plugin before vendoring" >&2
        exit 1
    }
    # A moved gitlore memory gitlink is the one dirt let through, as in
    # update.sh's dirt check, which this copies so the bootstrap script stays
    # runnable on its own: the store's path is read from .gitmodules by its
    # submodule name and excluded literally. `--ignore-submodules=untracked`
    # overrides the consumer's ignore settings, so any other moved gitlink
    # refuses under any of them. The index is compared too: `subtree add`
    # commits it, and a path staged and then reverted would ride that commit.
    memory=""
    if [ -f .gitmodules ]; then
        memory="$(git config -f .gitmodules --get submodule.gitlore-memory.path)" || memory=""
    fi
    dirt_specs=(.)
    [ -z "$memory" ] || dirt_specs+=(":(exclude,literal)$memory")
    if ! git diff --quiet --ignore-submodules=untracked HEAD -- "${dirt_specs[@]}" \
        || ! git diff --quiet --ignore-submodules=untracked --cached HEAD -- "${dirt_specs[@]}"; then
        echo "error: uncommitted changes — commit or stash before vendoring" >&2
        exit 1
    fi
    if [ -z "$ref" ]; then
        # Same resolver as update.sh's no-ref default. Kept as a copy here:
        # the bootstrap script must stay runnable on its own, without
        # depending on a sibling file.
        ref="$(git ls-remote --tags --refs --sort=-v:refname "$TOOLKIT_URL" 'dist-v*' | sed -n '1s|.*/||p')"
        if [ -z "$ref" ]; then
            echo "error: could not resolve a dist tag from $TOOLKIT_URL" >&2
            echo "hint: pass one explicitly: bash install.sh dist-vX.Y.Z" >&2
            exit 1
        fi
        echo "install: resolved newest dist tag: $ref"
    fi
    # Only a dist tag is vendorable. Every other ref -- source tag, branch,
    # sha -- resolves to the toolkit's root tree, which is its own working
    # environment: a `memory` gitlink, .claude/, CLAUDE.md, its own justfile.
    # Vendoring one copies all of that into this plugin and is invisible until
    # someone runs `git submodule status`, so it is refused, not warned about.
    case "$ref" in
      dist-v*) ;;
      v*)
          echo "error: '$ref' is a source tag — vendor the dist tag instead: dist-$ref" >&2
          exit 1
          ;;
      *)
          echo "error: '$ref' is not a dist tag — vendor dist-vX.Y.Z" >&2
          echo "       only the dist lineage contains the consumer-facing files." >&2
          exit 1
          ;;
    esac
    # A staged pointer would land in the commit `subtree add` makes, which
    # commits the index, so it is unstaged for the add and restored at exit to
    # the sha that was staged. Unlike update.sh's pull, an add into a new
    # prefix cannot stop on a merge conflict, so the restore is unconditional.
    if [ -n "$memory" ] && ! git diff --quiet --ignore-submodules=none --cached HEAD -- ":(literal)$memory"; then
        staged="$(git rev-parse ":$memory")"
        restage_memory() {
            git update-index --add --cacheinfo 160000 "$staged" "$memory"
        }
        trap restage_memory EXIT
        git reset -q -- ":(literal)$memory"
    fi
    # The ignore key, for the submodule named gitlore-memory only, hides its
    # pointer from `git subtree`'s own clean check, which refuses any tracked
    # change.
    git -c submodule.gitlore-memory.ignore=all subtree add --prefix="$TOOLKIT_PREFIX" "$TOOLKIT_URL" "$ref" --squash
    changed+=("$TOOLKIT_PREFIX/ (vendored at $ref)")
elif [ -n "$ref" ]; then
    echo "warning: $TOOLKIT_PREFIX/ already vendored — ignoring ref '$ref'." >&2
    echo "         to update, run: just update-plugin-dev $ref" >&2
fi

# 2. Justfile import.
import_line="import 'plugin-dev/release.just'"
if [ -f justfile ]; then
    if ! grep -qxF "$import_line" justfile; then
        # Trailing '\n': $(cat justfile) strips every trailing newline, so
        # without one the consumer's justfile comes back with no final newline.
        printf '%s\n\n%s\n' "$import_line" "$(cat justfile)" > justfile.tmp
        mv justfile.tmp justfile
        changed+=("justfile (added import)")
    fi
else
    cat > justfile <<EOF
$import_line

# Checks that run before every commit.
precommit:
    jq . .claude-plugin/plugin.json > /dev/null

# Checks that run before a release. Add slow or paid checks here.
prerelease: precommit
EOF
    changed+=("justfile (created)")
fi

settings_mark=${#changed[@]}
# 3. .claude/settings.json hook block. Append each hook only if not already
# present, and write only if that changed something.
#
# An existing file and a missing one run the same pipeline, the missing one
# seeded with {}, so a failure in any stage takes the one error branch: there
# is no fallback that writes a stub of just the toolkit's hooks, which over an
# existing settings.json would replace the consumer's whole configuration.
#
# A hook counts as present when any entry under its event carries its command,
# whatever that entry's matcher, a missing one included: the consumer may have
# rescoped it, and a second copy beside it would run the command twice wherever
# the two matchers overlap. An empty matcher argument omits the key, which is
# how SessionStart is wired.
#
# The optional fourth argument is a legacy spelling of the command, which
# presence is blind to: it is an exact match, so the new spelling appended
# beside an old one would run the guard twice. With it:
#   - the command present: any legacy entry is removed, and an entry left with
#     no hooks is dropped;
#   - else the legacy present: its command is rewritten in place, so a matcher
#     the consumer rescoped it to survives;
#   - neither: appended as without it.
add_hook() {
    jq --arg event "$1" --arg matcher "$2" --arg cmd "$3" --arg legacy "${4:-}" '
      def has_cmd($c): any(.hooks[$event][]?; any(.hooks[]?; .command == $c));
      if has_cmd($cmd)
      then if $legacy != "" and has_cmd($legacy)
           then .hooks[$event] |= [
                  .[] | if any(.hooks[]?; .command == $legacy)
                        then (.hooks |= map(select(.command != $legacy)))
                             | select(.hooks | length > 0)
                        else . end
                ]
           else . end
      elif $legacy != "" and has_cmd($legacy)
      then .hooks[$event] |= map(
             if any(.hooks[]?; .command == $legacy)
             then .hooks |= map(if .command == $legacy then .command = $cmd else . end)
             else . end)
      else .hooks //= {} |
           .hooks[$event] //= [] |
           .hooks[$event] += [
             (if $matcher == "" then {} else {matcher: $matcher} end)
             + {hooks: [{type: "command", command: $cmd}]}
           ]
      end
    '
}

# The sandbox denies writes into the vendored hook scripts, so a Bash call from
# the session cannot rewrite them. Exact match only: a near miss such as
# "./plugin-dev/" is the consumer's own entry and is kept as it is.
deny_present='any(.sandbox.filesystem.denyWrite[]?; . == "./plugin-dev")'
deny_plugin_dev() {
    jq "if $deny_present then . else .sandbox.filesystem.denyWrite += [\"./plugin-dev\"] end"
}

# shellcheck disable=SC2016  # ${CLAUDE_PROJECT_DIR} is for Claude Code to expand at hook-fire time, not bash now.
pretool_cmd='bash "${CLAUDE_PROJECT_DIR}/plugin-dev/dogfood.sh" pre-tool'
# shellcheck disable=SC2016  # same: expanded by Claude Code at hook-fire time.
session_cmd='bash "${CLAUDE_PROJECT_DIR}/plugin-dev/dogfood.sh" session-start'

mkdir -p .claude
tmp="$(mktemp "${TMPDIR:-/tmp}/install.XXXXXX")"
{ if [ -f "$settings" ]; then cat "$settings"; else echo '{}'; fi \
    | add_hook PreToolUse 'Write|Edit' "$hook_cmd" "$legacy_hook_cmd" \
    | add_hook PreToolUse 'Write|Edit|NotebookEdit' "$pretool_cmd" \
    | add_hook SessionStart '' "$session_cmd" \
    | deny_plugin_dev > "$tmp"; } || {
    rm -f "$tmp"
    echo "error: could not wire the hooks into $settings — nothing written." >&2
    exit 1
}

# Read before the write, from the file as the consumer left it: whether the
# legacy spelling is there decides what the run reports.
requoted=0
if [ -f "$settings" ] && jq -e --arg l "$legacy_hook_cmd" \
    '[.hooks.PreToolUse[]? | .hooks[]? | select(.command == $l)] | length > 0' \
    "$settings" > /dev/null; then
    requoted=1
fi
deny_added=1
if [ -f "$settings" ] && jq -e "$deny_present" "$settings" > /dev/null; then
    deny_added=0
fi

# Every distinct command wired anywhere in a settings file, one per line, empty
# for a missing file. Residual bound: a command holding a newline reads as two.
settings_cmds() {
    if [ -f "$1" ]; then
        jq -r '[.hooks[]?[]? | .hooks[]? | .command // empty] | unique[]' "$1"
    fi
}

if [ -f "$settings" ] && cmp -s "$settings" "$tmp"; then
    rm -f "$tmp"
else
    # Commands the file did not carry before. The version-guard's quoted one
    # does not count when it replaced the legacy entry: that is the requote.
    added="$(comm -13 <(settings_cmds "$settings") <(settings_cmds "$tmp"))"
    if [ "$requoted" -eq 1 ]; then
        added="$(grep -vxF -- "$hook_cmd" <<<"$added" || true)"
    fi
    # Write through the destination rather than `mv`-ing the mktemp file over
    # it: mktemp creates 0600, and mv carries that mode onto the consumer's
    # settings file. Redirection keeps an existing file's mode, ownership and
    # ACL, and creates a new one at the umask like any other tool would.
    cat "$tmp" > "$settings"
    rm -f "$tmp"
    if [ "$requoted" -eq 1 ]; then
        changed+=("$settings (version-guard hook requoted)")
    fi
    if [ "$deny_added" -eq 1 ]; then
        changed+=("$settings (denies sandbox writes into ./plugin-dev)")
    fi
    if [ -n "$added" ]; then
        changed+=("$settings (wired the version-guard and dogfood hooks)")
    fi
    # Whenever the file is written the report names it, even when no line above
    # fired: a hand-formatted file differs from jq's output byte for byte.
    if [ "${#changed[@]}" -eq "$settings_mark" ]; then
        changed+=("$settings (rewritten into jq's format)")
    fi
fi

if [ "${#changed[@]}" -eq 0 ]; then
    echo "claude-plugin-dev: already installed, nothing to do."
else
    echo "claude-plugin-dev: installed."
    for c in "${changed[@]}"; do
        echo "  - $c"
    done
    echo
    echo "Next steps:"
    echo "  1. Define your precommit and prerelease recipes in justfile."
    echo "  2. Commit the changes:"
    echo "     git add $TOOLKIT_PREFIX justfile .claude/settings.json"
    echo "     git commit -m 'add claude-plugin-dev toolkit'"
    echo "  3. Set up the dogfood launcher: $TOOLKIT_PREFIX/manual/dogfood.md,"
    echo "     section Setup. Until then the SessionStart check"
    echo "     warns on every session."
    echo "  4. Create the copy the session loads, then launch claude from the"
    echo "     repo root; without the copy the session starts without the plugin:"
    echo "     just dogfood"
fi
