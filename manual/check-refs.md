# Reference check

`just check-refs` refuses a broken Markdown reference: a link, image or
reference definition, `[text](target)`, `![alt](target)` or `[label]: target`,
whose relative target, resolved beside the file that holds it, is not a file git
lists (tracked, or untracked and not ignored) or a directory holding one. An
ignored target is refused, a target above the repository root too, and the match
is exact-case even on a case-insensitive disk. Links with a scheme, pure
`#anchors`, root `/paths`, fenced code, inline code spans and HTML comments are
not checked, and neither are backticked paths. It reads every Markdown file on
disk that git does not ignore, tracked or not, apart from `plugin-dev/`, a root
`plans/` and submodules. Wire it into the commit gate as a dependency, so it
runs on every call, ahead of any gate guard:

```just
precommit: check-refs
```

Files under `docs/changelog/` are exempt, since a dated record's link to a file
deleted later is still true. A `refs.exempt` at the root, one path per line with
`#` comments and an optional ` # reason` after a path, replaces that default; an
empty one exempts nothing. `plans/` is never read, like `plugin-dev/`, whatever
`refs.exempt` says.

With a `dist.include`, a link from a shipped file must also reach a shipped file
that exists, exempt or not: the `dist` tree holds only the listed paths, and
anything else dangles there. List the target in `dist.include`, or drop the
link. `dist.sh` checks the tree it builds from the release commit as well, and
the two differ in one case: a link to an untracked file passes `precommit`,
which lets you link a file before adding it, and the release refuses it until it
is committed. `plugin-dev/check-refs.sh --shipped <path>...` checks against the
given paths instead of `dist.include`.

Each broken reference is one line on stderr, `docs/a.md:12: target — reason`,
and the exit is 1. A pass prints one line with the counts.
