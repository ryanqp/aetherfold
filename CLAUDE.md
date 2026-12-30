# Aetherfold — guide for Claude

A fan **Magic: The Gathering Commander** table in **Godot 4.7** (GDScript). The goal: two friends duel with their own Commander decks (imported from Moxfield/Archidekt, later from card photos), over a room code, with the official rules deciding how cards and turns work.

## Layout

- `engine/` — headless rules kernel. **All gameplay rules live here.** Entry point `engine/engine.gd` (`RulesEngine`).
  - `zones/`, `stack/`, `priority/`, `turn/`, `combat/`, `mana/`, `costs/`, `targeting/`, `triggers/`, `replacement/`, `layers/` (CR 613), `sba/` (state-based actions, CR 704).
  - `abilities/ability_executor.gd` — runs IR effects (`DRAW`, `DEAL_DAMAGE`, `CREATE_TOKEN`, …).
  - `combat/attack_targets.gd` — attacking planeswalkers and battles, and a battle's defeat (CR 508.1b, 310): "is attacking you" asks `AttackTargets`, not `defender_of`.
  - Helpers next to it, each with its kinds in its header: `abilities/play_effects.gd` (playing exiled cards), `seat_effects.gd`, `search_effects.gd`, `name_effects.gd`, `choose_effects.gd`, `rare_effects.gd`, `spare_effects.gd`, `extra_effects.gd`; `mana/tap_mana.gd`, `mana/loose_mana.gd`, `replacement/damage_mods.gd`, `costs/cast_costs.gd`, `priority/bans.gd`, `keywords/lent_keywords.gd`, `keywords/borrowed.gd`, `keywords/player_wards.gd`.
  - `cards/` — `CardDefinition`, `CardDatabase`, `IrLoader`, `TokenCatalog`. `cards/ir/*.json` is per-card rules IR.
    - `cards/oracle_ir.gd` reads Oracle text into IR; its word helpers sit next to it, each saying in its header what it reads (`*_words.gd`: attach, attack, chosen, extra, fixed, grant, rare, spare, ward, copy, combat, cost, damage, dice, draw, energy, enter, event, if, instead, list, mana, more, odd, offer, pile, quote, seek, shield, short, small, split, stack, stat, tally, turn, type, zone, about, late, tail, fair, far, edge, rim, hem, nook, brim, crest, dune, mire, lark, wren, finch, robin, swift, tern, plover, heron, ibis, kite, dipper, merlin, osprey, avocet, gannet; each of these last ones is asked after the one before it, and the newest share `reading.gd` (their effects share `abilities/doing.gd`); `kite_rows.gd`, `linnet_rows.gd`, `dipper_rows.gd`, `merlin_rows.gd` and `osprey_rows.gd` hold wordings read as a whole). What they write is carried out by `abilities/*_effects.gd`, `combat/combat_rules.gd`, `layers/{lasting,holding,if_rules,type_changes}.gd`, `replacement/{shields,instead_rules,damage_mods}.gd`, `targeting/target_groups.gd`, `turn/turn_rules.gd`, `turn/puppets.gd` (controlling another player, CR 723), `keywords/rooms.gd`, `costs/{own_casts,zone_casts,cost_changes}.gd`, `triggers/turn_log.gd` and `triggers/events.gd`.
  - `import/` — deck import (Moxfield, Archidekt, Deckstats, TappedOut, plain text) + Commander legality; a deck's companion (CR 702.139) comes along and is checked by `CommanderValidator.companion_fault`.
  - `session/` — `GameSession` adapter between engine and UI, `TableView`, `DemoSetup`.
- `scripts/` — Godot UI: `table.gd`, `ui/main_menu.gd`, `net/game_net.gd` (LAN rooms, ENet + UDP beacon), autoloads `ScryfallCatalog`, `AppState`, `GameNet`.
- `scenes/` — `main_menu.tscn` (main scene), `table.tscn`.
- `tests/engine/` — `test_*.gd` suites (`extends McpTestSuite`), shared helpers in `fixtures.gd`.
- `tools/` — `run_tests.gd` (headless runner), `fetch_scryfall.py`, `fetch_card_images.py`.
- `docs/` — read before changing an area: `adding-a-card.md`, `adding-a-token.md`, `creatures-without-ir.md`, `testing.md`, `roadmap.md`, `migration-status.md`.

## Don't touch

- `addons/godot_ai/` — third-party editor plugin.
- `*.uid` files are Godot-generated; commit them alongside new scripts but don't hand-edit.

## Commands

Run from the repo root (folder with `project.godot`):

```
godot --headless --path . -s res://tools/run_tests.gd                         # all suites
godot --headless --path . -s res://tools/run_tests.gd -- --suite=engine_combat # one suite (suite_name(), not file name)
godot --headless --path . -s res://tools/run_tests.gd -- --suite=engine_combat --test=trample --verbose
```

Exit code 0 = all passed. In Claude's cloud workspace Godot 4.7 can be downloaded from GitHub releases to run the suites headless.

Scryfall catalog: ships in `data/scryfall/catalog.jsonl` and is read from `res://` (exported with builds; `data/scryfall/images/` is hidden from the exporter by its own `.gdignore`). Downloaded art is cached in `user://card_art`. Refresh: `python tools/fetch_scryfall.py` downloads the bulk file (to `AETHERFOLD_SCRYFALL_DIR`), then `godot --headless --path . -s res://tools/build_catalog.gd -- --src=<bulk .gz>` rewrites `data/scryfall/catalog.jsonl` (keeps every face of multi-face cards, drops art cards and tokens). Godot **4.7.x or 4.8** runs the tests.
Decks: `DeckStore` (user://imported_decks) writes atomically and never deletes a deck except on the player's request; tests must use `DeckStore.scratch("label")` and `wipe()`, never the real store.

## How rules are built

- **Cards are data, the engine is procedures.** Card names, cost, type line, Oracle text, P/T and `keywords` come from the Scryfall catalog row. Only behaviour the engine can't infer goes in `engine/cards/ir/<snake_name>.json`. Never add card-name special cases to engine or UI code.
- **IR schema is strict.** `IrLoader` rejects unknown keys on abilities/costs/effects. Allowed effect kinds and params are listed in `docs/adding-a-card.md` and `engine/cards/ir_loader.gd`. Use `"unparsed": true` for text the engine can't do yet.
- **Keywords come from the catalog**, not IR. Enforced today: haste, defender, vigilance, flying/reach, menace, first/double strike, trample, deathtouch, lifelink, indestructible, hexproof/shroud/protection-from-color (table in `docs/creatures-without-ir.md`). Use `RulesEngine.has_keyword(obj, "Name")`, which respects continuous effects.
- **Current characteristics come from `LayerManager.snapshot()`**, never straight off `CardDefinition`, so effects and counters apply.
- **Creature death is a state-based action** (`SbaManager._check_creatures`): call `engine.sba.check(engine)` after dealing damage instead of moving creatures to the graveyard yourself.
- Zone changes create a new object id (CR 400.7) — re-fetch objects after a move.
- What leaves the battlefield together sees each other leave (CR 603.10a): `GameState.move_group` numbers the moves of one instruction or one state-based-action pass, a ZONE_CHANGE event carries `old` and `group`, and `TriggerManager.gone_by_now` lists what had already left. Moves made one after another in a helper need no extra work; don't loop `ex._apply` for things that happen at once.
- A target on the stack is found with `StackEffects.on_stack(engine, target)`, which takes both ways a slot stores one (a plain stack id, or `TargetingManager.STACK_ID_BASE` + id in "spell or permanent" slots).
- What another player does inside an effect (`AS_PLAYERS` `do`) needs `"as_seat": true` on each inner effect; without it, it's still you doing it.
- A sacrifice is `ZoneManager.sacrifice(id)`, never a plain move to the graveyard: triggers and conditions about sacrificing depend on it.
- Cite Comprehensive Rules numbers (`CR 702.19`) in comments when implementing a rule.

## Adding a card or rule

1. Check whether a keyword or existing IR effect already covers it.
2. Add/extend IR per `docs/adding-a-card.md`; new tokens go in `TokenCatalog` (`docs/adding-a-token.md`).
3. Add test rows to `tests/engine/fixtures.gd` `memory_catalog()` (use `_keyword_creature()` for vanilla keyword bodies) and a test in the matching suite.
4. Update docs when you change what the engine enforces.

## Known gaps (as of 2026-12)

- ~29 cards have hand-written IR. Everything else is read from Oracle text by `engine/cards/oracle_ir.gd` (see `docs/adding-a-card.md` §6b–6e). Lines it can't read are listed in History ("not coded"); `tools/coverage_report.gd -- --cards=<rows.json>` lists them for a deck, `tools/catalog_coverage.gd -- --step=1` measures the whole catalog (2026-12-30: 100% of 32,643 Commander-legal cards fully read, which means every line is acted on, not that every card has been played; a line only counts when every sentence of it is read - a half-read line keeps a "Not coded yet" note and counts as unread, and so does a line with a word the reader doesn't know: subtypes are checked against `engine/cards/subtype_db.gd`), `tools/card_probe.gd -- --file=<names> --dump` shows one card's lines, the IR they became and which modes of a modal line are unread.
- An ability the reader writes that `IrLoader` turns down is never dropped quietly: it lands in `OracleIr.load_errors` (`catalog_coverage.gd` prints it as REJECTED) and its line counts as unread. An effect kind nothing carries out fails `engine_this_way.test_every_kind_of_effect_is_done_somewhere`.
- Keywords (cross-checked against the 2026-09-25 rules, see `docs/keyword-audit.md`): every CR 701/702 keyword has an entry in `engine/cards/keyword_db.gd` with a status (ENFORCED / PARTIAL / NONE for 1v1-irrelevant ones: Planechase, Archenemy, hidden agenda). `keyword_lines.gd` parses the keyword lines (costed, numbered, flags, level/station bands), `keyword_rules.gd` plans casts (alternative and additional costs, cast-from-graveyard/exile modes, timing), runs special actions (cycling, suspend, ninjutsu, plot, foretell, transmute, channel/forecast, unearth, scavenge, encore/eternalize/embalm, outlast, level up, station, saddle, fortify, reconfigure, crew, turn face up) and what a permanent cast a special way does as it lands (evoke, blitz, warp, offspring, squad, sneak, bestow, mutate). Keyword actions are in `engine/abilities/keyword_actions.gd`, precon effects in `precon_effects.gd`. Day/night, speed, the initiative, the monarch and the Ring are tracked; the life box shows them.
- Turn structure: additional combat and main phases (CR 500.8, `GameState.pending_phases` / `step_queue`, `TurnManager._queue_additional_phases`); playing lands and casting spells from the top of the library (`RulesEngine.can_play_from_top`, static `play_from_top`; click the library pile after the draw); phasing out; block requirements ("blocks ~ this turn if able", `RulesEngine.forced_block`).
- Commander damage (CR 903.10a): combat damage from a commander is tallied per commander in `PlayerState.commander_damage_from`; 21 from one loses the game (`SbaManager._check_commander_damage`). The table shows it under the life total (`TableView` player dict: `cmdr_damage`, `cmdr_need`, `lose_reason`), and the game-over banner (`table.gd` `_build_gameover`) names the cause.
- The table's pick menu (`GameSession.card_menu` / `zone_menu`) lists every legal cast mode, special action and activated ability of a card (abilities that can't be used now are listed greyed out with the reason). Decisions during resolution use `ChoiceDialog`. A person chooses their own targets: the legal ones glow on the table and the list docks at the side (`GameSession.target_prompt`); a spell with no legal target can't be cast (CR 601.2c). Costs that make you choose (sacrifice, discard, return, tap N untapped) open a cost prompt (`GameSession.cost_prompt`, `CostManager.choices`); the bot and tests pass `extra.cost_picks`. Targets of a person's *triggered* abilities are still chosen as the trigger resolves, not when it's put on the stack (CR 603.3d).
- Replacement and trigger statics read from Oracle text: token doubling (`token_mult`), counter doubling / +1 (`counter_repl`, CR 616.1 order is picked automatically for the most counters), "triggers an additional time" for entering / dying / attacking (`extra_trigger`, Panharmonicon-style; a rule about the trigger's source, like "abilities of Wizards you control trigger an additional time", is read too), trigger stoppers (`no_trigger`, Torpor Orb-style), "choose a card name" (`CHOOSE_NAME` with `cant_activate` / `cant_cast` on `$chosen`). "You may <effect>" asks the person (`MAY people_only`); the bot always says yes.
- The table is PC-first: right-click a card for its menu, I or "Inspect" opens the docked `CardInspector` (keyword notes with CR numbers, every way to use the card, unplayed lines), hover shows the enlarged card at the side away from the pointer with keyword notes, ⚡ marks your permanents with an ability you can use now, drag a hand card onto your side to play it and a creature onto the rival's side to attack, 1–9 pick on a choice screen, Esc backs out one thing at a time, A attacks, a click on a planeswalker or battle aims the creatures you picked at it, F1 lists the shortcuts (`table.gd` `SHORTCUTS`). Not tuned for touch or small screens yet (Android is paused).
- Catalog: 35,631 cards from the 2026-11-22 Scryfall bulk; `--keep=<old catalog>` on `build_catalog.gd` carries over rows the new bulk lacks (marked `not_in_bulk`, the 216 Alchemy `A-` cards). Rows carry per-face images, defense, `produced_mana` and `token_names`. Imported decks keep the chosen printing (set + collector number) and the table shows that printing's art.
- Blocking: against the bot you block via the table (the bot blocks with `engine/session/ai_blocks.gd`); in an online match each defender declares their own blockers (`GameSession.blocks_seat`, net action `blocks`).
- Combat damage: you divide your attackers' damage among several blockers (and the player, with trample) on the dividing screen; the bot, bands and single blockers are split automatically. First strike and regular damage are two steps with priority in between (CR 510.4). Bands (CR 702.22) are real: `engine/combat/bands.gd`. Another player can be the one who chooses attackers or blocks (`BLOCK_BOSS`, `WHO_ATTACKS`). "Divided as you choose" spells choose their targets and split together as they resolve.
- Online play (host + one guest, two seats): host and guest connect over LAN (room code) or the internet (host's public address, UPnP opens UDP 27777). `scripts/net/game_net.gd` holds the lobby (names, decks, ready, 3 s countdown), chat, and the version check (`PROTOCOL_VERSION`: bump it when an RPC changes). The host runs the whole game; the guest's table is a view (`TableView`) and sends actions that run on the host as that seat (`GameSession.as_seat`, `apply_net_action` in `scripts/table.gd`). Pinned: a player cap of 8 (needs a table that draws and routes more than two seats). The opponent never gets a response window unless they hold an instant-speed play (`GameSession._can_respond`).
- Mana abilities follow the 2026-09-25 wording of CR 605.1a (`RulesEngine.mana_does_more`, `MANA_RIDERS`): the card's menu lists those that do more than make mana, or use the card up.
- Choices "as ~ enters / transforms / is turned face up / becomes attached" are made before anything else happens (`AS_ENTERS`, `at_once` triggers, `KeywordRules.does_at_once`); a game can end in a draw (`state.winners` empty).
- Emblems and debts with something to activate sit beside the commander (`PreconEffects._ability_object`, `TableView._emblem_cards`). Serum Powder has its own mulligan button (net action `powder`). Cards that may go on top of the library instead wait in `state.diverted`.
- The cards of the first expansions (City in a Bottle, Golgothian Sylex, Apocalypse Chime: CR 206.3) are listed in `engine/cards/first_sets.gd`: data the rules themselves list.
- Modes, and the targets of "divided as you choose" spells, are chosen as the spell resolves (except spree, tiered, escalate and entwine).
- No photo-to-card scanning yet.

## Git

Branch off `main`, keep changes scoped, open a PR against `main`. Card names, art and rules text belong to Wizards of the Coast; code is MIT.
