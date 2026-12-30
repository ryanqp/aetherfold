# Catalog, ability engine and PC table: implementation report (2026-12)

This covers the work that came from the "complete MTG card catalog, ability engine, effect execution & UI" brief and the
"PC-first platform and UI" requirements that followed. Everything below is on branch `new-playmat`, uncommitted, on top of
`main` at `02e7b2f`. All numbers were measured on this machine with Godot 4.7.2, in a scratch copy of the project so real
decks in `user://` were never touched.

## 1. What was already working

The brief described an older layout (`USE_ENGINE`, `match_state.gd`). Those were removed in AUDIT-021; the real path is
`table.gd` → `GameSession` → `RulesEngine`. That path already had:

- the whole turn structure, priority, the stack, combat (including dividing damage and bot blocks), state-based actions,
  layers (CR 613), the Commander rules (tax, commander damage, color identity);
- `OracleIr`, which reads Oracle text into IR for cards with no hand-written file, and `AbilityExecutor` / `card_effects.gd`
  with about 150 effect kinds, links (`if_link` / `if_not_link`), `MAY` and `CHOOSE` decisions;
- every CR 701/702 keyword listed in `KeywordDb` with a status; costs, special actions and alternative casts in
  `keyword_rules.gd`;
- deck import from Moxfield, Archidekt, Deckstats, TappedOut and plain text, with legality checks and `DeckStore`;
- a 35k-card catalog from an older Scryfall bulk, LAN/internet play for two seats, and 664 passing tests.

## 2. What was incomplete

- Targets were chosen automatically for people; a spell with no legal target could still be offered.
- Costs that make you choose (sacrifice, discard, return, tap N) were paid by the engine's own pick.
- Activated abilities had no menu entry of their own on the table; mana abilities that consume a card (Ashnod's Altar) were
  treated as ordinary activated abilities and could be spent by auto-pay.
- "You may <effect>" was read as mandatory.
- Doubling Season / Anointed Procession / Hardened Scales-style replacements, Panharmonicon-style extra triggers, Torpor
  Orb-style trigger stoppers and "choose a card name" (Pithing Needle) were either unread or, in Panharmonicon's case, listed
  as handled when nothing applied it.
- "X unless that player pays {N}" (Rhystic Study-style taxes) had no payer other than you.
- The catalog was from an older bulk, had five Role tokens stored as cards, lost Alchemy `A-` cards on a rebuild, and
  imports dropped the printing a player chose.
- The table had no right-click menu for hand cards, no inspector, no drag and drop, no keyboard shortcuts beyond Space /
  Enter / F8, and the hover preview sat over the middle of the board.

## 3. What was implemented

**Engine**

- People choose targets: `GameSession.target_prompt`; legal targets glow and the list docks at the side; a spell with no
  legal target isn't offered (CR 601.2c, `RulesEngine._missing_required_target`).
- Cost choices: `CostManager.choices` lists each choosing cost and its candidates; `GameAction.extra.cost_picks` carries the
  player's picks; `GameSession.cost_prompt` asks a person. The bot keeps the engine's pick.
- Mana abilities per CR 605.1a (as of 2026-09-25): no target, could add mana, not a loyalty ability, and nothing in it moves a card to or from a library (`IrLoader.is_mana_ability`).
  Auto-pay skips ones that consume cards (`_consumes_cards`); the card menu offers them by hand.
- `you may <effect>` is wrapped in `MAY {people_only}`; a person is asked, the bot says yes.
- Replacements (CR 614.1a, 616.1): `token_mult` (x2 / x3, creature-only, yours) and `counter_repl` (x2, +1, also counters a
  permanent enters with) through `RulesEngine.tokens_to_create` / `counters_to_put`.
- Triggers (CR 603.2d): `extra_trigger` for entering / dying / attacking / being dealt damage, `no_trigger` for stoppers,
  both counted in `TriggerManager.trigger_count` / `_trigger_stopped`.
- `CHOOSE_NAME` with `cant_activate` / `cant_cast` on `$chosen`; the name shows as a badge.
- `PAY_OPTIONAL who: TRIGGER_PLAYER` for "unless that player pays {N}".
- Fixes found while testing: Blood Artist could target its own controller (`effects_hostile` now looks only at targeted
  effects); a per-card parse cache in `CardDatabase` (`_read_oracle`).

**Catalog and import**

- Rebuilt from the 2026-11-22 Scryfall bulk: 35,631 cards (35,415 from the bulk, 216 Alchemy `A-` cards carried over and
  marked `not_in_bulk`); Role tokens are skipped by the builder and the loader. New fields: per-face images, `defense`,
  `produced_mana`, `token_names`.
- Imports keep the printing (set, collector number, Scryfall id) from Moxfield, Archidekt and text lists (`(SET) 123` and
  `[SET]`); the table shows that printing's art, and the back face's art for a transformed card.

**PC table** (`scripts/table.gd`, `scripts/ui/card_inspector.gd`, `scripts/ui/choice_dialog.gd`)

- Right-click any card (hand, battlefield, graveyard/exile piles) for its menu: Inspect, every way to play or use it, greyed
  out with the reason when it can't be used now, "Choose as the target" while targeting, attack items while declaring.
  The rival's cards offer Inspect only.
- `CardInspector`: a panel docked at the right edge (the board stays visible and clickable) with the card, its text, each
  keyword's note and CR number, usable action buttons and the lines the game can't play yet. It follows the board and closes
  when the card leaves.
- Hover: the enlarged card sits on the side away from the pointer (left while the inspector or a target list is open), with
  keyword notes and a warning for unplayed lines underneath.
- ⚡ marks your permanents with an ability you can use right now (legal and affordable), with a tooltip.
- Drag and drop: a hand card onto your side plays it; one of your creatures that can attack onto the rival's side joins the
  attack. Only creatures that can attack can be picked up.
- Keys: 1–9 pick on any choice screen (numbers shown on the options), Esc backs out one thing at a time (inspector, shortcut
  list, a cancellable choice, Override, attackers), A attacks / confirms, I inspects the selected card, F1 lists all
  shortcuts. Existing Space / Enter / F8 / F3 kept.
- Layout uses anchors and containers only (no screen sizes in code); the target list and inspector dock to the right edge
  at any resolution.

## 4. Files created

- `scripts/ui/card_inspector.gd`
- `tests/engine/catalog_play.gd` (helpers for suites that play real catalog cards)
- `tests/engine/test_engine_showcase.gd`, `test_engine_replacements.gd`, `test_engine_cost_choices.gd`,
  `test_engine_chosen_name.gd`, `test_table_targeting.gd`, `test_table_pc.gd`
- `docs/implementation-report-2026-12.md` (this file)

## 5. Files modified

Engine: `engine.gd`, `game_object.gd`, `abilities/ability_executor.gd`, `abilities/card_effects.gd`,
`cards/card_database.gd`, `cards/deck_list.gd`, `cards/ir_loader.gd`, `cards/oracle_ir.gd`, `costs/cost_manager.gd`,
`targeting/targeting_manager.gd`, `triggers/trigger_manager.gd`, `zones/zone_manager.gd`.
Import: `import/normalized_deck.gd`, `import/scryfall_resolver.gd`, `import/text_deck_parser.gd`,
`import/importers/moxfield_importer.gd`, `import/importers/archidekt_importer.gd`.
Session: `session/game_session.gd`, `session/table_view.gd`, `session/demo_setup.gd`.
UI: `scripts/table.gd`, `scripts/ui/choice_dialog.gd`, `scripts/scryfall_catalog.gd`.
Data and tools: `data/scryfall/catalog.jsonl`, `data/scryfall/meta.json`, `tools/build_catalog.gd`.
Tests: `tests/engine/test_engine_catalog.gd`, `tests/engine/test_engine_import.gd`.
Docs: `CLAUDE.md`, `docs/adding-a-card.md`.

## 6. Mechanics supported (new in this pass)

Player-chosen targets and cost choices; consuming mana abilities; optional effects; token and counter doubling and +1;
extra triggers on entering / dying / attacking / damage; trigger stoppers; naming a card and the locks that use the name;
"unless that player pays"; printings in imports. The 14 cards named in the brief are played through the real engine from
the shipped catalog in `test_engine_showcase.gd`: Lightning Bolt, Sol Ring, Swords to Plowshares, Counterspell, Llanowar
Elves, Goblin Bombardment, Rhystic Study, Blood Artist, Doubling Season, Panharmonicon, Craterhoof Behemoth, Skullclamp,
Cyclonic Rift and Grave Pact, plus edge cases (a target that's gone, an ability whose source is gone, no legal target, a
cost that can't be paid). Ashnod's Altar and other choosing costs are in `test_engine_cost_choices.gd`; Anointed
Procession, Parallel Lives, Hardened Scales, Ojer Taq, Torpor Orb and friends in `test_engine_replacements.gd`; Pithing
Needle and Meddling Mage in `test_engine_chosen_name.gd`.

## 7. Unsupported or partial

- A person's *triggered* ability picks its targets as it resolves, not when it goes on the stack (CR 603.3d).
- "Abilities of creatures you control trigger an additional time" (source-based, Annie Joins Up, Harmonic Prodigy) is not
  read; such lines are listed on the card as not played.
- CR 616.1 ordering of several replacement effects is picked automatically (most counters / tokens), not asked.
- Oracle coverage on the full catalog is 46.8% of cards fully read; every unread line is shown on the card (inspector,
  hover, History) rather than ignored.
- No photo-to-card scanning. Touch and small screens are not tuned (Android is paused).

## 8. Tests passed

- Before: 664 of 664.
- After the engine and catalog work: 728 of 728.
- After the PC table work: 742 of 742 in 62 suites (the 14 `table_pc` tests included), exit code 0.
- 15 bot-vs-bot games over 5 precons finished with no stalls or script errors.
- The table scene runs headless for 300 frames with no script errors.

## 9. Known issues remaining

- Exit-time warnings (leaked RIDs / ObjectDB instances) and "Unexpected NUL character" warnings while Godot imports were
  there before this work and don't affect play.
- The drag preview and the right-click popup can't be exercised headless; their handlers are tested directly.
- Online guests get the right-click menu through the host (`menu` net action); the ⚡ mark is drawn only at the host.

## 10. Next priorities

1. Choose targets for triggered abilities when they're put on the stack (CR 603.3d).
2. Read source-based "triggers an additional time".
3. Raise Oracle coverage, starting with the most common unread lines in `tools/coverage_report.gd`.
4. Ask the player to order replacement effects (CR 616.1) when the order matters.
5. Send the ⚡ set to online guests in the view.
