# bash-filter development

Notes for developing the plugin; [README.md](README.md) is for users.

## Layout

`plugin/main.lua` wires three layers:

- The `tool.bash.input` slot runs the filters `lua/git_diff.lua`,
  `lua/git_c.lua`, `lua/rg.lua` and `lua/blocked_hosts.lua`; the first
  rejection returned stops the call.
- The `tool.webfetch.input` slot screens webfetch calls with
  `blocked_hosts` before the permission prompt fires.
- The `permission.prompt` slot auto-accepts safe `sed` scopes
  (`lua/safe_sed.lua`).

The host splits a bash command into one scope per pipeline stage, and only
the scopes no allow rule claims reach the prompt slot, so the `sed`
auto-accept stays exact inside pipelines.

## Tests

`sh tests/run.sh` runs the specs on luajit (maki's host dialect; ffi for the
real tree-sitter bash grammar). The specs parse real shell commands.

If `tests/lib/libtree-sitter-bash.so` is missing, build it first with
`sh tests/lib/build.sh`. That needs the `tree-sitter-bash` crate in the
cargo registry (the version is pinned in `build.sh`) and the system
`libtree-sitter`.
