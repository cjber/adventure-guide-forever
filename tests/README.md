# Tests

Every spec is a plain LuaJIT script run from the repository root (`luajit tests/<name>_spec.lua`). CI runs them all
with a glob, so a new `*_spec.lua` is picked up without being listed anywhere. None of them needs the game: the client
is stubbed in `harness.lua`. Checks that need the real client are manual and are listed in the PR.
`tests/laps_spec.lua` holds the fixed lap cases, and the eight random-character seeds run in one process each as
`tests/laps_seed_<n>_spec.lua`; shared setup and checks live in `tests/laps.lua`.

## Layers

| Layer | How it loads the addon | Use it for | Examples |
|---|---|---|---|
| Planner | `harness.model(ns)`: locale strings, geometry, Core with its client hooks stubbed, then `Planning/` in TOC order | eligibility, ordering and route rules on the test corpus, with no frames | `model_spec`, `route_order_spec`, `objective_names_spec` |
| Shown route | `harness.shown(ns)`: the planner plus the player's order and `Shown.Build` | what the route shows after skips and reordering | `shown_spec`, `order_spec` |
| Whole addon | `harness.load(options)`: every TOC file in order into a fresh client stub, then the login events | UI, events, guidance, integrations, slash commands | `ui_spec`, `tooltip_spec`, `report_spec`, `subscribe_spec` |
| Golden routes | `harness.load` for fixed characters, compared with `tests/golden/*.txt` | catching a route change you didn't mean | `plan_golden_spec` (`AGF_UPDATE_GOLDEN=1` rewrites them) |
| Contract | reads `types/Namespace.lua` and the vendored `fixtures/spf_types_API.lua` | AGF's mirror of Shortest Path's API at the pinned `SPF_SHA` | `contract_spec` |

`plan_bench.lua` is not a spec. It times every rebuild frame (`luajit -joff tests/plan_bench.lua`); it fails on its
call counts or a frame over budget, with three times the measured time allowed, and `AGF_BENCH_STRICT=1` checks the
budget as measured.

## Native adapter scenario

Run `python3 tools/forever_sim/fetch.py`, then `luajit tools/forever_sim/run.lua`. CI verifies the vendored simulator before running every `tests/sim/*_scenario.lua`.

The RestedXP scenario loads the integration module with real Blizzard frames and example secure action controls. It checks guide suppression, preserved anchors and action attributes, RestedXP-hidden controls, combat and gamepad input. It is a focused adapter test, not a complete TOC or RestedXP engine test. Full-addon native map-provider ownership remains tracked in #304; real RestedXP clicks need the PR’s live-client check.

## The harness

`harness.lua` builds a stub of the client big enough for the addon's frames, events, timers and APIs. Unknown frame
methods are errors, so each new client call is stubbed on purpose.

- `harness.load(options)` returns `h`. The options are listed above the function: `log`, `completed`, `player`,
  `charDB` and `db` (saved variables), `spf` (a Shortest Path profile: `"v1"`, `"v1+"`, `"ended"`, `"subscribe"`),
  `waypointui` (Waypoint UI loaded with its public API), `questiedb` (a synthetic QuestieDB), `planned`, `version`
  and more.
- `h.flush()` runs the queued timers and frames until nothing is due. Most specs call it after each action.
- `h.fire(event, ...)`, `h.Slash(text)`, `h.Click(frame)`, `h.Hover(frame)`, `h.HoverUnit(guid)`, `h.Type(box, text)`,
  `h.MovePlayer(map, x, y)`, `h.SetCombat(on)` drive the addon as a player would.
- `h.ns` is the addon's namespace, `h.G` its globals. `h.errors` collects every error the addon raised, and most specs
  end by checking that it is empty.
- `h.spf` counts Shortest Path calls; `h.spfAdvance`, `h.spfEnd(reason)` and `h.spfOther` move its journey on, and
  under `"subscribe"` its subscribers hear about it on the next frame (`h.spfNotify(changes)` calls them at once).
- `h.secrets` and `h.Secret()` stand in for values the client keeps secret; a stand-in errors on any use.

`ui_helpers.lua` has the shared lookups the UI specs use (find a button by its text, read a tracker block).

## Data

- `.corpus/quests.lua`, `.corpus/towns.lua` and `.corpus/books.lua` are the test corpus, built by
  `python3 tools/gen_corpus.py` from the sha-pinned QuestieDB release through the addon's own QuestieSource build,
  before the specs run. They are gitignored: QuestieDB's licence treats the pinned release's content as all rights
  reserved, so the corpus is never committed. The release downloads once into `tools/.cache`.
- `fixtures/client.lua` holds the hand-written facts only the client gives (objective counts, timed and elite flags)
  for the quests a spec names.
- `fixtures/characters.lua`, `dungeons.lua`, `skillup.lua` and `dun_morogh_live.lua` are smaller hand-written inputs
  for the specs that name them.
- `golden/` holds the golden routes and `layout.json`, the drawn panel that `scenes.lua` and `dump_diff.lua` compare
  against.

## Tools that live here

- `scenes.lua` prints what `tools/screenshots.py` draws, taken from the addon through the harness.
- `dump_diff.lua` compares an in-game `/agf dump` with `golden/layout.json`.
- `json.lua` writes stable JSON for both.
