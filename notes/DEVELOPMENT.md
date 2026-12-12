# notes development

Notes for developing the plugin; [README.md](README.md) is for users.

## Tests

`sh tests/run.sh` (luajit only).

## Feature gating

Features the host may not have gate on `maki.version` at load, e.g.
`context_usage` on `maki.version.gt(maki.version(), "0.7.4")`. A gate must
degrade silently: older hosts load the plugin without the gated tool or
hint, never failing the load.

The fake host in `tests/main_spec.lua` mocks `maki.version` as a callable
table with `gt` and `ge`; a missing mock breaks plugin load outright once
any feature is gated. Gate-specific behavior has intentionally no tests of
its own.
