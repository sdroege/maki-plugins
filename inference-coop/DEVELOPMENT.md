# inference-coop development

Notes for developing and maintaining the plugin; [README.md](README.md) is
for users.

## Keeping the curated table current

The rows live in the `MODELS` table at the top of `plugin/main.lua`. Prices
are not really kept here: `list_models` reads the live per-token
costs off the gateway's `/model/info` route (a LiteLLM route at the host
root, reachable with a member key but documented nowhere, so it could be
closed without notice) and maki lets a discovered price outrank a row's. The
gateway meters each call at exactly those figures, EUR-quoted providers
included at the ECB daily rate, so a session prices at real co-op spend.
What follows is therefore about the fallback rates: the last figures that
stand in when the route answers nothing or the gateway is unreachable. Keep
them at what `/model/info` serves (the EUR lists at the ECB daily rate the
gateway booted with) so the fallback and the live overlay agree.

The curated table covers the co-op's chat models. Check these when the co-op
adds models or rates change:

- Member-facing model list, context windows, vision support:
  https://git.inference.coop/co-op/docs/src/branch/main/guides/models.md
- Authoritative pricing and the EUR list behind it:
  https://git.inference.coop/code/litellm/src/branch/main/config.yaml and
  https://git.inference.coop/code/litellm/src/branch/main/eur_prices.json
- Regolo's own catalogue and rates, for the pricing of regolo/* rows:
  https://regolo.ai/models (announcements: https://regolo.ai/pricing-update/)
- API usage and auth: https://git.inference.coop/co-op/docs/src/branch/main/guides/api-access.md
  (it documents the chat and completion endpoints only: the usage routes above
  are LiteLLM's own, and the docs list no usage endpoint for members)

The docs state the two stay in sync: models.md mirrors the config, and the
config's `model_info` is generated from `eur_prices.json`, the EUR list
prices. In practice they disagree, and each in its own way,
so read both before touching a row:

- The config carries an operator-only model models.md never shows
  (`tinfoil/nomic-embed-text`, scoped to the admin team for the co-op's own
  docs RAG).
- The config's comments record removals models.md no longer shows
  (greenpt/green-r and green-l, removed 2026-10 once GreenPT marked them
  "not recommended").
- The config declares four short route aliases members can pin
  (`deepseek-flash-green`, `deepseek-flash-tee`, `glm-flash-green`, `glm-tee`)
  that models.md never mentions. They are the same four upstream routes at the
  same prices, so they are not rows and `list_models` filters them out.

A row needs both sources behind it: drop it when either drops the model.

A dash for cached input is not always a rate that does not exist, and the
same goes for any other price that disagrees: when a co-op source and a
provider's own price list disagree, the co-op's sources win, because the
rows record what the co-op pays in dollars and that is what its spend
records show. The standing example is kimi-k3.1-pro: GreenPT cut its list
on 2026-12-15 while the gateway still metered the old figures until the
config adopted the cut, and the row moved exactly then. Check both before
recording 0.0.

GreenPT's list is https://docs.greenpt.ai/model-cards. The rule came from
cached input on greenpt/glm-5.3, where the config listed no cached rate and
models.md showed a dash while GreenPT billed 0.275 (both co-op sources list
the rate now and agree with the row). GreenPT and Regolo quote EUR, and those
list prices live in the config repo's eur_prices.json - the only source of
those numbers. The config's dollar fields for them are generated: fx_sync.py
converts the EUR list at the ECB daily reference rate at every boot, and the
gateway serves the synced figures over `/model/info` (1.0704 = ECB
2026-12-16 at the 2026-12-17 audit). The config also carries a pinned
generated figure as a fallback for a boot without the feed, named in its
header (FX_FALLBACK_USD, 1.0975 = ECB 2026-11-26), so it trails the served
rate between their re-pins. Before 2026-11-26 the co-op instead converted at
a fixed policy rate, FX 1.16, and a header that still said so sat over
numbers the boot sync had already moved. So greenpt/* and regolo/* rows sit
a little above the EUR figure on the provider's own page (the EUR list for
greenpt/glm-5.3 is 1.10/4.40/0.275, and the row says 1.17744/4.70976/0.29436,
the served ECB rate times the list, restated when it moves: 1.0733 went to
1.0704 at the 2026-12-17 audit, after the gateway had served it since
2026-12-16) and track the ECB rate with some lag - the row pin being
whatever `/model/info` serves on audit day.
Copying a provider's EUR numerals into a row under-states co-op spend by the
FX gap, which is the same mistake the co-op's own config header warns its
operators against. Tinfoil quotes dollars, so tinfoil/* rows match its list
directly. Regolo's own list is the per-token catalogue embedded
in https://regolo.ai/models (a `regolo_model_list` JSON blob in the page HTML,
mirrored by the visible pricing table), plus its rate announcements at
https://regolo.ai/pricing-update/.

The upstream lists settle prices only: which models are rows still comes
from the co-op's docs, since Regolo serves many models the co-op does not.
The tinfoil rows have no upstream list to fall back on, so for those the
co-op's sources are the last word.

Reasoning values come from the upstream provider's docs, not the co-op's:
GreenPT spells what each model accepts at
https://docs.greenpt.ai/reasoning, and the tinfoil rows mirror those values
for the same models. The one outlier is Tinfoil's deepseek-v4-1-flash:
its catalog declares the five rungs the co-op's config carries, and reads
off the model itself differ between builds - the build before the 1214 snapshot
refused the undeclared values with a 400 that also names an integer budget
form LiteLLM's schema refuses before Tinfoil sees it (the 2026-12-05
probes), while the 1214 snapshot answers every level 200
(probe-verified 2026-12-17), so the row keeps the catalog's five instead
of following a single build's acceptance. And never declare an
`openai.thinking` dialect for the slug: a declared dialect replaces the
per-row `thinking_fields` wholesale, and the `standard` one omits the field
on off, which leaves a reason-by-default model thinking after the user
asked for off.

Ids outside the table stay hidden from the picker: `list_models` filters
anything the table does not list, which also keeps the whisper and voxtral
speech models out.
