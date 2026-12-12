# maki-plugins development

Notes for developing and maintaining the plugins in this repository. The
READMEs speak to users; this file and the `DEVELOPMENT.md` files next to
individual plugin READMEs do not.

## Package layout

A plugin is a maki package: an entry point at `plugin/main.lua` (or any
sorted `plugin/*.lua`), modules under `lua/` where needed, and the
`plugin.toml` manifest, which sets `min_maki_version` and the permissions the
package requests.

## Editing and reloading

Edit a plugin in place and run `/reload` in maki to pick up the change. Logs
go to maki's log directory, and `MAKI_LOG=debug` keeps debug output.

## Docs conventions

- READMEs are for users: what the plugin does, how to install and configure
  it, and which permissions it requests and why.
- Developer and agent notes (tests, feature gating, curated-table upkeep)
  go into `DEVELOPMENT.md` next to the README, never into the README itself.
- The maki version a README states must match `plugin.toml`'s
  `min_maki_version`, and the permission claims must match the
  `[permissions]` table there.

## Tests

Tests use luajit, maki's host dialect:

```sh
sh history/tests/run.sh
sh notes/tests/run.sh
sh bash-filter/tests/run.sh
```

`bash-filter` tests parse real shell commands with the tree-sitter bash
grammar; see [bash-filter/DEVELOPMENT.md](bash-filter/DEVELOPMENT.md) for how
to build the grammar library. The provider plugins have no automated tests.
