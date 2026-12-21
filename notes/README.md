# notes

Session-scoped notes for maki: a `notes` tool the model uses to save
session state that must survive compaction, plus a `/notes` picker for the
user.

Notes live under `<state>/sessions/data/<session-id>/notes/`, so they
survive compaction and session resume, and are deleted together with the
session.
For cross-session, project-scoped notes use the built-in `memory` tool.

## What it adds

- `notes` tool: `list`, `read` (with line ranges; an unbounded read over
  20 KiB shows the note's newest part, since notes are a session log),
  `search`, `append`, `write`. Strongly consistent local files, capped at
  1 MiB per note. Limit-like arguments are clamped, never rejected. No
  model-facing delete. Replacing an existing note with `write` needs
  `force = true`, so updates default to `append`.
- A `compact` tool the model calls at a natural boundary to summarize the
  session itself, with the same free-form guidance input as `/compact`. A
  subagent calling it compacts its own conversation.
- A `context_usage` tool reporting the calling agent's own context: tokens in
  use, window size, percentage, and the room left. A subagent sees its own
  window, never the parent's. Pairs with `compact`. Needs maki 0.7.5 or later,
  and is skipped silently on older hosts.
- A `TurnComplete` listener that nudges the model to append important state to
  `notes` as the context window fills, at 40%, 60%, and 80% of the window
  (configurable), with hysteresis: each step fires once per crossing, one
  nudge per event even when a jump crosses several steps. The last step,
  at 85%, still asks to append and lightly mentions the `compact` tool;
  the remaining window is framed as usable context, not a deadline. Subagents
  are nudged too, addressed by the task id their events carry, and their state
  dies with the session that opened them.
- Prompt hints: a system-prompt nudge to save/read notes around compaction
  and to append rather than rewrite, and one to check `context_usage` while
  keeping notes appended as you go, so no early compaction is needed.
- An `agent.compact.before` layer that gives every automatic compaction one
  turn: the ask defers with a nudge to save notes, delivered as the model's
  next message, and the ask after that turn runs with a read-back naming the
  surviving notes. The same verdict adds the note filenames to the
  compaction summary's instructions, computed at the compaction moment so
  they are never stale. The host caps the defer to one per compaction, so
  the layer keeps no state. A manual `/compact` or an overflow recovery is
  obeyed at once, only read back. The summary alone is passive text the
  model can skim past; the read-back is a fresh message naming the files,
  which is what makes it actually happen. Subagent runs ride the same hook,
  so the save turn and read-back work without ever addressing them.
- `/notes`: a picker over the current session's notes. Enter opens a file
  in `$EDITOR`, Ctrl+D deletes.

## Install

Requires maki 0.7.2 or newer. The `context_usage` tool and its prompt hint
need maki 0.7.5 or later (0.7.5-dev builds count); older hosts load the
plugin without them.

Clone the repository and symlink this plugin into maki's package directory:

```sh
git clone https://github.com/sdroege/maki-plugins.git ~/src/maki-plugins
ln -s ~/src/maki-plugins/notes ~/.local/share/maki/site/pack/local/start/notes
```

Copying the directory works the same way. `maki.pack.add` installs the root of
a Git repository, not a subdirectory, so it does not work with this monorepo.
See the [repository README](../README.md#install) for other platforms and
details.

## Configuration

Defaults need no configuration. To tune the reminders, call `setup` from
your `init.lua`:

```lua
require("notes_helpers").setup({
  remind_steps = { 0.4, 0.6, 0.8, 0.85 }, -- nudge as context passes each fraction, at least three
  -- reminder_text = "custom nudge text", -- overrides every step's text
})
```

Each step nudges once per crossing and re-arms when usage falls below it or a
compaction runs. The roles are positional: the first step asks to start the
log, the one below the last to append before compaction, and the last
mentions the `compact` tool for a finished task without asking for it.
Middle steps ask to append the current state. `reminder_text` overrides
every step's text.

## Permissions

`fs_read` and `fs_write` cover the session's own notes dir and the `/notes`
picker. `agent`, `session_read` and `session_write` are the price of the
`agent.compact.before` layer, and the reminders need them too: waking the
session with a `notify` observation and asking for a compaction both cost
the same.

## Development

Development notes live in [DEVELOPMENT.md](DEVELOPMENT.md).
