## Remaining

- Release dev onto main through `/edify:release`, then `just release minor` per its cascade; bumps `handoff` (tag + GH release) and `claude-plugins` (marketplace entry), with the Vibe manifest bump as its own commit first.
- When a claude-plugin-dev dist tag ships the extra-manifest release (brief: ~/code/claude-plugin-dev/inbox/2026-11-27-release-extra-manifests-brief.md), run `just update-plugin-dev` to it, declare vibe-plugin/plugin.json, reduce check-versions to equality and rewrite the coupled-version section of docs/design/release-infrastructure.md.
- Drop the gitlore launcher note into the gitlore repo so gate runs here stop needing GITLORE_LAUNCHED=1: its launcher injects --settings ahead of the subcommand, and claude 2.1.330 refuses any option before plugin.
- Headless live-probe of a ported Vibe skill end to end in a consumer repo, the last "not yet verified live" line in docs/design/vibe-port.md.