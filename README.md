# maki-plugins

A collection of plugins for [maki](https://maki.sh), an AI coding agent for the
terminal. Each top-level directory is a self-contained maki package: an entry
file under `plugin/`, modules under `lua/` where needed, a `plugin.toml`
manifest, and its own README.

## Plugins

| Plugin | What it adds | Requires |
| --- | --- | --- |
| [`bash-filter`](bash-filter/README.md) | Layers over the bash tool, `webfetch` and the permission prompt: rejects patch-printing `git diff` without `--no-ext-diff`, `git -C`, `rg` replacement and external-command modes, fetches to junk file-proxy hosts, and auto-accepts read-only `sed` prints. | maki 0.5.0 |
| [`greenpt`](greenpt/README.md) | The `greenpt` provider with a curated model table for GreenPT's OpenAI-compatible API, live pricing and a credit-balance `/usage`. | maki 0.6.0 |
| [`history`](history/README.md) | A `history` tool that lets the model read its own transcript, including archived pre-compaction windows and subagent transcripts. | maki 0.7.2 |
| [`inference-coop`](inference-coop/README.md) | The `inference-coop` provider, a member-governed gateway in front of Tinfoil, GreenPT and Regolo, with an allowance-and-credit-packs `/usage`. | maki 0.6.0 |
| [`notes`](notes/README.md) | A session-scoped `notes` tool and a `compact` tool, a `/notes` picker, save reminders as the context window fills, and a read-back after compaction. | maki 0.8.0 |
| [`strata`](strata/README.md) | The `strata` provider for a local Strata server, listing whatever model the server reports. | maki 0.6.0 |

Configuration details and the permissions each package requests are described
in the linked plugin READMEs. Developer and agent notes live in
[DEVELOPMENT.md](DEVELOPMENT.md), and in a `DEVELOPMENT.md` next to each
plugin's README where one exists.

## Install

Maki loads hand-placed packages from a Neovim-style package directory:

```
<maki-data>/site/pack/<group>/start/<name>/
```

On Linux `<maki-data>` is `~/.local/share/maki`, so the usual location is
`~/.local/share/maki/site/pack/local/start/`. Clone this repository and
symlink the plugins you want:

```sh
git clone https://github.com/sdroege/maki-plugins.git ~/src/maki-plugins
ln -s ~/src/maki-plugins/notes ~/.local/share/maki/site/pack/local/start/notes
```

Copying a directory works the same way. `maki.pack.add` installs the root of a
Git repository, not a subdirectory, so it does not work with this monorepo.
Use a symlink or a copy for the individual plugins.

Restart maki or run `/reload` after adding a package. A hand-placed package is
trusted like your own `init.lua` and receives exactly the permissions its
`plugin.toml` requests, with no approval prompt. Read that file before
installing.

Provider plugins also need their API key or endpoint configured. See the
individual README for the environment variables, `net_hosts` and any extra
maki setup.
