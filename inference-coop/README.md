# inference-coop

A maki plugin that adds the [Inference Cooperative](https://inference.coop)
as a provider: a member-governed gateway in front of several providers
(Tinfoil, GreenPT, Regolo) behind one OpenAI-compatible endpoint.

Model ids are `<provider>/<model>`, so a maki spec reads
`inference-coop/greenpt/glm-5.3`. The same model behind two providers stays
two ids, which is the co-op's point: you pick privacy (Tinfoil enclaves),
renewable energy (GreenPT) or publicly developed sovereign models
(Regolo).

## What it adds

- The `inference-coop` provider: its models become
  `inference-coop/<provider>/<model>` in `/model` and the picker.
- Curated rows for the 12 chat models, with context windows, vision support
  and thinking ladders, and prices read live from the co-op's gateway
  (the rows' own rates are the fallback when it does not answer).
- `/usage` from the co-op's own meter: the monthly allowance and any credit
  packs as two buckets, with the share of the cycle spent and the reset date,
  the same split the member dashboard shows.
- Thinking uses the standard `reasoning_effort` spelling, with each row
  spelling its own `thinking_fields` ladder: off sends `reasoning_effort =
  "none"` where the model accepts it, each named level sends itself, and a
  mode the row leaves out sends no field at all. The DeepSeek rows,
  gemma4-31b and mistral-small-4-119b switch thinking off with `"none"`, and
  both regolo thinking rows also leave it off when the level is omitted. The
  greenpt GLM rows accept `"none"` but their model still auto-reasons much of
  the time, so off there is best-effort. gpt-oss-120b reasons whether asked or
  not and accepts no `"none"`, so off clamps to `low`, the lowest rung of its
  ladder. Every ladder carries only values its own upstream serves, and a
  level a row does not spell clamps to the nearest declared one, so maki
  never sends a refusal - meaningful because since support#69 the gateway
  propagates a provider's refusal to the caller as a raw 400 instead of
  rerouting to the fallback chain. tinfoil/glm-5.3 is the looser kind: its
  endpoint accepts the whole OpenAI-style enum without documenting what the
  undeclared values mean (the co-op measured no ordering; litellm#12), so
  its row spells only the declared `low`, `high` and `max`, and off,
  minimal and medium clamp to `low` while xhigh clamps to `high`.

## Install

Requires maki 0.6.0 or newer.

Clone the repository and symlink this plugin into maki's package directory:

```sh
git clone https://github.com/sdroege/maki-plugins.git ~/src/maki-plugins
ln -s ~/src/maki-plugins/inference-coop ~/.local/share/maki/site/pack/local/start/inference-coop
```

Copying the directory works the same way. `maki.pack.add` installs the root of
a Git repository, not a subdirectory, so it does not work with this monorepo.
See the [repository README](../README.md#install) for other platforms and
details.

## Usage

Set `INFERENCE_COOP_API_KEY` to a member key from the
[dashboard](https://dashboard.inference.coop). The plugin sends it as a
bearer token. Point the slug elsewhere with `INFERENCE_COOP_BASE_URL` or
`providers.toml`.

The co-op can tune an individual member's allowance away from the documented
$15 standard; if yours differs, set `INFERENCE_COOP_ALLOWANCE` to the real
figure and the `/usage` split follows it.

API usage draws from the same monthly allowance as the co-op's chat. The
recorded prices are what the co-op pays the provider, not what you pay, so
maki's cost sums track co-op spend rather than a bill.

### The co-op's meter behind `/usage`

`/usage` shows the co-op's own meter, the number the dashboard shows, read off
the gateway with the key you already set: `GET /key/info` names the budget team
behind the key, and `GET /team/info` on that team carries the spend and the cap.
Both are LiteLLM management routes at the host root, so they are fetched on the
gateway's origin rather than under `/v1`. Team spend counts the chat and every
API key at once, which is what the co-op meters; what a single key has spent is
lifetime for that key and says nothing about the allowance.

Three things the gateway cannot tell an API key:

- The split between the monthly allowance and any credit pack. The co-op keeps
  purchased credit in its portal database and pushes only the sum to the
  gateway, so a $15 allowance plus a $10 pack reads as one $25 cap. `/usage`
  derives the split: the documented $15 standard allowance first, the packs
  from everything above it, with the pack line hidden while the cap says none
  were bought. The boundary between the buckets is derived, but the two lines
  always sum to what the gateway actually meters and enforces.
- The per-day and per-model history behind the dashboard's charts. `/spend/logs`
  answers to the co-op's master key, and the daily-activity routes refuse a
  member key outright, so `by_model_today` stays empty here.
- The allowance as a figure of its own. What the split assumes is the
  documents' $15 standard, which the co-op can tune per member and nothing on
  the gateway can report; `INFERENCE_COOP_ALLOWANCE` states the real one when
  yours differs. The window itself is the co-op's, 30 days pinned to your
  billing day, so the reset `/usage` reports is the gateway's, not a calendar
  month.

## Permissions

- `net`: calls `https://gateway.inference.coop/v1`.
- `env`: reads `INFERENCE_COOP_API_KEY`, and `INFERENCE_COOP_ALLOWANCE` when
  set.
- `net_hosts`: `gateway.inference.coop`.

## Development

Development notes live in [DEVELOPMENT.md](DEVELOPMENT.md).
