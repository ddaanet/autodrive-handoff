## Remaining

- Release dev onto main through `/edify:release`, then `just release minor` per its cascade; bumps `handoff` (tag + GH release) and `claude-plugins` (marketplace entry), with the Vibe manifest bump as its own commit first.
- When a claude-plugin-dev dist tag ships the extra-manifest release (brief: ~/code/claude-plugin-dev/inbox/2026-11-27-release-extra-manifests-brief.md), run `just update-plugin-dev` to it, declare vibe-plugin/plugin.json, reduce check-versions to equality and rewrite the coupled-version section of docs/design/release-infrastructure.md.