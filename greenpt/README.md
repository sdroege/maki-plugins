# greenpt

A maki plugin that adds the [GreenPT](https://greenpt.ai) API as a provider.
GreenPT is an OpenAI-compatible endpoint whose `GET /v1/models` lists ids
without metadata, so a curated model table is the catalogue; `list_models`
drops an id the API no longer lists and overlays the live figures of
`GET /v1/pricing` on the rows that remain.

## What it adds

- The `greenpt` provider: its models become `greenpt/<model_id>` in `/model`
  and the picker. GreenPT is in the models.dev catalog, so the plugin takes
  over the `greenpt` name (listed as `providers = ["greenpt"]` in
  `plugin.toml`, shown in the install approval prompt) and receives the key
  saved for it.
- Curated rows for glm-5.3, glm-5.3-flash, kimi-k3.1-pro,
  deepseek-v4.1-flash-1214, deepseek-v4.1-flash-1017 and minimax-m3, with
  context windows, the output caps their cards declare, and vision and
  thinking support, plus GreenPT's own EUR rates per 1M tokens as the
  offline fallback - `list_models` prices every listing from the live
  `/v1/pricing` figures instead.
- `/usage` from GreenPT's credit balance, the one usage figure an API key can
  read: what is left of your prepaid credits, in EUR with a USD approximation.
- GreenPT bills no cache write, so `cache_write` is 0.0. It enables reasoning
  by default, so every row spells its own `thinking_fields` ladder: off sends
  `reasoning_effort = "none"`, each named level sends itself, and a mode the
  row leaves out sends no field at all, leaving GreenPT's own default in
  charge. Probes against the endpoint confirmed every row's ladder (the
  initial run on 2026-12-05, each widened row re-probed on 2026-12-16 after
  GreenPT's `/reasoning` table grew `xhigh` and `max`) and caught two quirks
  the rows spell out in their comments: the GLM-5.3 pair accepts `"none"`
  but still auto-reasons much of the time, so off there is best-effort, and
  minimax-m3 answers `"minimal"` exactly like `"none"`. A rejection still
  comes back as a 400 that names the accepted set, so the table can be
  checked against the endpoint with one call per model.

## Install

Requires maki 0.6.0 or newer.

Clone the repository and symlink this plugin into maki's package directory:

```sh
git clone https://github.com/sdroege/maki-plugins.git ~/src/maki-plugins
ln -s ~/src/maki-plugins/greenpt ~/.local/share/maki/site/pack/local/start/greenpt
```

Copying the directory works the same way. `maki.pack.add` installs the root of
a Git repository, not a subdirectory, so it does not work with this monorepo.
See the [repository README](../README.md#install) for other platforms and
details.

## Usage

Set `GREENPT_API_KEY` in your environment. The plugin sends it as a bearer
token. Point the slug elsewhere with `GREENPT_BASE_URL` or `providers.toml`.

### The credit balance behind `/usage`

GreenPT has no usage endpoint for API keys: the account portal's analytics sit
behind its login session and `/v1` answers 404 for `credits`, `usage` and
`balance` alike. What a key can read is the prepaid credit balance, which
GreenPT returns in the `X-Credits-Remaining` header of billed API responses -
but not of `GET /v1/models`, which omits it. The plugin reads it off the free
Mangrove discovery call `GET /v1/agents`, which carries the header, bills
nothing and keeps answering at a zero balance, so `/usage` still reports after
the credits run out.

That balance is all `/usage` can show, and only because there is nothing else
to ask for:

- No percentage: credits are a prepaid top-up that never expires, with no
  budget or window to divide by, so no reset is reported either.
- No spend, per-day or per-model history: those live in the portal's usage
  dashboard, which no key can reach.

The balance is EUR, GreenPT's billing currency; the USD figure in the detail
line converts at the same live ECB rate as the prices, falling back to the
pin when the feed does not answer.

## Permissions

- `net`: calls the GreenPT base URL and the ECB rate feed.
- `env`: reads `GREENPT_API_KEY`.
- `net_hosts`: `api.greenpt.ai`, `api.us.greenpt.ai`,
  `data-api.ecb.europa.eu`.

## Development

Development notes live in [DEVELOPMENT.md](DEVELOPMENT.md).
