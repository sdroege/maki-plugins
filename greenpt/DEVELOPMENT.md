# greenpt development

Notes for developing and maintaining the plugin; [README.md](README.md) is
for users.

## Keeping the curated table current

The rows live in the `MODELS` table at the top of `plugin/main.lua`. The
curated table covers GreenPT's recommended catalogue. Every `list_models`
run fetches `GET /v1/pricing` and overlays its live EUR rates per 1M,
context windows and output caps on the rows the table lets through, so a
GreenPT price change moves the cost lines without touching the plugin (the
endpoint is documented at https://docs.greenpt.ai/regions: per endpoint, so
a US base URL prices from the US list). The rows are the offline fallback
and the readable description; what no endpoint states remains the curation
job - the recommended catalogue itself, the tiers, vision and the thinking
ladders. Check these when GreenPT announces models or price changes:

- Model list, prices, context windows and limits:
  https://docs.greenpt.ai/model-cards
- Every release, price change and deprecation: the "Model changes" list at
  the bottom of the same page
- What `GET /v1/models` answers: https://docs.greenpt.ai/models
- What `GET /v1/pricing` answers: https://docs.greenpt.ai/regions
- Which `reasoning_effort` values each model accepts, and which reject
  `"none"`: https://docs.greenpt.ai/reasoning. A rejected value's 400 names
  the accepted set, so the page can be checked against the endpoint with one
  call per model.
- Token pricing overview: https://docs.greenpt.ai/pricing

The "Model changes" list is the place to start: newest first, it tracks every
release, price change and status change. A "New model" line there without a
model card or a `/v1/models` listing has nothing to curate yet, so wait for
the card - and a card alone is not enough when it is not a chat model: the
`metis` entry of 30 September 2026 now has a card, but it is a decision model
called through `POST /v1/systemone` rather than chat completions, and
`/v1/models` does not list it either, so it stays out of the table. A listing
is no guarantee either way: `/v1/models` still answers `minimax-m2.5`, the row
this table carried until October 2026, but its card is gone and no changelog
line records its removal, and without a card there is no rate, context window
or effort ladder to curate. Status changes mean different things:

- A deprecated id stops answering (`400 Unsupported model`) and drops out of
  `/v1/models`, so the picker loses it through `list_models` on its own - but
  remove its row anyway, or the table keeps claiming a price for it.
- A "not recommended" id still answers and still bills. The table
  deliberately carries only the recommended catalogue, so leave those out
  unless GreenPT moves one back.

Whatever the table does not list, `list_models` filters out, which is also how
the embedding, speech and rerank ids stay out of the picker. `/v1/pricing`
carries the not-recommended ids too, so it refreshes prices but never adds a
model.

Prices are GreenPT's EU endpoint list in EUR per 1M tokens - the US endpoint
(`api.us.greenpt.ai`) serves a subset at its own prices, and `/v1/pricing` on
that host answers with the US figures, so pointing `GREENPT_BASE_URL` there
prices from the US list; the plugin targets the EU default. GreenPT quotes
and bills in EUR while maki counts in dollars: every listing fetches the
European Central Bank's daily euro reference rate from its key-free SDMX
feed and converts the live figures at it. Only a listing where that feed
does not answer converts at the pinned `EUR_TO_USD`, which is also what the
fallback rows registered at startup carry. Keep the rows in EUR: writing
dollars into a row makes it unreadable against its model card, and two
conversions drift apart. The pin takes one edit to refresh:

```sh
curl -s "https://data-api.ecb.europa.eu/service/data/EXR/D.USD.EUR.SP00.A?lastNObservations=1&format=csvdata" | tail -1
```

GreenPT's own list prices are the thing to keep exact; the live `/pricing`
figures take care of that, and the pin only has to be current enough that a
listing without the ECB feed still means something, so refreshing it on a
table sync is enough.

When adding a model, copy the ladder straight off the `/reasoning` page and
spare a thought for the trap the table layout exists to avoid: never declare
an `openai.thinking` dialect. A declared dialect replaces the per-row
`thinking_fields` wholesale, and the `standard` one omits the field on off,
which leaves a reason-by-default model thinking after the user asked for
off. The rows are the only spelling maki sees, and that is the point.
