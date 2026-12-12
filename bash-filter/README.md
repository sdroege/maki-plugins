# bash-filter

A safety and convenience layer for maki's bash tool and permission prompt.
Hooks replace or extend what maki would do with a call, so bad shell
invocations come back to the model with a reason and a fix instead of
running.

## What it adds

- A guard on the bash tool's input that rejects:
  - `git diff` calls that would print a full external-diff patch, pointing
    at the same command with `--no-ext-diff`.
  - `git -C <dir>` calls, which point git at a directory other than the one
    the shell runs in, with a hint to pass that directory as the bash tool's
    `workdir` parameter instead.
  - `rg -r` and `--replace` calls, which run replacement mode rather than
    recursive search, and `rg --pre` and `--hostname-bin` calls, which run
    external commands hidden inside an argument.
  - `curl` and `wget` fetches to routify file-proxy hosts: URLs that leak
    from model-serving infrastructure into the context and always answer
    HTTP 403. Commands that merely quote such a URL are fine.
- The same host check on `webfetch` calls at input, before the permission
  prompt fires.
- A permission-prompt hook that auto-accepts `sed` invocations whose script
  only prints (`[addr[,addr]]p`), provided the shell cannot rewrite the
  script on the way to `sed`. In pipelines this stays exact: every stage
  must be allowed, so `git log -p | sed -n '400,900p'` is allowed only when
  the `git log` stage was allowed too.

## Install

Requires maki 0.5.0 or newer.

Clone the repository and symlink this plugin into maki's package directory:

```sh
git clone https://github.com/sdroege/maki-plugins.git ~/src/maki-plugins
ln -s ~/src/maki-plugins/bash-filter ~/.local/share/maki/site/pack/local/start/bash-filter
```

Copying the directory works the same way. `maki.pack.add` installs the root of
a Git repository, not a subdirectory, so it does not work with this monorepo.
See the [repository README](../README.md#install) for other platforms and
details.

## Permissions

The plugin only hooks input and permission slots; it never runs shell
commands, writes files or opens network connections. `plugin.toml` documents
each declared permission in a comment.

- `run`: the price of steering bash calls.
- `fs_write`: keeps the permission layer alive on edit and write prompts,
  which the host skips it from otherwise.
- `net`: pays the authority of the `webfetch` call the input layer steers.
- `session_read`, `session_write`: layers see conversation content both
  ways, the call they filter and the text the model gets back, and the host
  prices that on every tool layer, prompt layers included.
