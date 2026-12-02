#!/usr/bin/env bats

# --- check-versions (precommit, uncached) ---
#
# The Vibe manifest equals the Claude one; see
# docs/design/release-infrastructure.md for the coupling.

setup() {
    ROOT="$(mktemp -d)"
}

teardown() {
    rm -rf "$ROOT"
}

write_manifests() {
    local claude="$1" vibe="$2"
    mkdir -p "$ROOT/.claude-plugin" "$ROOT/agent-plugin"
    printf '{"version": "%s"}\n' "$claude" > "$ROOT/.claude-plugin/plugin.json"
    printf '{"version": "%s"}\n' "$vibe" > "$ROOT/agent-plugin/plugin.json"
}

expect_equal() {
    write_manifests "$1" "$2"
    run bash scripts/check-versions.sh "$ROOT"
    [ "$status" -eq 0 ]
    [[ "$output" == "check-versions: equal (claude $1, vibe $2)" ]]
}

expect_refused() {
    write_manifests "$1" "$2"
    run bash scripts/check-versions.sh "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"$ROOT/.claude-plugin/plugin.json $1, $ROOT/agent-plugin/plugin.json $2"* ]]
}

@test "equal manifests pass, naming both versions" {
    expect_equal 1.2.3 1.2.3
}

@test "vibe one patch ahead is refused" {
    expect_refused 1.2.3 1.2.4
}

@test "vibe behind is refused, naming both versions" {
    expect_refused 1.3.0 1.2.3
}

@test "a missing vibe manifest is refused, not skipped" {
    mkdir -p "$ROOT/.claude-plugin"
    printf '{"version": "1.2.3"}\n' > "$ROOT/.claude-plugin/plugin.json"
    run bash scripts/check-versions.sh "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"missing $ROOT/agent-plugin/plugin.json"* ]]
}

@test "an empty .version is refused" {
    write_manifests 1.2.3 1.2.3
    printf '{}\n' > "$ROOT/.claude-plugin/plugin.json"
    run bash scripts/check-versions.sh "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"empty .version"* ]]
}

@test "an unparseable manifest is refused with the friendly message" {
    write_manifests 1.2.3 1.2.3
    printf '{not json}\n' > "$ROOT/.claude-plugin/plugin.json"
    run bash scripts/check-versions.sh "$ROOT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"check-versions: unparseable .version in"* ]]
}
