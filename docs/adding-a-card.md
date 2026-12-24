# Adding a card to `engine/cards/ir`

Printed name, mana cost, type line, and Oracle text come from the **catalog** (Scryfall / `CatalogSource`).  
`engine/cards/ir/*.json` is only the **rules IR**: what the engine actually does when you cast, tap, or trigger the card.

You do **not** need an IR file for:

- Basic lands (Mountain / Island / … get `{T}: Add {M}` automatically)
- Vanilla permanents that just sit on the battlefield

You **do** need an IR file if the card should draw, make tokens, counter, bounce, tap for non-basic mana, or fire a trigger.

Authored IR lives in `engine/cards/ir/` (Opt, Dragon Fodder, Krenko, burn, rituals, Sol Ring, …). This is how you add the next one.

## 1. Create the file

Put a JSON object in:

```
engine/cards/ir/<snake_name>.json
```

The file name is only for humans. The engine indexes the file by:

1. `"oracle_id"` if present, else
2. `"name"` lowercased (`"Dragon Fodder"` → `"dragon fodder"`)

`CardDatabase` looks up a catalog card the same way: oracle id first, then printed name. **The `"name"` field must match the catalog name exactly.**

`IrLoader.load_dir("res://engine/cards/ir")` runs at `CardDatabase.setup()`. Unknown keys on an **ability / cost / effect** object fail the load — do not invent fields.

## 2. Top-level object

| Field | Required | Meaning |
|---|---|---|
| `name` | yes (unless `oracle_id`) | Printed English name |
| `oracle_id` | optional | Scryfall oracle id; preferred if you have it |
| `abilities` | yes | Array of ability objects (may be empty) |

Anything else at the top level is ignored. `abilities` must be an array.

## 3. Ability object

Allowed keys (anything else is an error):

`ability_id`, `kind`, `costs`, `targets`, `effects`, `trigger`, `replacement`, `restrictions`, `text`, `unparsed`

| Field | Meaning |
|---|---|
| `ability_id` | Unique string for this ability (`"opt_draw"`) |
| `kind` | One of `SPELL`, `ACTIVATED`, `TRIGGERED`, `STATIC`, `REPLACEMENT`, `MANA` |
| `costs` | Array of cost objects |
| `targets` | Array of target slots (see below) |
| `effects` | Array of effect objects, resolved in order |
| `trigger` | Object used by `TRIGGERED` abilities |
| `replacement` | Object used by `REPLACEMENT` abilities |
| `restrictions` | Array (timing / “only as a sorcery”, etc.; often `[]`) |
| `text` | Oracle reminder; not executed |
| `unparsed` | `true` = store the text, **do not** run it |

Use `unparsed: true` when the reminder exists but the engine cannot do it yet (Opt’s Scry, Ponder’s reorder, Forgotten Cave cycling).

### Kinds you will actually use

- **`SPELL`** — the card’s spell ability (what happens when it resolves). Instants/sorceries need this. The `MANA` cost here should match the printed mana cost.
- **`MANA`** — `{T}: Add {R}.` (Forgotten Cave). Distinct from `ACTIVATED`.
- **`ACTIVATED`** — `{T}: …` that is not a mana ability (Krenko).
- **`TRIGGERED`** — “Whenever …, …” (Talrand). Needs a `trigger` object.

`STATIC` / `REPLACEMENT` are accepted by the loader; keep them `unparsed` unless you are extending those systems.

## 4. Cost object

Allowed keys: `kind`, `mana`, `from`

`kind` is one of:

| `kind` | Fields |
|---|---|
| `MANA` | `mana` — Scryfall-style string, e.g. `"{1}{R}"`, `"{U}{U}"` |
| `TAP` | no mana (the `{T}` symbol) |
| `ADDITIONAL_MANA` | extra mana (commander tax uses the engine, not this file) |

Example: tap plus nothing else:

```json
{ "kind": "TAP" }
```

## 5. Effect object

Allowed keys: `kind`, `params`

`params` must be an object. **Only the params listed for that kind are allowed.**

| `kind` | `params` | Notes |
|---|---|---|
| `DRAW` | `n`, `if_link` | Draw that many cards. `if_link` runs only after that decision was accepted |
| `SET_CHARACTERISTICS` | `if_subtype`, `subtypes`, `power`, `toughness`, `keywords`, `gain_abilities`, `duration` | Continuous effect on the source. `if_subtype` is checked when the effect resolves. `duration` is `PERMANENT` or `END_OF_TURN`. Does not rewrite the printed card |
| `EXILE_TOP` | `n`, `who`, `may_play` | Exile that many cards from the top of the effect controller's library. `may_play` `END_OF_TURN` lets that player play them until cleanup |
| `MAY` | `link`, `prompt`, `people_only` | Pause for a yes/no. Does not pick an answer. `people_only`: only a person is asked ("you may draw a card" read from Oracle text); the bot and non-interactive seats always say yes |
| `CHOOSE_NAME` | `nonland` | "As ~ enters, choose a [nonland] card name" (CR 201.3). A person picks from the public names on the table (opponents' first); the bot names an opponent's permanent with an activated ability, else their commander. Sets `GameObject.chosen_name` (badge "Named: X") for statics with `"name": "$chosen"` |
| `CHOOSE` | `choice`, `link`, `options`, `optional`, `prompt` | Pause for one of `options`. Does not invent an option |
| `PUT_COUNTER` | `name`, `n`, `target` | Add counters on the targeted object. A `+1/+1` counter is not a power change |
| `CREATE_TOKEN` | `token`, `count` | `token` is a `TokenCatalog` id. `count` is an int **or** a `{ "query": { … } }` |
| `COUNTER_SPELL` | `target` | Index into this ability’s `targets` array |
| `MOVE_ZONE` | `target`, `to` | `to` is a zone name (`HAND`, `GRAVEYARD`, …) |
| `ADD_MANA` | `mana` | e.g. `"{R}"`. Choices: `"{R|G}"` (one of), `"{W|U|B|R|G}"` (any color), `"{CI}"` (a color in your commander's identity) |
| `TAP` | `target` | |
| `UNTAP` | `target` | |
| `DEAL_DAMAGE` | `n`, `target` | |
| `LOSE_LIFE` | `n`, `target` | That object's controller loses `n` life. Not damage. |
| `GAIN_LIFE` | `n`, `target` | Omit `target` and the effect's controller gains `n` life. With `target`, that player (or that object's controller) does |
| `DESTROY` | `target` | CR 701.7. Goes to the owner's graveyard unless indestructible. Not a regenerate or "can't be destroyed" check beyond that |
| `PUMP` | `target`, `power`, `toughness`, `keywords`, `duration` | Temporary +X/+Y and keywords on one creature. `duration` defaults to `END_OF_TURN` |
| `SCRY` | `n` | Loader accepts it; Opt still marks Scry `unparsed` |
| `SHUFFLE` | `n` | |

### Tokens

`CREATE_TOKEN` `token` values that exist today in `engine/cards/token_catalog.gd`:

- `goblin_1_1_r` — 1/1 red Goblin
- `drake_2_2_u_flying` — 2/2 blue Drake with flying
- `soldier_1_1_w` — 1/1 white Soldier

A token is not its own IR file. Add a branch in `TokenCatalog.definition_for()`, then point a spell's `CREATE_TOKEN` effect at that id. Step by step: [adding-a-token.md](adding-a-token.md).

Krenko’s `count` is a query, not a number:

```json
"count": {
  "query": {
    "zone": "BATTLEFIELD",
    "controller": "SOURCE_CONTROLLER",
    "type": "creature",
    "subtype": "Goblin"
  }
}
```

## 6. Targets

Each entry is an object. Common shape:

```json
{ "id": 0, "kind": "SPELL_ON_STACK", "count": 1 }
```

```json
{ "id": 0, "kind": "PERMANENT", "count": 1, "query": { "type": "creature" } }
```

`id` is the slot index. Effects refer to it with `"target": 0`.

Known `kind` values in the authored cards:

- `SPELL_ON_STACK` — Counterspell / Cancel
- `PERMANENT` — Unsummon (`query.type = "creature"`)

Target `query` accepts `type`, `not_type`, `subtype`, and `controller`: `SOURCE_CONTROLLER`, `OPPONENT` ("you don't control"), or `ANY`.

## 6b. Cards you don't have to write

`engine/cards/oracle_ir.gd` (`OracleIr`) reads plain Oracle text into IR when a card has no `ir/*.json`. Hand-written IR always wins. Cards from any source (Moxfield, Archidekt, Scryfall) work this way: the engine finds the wording and responds.

**Instants and sorceries** are all-or-nothing: every sentence must match or the card stays unimplemented. **Permanents** are read line by line; a line that isn't understood is skipped and listed under "not coded" in History, and the card keeps its other abilities. Reminder text is ignored, the card's name / "this creature" becomes `~`, and ability words ("Landfall —") are stripped.

| Oracle wording | Becomes |
| --- | --- |
| `{T}: Add {G}.` / `{R} or {G}` / `one mana of any color` | mana ability |
| `Equip {N}` + `Equipped creature gets +X/+Y and has <keywords>` | `ATTACH` (sorcery speed) + static boost |
| `Other Dinosaurs you control get +1/+1`, `... of the chosen type` | static `STATIC` |
| `Dinosaur spells you cast cost {1} less` | static cost reduction |
| `When ~ enters / dies / attacks / deals combat damage to a player / is dealt damage` | trigger |
| `Whenever another Dinosaur you control enters / dies / attacks`, `you cast a <type> spell`, `you gain life` | trigger with a filter |
| `At the beginning of your upkeep / end step / combat` | step trigger |
| `deals N damage to <target / each opponent / each other creature>` | `DEAL_DAMAGE` / `DEAL_DAMAGE_EACH` |
| `Destroy target …`, `Destroy all creatures` | `DESTROY` / `DESTROY_ALL` |
| `Exile target …`, `Return target … to its owner's hand` | `MOVE_ZONE` |
| `Return target <type> card from your graveyard to your hand / the battlefield` | `RETURN_FROM_GRAVEYARD` |
| `Draw N cards`, `You gain / lose N life`, `Each opponent loses N life` | `DRAW`, `GAIN_LIFE`, `LOSE_LIFE` |
| `Create a Treasure / Food / Clue`, `Create a 3/3 green Dinosaur creature token [with trample]` | `CREATE_TOKEN` |
| `Put N +1/+1 counters on <~ / target / each creature you control>` | `PUT_COUNTER` |
| `<target> gets +X/+Y [and gains <keywords>] until end of turn` | `PUMP` |
| `Search your library for a basic land card, put it onto the battlefield tapped` | `SEARCH_LIBRARY` |
| `Scry N`, `Untap …`, `Counter target spell`, `~ fights target …` | `SCRY`, `UNTAP`, `COUNTER_SPELL`, `FIGHT` |
| `Prowess`, `As ~ enters, choose a creature type`, `~ enters with N +1/+1 counters` | built in |

| `~ costs {2} less to cast if it targets a Dinosaur you control` | spell discount (`cost_reduction_if_target`) |
| `enters tapped unless you control …`, "reveal a Mountain or Forest", "pay 2 life" | `EtbRules`, applied as the land arrives |

Keywords are looked up in `engine/cards/keyword_db.gd` (`KeywordDb`): each has a status (ENFORCED, READ, NONE or MISSING). Missing ones show in History as "(ward: not enforced yet)". When you implement one, change its status there. Reveal and pay-life choices have no prompt yet: revealing always happens when you can, life is paid while you have 8 or more.

Up to three targets per card; each is chosen one at a time. A person picks targets on the table (legal ones glow); the bot picks automatically (see CLAUDE.md). Not read yet: Auras, X costs, modal "choose one", conditional ("if ...") triggers, discover / monarch. Keywords are covered in §10. To teach it a new wording, add the pattern to `OracleIr._sentence` (or `_header` for triggers) and a row to `tests/engine/fixtures.gd`; to cover a card it can't read, write IR as below.

## 7. Triggers

Used when `kind` is `TRIGGERED`. Talrand:

```json
"trigger": {
  "on": "SPELL_CAST",
  "filter": {
    "controller": "SOURCE_CONTROLLER",
    "types": ["instant", "sorcery"]
  }
}
```

`TriggerManager` currently matches `on: "SPELL_CAST"` only.

## 8. Worked example: Dragon Fodder

This is a complete, executable spell — copy this shape for “do X on resolve”.

```json
{
  "name": "Dragon Fodder",
  "abilities": [
    {
      "ability_id": "dragon_fodder_spell",
      "kind": "SPELL",
      "costs": [{ "kind": "MANA", "mana": "{1}{R}" }],
      "targets": [],
      "effects": [{
        "kind": "CREATE_TOKEN",
        "params": { "token": "goblin_1_1_r", "count": 2 }
      }],
      "text": "Create two 1/1 red Goblin creature tokens."
    }
  ]
}
```

Opt shows a **partial** card: draw is implemented, Scry is `unparsed`:

```json
{
  "ability_id": "opt_scry",
  "kind": "SPELL",
  "unparsed": true,
  "text": "Scry 1."
}
```

## 9. Copy-paste template

Save as `engine/cards/ir/shock.json` (rename everything):

```json
{
  "name": "Shock",
  "abilities": [
    {
      "ability_id": "shock",
      "kind": "SPELL",
      "costs": [{ "kind": "MANA", "mana": "{R}" }],
      "targets": [{ "id": 0, "kind": "PERMANENT", "count": 1 }],
      "effects": [{ "kind": "DEAL_DAMAGE", "params": { "n": 2, "target": 0 } }],
      "text": "Shock deals 2 damage to any target."
    }
  ]
}
```

Then:

1. Make sure the catalog (or `DemoSetup` / `Fixtures` memory db) contains a card named **Shock**.
2. If you need a new token, add it to `token_catalog.gd`.
3. Add a test in `tests/engine/` (see `test_engine_ir.gd` for Fodder / Opt).
4. Run:

```
godot --headless --path . -s res://tools/run_tests.gd -- --suite=engine_ir
```

A load error from `IrLoader` (unknown key / unknown effect kind) means the JSON does not match the tables above — fix the file, don’t special-case the loader.

### Hideaway, mill, discard, surveil (BF-42)

| Oracle wording | Effect kind |
| --- | --- |
| `Hideaway N` | trigger on enter: `HIDEAWAY {n}` (exiles the best of the top N, rest to the bottom) |
| `play the exiled card without paying its mana cost [if creatures you control have total power N or greater]` | `PLAY_HIDDEN {min_total_power}` |
| `each opponent mills N cards` / `you mill N cards` | `MILL {n, who}` |
| `each opponent discards N cards` / `you discard N cards` | `DISCARD {n, who}` (auto-picks the cheapest) |
| `surveil N` | `SURVEIL {n}` (spare lands go to the graveyard) |

Fear, intimidate and skulk are enforced when blocking. Unread lines print as `UNIMPLEMENTED_MECHANIC: <Card> — <line>` in the Godot Output panel.

### Keyword abilities that are read (BF-44)

| Keyword line / sentence | What the engine does |
| --- | --- |
| `Exalted` | trigger `ATTACKS_ALONE`: the lone attacker gets +1/+1 |
| `Battle cry` | on attack, each other attacking creature gets +1/+0 |
| `Afterlife N`, `Annihilator N` | dies: N 1/1 Spirit fliers; attacks: defending player sacrifices N (they choose) |
| `Evolve`, `Renown N`, `Fabricate N` | counters (fabricate asks counters or Servo tokens) |
| `Undying`, `Persist` | returns from the graveyard with a +1/+1 / -1/-1 counter if it had none |
| `Cascade` | exile to a cheaper nonland card, cast it free (you choose) |
| `investigate`, `proliferate`, `explores`, `amass N`, `bolster N`, `populate` | sentences inside any trigger or spell |
| `Infect`, `Toxic N`, poison | poison counters, ten lose (CR 704.5c); infect damage to creatures is -1/-1 counters |
| `Shadow`, `Horsemanship`, "can't be blocked." | blocking restrictions |
| `Changeling`, `Affinity for X` | every creature type; cost reduction |

Everything in that list is now implemented; see §10.


## 10. All keywords (BF-45)

Every keyword in `KeywordDb` is READ or ENFORCED. Nothing needs IR; the Oracle line is enough.

| Where | What |
|---|---|
| `engine/cards/keyword_lines.gd` | Parses keyword lines into `CardDefinition.kw()` (kicker, flashback, escape, retrace, madness, miracle, dash, prowl, emerge, morph, ninjutsu, echo, suspend, cycling, convoke, delve, ward, crew ...). Costs are matched lower-case and returned upper-case. |
| `engine/keywords/keyword_rules.gd` | `plan()` works out the cost of a cast (kicker, alternative costs, hybrid, escape/retrace/emerge extras); `affordable_options()` is what the table shows as playable; `special_actions()` lists cycle, suspend, ninjutsu, turn face up and crew; `on_untap` / `on_step_begin` run phasing, suspend, rebound and dash. |
| `engine/abilities/keyword_effects.gd` | Effects for echo, cumulative upkeep, extort, enlist, flanking, rampage, ward, madness, miracle, adapt, connive, learn, incubate, support, manifest/cloak, suspect, goad, fateseal. |
| `GameSession.card_menu(id)` | The pick menu: ways to cast (only payable ones), special actions, activated abilities. `zone_menu()` lists flashback/escape/retrace casts from graveyard or exile. |

A card shows the gold "playable" border only when some cast option can actually be paid (colors, hybrid, Phyrexian life, convoke, delve, commander tax, cost reductions). To add a keyword: add its line pattern to `KeywordLines`, rules to `KeywordRules`, a row in `KeywordDb`, a fixture in `tests/engine/fixtures.gd` and a test in `test_engine_keywords_more.gd`.

### Also read now (BF-46)

- Additional cost "reveal a Dinosaur card from your hand or pay {1}" (`KeywordLines`, `reveal_or_pay`), searches that end "..., then shuffle" or say "that card".
- "Draw a card for each other Dinosaur you control", "Its controller creates / may search ..." after a destroy or exile (`for: "TARGET_CONTROLLER"`).
- "If you cast it [from your hand], ..." gates (`if_cast`, `if_cast_from_hand`, from `GameObject.cast_from`).
- "Enters tapped unless you control two or more basic lands" (`EtbRules` MIN_BASIC), "Creatures your opponents control enter tapped", "You may play an additional land on each of your turns" (`RulesEngine.extra_land_drops`).
- History lines carry the cards they name (hover shows the whole card); questions about specific cards (discover, cascade, scry, surveil, explore, fateseal, hideaway) show the card face in the pick screen (`PlayerDecision.show_ids`).

## 6d. Replacement and trigger statics (2026-12)

Read from Oracle text by `OracleIr._read_line` into `STATIC` abilities' `static_spec`; applied by `RulesEngine` and `TriggerManager`, never by card name.

| `static_spec` key | Oracle wording | Applied in |
| --- | --- | --- |
| `extra_trigger` `{on, subject}` | "If an artifact or creature entering the battlefield causes a triggered ability of a permanent you control to trigger, that ability triggers an additional time." / "Creatures entering ... cause triggered abilities ... an additional time" / dying / attacking / being dealt damage (CR 603.2d) | `TriggerManager.trigger_count` |
| `no_trigger` `{on, subject, opponents_only}` | "Creatures entering the battlefield don't cause abilities to trigger." (Torpor Orb, Hushwing Gryff) | `TriggerManager._trigger_stopped` |
| `token_mult` `{factor, creature_only, yours}` | "If an effect would create one or more tokens under your control, it creates twice that many of those tokens instead." (CR 614.1a, 111.1) | `RulesEngine.tokens_to_create` |
| `counter_repl` `{counter, on, yours, factor \| plus}` | "...twice that many of those counters are put on it instead" / "...that many plus one +1/+1 counters ..." (CR 614.1a, 122.6; order per CR 616.1 is picked for the most counters) | `RulesEngine.counters_to_put` (also counters a permanent enters with) |
| `cant_activate` `{"name": "$chosen"}` + `mana_too` beside it | "Activated abilities of sources with the chosen name can't be activated [unless they're mana abilities]." | `RulesEngine._activation_reason` |
| `cant_cast` `{"name": "$chosen"}` | "Spells with the chosen name can't be cast." | cast legality |

A "triggers an additional time" that names *sources* ("Abilities of creatures you control trigger an additional time") is not read and stays listed as not coded.

Effects that go with these: `PAY_OPTIONAL` takes `who` (`"TRIGGER_PLAYER"`: "Counter that spell unless that player pays {1}", "X unless that player pays {N}") and later effects gate on its `link` with `if_not_link`. A cost that makes you choose (sacrifice, discard, return, tap N untapped) is chosen by the player: `GameAction.extra.cost_picks` is `{cost index: [object ids]}` (`CostManager.choices` lists the candidates); without it the engine picks.

## 6e. More wordings read in the December 2026 coverage pass

Statics and restrictions (no card names anywhere; each with a test in `tests/engine/test_engine_oracle_batch1.gd` … `batch5.gd`):

| Key | Oracle wording | Applied in |
| --- | --- | --- |
| `cost_increase` `{amount, filter, who, targets_self}` | "Noncreature spells cost {1} more to cast", "Spells your opponents cast that target ~ cost {2} more" (CR 601.2f) | `RulesEngine.cost_increase` (a negative reduction) |
| `cost_reduction_if_target` (any target query) | "~ costs {2} less to cast if it targets a tapped creature" | `RulesEngine._own_discount`; the cost is planned again once targets are chosen |
| `cast_condition` from `OracleIr.cast_timing` | "Cast ~ only during combat / the declare attackers step and only if you've been attacked this step / after combat ..." | `RulesEngine._cast_forbidden` (`step_min`, `step_max`, `my_turn`, `attacked_me`, `spells_cast_min`) |
| `no_activate` on an Aura | "Enchanted creature can't attack or block, and its activated abilities can't be activated" | `RulesEngine.activation_locked` |
| conditions `saddled`, `attacking`, `blocking`, `kicked`, `self_subtype` | "attacks while saddled", "as long as it's attacking", "If ~ was kicked", "as long as it's a Wall" | `LayerManager.condition_met` |
| restriction `FROM_GRAVEYARD` | "{2}, Exile ~ from your graveyard: ..." (cost `EXILE_SELF`), "{2}{B}: Return ~ from your graveyard to your hand" (CR 113.6k) | `_activation_reason`, `_legal_activated`, the graveyard pile menu (`GameSession.zone_menu`) |
| restriction `ANY_PLAYER` | "Any player may activate this ability." (CR 602.2) | `_activation_reason`, `_legal_activated`, `GameSession.card_menu` |
| activation timing `{cond: cast_timing(...)}` | "Activate only during your upkeep / during combat / before attackers are declared" | `_activation_reason` |

New effects / params: `FREEZE` `self` and `while_source` ("doesn't untap ... for as long as you control ~"), `SWITCH_PT` (CR 613.4d),
`MOVE_COUNTERS` `name: "ALL"` (last-known counters), `COPY_TARGET_SPELL` `{target, n}` (CR 707.10), `MARK_TURN`
`{self|target, mark}` (e.g. `ignore_defender_turn`), `COUNTER_SPELL` `exile`, `DEAL_DAMAGE` `combat_partner`, `ADD_MANA`
`per_power`, `DELAY` `ref: "LAST_MOVED"` + action `RETURN_BATTLEFIELD` (flicker), `LOOK_TOP` `take.to` `GRAVEYARD` / `TOP`,
value exprs `TIMES_KICKED` and `BLOCKER_COUNT`, target kind `ABILITY_ON_STACK` (Stifle) and `stack_controller` on
`SPELL_ON_STACK`. Trigger keys: `vs_filter` (BLOCKS: what it blocks), `or_copy` (SPELL_CAST also on copies). Turn-based: the
"sacrifice at end of combat" mark (decayed, "When ~ attacks or blocks, sacrifice it at end of combat") is acted on as the end of
combat step begins.

Later in the same pass (tests in `test_engine_oracle_batch6.gd` … `batch9.gd`, `test_engine_dice.gd`):

- Dice (CR 706): "Roll a d20." with its result rows ("1—9 | ...", "20 | ...") is `ROLL_DIE {sides, table: [{min, max, effects, targets}]}`;
  rows are collected by `OracleIr.die_table` and read like modes; a table with an unreadable row leaves the roll unread.
- Triggers: `LEAVES_GRAVEYARD` with `batch` ("one or more cards leave your graveyard", once per batch, CR 603.2c), `DIES` with
  `damaged_by_self` ("a creature dealt damage by ~ this turn dies"; damage sources are kept in last-known information), `CRIME`
  (CR 700.13, `TriggerManager.check_crime`), `DAY_NIGHT_CHANGED`, `SACRIFICED` with `scope_self` ("When you sacrifice ~"),
  `BECOMES_TARGET` with `spell_only` / `by` (handled with ward in `KeywordRules.check_ward`), `TRANSFORMED` ("enters or transforms
  into ~"), plural "~ enter" for two-name cards. In a combat-damage-to-player trigger `ctx.player_id` is the damaged player.
- Effects: `WHEEL_SHUFFLE` (Timetwister), `TOP_OR_BOTTOM` (owner chooses), `LOSE_LIFE` n `HALF_LIFE_UP` / `HALF_LIFE_DOWN`,
  `SELF_TO_LIBRARY_SHUFFLE`, `DESTROY` / `DESTROY_ALL` `no_regen` (CR 701.19c), `DEAL_DAMAGE_EACH` `exile_if_dies`, `ADD_MANA`
  `same_times` ("three mana of any one color"), token `spec.rules` from 'It has "..."', `SEARCH_LIBRARY` filter
  `same_name_as_source` ("cards named ~"), `LOOK_TOP` reveal-and-take with `LOOK_TAKEN_MV`.
- Statics: `lose_types` + condition `devotion_lt` (Theros gods, CR 700.5) are now applied (they were read before but did nothing),
  "protection from red and from blue", "As an additional cost to cast ~, exile a creature card from your graveyard".
- "If that creature would die this turn, exile it instead" is now placed before the damage (state-based actions run as damage is
  dealt, so the old order never exiled anything).

Batches 10 and 11 (`test_engine_oracle_batch10.gd`, `batch11.gd`):

- Triggers: `SCRIED` + `also_on: SURVEILED` ("whenever you scry or surveil"), `DIES` with a `has_counter` filter (the counters come
  from last-known information), `CLASS_LEVEL {level}` ("When this Class becomes level 2", CR 716, fired by the level counter),
  `EXPEND {n}` ("Whenever you expend 4": `PlayerState.mana_spent_spells_turn`, counted as each spell is cast). A dies trigger
  about another creature carries `ctx.new_id` (the card in the graveyard, CR 400.7).
- Effects: `DAMAGE_ITSELF` ("deals damage to itself equal to its power"), `PUMP` with an `X` amount ("-X/-X"),
  `SACRIFICED_POWER` / `SACRIFICED_TOUGHNESS` for a creature sacrificed as a spell's additional cost (Fling, Bushmeat Poacher),
  `MARK_COMBAT_PARTNER` ("destroy that creature at end of combat", done as the end of combat step begins), `SWITCH_PT` `self`,
  `ADD_MANA` `same_times` as an amount ("X mana of any one color, where X is ~'s power"), `MUST_BLOCK {target, source_only}`
  ("Target creature blocks ~ this turn if able", CR 509.1c: checked in declare blockers and followed by the bot), `GIVE_CONTROL`
  ("Target opponent gains control of ~"), `RETURN_DIED` ("return that card to its owner's hand"), `ATTACH` `trigger_object`
  ("you may attach this Equipment to it"), `EXILE_TOP` for another player's library and X cards (the cards are yours to play),
  `EXILE_UNTIL_NONLAND` + `CAST_FOUND_FREE` / its `may_play`, value `LAST_MOVED_MV` ("that card's mana value").
- Statics: `goaded` on an Aura ("Enchanted creature gets +2/+2 and is goaded", CR 701.15), `extra_mana` on an Aura ("Whenever
  enchanted land is tapped for mana, its controller adds an additional {G}": a triggered mana ability, CR 605.1b, added as the
  land makes mana and counted by `RulesEngine.mana_slots`).
- Keywords: tokens "with decayed" get decayed's trigger and can't block (CR 702.147a, previously not enforced), "with changeling";
  the rest of the ability words (converge, domain, adamant, ...) are labels only.
- Additional phases (CR 500.8): `ADDITIONAL_PHASES {phases: ["COMBAT"] | ["COMBAT", "MAIN"]}` ("After this [main] phase, there is
  an additional combat phase [followed by an additional main phase]") is kept in `GameState.pending_phases` until the phase it was
  made in ends; `TurnManager._queue_additional_phases` then fills `GameState.step_queue` (the most recently made phase first, then
  the step that would have come next). A new beginning of combat step removes the last combat's creatures from combat;
  `GameState.combats_this_turn` backs the condition `first_combat` ("if it's the first combat phase of the turn") and ATTACKS
  `once_per_turn` reads "attacks for the first time each turn". Query key `attacked_this_turn` ("untap all creatures that attacked
  this turn").
- Batch 12 (`test_engine_oracle_batch12.gd`): `PUMP` `lose_keywords` ("Target creature loses flying until end of turn": a layer-6
  loss kept on the `ContinuousEffect` as `remove_keywords`, applied after the statics in timestamp order, CR 613.7), `PUMP`
  `moved` ("It gains haste" after a return), `PHASE_OUT {self|target}` (CR 702.26, attached Auras and Equipment go too), `SET_LIFE`
  ("your life total becomes 7"), `LOSE_GAME {who}`, `FREEZE` after "It doesn't untap during its controller's next untap step",
  `MARK_TURN no_regen_turn` ("can't be regenerated this turn"), ATTACKS `attacker_filter` ("one or more Vampires you control
  attack"), COMBAT_DAMAGE_TO_PLAYER `to_you` ("a creature deals combat damage to you").
- Batch 13 (`test_engine_oracle_batch13.gd`): battalion, ATTACKS with `others_min` / `others_filter` ("Whenever ~ and at least two
  other creatures attack"; the attack trigger's ctx carries `attacker_ids`); `PLAYER_CYCLED {who}` ("Whenever a player cycles a
  card", `TriggerManager.fire_any_player_event`); "enters or deals combat damage to a player" and "When ~ enters and at the
  beginning of your upkeep" become two triggers; "Tap it." / "Untap it." after an effect on ~; `SET_CHARACTERISTICS` for "~ has
  base power and toughness 3/3 until end of turn"; `MARK_GAME_TURN no_prevention` ("Damage can't be prevented this turn",
  `GameState.turn_marks`); "Scry 2, then reveal the top card of your library. If it's a creature card, put it into your hand."
  (the look chain with a scry first); conditions "your life total is less than 7" and `life_half_or_less`.
- Batch 14 (`test_engine_oracle_batch14.gd`): "Exile ~." on a permanent's own ability now exiles it (it used to only flag spells)
  and "Return it to the battlefield ... at the beginning of the next end step" brings it back; `DELAY` refs `DIED_CARD` and action
  `RETURN_HAND_FROM_GRAVEYARD` ("Whenever another ... creature dies, return it to its owner's hand at the beginning of the next end
  step"); tokens with prowess, and prowess granted by an effect triggers (`TriggerManager._prints_prowess` keeps a printed one from
  counting twice); `GRAVEYARD_INTO_LIBRARY {who}`; `LOOK_TARGET_TOP {target, may_move}` (the card is shown in a note only you see,
  `private_to`); condition `self_counter` (the Myojin); `EXILE_DIED` ("Whenever you sacrifice another creature, exile it"); DISCARDED
  `batch` ("Whenever you discard one or more cards", ctx.amount counts the batch); `YOU_DAMAGED` ("Whenever you're dealt damage")
  and DAMAGED for "a source deals damage to ~" with `who: DAMAGE_SOURCE_CONTROLLER` ("that source's controller"); "that many /
  that much" amounts (`EVENT_AMOUNT`); static `play_from_graveyard` ("You may play lands from your graveyard",
  `RulesEngine.can_play_from_graveyard`); the untap symbol `{Q}` as a cost; `DISCARD_ANY_DRAW most` ("Discard up to two cards, then
  draw that many cards"). On a trigger of the permanent itself, "it" after a target (or a returned card or a new token) now means
  that object, not ~ (`OracleIr._it_is_other`).
- Batch 15 (`test_engine_oracle_batch15.gd`): `MARK_TURN` marks `destroy at end of combat` on ~ ("When ~ blocks, destroy it at
  end of combat") and `block_extra_turn` / `block_any_turn` ("~ can block an additional creature this turn",
  `RulesEngine._extra_blocks`); `MARK_COMBAT_PARTNER frozen` ("that creature doesn't untap ..." on a block trigger); `UNTAP` /
  `TAP` `trigger_object`; "each player draws X cards"; "you lose that much life"; ATTACKS `to_you` ("Whenever a creature attacks
  you"); `PREVENT` `to: FROM_TARGET_n` (a shield on damage dealt *by* that object: Maze of Ith, "Prevent all damage target creature
  would deal this turn"). Prevented damage is no longer counted as dealt: `_mark_damage` returns what was dealt, so lifelink,
  deathtouch and "dealt damage" triggers only see that (CR 615.1).
- Reflexive triggers (CR 603.12): "<action>. When you do, <effect>" reads the effect with its own targets into a `REFLEXIVE
  {ability}` effect (`OracleIr._reflexive`); as it resolves it puts that ability on the stack (`TriggerManager._put_trigger`), so
  its targets are chosen after the action ("mill four cards. When you do, return target creature card ..." can return a milled
  card). After "You may X" / "You may pay {N}" it only triggers if the player did it (`if_link`).
- Also batch 15: `EXTRA_TURN who` ("Target player takes an extra turn after this one"), CARD_TO_GY_ANY ("Whenever a land card is
  put into your graveyard from anywhere", and "one or more ... cards are put into your graveyard from your library" with `batch` +
  `from_zone`), "~ can't be blocked as long as defending player controls an Island", "it deals that much damage to any target" on
  an Equipment's trigger (the creature is the source).
- Batch 16 (`test_engine_oracle_batch16.gd`): `BECOME_CREATURE` `target` and `subtypes` ("Target land you control becomes a 3/3
  Elemental creature with haste until end of turn. It's still a land."; `ContinuousEffect.add_subtypes` adds layer-4 subtypes to
  the ones it has); group "can't be blocked this turn" / "with power 3 or less can't block this turn" / "don't untap during your
  next untap step" (`FREEZE each`); "Double target creature's power"; "Target player draws a card, then discards a card"; "you
  may have it fight / deal ..."; Aura `must_attack` ("Enchanted creature attacks each combat if able") and "... and can't block";
  static `must_attack` with a query (Grand Melee); `DISCARD` cost with a card type in `mana` ("Discard a creature card:",
  `CostManager.discard_fits`); condition `attacking_alone`; `DAMAGE_DEALT` ("You gain life equal to the damage dealt this way",
  the damage after prevention); pronouns for a character on its own trigger ("put a +1/+1 counter on him"). Damage an ability
  deals to a player now gets lifelink (CR 702.15b), and `RulesEngine.damage_object` returns the damage dealt.
- Mana abilities: `spend_only` now comes from any "Spend this mana only to cast an instant or sorcery spell / artifact spells or
  activate abilities of artifacts / activate abilities" (`OracleIr._spend_only`: `query` for spells, `ability_query` and
  `no_spells` for abilities); "Activate only if you control a Plains or a Swamp" is a `cond` (the Verge lands); "{T}: Add X mana of
  any one color, where X is ~'s power" (`SELF_POWER` / `SELF_TOUGHNESS`).
- Granted quoted abilities (batch 17, `test_engine_oracle_batch17.gd`): 'Enchanted / Equipped creature [gets +2/+2 and] has
  "<ability>"' is a static `grant_text`; `LayerManager.abilities_for` gives the creature the abilities read from the quote
  (`LayerManager.granted_abilities`, "~" being the creature), activated and triggered alike. The line only counts as read when
  the whole quote reads (`OracleIr.quote_reads`).
- Batch 18 (`test_engine_oracle_batch18.gd`): static `dies_exile_query` ("If a creature an opponent controls would die, exile it
  instead", `ZoneManager._dies_exiled`, CR 614.6); `SELF_SHUFFLE_ON_RESOLVE` ("Shuffle ~ into its owner's library" at the end of a
  spell); "the upkeep of enchanted land's controller"; MAIN2 step triggers ("your second main phase"); `YOU_LOSE_LIFE` (+
  `first_each_turn`), `DICE_ROLLED`, DRAWS `who: OPPONENT` + `nth`; SPELL_CAST `from_hand`; ATTACKS `you_power_min` ("Whenever you
  attack while creatures you control have total power 8 or greater"); kinship (`TOP_SHARES_TYPE {link}`, the effect gated on it);
  `EXILE_FROM_HAND {who}` (that player picks); `ENCHANTED_BECOMES_TARGET` (an Aura's "whenever enchanted creature becomes the
  target of a spell or ability"); `MOVE_ZONE trigger_object` ("exile that creature", "return that creature to its owner's hand");
  `RETURN_SELF_FROM_GY finality`.
- Batch 19 (`test_engine_oracle_batch19.gd`): static `flash_cost` ("You may cast ~ as though it had flash if you pay {2} more to
  cast it": cast mode `flash_paid`, `KeywordRules.flash_for`; not `flash_for`, which is Yeva's "cast green creature spells as though
  they had flash" query); keyword lines `additional_life_x` / `additional_discard_x` ("As an additional cost to cast ~, pay X life /
  discard X cards [at random]": the cast menu lists one option per X, `extra.x`; life paid as an additional cost is now actually
  paid, `KeywordRules.pay_extras`); "All creatures get -X/-X until end of turn"; "Each other player loses X life".
- Batch 20: Clone and friends — static `enter_as_copy {query, add_types, add_subtypes, not_legendary, add_keywords, base_pt,
  plus_counters}` ("You may have ~ enter as a copy of any creature on the battlefield[, except ...]", CR 707.2 / 614.1c). The copy
  is made as it enters (`ZoneManager._enter_as_copy`, so the copied card's enter triggers fire); a person picks the permanent as
  the spell resolves (`enter_copy` decision), the bot takes the highest mana value. `GameObject.printed_def` keeps the card's own
  definition while it's a copy, so it's itself again in any other zone (also for `BECOME_COPY`). "Enters with N counters" lines
  are no longer triggers: abilities marked `trigger.enters_with` run as the permanent enters (CR 614.1c), so a 0/0 survives and
  Torpor Orb / Panharmonicon don't touch them (`TriggerManager._apply_enters_with`). Also `SKIP_TURN` ("you skip your next turn",
  `PlayerState.turns_to_skip`), "Creatures don't untap during their controllers' untap steps", "Prevent all damage that would be
  dealt to ~", "~ can't block creatures with power N or greater", "If you control two or more other lands, ~ enters tapped",
  `MANA_SPENT`, `SELF_COUNTERS` ("for each +1/+1 counter on it"; last known when it died), "~ is also a Cleric, Rogue, Warrior, and
  Wizard", "as long as ..., ~ gets +2/+2 and can't block", "investigate twice", depletion counters ("enters tapped with two
  depletion counters", "if there are no depletion counters on ~, sacrifice it").
- Batch 21: static `damage_by_toughness {query}` (+ `toughness_gt_power`, Doran / Ghalta: `RulesEngine._combat_amount`),
  `attack_despite_defender`, `no_lose_life` (Georgiou), colored taxes (`cost_increase.mana`, "Black spells you cast cost {B} more",
  `RulesEngine.colored_tax`), `SAC_UNLESS_DISCARD {type}`, `DESTROY self`, "two target X" (one slot each), "defending player /
  target opponent exiles the top N cards of their library", "~ can't attack if defending player controls an untapped creature with
  power 3 or greater", DIES `has_counter` for any player's creature, "that creature" on an enchanted-controller upkeep trigger.
- Batch 22: colors are layer 5 now (CR 613.1e): `GameObject.colors_now()` (an effect's `color_override` or the card's colors) is
  what Query, protection, fear / intimidate and the rest read; `SET_COLOR {target, colors, eot, colorless}` ("becomes white until
  end of turn", "the color of your choice"). `ADD_MANA keep_turn` ("Until end of turn, you don't lose this mana as steps and
  phases end", `GameState.turn_mana`); party size (`RulesEngine.party_size`, CR 700.8; `PARTY`, `cost_reduction_self.party`);
  DAMAGED `combat_only` ("is dealt combat damage"); "Untap ~ during each other player's untap step"; Darksteel Colossus's "If ~ would
  be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead" (`ZoneManager.move`);
  `EXILED_CREATURES` ("for each creature card exiled this way").
- Batch 23: `FIGHT a: SELF` for Vein Drinker's two-way damage; DELAY `ref: ALL_CREATED` ("exile them at the beginning of the next
  end step"); `cant_activate` by card type ("Activated abilities of artifacts can't be activated", Collector Ouphe); the
  `spells_cast_min` condition and its negation; `PUT_COUNTER each` with `has_counter`; `TAP_EACH` / `UNTAP_EACH` with `controller:
  TARGET_n` (resolved by `AbilityExecutor._each`); "add eight {C}"; `cost_reduction_self.greatest` (The Great Henge, Ghalta).
- Batch 24: keyword line `alt_pitch {color, life, not_your_turn}` (Force of Will, Force of Negation, Unmask; cast mode
  `alt_pitch`, one cast option per card that could be exiled, `extra.pitch_id`); static `flash_sac_cleanup` (Spider Climb: cast any
  time, sacrificed at the next cleanup if cast when a sorcery couldn't have been).
- Batch 25: `NEXT_SPELL_COPY {types, times, mv_max}` ("When you next cast an instant or sorcery spell this turn, copy that
  spell", `GameState.next_spell_copies`, a delayed trigger fired by `TriggerManager.on_spell_cast`); ADD_MANA `same_times` from an
  amount ("Add {B} for each charge counter on ~").
- Batch 26-28: "You may have ~ assign its combat damage as though it weren't blocked" (CR 510.1c; a person is asked before
  combat damage, the bot does it when it can't kill every blocker; Indomitable Might grants it); YOU_DAMAGED `source_filter`
  ("Whenever a creature deals damage to you, destroy it"); in an enchanted / equipped creature's trigger "it" is that creature (the
  Ordeals; condition `attached_counters`); `SACRIFICED_MV`; `cost_reduction.nth` ("The second spell you cast each turn costs {2}
  less").
- Batch 29: Curses (CR 303.4). "Enchant player" / "Enchant opponent" makes the Aura spell target a player; `AURA_ATTACH player`
  puts `TargetingManager.encode_player(pid)` in `attached_to`, and `SbaManager._check_auras` keeps it while that player is in the
  game. Triggers: BEGIN_STEP `whose: ENCHANTED_PLAYER` ("At the beginning of enchanted player's upkeep / draw step / end step",
  "that player" is them) and `ENCHANTED_PLAYER_ATTACKED` ("Whenever enchanted player is attacked", once per combat; ctx
  `attacking_player`); `SAME_FOR_ATTACKING_OPPONENT` ("Each opponent attacking that player does the same": the effects before it
  again, with the attacking player as controller, if they're your opponent).
- Batch 30: "That player may pay {2}. If the player doesn't, ..." (Smothering Tithe: `PAY_OPTIONAL who` + `if_not_link`);
  `SAC_UNLESS_SAC {query}` ("Sacrifice ~ unless you sacrifice a creature"); "unless that player pays {X}, where X is ~'s power"
  (`PAY_OPTIONAL x`, Esper Sentinel); "an opponent casts their first noncreature spell each turn".
- Batch 31: "Its controller may search their library for a basic land card, put it onto the battlefield [tapped]" (Assassin's
  Trophy, Erode); the Phantoms' "If damage would be dealt to ~, prevent that damage. Remove a +1/+1 counter from ~"
  (`RulesEngine.apply_prevention`); "Untap / Tap those creatures" after several targets; `SELF_EXILE_ON_RESOLVE time` ("Exile ~
  with three time counters on it": a card with suspend is suspended again, `MagicStack.resolve_top`).
- Batch 32: two-color discounts ("Red spells and white spells you cast cost {1} less", filter `any`); `cant_cast on_your_turn`
  (Kutzil); `prevent_color_to_you {color, n}` (the Spheres); "doesn't untap during your untap step if it has a depletion counter
  on it"; "~ escapes with a +1/+1 counter on it" (`ZoneManager._on_enter`, cast mode `escape`); restriction `TWICE_EACH_TURN`. A
  spell's damage to a player now names the spell on the stack as its source (it used to be the card's old hand id).
- Batch 33: an Aura's "Enchanted creature can't be blocked by black creatures" (`RulesEngine._block_text_allows`) and "gets +2/+2 as
  long as an opponent controls a black permanent" (condition `controls` with `controller: OPPONENT`); `REMOVE_FROM_COMBAT target:
  SELF` (Gustcloak); `FREEZE while_tapped` ("for as long as ~ remains tapped").
- Batch 34: adamant (`ManaPool.spent_amounts` → `marks.spent_amounts`, condition `spent_min {color | same, n}`); a kicked "instead"
  pump; "Spend this mana only to ..." on any mana ability line (peeled off in `OracleIr._read_clean`, kept only on MANA abilities);
  mana abilities can use `SACRIFICED_MV`, `SELF_COUNTERS` and `PARTY` amounts.
- Batch 35: static `choose_player {opponent}` ("As ~ enters, choose a player / an opponent": `GameObject.chosen_player`, set by
  `ZoneManager._enter_choose_player`; a person picks as the spell resolves when there's a choice); protection from the chosen
  player (True-Name Nemesis, `RulesEngine.protected_from`); `who: CHOSEN_PLAYER`; BEGIN_STEP `whose: CHOSEN_PLAYER`;
  `TRIGGER_PLAYER_HAND` ("the number of cards in their hand minus 4"); `DEAL_DAMAGE to_self`.
- Batch 36: restricted mana in the pool (CR 106.6). `ADD_MANA spend_only {query, abilities, ability_query, no_spells}` puts the
  mana in `ManaPool.restricted`; `RulesEngine.pool_spend_ok` / `_spend_spec_ok` say whether it may pay for the spell or ability
  being paid for (or asked about), `ManaPool.can_pay` / `pay` count it only then and spend it before unrestricted mana, and
  `mana_slots` / the auto-payer see it through `ManaPool.usable`. A trigger, loyalty ability or spell reads "Spend this mana only to
  ..." as that param (`OracleIr._clause`); a mana ability keeps it as a restriction on activating it, and its mana goes into the pool
  marked too, so what's left over can't buy anything else. `_spend_only` reads subtypes and supertypes ("Dragon spells",
  "legendary spells", "an Elf creature spell", "activate abilities of Dragons") and "cast spells". A line read sentence by sentence
  where some sentence isn't understood now counts as unread: the abilities that were read keep a `NOTE_UNREAD` for the rest
  (`OracleIr._read_whole_or_by_sentence`), and `CardDatabase.line_status` checks that note before the "covered" shortcut.
- Batch 37: "Creatures target player / opponent controls get ... / gain ..." (`PUMP each {controller: TARGET_n}`), damage to "each
  creature [and planeswalker] target player controls" and "each creature and planeswalker [you don't control]" (battles aren't
  modelled, so "..., and battle" stays unread); "one or two target X" (`_singular_rest`: a required slot and an optional one);
  "Return all <group> to their owners' hands"; "<group> gain <keywords> until end of turn" (`_event_subject` now reads a leading
  "other" as `other: true`, not a creature type); "... until your next turn" on a pump (`PUMP duration: UNTIL_YOUR_NEXT_TURN`,
  `ContinuousEffect.until_turn_of`, removed in `TurnManager._rotate_turn` as that player's turn begins, CR 611.2b); "gets -2/-0
  and loses flying"; gate `if_target_matches {target, query, spell}` ("Counter target spell if it's blue", Pyroblast); "Remove all
  counters from target permanent" (`REMOVE_COUNTERS any_kind`), "Remove two loyalty counters from each planeswalker"; "Each player
  draws seven cards / gains 2 life / mills X cards"; "you may pay {X}" (`PAY_OPTIONAL` asks for X, the bot pays the most, `ctx.x`;
  an X the card sets is passed as `x`); a "When you do" reflexive ability takes the rest of the ability's sentences (CR 603.12a).
  Modal modes now run each effect behind its gates (`AbilityExecutor.gate_passes`; a mode's "you may" is asked before any mode
  runs) - they used to skip every "if you do", condition and kicker gate.
- Batch 38: "[Scry N, then] reveal the top card of your library" followed by sentences the look-chain reader doesn't know:
  `REVEAL_TOP` (keeps `ctx.revealed_id`, and the card's mana value / power / toughness as `REVEALED_MV` / `REVEALED_POWER` /
  `REVEALED_TOUGHNESS`), gate `if_revealed {query}` ("If it's a creature or land card, draw a card"; decided the first time it's
  checked, since a draw moves the card), `MOVE_REVEALED {to, tapped}` ("Put it into your hand"); "draw cards equal to its power and
  gain life equal to its toughness" reads each half with its own X. General X pumps ("~ gets -X/-X", "Target creature gets +X/+0",
  "Each creature gets -X/-X", `_signed_amt`). "... until end of turn and can't be blocked / can't block this turn" adds
  `Unblockable` / `Can't block` to the pump it follows; "It / That creature / Those creatures can't block this turn" after targets.
  `LIFE_GAINED_TURN` ("the amount of life you gained this turn": `PlayerState.life_gained_this_turn` plus gains logged earlier in the
  same resolution, which TriggerManager hasn't tallied yet); "each opponent mills X cards".
- Batch 39: "Untap those creatures / them" after a group pump (`UNTAP_EACH` with the pump's query); "Put a stun counter on each of
  them" after targets; "put a +1/+1 counter on that creature" in a trigger about another creature (`trigger_object`); "target
  creature or Vehicle you control" (`{any: [type, subtype]}`); `CLASH link` and "If you win, ..." after a clash (CR 701.23);
  `RETURN_SELF_HAND` now also sends a resolving spell to its owner's hand instead of the graveyard (`ctx.hand_self`, MagicStack) and
  bounces a permanent's own source; `SHUFFLE_HAND_DRAW` ("Shuffle the cards from your hand into your library, then draw that many").
- Batch 40: `DISCARD_CHOSEN exile` ("Target opponent reveals their hand. You choose a nonland card from it [and] exile that card",
  "... a card from it with mana value 4 or greater"); fog shields `PREVENT to: PLAYERS` ("dealt to players this turn"),
  `YOU_AND_CREATURES`, and `FROM_QUERY {query}` ("dealt by nongreen creatures this turn", "dealt this turn by creatures target opponent
  controls": the group's controller is fixed as the spell resolves; `RulesEngine.apply_prevention`).
- Batch 41: "tap / sacrifice ~ unless you pay 1 life / {E}" (PAY_OPTIONAL life / energy, then TAP / SACRIFICE self); "you lose 2
  life for each card in your hand"; "~ deals 2 damage to you for each Treasure you control" (`_damage` reads "you"); "put a +1/+1
  counter on each creature each opponent controls"; condition `descended` ("if you descended this turn", CR 701.58:
  `PlayerState.descended_this_turn`, set by `ZoneManager.move` when a permanent card goes to its owner's graveyard) and
  "a permanent left the battlefield under your control this turn" (`permanent_left`); `SAC_UNLESS_SAC return_it` ("Sacrifice ~
  unless you return a land you control to its owner's hand"); damage to "each planeswalker".
- Batch 42: combat-damage triggers - "it deals that much damage to each other opponent / each creature that player controls"
  (query `controller: TRIGGER_PLAYER`, resolved by `AbilityExecutor._each`), "you and that player each draw that many cards", "that
  player loses life equal to the number of ...", "that player loses / gains X life"; counter amounts up to ten ("put six +1/+1
  counters on ~").
- Batch 43: `SEARCH_LIB_GY_NAMED {name}` ("search your library and/or graveyard for a card named <name>, reveal it, and put it
  into your hand. If you search your library this way, shuffle": the graveyard copy first, else the library, shuffled); library
  searches accept "reveal that card" and "a basic land card or a Gate card" (filter `any`).
- Batch 44: "If ~ was kicked, it deals 4 damage [to that creature] instead" (the first DEAL_DAMAGE gets `if_cond {kicked: false}`,
  the kicked one `if_kicked`); "deals 2 damage to each of two targets / target creatures"; "deals 2 damage to any target and 1
  damage to any other target" (separate slots; a target already chosen isn't offered for the next); "deals 2 damage to target player
  and [1 damage to] each creature that player controls"; "Put a -1/-1 counter on that creature" after a target.
- Batch 45: CREATE_TOKEN `attacking` ("... tokens that are tapped and attacking", "... token with vigilance that's attacking": put
  into combat against the player the source attacks, CR 506.3 - never declared, so no attack triggers); PUMP `created` (the tokens
  this ability just made: "That token gains haste until end of turn and attacks this combat if able" - `Must attack`).
- Batch 46: condition `spells_kind_min {kind, n, another}` ("if you've cast another spell / a noncreature spell / another blue
  spell / a historic spell this turn"; `PlayerState.spells_this_turn` now also records each spell's colors, `legendary` and
  `historic`; "another" doesn't count a permanent's own spell on its ETB). `cast_timing` accepts any "if <condition>" part ("Cast
  ~ only if you've cast another green spell this turn"); "Activate only as a sorcery and only if <condition>".
- Batch 47: `_general_query` reads "with a [+1/+1] counter on it" / "with one or more counters on it" (`has_counter` /
  `has_any_counter`); trigger header "a creature you control <group> deals combat damage to a player" for any group the subject
  reader knows.
- Batch 48: "As long as ~ is equipped / untapped / tapped, it gets +1/+1 and has vigilance" (the self-static reader takes "it" after
  the condition); condition "~ is renowned" (`self_counter: renowned`).
- Batch 49: Aura and Equipment clause lists (`_attached_clauses`, now also for "Equipped creature ...") read "and loses flying" (static
  `lose_keywords`: `LayerManager._static_mods` collects them and the snapshot applies them as the oldest keyword loss, so a later
  "gains flying until end of turn" still wins, CR 613.7) and "and can't be blocked" (Unblockable).
- Batch 50: an Aura's or Equipment's "[gets +N/+N and] can't be blocked [except] by <group>" - the pump is the static, the block rule
  is read from the text by `RulesEngine._block_text_allows` (now for Equipment and "except by" too; `CardDatabase._handled_elsewhere`
  marks the bare line).
- Batch 51: damage prevention by group. A permanent's static `prevent_damage` (one shield or a list) {to: SELF | ENCHANTED | YOU |
  QUERY + to_query | ANY, from: ANY | SELF | ENCHANTED | QUERY + from_query, combat_only}, checked by `RulesEngine._static_prevents`
  ("Prevent all damage that would be dealt to ~ by creatures", "... to creatures you control", "... dealt to and dealt by ~ /
  enchanted creature"); one-turn PREVENT `to: TO_QUERY` + `to_query` and `query` (the sources) - "... dealt to creatures this turn",
  "... to you this turn by attacking creatures" (`_source_group`: "sources you don't control" is any source of an opponent's, not
  only permanents; "attacking" is checked against the combat). Dawn Elemental's / Seraph of the Sword's printed rule now needs the
  whole sentence ("... dealt to ~."), so the narrower "... dealt to ~ by creatures" isn't mistaken for it.
- Batch 52: "You may tap another untapped <X> you control. If you do / When you do, ..." (PAY_OPTIONAL `tap_own {query}`: the
  payment is tapping one of your untapped matching permanents, so the payoff happens only when one was tapped; read only inside
  "you may", `OracleIr._may_body`); damage to "each creature [with / without flying] defending player controls".
- Batch 53: "create a 1/1 ... token, then attach ~ to it" / "Attach ~ to it." after a token (ATTACH `created`: the token this ability
  just made); "create a number of ... tokens equal to your devotion to <color> / the number of <group> / the number of opponents you
  have" (amount OPPONENTS).
- Batch 54: a sentence split on " and " / ", then " keeps a trailing ", where X is ..." for each half that uses X
  (`_clause_body`, `_mentions_x`) - "target opponent loses X life and you gain X life, where X is the number of +1/+1 counters on
  it" used to give the first half the X paid (0); "target player / opponent / each opponent loses X life"; "Those creatures gain
  <keywords> until end of turn" after a group effect; "Each creature you control <group> gains <keywords> until end of turn".
- Batch 55: library searches read "with mana value X or less" (filter `mv_max_x`, resolved by `_search_library` from the X paid or
  the "where X is" amount), "up to four ... ten / X cards" (SEARCH_LIBRARY `n` may be an amount) and "basic land cards and/or Gate
  cards" (filter `any`).
- Batch 56: 'Until end of turn, target creature [gets +2/+0 and] gains [keywords and] "<ability>"' (PUMP `grant_text`: the quoted
  ability, read by `LayerManager.granted_abilities`, is the creature's own while the effect lasts; the quote must read
  (`quote_reads`)). "When ~ dies, return it to the battlefield [tapped] under its owner's control" (RETURN_SELF_FROM_GY). Dies
  triggers now also look at the abilities the permanent had as it left (`TriggerManager._fire`, CR 603.10a), so a granted dies
  trigger fires - before, only the card in the graveyard was asked. "... return it ... with a +1/+1 counter on it" (`counter`).
- Batch 57: "As an additional cost to cast this spell, sacrifice a creature or pay {3}{B}" / "discard a card or pay {5}" / "pay
  {2} or sacrifice an artifact or creature" (KeywordLines `or_pay_sacrifice` / `or_pay_discard`; KeywordRules: "Cast" pays the
  mana, a second cast option `{or_pay_alt: true}` sacrifices the least valuable match / discards instead).
- Batch 58: "target opponent reveals their hand and you choose a nonland card from it. Exile that card." (one sentence for the reveal
  and the choice); "each opponent gains N life"; "each opponent creates <token>" (CREATE_TOKEN `for: EACH_OPPONENT`); "creatures in
  your party" as a count.
- Batch 59: '<group> have [keywords and] "<ability>"' for any group the subject reader knows that names a controller ("Sliver
  creatures you control have ...", "Other Elves you control have ...") and "Commander creatures you own" (Query `owner:
  SOURCE_CONTROLLER` + `commander`): a static `{scope: ALL, query, grant_text}` - LayerManager gives each matching permanent the
  quoted ability (`granted_abilities`) while the source is on the battlefield.
- Batch 60: "~ deals N damage instead" after a targeted damage (`OracleIr._damage_instead`): "If that creature is white or blue,
  ~ deals 4 damage to it instead." / "It deals 5 damage instead if that target is white and/or blue." / "If it's an artifact
  creature, ..." / "If that creature has a +1/+1 counter on it, ..." put `if_target_matches` (the first damage with `negate`) on
  both; "... instead if <condition>" / "If <condition>, it deals N damage instead." use `if_cond` (the first with `{not: ...}`).
  Kicker, gift and "as you cast" checks stay unread. `CardDatabase.line_status` reads a spell line that fails alone again after
  the line above it, the way `OracleIr._read` reads a spell's lines into one effect list (Brimstone Volley's morbid line).
- Batch 61: "[Until end of turn,] target creature loses all abilities and becomes a blue Frog with base power and toughness 1/1"
  / "... becomes a blue Dragon Illusion with base power and toughness 4/4, loses all abilities, and gains flying" / "... has base
  power and toughness 0/1" / "... becomes an Avatar in addition to its other types and gains ..." (`OracleIr._become_parts`): one
  PUMP with `lose_all` (ContinuousEffect.lose_all, layer 6: keywords and abilities given by the same or a later effect stay, CR
  613.7), `base_pt` (7b), `set_subtypes` (4: instead of its other creature types) or `add_subtypes`, `set_colors` (5, until end
  of turn). A permanent whose abilities are lost this way has no static abilities working (`LayerManager.timed_loss`, checked in
  the static source loops) and `loses_abilities` is true for it.
- Batch 62: combat damage triggers about the damaged player: "for each <permanent> they control / that player controls"
  (`_count_expr` with `controller: TRIGGER_PLAYER`; AbilityExecutor COUNT counts it through `_each`), "that player loses N life
  for each ...", "create a Treasure token for each ...", "put a +1/+1 counter on it for each ...", "create that many tapped
  Treasure tokens" (artifact tokens accept X), "investigate that many times", "<player> exiles the top N cards of their library"
  (EXILE_TOP, up to ten).
- Batch 63: "target Elf you control gains trample and gets +X/+X until end of turn" (gains before gets; the "target ... gets"
  readers leave such a sentence alone), "up to one [other] target creature gains K until end of turn", "you may have target
  Vampire get +2/+0 until end of turn" (MAY + PUMP; "have target ... get" after the MAY reader took "you may" off), "..., where X
  is one plus the amount of ..." (`add` on the count), "becomes a Bird with base power and toughness 1/1 and flying".
- Batch 64: "you may sacrifice another creature / discard a land card / exile a creature card (two cards) from your graveyard. If
  you do / When you do, ..." (`OracleIr._may_cost`, read first inside "you may"): PAY_OPTIONAL `opt_cost {kind: sacrifice |
  discard | exile_gy, query, n, other}` - the player picks what to pay with or declines (the bot pays with the least valuable),
  and what follows needs it paid; after a sacrifice "that creature's power" is the sacrificed creature's (SACRIFICED_POWER).
- Batch 65: soulbond statics (CR 702.95) "As long as ~ is paired with another creature, both creatures have K / each of those
  creatures gets +N/+N / has "<ability>"" - a static with scope `PAIRED` (`LayerManager.static_applies`: it and its partner while
  both are on the battlefield and paired with each other); conditions "~ is monstrous" (`self_mark`, KeywordActions marks it) and
  "~ is paired with another creature" (`self_paired`).
- Batch 66: "As long as <condition>, ~ can attack as though it didn't have defender" (static `attack_despite_defender_self`,
  `RulesEngine._defender_ignored`); conditions "~ has a counter on it" (`self_any_counter`) and "~ is enchanted or equipped".
- Batch 67: linked exile (CR 607.2a, 610.3). Every effect that exiles a card another line of the same card is about calls
  `AbilityExecutor._remember_exiled` (marks.exiled_with + `imprinted`). RETURN_EXILED ("When ~ leaves the battlefield, return the
  exiled card ...") looks the cards up by the id the permanent had on the battlefield: by the time it resolves the source is a new
  object (CR 400.7). "Exile that card until ~ leaves the battlefield" from a hand: DISCARD_CHOSEN `until_leaves` (back to the hand).
- **Unknown words.** `OracleIr._general_query` reads a group or target phrase word by word, and a word it doesn't know makes the
  phrase unreadable (`{}`). It must never fall back to "some subtype": "historic", "nonbasic" or "Artifact," as a subtype matches
  nothing, and the line would count as read while doing nothing. A subtype has to be in `SubtypeDb` (`canonical()` also knows the
  plurals), and `OracleIr.words_known` turns down any line whose IR still carries another one. Builders of new queries should go
  through `_general_query` / `_event_subject` rather than `_cap(word)`. What it reads now: comma lists ("artifact, creature, or
  land"), "historic", "basic" / "nonbasic", "outlaw", "commander", "without <keyword>", "white or blue", "creature or Vehicle"
  (`any`), "non-Vampire, non-Zombie" (`not_subtypes`, `not_colors`); in "artifact, enchantment, or creature with flying" only the
  creature needs the keyword.
- Qualifiers about the game around a permanent - `attacking`, `blocking`, `nonattacking`, `nonblocking`, `enchanted`, `equipped`,
  `modified` (CR 700.9) - are answered by `Query._matches` itself (`Query.situation`, through `GameObject.game`), so statics and
  triggers respect them too; a permanent that died answers from last known information.
- Also: "Whenever you cast a spell from your graveyard / from exile" (`from_zone`), "... a spell of the chosen color / type",
  "Return target spell to its owner's hand", "the number of colors among ..." (COLORS_AMONG), "differently named ..."
  (DISTINCT_NAMES), "can't be blocked by more than one creature" from an Aura or Equipment.
- **Targets.** A target slot with `optional: true` ("up to N target ...") can be left empty: the list holds `TargetingManager.NO_TARGET`
  (-1) in its place, so later slots keep their index. Stopping leaves the rest of the same group empty, and a slot nothing can fill is
  skipped (`RulesEngine._fill_empty_slots`). `any_number: true` ("any number of target creatures ...", read by
  `OracleIr._any_number_of_targets`) opens another slot after each choice; its effects carry `each_target: <first slot>` and are done
  once per target (`AbilityExecutor._repeat_for_targets`). `StackEntry.target_slots` keeps what each target had to be:
  `AbilityExecutor._check_targets` looks again as the entry resolves, drops the illegal ones, and with all of them illegal it doesn't
  resolve (CR 608.2b, a note in History). Strive ("costs {2}{U} more to cast for each target beyond the first") is a keyword line
  (`kw.strive`), and no further target is offered than can be paid for.
- Batch 68: Role tokens (CR 111.10, 303.7): `CREATE_TOKEN attach_to` with who the token goes on ({target}, {self}, {created}, {moved},
  {each}); the Roles are in `TokenCatalog.TEXT_TOKENS`, and `SbaManager._check_roles` keeps a player's newest one per permanent.
- "It" in an effect goes through `OracleIr._it_ref`: the token just made, the card just returned or manifested, the last permanent
  targeted, else the permanent whose ability this is. In an instant or sorcery it is never the spell (`_is_spell`).
- Granted ward ("Dragons you control have ward {1}"): a keyword "Ward {1}" in the snapshot; `KeywordRules.wards_of` lists every ward a
  permanent has and each one triggers. Condition `self_pt` ("if its toughness is 3 or less").
- Flavor words (CR 207.2d, "Teleport — {3}{W}: ~ phases out.") and ability words not in `OracleIr.ABILITY_WORDS` are stripped by
  `OracleIr.strip_ability_word`; dash labels with a meaning (boast, exhaust, max speed, channel, forecast, Case lines, Saga
  chapters, anything in `KeywordDb.KEYWORDS`) are kept for the code that reads them.
- Playing from the top of the library: static `play_from_top {lands, spells: [query]}` ("You may play lands and cast creature
  spells from the top of your library"); `RulesEngine.can_play_from_top` allows the top card only, to its owner; legal actions,
  land plays and casting accept it, the owner sees the card on their library pile (`TableView._revealed_top`), and clicking the
  pile after the draw lists what can be played from it.
- Also: `CANT_BLOCK_SOURCE` ("Target creature can't block ~ this turn"), `RETURN_ALL_GY {query, tapped}` ("Return all land cards
  from your graveyard to the battlefield tapped"), `DRAW` for target player X cards, `PUMP` "+X/+0", `REGENERATE` /
  `TAP` on the trigger object or ~, "its controller draws a card" (the player the trigger is about).
- Batch 69, prepared creatures (CR 722): the second face of a `prepare` card is `CardDefinition.prepare_spell`. `PREPARE` /
  static `enters_prepared` put a copy of that spell in exile (`ZoneManager.prepare`, `GameObject.spell_copy`); only the creature's
  controller may cast it (`can_play_from_exile`), casting it unprepares the creature, and `check_spell_copies` removes it when the
  creature goes. The creature's menu lists it. Condition `self_mark: prepared`; "a prepared spell" is `{prepared_spell: true}`.
- `Query._matches` looks at what a permanent **is now** (`Query._now`, from `LayerManager.snapshot`): an animated land is a creature,
  counters count for "power 4 or greater", lost keywords are lost, a face-down permanent is a blank 2/2.
- "You may <effect>" always asks: `OracleIr._wrap_may` puts a `MAY` in front of everything except the kinds in `ASKS_ITSELF`. A new
  effect that asks its own yes/no question belongs in that list.
- `BECOME_CREATURE` (`OracleIr._becomes_creature`): colors, creature types, "all creature types", keywords, X, a quoted ability;
  `only_creature` when no "It's still a land." follows. A sentence with a word it doesn't know stays unread.
- A copied spell keeps its targets (`same_targets`) unless "You may choose new targets for the copy" follows: then a person is asked
  as it resolves (`_pick_copy_targets`).
- Text is cut into sentences by `OracleIr.split_sentences`, which leaves quoted abilities whole. A quoted **static** ability stays
  unread: granted statics aren't applied yet.
- Costs "Exile two creature cards from your graveyard:" (`EXILE_FROM_GRAVEYARD`, `another|n|what`). "Activate only as a sorcery and
  only once each turn", "When ~ enters and whenever ..." (two triggers), "choose up to one —", "Then if ...". Conditions
  `creatures_died_min`, `player_hand`, `opp_more_hand`, `more_life_than_opp`, `opp_noncombat_damaged`; `if_target_matches` for "If that
  creature has power 4 or greater".
- `CardDatabase.line_status` and `unread_lines` cover **every face** (`CardDefinition.all_faces`), so a card counts as read only when
  its back, other half, adventure or prepare spell is read too.
- Batch 70, amounts worked out live. A query may carry `limits`: `{mv_max|mv_min|mv|power_max|power_min|power|toughness_*: <amount>}`,
  where the amount is any `{"expr": ...}` ("mana value X or less", "power less than ~'s power"). `Query._with_limits` asks
  `RulesEngine.amount_now(source, amount)` each time something is matched, so targets are checked again with the same numbers as the
  spell resolves. The entry being announced or resolved is `RulesEngine.amount_entry`.
- The reader does this with stand-in numbers: `OracleIr._mark_limits` puts a number from `LIMIT_BASE` where the text says X, the
  sentence is read as usual, and `_settle_limits` swaps the numbers for what they stand for. A stand-in that ends up anywhere it
  can't be swapped leaves the sentence unread. An effect's own number becomes `{"expr": ..., "now": true}` and is worked out as the
  effect begins (`AbilityExecutor._numbers_now`), so every effect kind takes a counted `n`, `count`, `power`, `toughness` or `times`.
- Casting a spell with {X}: the card's menu lists "Cast with X = n" for what can be paid (`KeywordRules.x_choices`). Plain "Cast"
  and the bot take the largest.
- Cost statics `cost_change` (on a permanent) and `cost_change_self` (on the spell): `{less|more, amount, who, filter, zones, not_hand,
  condition, not_casters_turn, nth_words, targets, per_target}`, read by `OracleIr._cost_change` and applied in
  `RulesEngine.cost_reduction`.
- More conditions: `attacked_me`, `day_night`, `opp_poison_min`, `draws_min`, `opp_graveyard_min`, `opp_spells_min`, `crime`,
  `graveyard_left`, `sacrificed`. "If you control a creature with power 4 or greater" looks at current power.
- "If ~ would be put into a graveyard from anywhere, exile it instead." (`ZoneManager.move`), and "All creatures able to block ~ do so"
  from an Aura, an Equipment or for a turn (`RulesEngine.lures_blockers`, mark `lure turn`).
- "Create an X/X token": the token's printed power and toughness are X (CR 111.3), not a 0/0 with counters.
- Every sacrifice goes through `ZoneManager.sacrifice(id)` (CR 701.21), never `move(..., GRAVEYARD)`: that is what "whenever you
  sacrifice" and `sacrificed` conditions see. An ability that sacrifices its own source remembers its counters, power and toughness
  in `entry.ctx` (`counters`, `self_power`, `self_toughness`, CR 608.2h).
- Paying: `KeywordRules.affordable_options` and `RulesEngine._auto_finish_payment` keep sources that only make a color the cost needs for
  last, and `TapMana` (`engine/mana/tap_mana.gd`) works out what a tapped land adds with "whenever you tap a land for mana" effects.
  A trigger that only watches one kind of land has `trigger.filter` on `TAPPED_FOR_MANA`.
- Lasting triggers: `WATCH` ("until end of turn, whenever ...", "whenever ... this turn") keeps a triggered ability for a while.
- Damage: `static.damage_mod` (doubling, "plus 2", "prevent 1 of it") lives in `engine/replacement/damage_mods.gd`. `SOURCE_DAMAGE` is the
  trigger for "a source you control deals damage to ...", with `to` for who or what was hit.
- `AS_PLAYERS` (`engine/abilities/seat_effects.gd`): "each opponent may sacrifice a creature. If they don't, ..." runs `do`, `then` and
  `else` once for each player with that player as "you" (`as_seat`). `who` can be `EXILED_OWNER` ("the exiled card's owner").
- `SEARCH` (`engine/abilities/search_effects.gd`): searches with several picks, other zones ("graveyard, hand, and library") and other
  players' libraries. `NAME_CARD` / `any_name` (`engine/abilities/name_effects.gd`): "choose a card name"; a person types the name.
- `JUST_MOVED`, `LIFE_LOST`, `COUNTERS_REMOVED`, `DAMAGE_DEALT`: "that many" / "that much" after an effect in the same ability.
  `AbilityExecutor.ONE_NUMBER` lists the kinds whose counted number is worked out once, as the effect begins.
- Playing exiled cards (`engine/abilities/play_effects.gd`, the header lists every kind and word):
  - `EXILE_TOP {link}`, `EXILE_UNTIL`, `EXILE_FROM` (hand or graveyard) and `GRAVE_CARD_MOVE {to: EXILE}` exile cards. What follows
    names them with `cards`: `IT` (just exiled), `ALL` (exiled by this ability), `WITH` (all "exiled with ~"), `TARGET_n`,
    `YARD:<who>`, `HANDS:<who>`, `MILLED`, `LOOKED` (after `LOOK_AT`).
  - `PERMIT` lets a player play them later (`until`: `TURN`, `NEXT_TURN`, `NEXT_END`, `EXILED`, `ANOTHER`; `n`, `filter`, `free`, `any`),
    `CAST_EXILED` offers them now, `COPY_CARD` makes copies to cast (CR 707.12), `EXILED_REST` puts the others somewhere.
  - The static `play_exiled_with` is "you may play cards exiled with ~". `RulesEngine.legal_actions` offers all of these from either
    player's exile pile and graveyard, and the table marks the pile with a gold star and a number.
  - A face-down exiled card is shown only to its `looker` (CR 406.3).
- What was exiled: gates `if_exiled` / `if_not_exiled: {filter}` ("If it was a creature card, ... Otherwise, ...") and the amount
  `{"expr": "EXILED", "stat": count|mv|power|toughness, "cards", "query", "max"}`.
- What something was before it left (CR 608.2h): `note_target` on the effect that removes it plus `if_target_matches {was}` after it ("If it
  was a Soldier, ..."), and `if_trigger_was: {query}` for the creature a dies trigger is about.
- Query key `put_there`: `BATTLEFIELD`, `LIBRARY`, `NOT_BATTLEFIELD` or `ANY` for "cards in your graveyard that were put there from the
  battlefield this turn". `exiled_with_self` is "target card exiled with ~".
- "You may X. If you do, Y": when X can turn out to do nothing (`OracleIr.CAN_FAIL`), Y waits for `did_link` (it really happened), not for the
  yes. `PAY_OPTIONAL.opt_cost` takes `or` for "sacrifice an artifact or discard a card".

## 6c. Effects in `engine/abilities/card_effects.gd`

Effect kinds added for cards that need more than the basic list: `MODAL` (choose N modes at resolution; `choose`, `repeat`, `both_if_commander`, `any_up_to`, `modes`), `POWER_DAMAGE_EACH`, `CAST_FREE_FROM_HAND` (`max_mv`), `PAY_OPTIONAL` (+ `if_link` gate on later effects), `GRANT_FLASH`, `GAIN_KEYWORD_CHOICE`, `BECOME_COPY`, `EXILE_CARD`, `GRAVEYARD_EXILED_WITH`, `REVEAL_TOP_CAST_FREE`, `EXILE_TOP_EACH_CAST_FREE`, `RIOT`. Value expressions also include `X`, `GREATEST_POWER` and `TARGET_POWER`. New gates: `if_link`, `if_exiled_creature`, `if_exiled_noncreature`, `if_trigger_subtype`. Rules read straight from Oracle text (no IR): "can't be countered" (`RulesEngine.cant_be_countered`), riot, Wayta's doubled damage triggers, Temple Altisaur's damage prevention, finality counters (`ZoneManager.move`).
