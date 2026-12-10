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
| `CREATE_CONTINUOUS_EFFECT` | `layer`, `mod`, `duration`, `query` | |
| `SCRY` | `n` | Loader accepts it; Opt still marks Scry `unparsed` |
| `LOOK` | `n` | |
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

## 6c. Effects in `engine/abilities/card_effects.gd`

Effect kinds added for cards that need more than the basic list: `MODAL` (choose N modes at resolution; `choose`, `repeat`, `both_if_commander`, `any_up_to`, `modes`), `POWER_DAMAGE_EACH`, `CAST_FREE_FROM_HAND` (`max_mv`), `PAY_OPTIONAL` (+ `if_link` gate on later effects), `GRANT_FLASH`, `GAIN_KEYWORD_CHOICE`, `BECOME_COPY`, `EXILE_CARD`, `GRAVEYARD_EXILED_WITH`, `REVEAL_TOP_CAST_FREE`, `EXILE_TOP_EACH_CAST_FREE`, `RIOT`. Value expressions also include `X`, `GREATEST_POWER` and `TARGET_POWER`. New gates: `if_link`, `if_exiled_creature`, `if_exiled_noncreature`, `if_trigger_subtype`. Rules read straight from Oracle text (no IR): "can't be countered" (`RulesEngine.cant_be_countered`), riot, Wayta's doubled damage triggers, Temple Altisaur's damage prevention, finality counters (`ZoneManager.move`).
