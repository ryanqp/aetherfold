extends "res://engine/cards/reading.gd"
## Oracle text about what a creature was made of when it left, who may stop or repeat something, and cards played from odd places with a rule
## of their own. Asked by SwiftWords after its own; what it writes is done by TernEffects (abilities/tern_effects.gd).
## No class_name: preload it (SwiftWords.TernWords).

## [text that shows it's there, what it's found by, the plainer words] (ExtraWords.said_plainly)
const PloverWords := preload("res://engine/cards/plover_words.gd")
const TEXT_SAME := [
	["It also costs", "(?m)^(~ costs \\{\\d\\} less to cast if .+?)\\. It also costs (\\{\\d\\} less to cast if .+?)\\.", "$1.\n~ costs $2."],
	["Repeat this process until no one pays life", "(?i)starting with you, each player may pay any amount of life\\. repeat this process until no one pays life\\. each player creates a 1/1 black rat creature token for each 1 life they paid this way\\.",
		"You, then each other player, may pay any amount of life, again and again until no one does, for a 1/1 black Rat creature token for each 1 life."],
	["Repeat this process until no one puts a card", "(?i)starting with you, each player may put an artifact, creature, enchantment, or land card from their hand onto the battlefield\\. repeat this process until no one puts a card onto the battlefield\\.",
		"Players take turns putting artifact, creature, enchantment, or land cards from their hands onto the battlefield."],
	["this combat become unblocked", "(?i)remove ~ from combat and it can't block this turn\\. creatures it was blocking that had become blocked by only ~ this combat become unblocked\\.",
		"remove ~ from combat, unblock what only it blocked, and it can't block this turn."],
	["with the lowest mana value puts it onto", "(?i)each player chooses a card in their hand\\. then each player reveals their chosen card\\. the owner of each creature card revealed this way with the lowest mana value puts it onto the battlefield\\.",
		"Each player reveals a card from their hand, and the creature cards with the lowest mana value are put onto the battlefield."],
	["for as long as it has a", "(?i)each player puts an? (\\w+) counter on a creature they control and sacrifices the rest\\. each of those creatures can't attack you or planeswalkers you control for as long as it has a \\1 counter on it\\.",
		"Each player keeps a creature with a $1 counter and sacrifices the rest."],
	["sneak cost was paid this turn", "If (?:her|his|its|their) sneak cost was paid this turn, instead return that card to the battlefield\\.", "If ~'s sneak cost was paid this turn, return that card to the battlefield instead."],
	["that targets only a single creature, gain control of that creature", "gain control of that creature until end of turn\\. If it's your turn, untap that creature and it gains haste until end of turn\\.",
		"you take the creature it targets for the turn."],
	["by it and each creature it's blocking", "Choose target creature\\. If it's attacking, it can't be blocked this turn\\. If it's blocking, prevent all combat damage that would be dealt this combat by it and each creature it's blocking\\.",
		"Target creature slips by if it's attacking, or fights without harm if it's blocking."],
	["For each player, choose up to one target creature card in that player's graveyard", "For each player, choose up to one target creature card in that player's graveyard\\. Put those cards onto the battlefield under your control\\.",
		"Put up to one target creature card from each graveyard onto the battlefield under your control."],
	["until you exile X permanent cards", "exile cards from the top of your library until you exile X permanent cards, where X is the number of times ~ has mutated\\. Put those permanent cards onto the battlefield\\.",
		"put a permanent card from the top of your library onto the battlefield for each time ~ has mutated, exiling the others on the way."],
	["another player controls that shares a card type with it", "its controller chooses target permanent another player controls that shares a card type with it\\. Exchange control of those permanents\\.",
		"its controller exchanges it for target permanent of its kind another player controls."],
	["with the same mana value as that card", "discard a nonland card\\. If you do, search your library for a card with the same mana value as that card,",
		"discard a nonland card. If you do, search your library for a card with mana value equal to the discarded card's mana value,"],
	["for each other opponent, create a token that's a copy of ~", "for each other opponent, create a token that's a copy of ~ tapped and attacking that player, except it isn't legendary\\. Sacrifice those tokens at end of combat\\.",
		"a nonlegendary token copy of ~ attacks each other opponent until end of combat."],
	["create ~ Twin, a legendary", "create ~ Twin, a legendary (\\S+) (.+?) creature token\\. Exile that token when ~ leaves the battlefield\\. Sacrifice ~ when that token leaves the battlefield\\.",
		"create a legendary $1 $2 creature token named ~ Twin. Exile that token when ~ leaves the battlefield. ~ is sacrificed when that token leaves the battlefield."],
	["to each of those permanents and/or players", "If at least (\\w+) (\\w+) mana was spent to cast ~, instead ~ deals \\d+ damage to each of those permanents and/or players\\.",
		"Each of them takes all of it instead, given at least $1 $2 mana was spent to cast ~."],
	["it has base power and toughness 10/10 and gains trample, annihilator 2", "Until end of turn, it has base power and toughness (\\S+) and gains trample, annihilator 2, and haste\\.",
		"It has base power and toughness $1 until end of turn. It gains trample, annihilator 2, and haste until end of turn."],
	["If the card's mana value is", "If the card's mana value is (\\d+) or less", "If that card's mana value is $1 or less"],
	["if they entered or were cast from a graveyard", "if they entered or were cast from a graveyard", "if one or more of them entered from a graveyard or was cast from a graveyard"],
	["If you cast a spell this way, mana of any type", "you may play those cards\\. If you cast a spell this way, mana of any type can be spent to cast it\\.", "you may play those cards, and mana of any type can be spent to cast those spells."],
	["put it on the bottom of its owner's library instead", "you may cast an instant or sorcery spell from among cards exiled with it\\. If that spell would be put into a graveyard, put it on the bottom of its owner's library instead\\.",
		"you may cast an instant or sorcery spell from among cards exiled with ~ that goes to the bottom of its owner's library afterwards."],
	["then return a creature card put into a graveyard this way", "Destroy all creatures, then return a creature card put into a graveyard this way", "Destroy all creatures. Return a creature card put into a graveyard this way"],
	["If its mana cost contains {X}, it enters with", "If its mana cost contains \\{X\\}, it enters with a number of", "If its mana cost contains {X}, put a number of"],
	["If the player does, they create a", "that creature's controller sacrifices it at end of combat\\. If the player does, they create an? (.+?) creature token with defender\\.",
		"that creature's controller trades it for a $1 creature token with defender at end of combat."],
	["planeswalker's controller would gain life this turn", "If that player or that planeswalker's controller would gain life this turn, that player gains no life instead\\.", "That player or that planeswalker's controller gains no life this turn."],
	["If the creature had power", "If the creature had power (\\d+) or greater, create", "If that creature had power $1 or greater, create"],
	["gains trample if it's red, and gains vigilance if it's white", "Until end of turn, that creature gets \\+2/\\+0, gains trample if it's red, and gains vigilance if it's white\\.",
		"That creature gets +2/+0 until end of turn. That creature gains trample until end of turn if it's red. That creature gains vigilance until end of turn if it's white."],
	["then you may cast a spell from your hand with mana value less than", "draw a card, then you may cast a spell from your hand with", "draw a card. You may cast a spell from your hand with"],
	["from your hand with mana value less than or equal to that damage", "cast (a|an instant or sorcery) spell from your hand with mana value less than or equal to that damage without", "cast $1 spell with mana value less than or equal to that damage from your hand without"],
	["then you may cast a spell from each opponent's graveyard", ", then you may cast a spell from each opponent's graveyard without paying its mana cost\\. If a spell cast this way would be put into a graveyard, exile it instead\\.",
		". You may cast a spell from each opponent's graveyard without paying its mana cost, exiling it afterwards."],
	["You may put one of those cards onto the battlefield if it has the same name as a permanent", "You may put one of those cards onto the battlefield if it has the same name as a permanent\\.",
		"You may put a permanent card with the same name as a permanent from among them onto the battlefield."],
	["copy that spell if it targets a permanent or player", "copy that spell if it targets a permanent or player, and you may choose new targets for the copy\\. If you don't copy a spell this way, draw a card\\.",
		"copy that spell if it targets a permanent or player, otherwise draw a card."],
	["the difference between the chosen creatures' powers", "Choose exactly two creatures you control\\. You draw X cards and the chosen creatures get \\+X/\\+X and gain trample until end of turn, where X is the difference between the chosen creatures' powers\\.",
		"Two creatures of your choice you control get the difference of their powers as +1/+1s and trample until end of turn, and you draw that many cards."],
	["Sacrifice ~ and any number of creatures you control", "Sacrifice ~ and any number of creatures you control: (.+?), then exile ~ and those creature cards\\.", "Sacrifice ~, Sacrifice any number of creatures you control: $1. Then exile ~ and those creature cards."],
	["You may reveal it if it's a land card", "You may reveal it if it's a land card\\. Create a (.+?) creature token if you revealed it this way\\.", "If it's a land card, you may reveal it. If you do, create a $1 creature token."],
	["the player may put it onto the battlefield", "If it's an artifact, creature, enchantment, or land card, the player may put it onto the battlefield\\.", "If it's an artifact or creature or enchantment or land card, they may put it onto the battlefield."],
	["You may cast that card by discarding a card", "You may cast that card by discarding a card rather than paying its mana cost\\.", "Discarding a card pays for casting that card."],
	["Each opponent who does can't attack you", "Each opponent who does can't attack you during their next turn\\.", "Then each opponent who did can't attack you during their next turn."],
	["counter on the creature you control if it has power 4 or greater", "Put a \\+1/\\+1 counter on the creature you control if it has power (\\d+) or greater\\.", "The creature you control gets a +1/+1 counter given power $1 or greater."],
	["When you next attack this turn", "When you next attack this turn, ", "The next time you attack this turn, "],
	["sacrifices a creature of their choice that attacked or blocked", "that player sacrifices two of those creatures of their choice instead", "that player sacrifices two creatures of their choice that attacked or blocked this turn instead"],
	["next end step, put a +0/+1 counter on that creature for each 1 damage prevented this way",
		"Prevent the next (\\d+) damage that would be dealt to target creature this turn\\. At the beginning of the next end step, put a (\\S+) counter on that creature for each 1 damage prevented this way\\.",
		"Prevent the next $1 damage that would be dealt to target creature this turn and give a $2 counter at the next end step for each 1 prevented."],
	["counter on it for each 1 damage prevented this way at the beginning",
		"Prevent the next (\\d+) damage that would be dealt to any target this turn\\. If it's a creature, put a (\\S+) counter on it for each 1 damage prevented this way at the beginning of the next end step\\.",
		"Prevent the next $1 damage that would be dealt to any target this turn and give a $2 counter at the next end step for each 1 prevented."],
	["As long as ~ is enchanted, equipped, and has a counter on it", "As long as ~ is enchanted, equipped, and has a counter on it,", "As long as ~ is enchanted and ~ is equipped and ~ has a counter on it,"],
	["on top of their library in any order. That player draws a card at the beginning", "That player draws a card at the beginning of the next turn's upkeep\\.", "The owner of the first of those cards draws a card at the beginning of the next turn's upkeep."],
	["copy that card and you may cast the copy. That copy costs", "copy that card and you may cast the copy\\. That copy costs \\{(\\d+)\\} less to cast\\.", "copy that card and you may cast the copy for $1 less."],
	["You lose life equal to that card's mana value if ~ isn't saddled", "You lose life equal to that card's mana value if ~ isn't saddled\\. Otherwise, each opponent loses that much life\\.",
		"If ~ isn't saddled, you lose life equal to that card's mana value. If ~ is saddled, each opponent loses life equal to that card's mana value."],
	["creature and/or planeswalker cards in graveyards. ~ deals damage to you", "Choose any number of target creature and/or planeswalker cards in graveyards\\. ~ deals damage to you equal to the total mana value of those cards\\. Put them onto the battlefield under your control\\.",
		"Take any number of target creature and/or planeswalker cards from graveyards for damage equal to their total mana value."],
	["creature token named Lightning Rager. It has", "creature token named Lightning Rager\\. It has trample", "creature token named Lightning Rager with trample"],
	["if you haven't added mana with this ability this turn", "if you haven't added mana with this ability this turn, (you may add X mana of any one color, where X is [^.]+)\\.", "$1. Do this only once each turn."],
	["If they didn't put the card on top", "Choose target nonland permanent\\. Its owner may put it on top of their library\\. If they do, ~ deals (\\d+) damage to them\\. If they didn't put the card on top of their library, they put it on the bottom\\.",
		"The owner of target nonland permanent puts it on top of their library and takes $1 damage, or puts it on the bottom."],
	["You may exile ~ and four cards named ~ from your graveyard", "You may exile ~ and four cards named ~ from your graveyard\\. If you do, search", "You may exile four cards named ~ from your graveyard. If you do, exile ~ and search"],
	["each equal to the number of slime counters on ~.", "(creature token with \"~'s power and toughness are each equal to the number of \\w+ counters on )~", "$1@"],
	["draws an additional card for each", "that player draws an additional card for each (\\w+) counter on ~, then ~ deals damage to the player equal to the number of cards they drew this way\\.",
		"that player draws a card for each $1 counter on ~ and takes that much damage for them."],
	["When you search your library this way, put", "then shuffle\\. When you search your library this way, put", "then shuffle. When you do, put"],
	["that opponent may pay {X}, where X is the number of cards in their hand", "that opponent may pay \\{X\\}, where X is the number of cards in their hand\\. If they don't, they can't attack you this combat\\.",
		"that opponent can't attack you this combat unless they pay {1} for each card in their hand."],
	["Note a creature type that hasn't been noted for ~", "Note a creature type that hasn't been noted for ~\\. When you next cast a creature spell of that type this turn,", "Choose a creature type that hasn't been noted for ~. When you next cast a creature spell of the chosen type this turn,"],
	["and separate them into two piles. An opponent chooses one of those piles", "(Exile up to \\w+ target permanent cards from your graveyard) and separate them into two piles\\. An opponent chooses one of those piles\\. Put that pile into your hand and the other into your graveyard\\.",
		"$1. Two piles of them go to your hand and to your graveyard, as an opponent chooses."],
	["Then destroy all creatures of that type that player controls", "Then destroy all creatures of that type that player controls\\.", "Destroy all creatures of the chosen type that player controls."],
	["if life was paid to activate it, you may pay that much life again", "if life was paid to activate it, you may pay that much life again\\. If you do, copy that ability\\. You may choose new targets for the copy\\.",
		"if life was paid to activate it, you may pay that much life again to copy it."],
	["Then choose another attacking creature with lesser power", "Then choose another attacking creature with lesser power\\. That creature gains double strike until end of turn\\.", "Another attacking creature of your choice with lesser power gains double strike until end of turn."],
	["you may play that card without paying its mana cost", "you may look at the top card of your library\\. If it shares a creature type with ~, you may reveal it\\. If you do, you may play that card without paying its mana cost\\.",
		"you may look at the top card of your library. If it shares a creature type with ~, you may reveal it. If you do, the top card of your library is yours to play without paying its mana cost."],
	["exile each creature not chosen by any player this way", "Choose a creature you control, then each opponent chooses a creature they control with equal or lesser power\\. If you chose a creature this way, exile each creature not chosen by any player this way\\.",
		"Each player spares a creature, yours first and theirs no stronger, and the other creatures are exiled."],
	["When you discard a card this way", "Then you may discard a nonland card\\. When you discard a card this way,", "You may discard a nonland card. When you do,"],
	["If you don't, convert it", "If you don't, convert it\\.", "Without that, ~ converts."],
	["You may have ~ deal damage to that creature equal to the exiled card's mana value", "You may have ~ deal damage to that creature equal to the exiled card's mana value\\. If you don't, you may play that card until end of turn\\.",
		"~ deals damage to that creature equal to the exiled card's mana value, or you may play that card until end of turn."],
	["If an Equipment is put onto the battlefield this way", "If an Equipment is put onto the battlefield this way, you may attach it to a creature you control\\.", "You may attach it to a creature you control, being an Equipment."],
	["looks at the top three cards of your library and separates them", "target opponent looks at the top three cards of your library and separates them into a face-down pile and a face-up pile\\.", "target opponent makes a face-down pile and a face-up pile of the top three cards of your library."],
	["return that permanent card to the battlefield instead", "return that permanent card to the battlefield instead", "return that card to the battlefield instead"],
	["If a permanent you control would be put into a graveyard from the battlefield this turn, exile it instead. Return it", "If a permanent you control would be put into a graveyard from the battlefield this turn, exile it instead\\. Return it to the battlefield under its owner's control at the beginning of the next end step\\.",
		"Permanents you control that would be put into a graveyard this turn are exiled, and come back at the beginning of the next end step."],
	["Only creatures in the chosen piles can block this turn", "for each defending player, separate all creatures that player controls into two piles and that player chooses one\\. Only creatures in the chosen piles can block this turn\\.",
		"separate all creatures each opponent controls into two piles, of which only the one they choose can block this turn."],
	["then you may have ~ fight that creature", "choose up to one target creature you don't control with flying\\. ~ gets \\+X/\\+0 until end of turn, where X is (.+?), then you may have ~ fight that creature\\.",
		"~ gets +X/+0 until end of turn, where X is $1. You may have ~ fight up to one target creature you don't control with flying."],
	["to that creature's controller equal to the creature's power", "~ deals damage to that creature's controller equal to the creature's power", "~ deals damage equal to that creature's power to that creature's controller"],
	["if you've drawn more than one card this turn", "if you've drawn more than one card this turn", "if you've drawn two or more cards this turn"],
	["or if you control another", "If that creature's power is (\\d+) or less or if you control another (\\w+), gain control of that creature until end of turn, untap it, and it gains haste until end of turn\\.",
		"You take that creature for the turn, untapped and with haste, given its power is $1 or less or you control another $2."],
	["then attach it to that token", "to the battlefield, then attach it to that token", "to the battlefield attached to that token"],
	["it loses all abilities, and it can't attack or block", "choose (target Human or artifact an opponent controls)\\. For as long as ~ remains on the battlefield, gain control of that permanent, it loses all abilities, and it can't attack or block\\.",
		"gain control of $1 for as long as ~ remains on the battlefield. That permanent loses all abilities for as long as ~ remains on the battlefield. That permanent can't attack or block for as long as ~ remains on the battlefield."],
	["instead choose target creature card in your graveyard", "Choose target creature card in your graveyard with mana value (\\d+) or less\\. If ~ was cast using teamwork, instead choose target creature card in your graveyard\\. Return the chosen card to the battlefield\\.",
		"Return target creature card with mana value $1 or less from your graveyard to the battlefield. If ~ was cast using teamwork, instead return target creature card from your graveyard to the battlefield."],
	["If you sacrifice a snow Forest this way", "If you sacrifice a snow Forest this way, (.+?)\\. If you don't sacrifice a Forest, sacrifice", "If the sacrificed permanent was snow, $1. If you don't, sacrifice"],
	["whenever any of those creatures deals combat damage to a player, draw a card", "whenever any of those creatures deals combat damage", "whenever that creature deals combat damage"],
	["Cast the copies if able without paying", "Cast the copies if able without paying their mana costs", "You have to cast the copies without paying their mana costs"],
	["and can attack as though it didn't have defender", "Until end of turn, (target creature you control) gets (\\+\\d+/\\+\\d+), gains \"([^\"]+),\" and can attack as though it didn't have defender\\.",
		"$1 gets $2 until end of turn. It gains \"$3.\" until end of turn. It can attack this turn as though it didn't have defender."],
	["annihilator 1, and \"Whenever an opponent sacrifices", "(?m)^Equipped creature has menace, deathtouch, annihilator 1, and \"", "Equipped creature has menace, deathtouch, and annihilator 1.\nEquipped creature has \""],
	["equal to the number of differently named tokens you control", "exile a number of cards from the top of your library equal to the number of differently named tokens you control\\.",
		"exile the top X cards of your library, where X is the number of differently named tokens you control."],
	["mills a card for each 1 damage dealt to them", "that player mills a card for each 1 damage dealt to them\\. If the player mills at least one creature card this way, you draw a card\\.",
		"that player mills that many cards. If at least one creature card was milled this way, you draw a card."],
	["if that spell targets only ~, copy the spell for each other", "Whenever a player casts an instant or sorcery spell, if that spell targets only ~, copy the spell for", "Whenever a player casts an instant or sorcery spell that targets only ~, copy that spell for"],
	["its controller searches their library for a basic land card. Those players", "For each creature exiled this way, its controller searches their library for a basic land card\\. Those players put those cards onto the battlefield tapped, then shuffle\\.",
		"For each creature exiled this way, its controller gets a basic land card from their library onto the battlefield tapped."],
	["Each land played this way enters tapped", "exiles a card from their hand and may play that card for as long as it remains exiled\\. Each spell cast this way costs (\\{\\d\\}) more to cast\\. Each land played this way enters tapped\\.",
		"exiles a card from their hand. The owners of those cards may play them while they stay exiled, spells for $1 more and lands tapped."],
	["They look at the top four cards of your library and separate", "Choose an opponent\\. They look at the top (\\w+) cards of your library and separate them into a face-down pile and a face-up pile\\.",
		"Look at the top $1 cards of your library. An opponent separates them into a face-down pile and a face-up pile."],
	["If you can't sacrifice a creature, tap ~", "(?i)if you can't sacrifice a creature, tap ~ and you lose (\\d+) life\\.", "The lack of a creature to sacrifice taps ~ and costs you $1 life."],
	["\" Only you may activate this ability.", "(?i)until end of turn, (target creature you control) gains \"(\\{0\\}: [^\"]+?)\\.?\" only you may activate this ability\\.", "Until end of turn, $1 gains \"$2\" that nobody else may activate."],
	["Spend this mana only to pay cumulative upkeep costs", "(?<=\\{U\\}\\{U\\} instead\\. )Spend this mana only to pay cumulative upkeep costs\\.", "That mana is for cumulative upkeep costs and nothing else."],
	["If that land is a Plains, you may return", "(?i)(you may return target nonland permanent card from your graveyard to your hand)\\. if that land is a plains, you may return that nonland permanent card to the battlefield instead\\.",
		"$1, or to the battlefield if that land is a Plains."],
	["from among the cards milled this way. If you do, ~ becomes a copy", "(?i)you may exile (an? [a-z]+ card) from among the cards milled this way\\. if you do, ~ becomes a copy of that card, except it has this ability\\.",
		"~ becomes a copy of $1 milled this way that you may exile, except it has this ability."],
	["chooses a card name, then reveals the top card of their library", "(?i)target player chooses a card name, then reveals the top card of their library\\. if that card has the chosen name, that player puts it into their hand\\. if it doesn't, the player puts it into their graveyard\\.",
		"Target player names a card and reveals the top card of their library, for their hand if it's right or their graveyard if it's wrong."],
	["chooses a card name, then reveals the top card of their library", "(?i)target player chooses a card name, then reveals the top card of their library\\. if that card has the chosen name, that player puts it into their hand\\. otherwise, they put it into their graveyard and ~ deals (\\d+) damage to them\\.",
		"Target player names a card and reveals the top card of their library, for their hand if it's right or their graveyard and $1 damage from ~ if it's wrong."],
	["creature token with \"~'s power is equal to", "(?i)create an? ((?:white|blue|black|red|green|colorless) \\w+ creature token with \"~'s power is equal to )", "create a 0/0 $1"],
	["you cast this turn when you cast it", "copy the next instant or sorcery spell with mana value (\\d+) or less you cast this turn when you cast it\\. If ~ was kicked, copy that spell twice instead\\. You may choose new targets for the copies\\.",
		"your next instant or sorcery spell this turn with mana value $1 or less is copied, twice in case ~ was kicked."],
	["except it's an artifact and it loses all other card types", "When you do, choose up to one target creature card exiled this way\\. Create a token that's a copy of that card, except it's an artifact and it loses all other card types\\.",
		"You may choose one of the creature cards exiled this way for a token copy of it that's only an artifact."],
	["you may cast instant and sorcery spells from any graveyard", "Until end of turn, you may cast instant and sorcery spells from any graveyard\\. If a spell cast this way would be put into a graveyard, exile it instead\\.",
		"You may cast instant and sorcery spells from any graveyard this turn, exiling them afterwards."],
	["They reveal their hand. You may exile a nonland card from their hand or", "choose target opponent and up to one target creature they control\\. They reveal their hand\\. You may exile a nonland card from their hand or the chosen creature until ~ leaves? the battlefield\\.",
		"target opponent reveals their hand, and you may exile a nonland card from it or up to one target creature they control until ~ leaves the battlefield."],
	["cards equal to the number of opponents dealt damage this way", "you may draw cards equal to the number of opponents dealt damage this way\\. If you do, discard that many cards\\.",
		"you may draw a card for each opponent dealt damage this way, then discard as many."],
	["If that creature dies this way, create a", "If that creature dies this way, create a (\\w+) (\\w+) creature token\\. Its power is equal to that creature's power and its toughness is equal to that creature's toughness\\.",
		"Its death this way leaves you a $1 $2 creature token with the power and toughness it had."],
	["The token enters with half that many", "create a token that's a copy of it at the beginning of the next end step\\. The token enters with half that many \\+1/\\+1 counters on it, rounded down\\.",
		"a token copy of it with half as many +1/+1 counters comes at the beginning of the next end step."],
	["it and put three time counters on it. If you do, exile up to one", "you may exile it and put (\\w+) time counters on it\\. If you do, exile up to one target creature and put \\w+ time counters on it\\. Each card exiled this way that doesn't have suspend gains suspend\\.",
		"you may suspend it from your graveyard with $1 time counters, and up to one target creature along with it."],
	["put a number of time counters on that card equal to its mana value", "For each nonland card exiled this way, put a number of time counters on that card equal to its mana value\\. If it doesn't have suspend, it gains suspend\\.",
		"The nonland cards exiled this way are suspended with as many time counters as their mana value."],
	["if you discarded the card with the greatest mana value among those cards", "Put two \\+1/\\+1 counters on ~ if you discarded the card with the greatest mana value among those cards or tied for greatest\\.",
		"The better discard earns ~ two +1/+1 counters."],
	["If they do, you copy that spell. You may choose new targets", "Target opponent whose turn it is may cast a spell from their hand without paying its mana cost\\. If they do, you copy that spell\\. You may choose new targets for the copy\\. If they don't, you draw a card\\.",
		"Target opponent whose turn it is may cast a spell from their hand without paying its mana cost, for a copy of it to you, or else for a card."],
	["you may choose to have it deal damage equal to its power to a target creature", "you may choose to have it deal damage equal to its power to a target creature\\. If you do, it assigns", "you may have it deal damage equal to its power to target creature. If you do, that attacker assigns"],
	["If eight or more cards were returned to your hand this way", "If (\\w+) or more cards were returned to your hand this way, your life total becomes equal to your starting life total\\.",
		"Your life total goes back to what it started at in case $1 or more cards were returned that way."],
	["you may put one of those cards with mana value", "Return up to two target creature cards from your graveyard to your hand\\. If ~ was bargained, you may put one of those cards with mana value (\\d+) or less onto the battlefield instead of putting it into your hand\\.",
		"Return up to two target creature cards from your graveyard to your hand. In case ~ was bargained, one of them with mana value $1 or less may go onto the battlefield instead."],
	["for each card discarded this way. Whenever that creature deals", "target creature gets \\+2/\\+0 until end of turn for each card discarded this way\\. Whenever that creature deals combat damage to a player this turn, you draw a card\\.",
		"target creature gets +2/+0 until end of turn for each of them. Until end of turn, whenever that creature deals combat damage to a player, you draw a card."],
	["If you do, you can't cast additional spells this turn", "Choose target nonland permanent card in your graveyard\\. If you haven't cast a spell this turn, you may cast that card\\. If you do, you can't cast additional spells this turn\\.",
		"Target nonland permanent card in your graveyard may be your only spell this turn."],
	["If a permanent spell is countered this way", "Counter target spell\\. If a permanent spell is countered this way, exile it instead of putting it into its owner's graveyard\\. You may cast that card without paying its mana cost for as long as it remains exiled\\.",
		"Counter target spell. A permanent spell countered this way is exiled, and you may cast it without paying its mana cost while it stays there."],
	["that doesn't have cumulative upkeep by replacing", "Change the text of target white enchantment you control that doesn't have cumulative upkeep by replacing all instances of one color word with another\\. +That enchantment gains \"([^\"]+)\"",
		"Target white enchantment you control without cumulative upkeep changes one color word for another. That enchantment gains \"$1\""],
	["If you don't or can't make an exchange, sacrifice ~", "exchange control of ~ and (up to one target creature an opponent controls)\\. If you don't or can't make an exchange, sacrifice ~\\. This ability still resolves if its target becomes illegal\\.",
		"exchange control of ~ and $1, or sacrifice ~ when there's no exchange."],
	["you choose one of them, and that player gains control of ~", "the player with the lowest life total gains control of ~\\. If two or more players are tied for lowest life total, you choose one of them, and that player gains control of ~\\.",
		"~ goes to the player with the lowest life total, one you choose among those tied."],
	["Shuffle the chosen cards into your library and put the rest into your hand", "Search your library for up to (\\w+) creature cards with different powers and reveal them\\. An opponent chooses (\\w+) of those cards\\. Shuffle the chosen cards into your library and put the rest into your hand\\.",
		"Search your library for up to $1 creature cards with different powers and reveal them; an opponent sends $2 of them back and the rest go to your hand."],
	["you may cast a creature spell from that player's graveyard this turn, and", "you may cast a creature spell from that player's graveyard this turn, and you may spend mana as though it were mana of any color to cast that spell\\.",
		"you may cast a creature spell from that player's graveyard this turn with mana of any color."],
	["becomes saddled if it's a Mount and becomes an artifact creature if it's a Vehicle", "choose up to one target Mount or Vehicle you control\\. Until end of turn, that permanent becomes saddled if it's a Mount and becomes an artifact creature if it's a Vehicle\\.",
		"up to one target Mount or Vehicle you control is saddled or becomes an artifact creature until end of turn."],
	["then give each player a rad counter for each", ", prevent that damage, remove that many \\+1/\\+1 counters from it, then give each player a rad counter for each \\+1/\\+1 counter removed this way\\.", ", prevent that damage and remove that many +1/+1 counters from it. Each player gets as many rad counters."],
	["For each time vote, take an extra turn after this one. For each money vote", "For each money vote, choose a permanent owned by the voter and gain control of it\\.", "Each money vote gives you a permanent its voter owns."],
	["you may return one of them to its owner's hand. If you do, you may activate", "you may return one of them to its owner's hand\\. If you do, you may activate loyalty abilities of ~ twice this turn rather than only once\\.",
		"you may return one of them to its owner's hand to activate loyalty abilities of ~ twice this turn."],
	["if it's a spell with lesser mana value", "You may cast it without paying its mana cost if it's a spell with lesser mana value\\.", "You may cast it without paying its mana cost, being a spell with lesser mana value."],
	["search your library for an additional Plains card", "Search your library for a (\\w+) card\\. If target opponent controls more lands than you, you may search your library for an additional \\w+ card\\. Reveal those cards, put them into your hand, then shuffle\\.",
		"Search your library for a $1 card, or two in case target opponent controls more lands than you, reveal them, put them into your hand, then shuffle."],
	["If a Goblin is sacrificed this way, that player creates", "If a (\\w+) is sacrificed this way, that player creates (.+? creature tokens), and those tokens gain haste until end of turn\\.", "A $1 sacrificed this way gives them $2 with haste until end of turn."],
	["Then exile all other tokens created with ~", "create a token that's a copy of that creature except it's an artifact in addition to its other types\\. Then exile all other tokens created with ~\\.",
		"create a token that's a copy of that creature, except it's an artifact in addition to its other types. The other tokens created with ~ are exiled."],
	["controller may ", "(?m)^Enchanted creature can't attack or block, and its activated abilities can't be activated\\. (?:Its|That creature's) controller may (.+?) for that player to ignore this effect until end of turn\\.",
		"Enchanted creature can't attack or block, and its activated abilities can't be activated, unless its controller had this ignored this turn.\nEnchanted creature's controller may $1 to have this ignored this turn."],
	["proceeding in the chosen direction", "(?i)choose left or right\\. Starting with you and proceeding in the chosen direction, each player chooses a creature controlled by the next player in that direction\\. Each player gains control of the creature they chose\\.",
		"Each player gains control of a creature of the next player in a direction you choose."],
	["controlled by the player to their left", "Starting with you, each player chooses an artifact, a creature, and a land from among the permanents controlled by the player to their left\\. Destroy each permanent chosen this way\\.",
		"Each player picks an artifact, a creature and a land of the player to their left to be destroyed."],
	["each gain control of all creatures the other controls", "Untap all creatures you control and all creatures (target opponent controls)\\. You and that opponent each gain control of all creatures the other controls until end of turn\\. Those creatures gain haste until end of turn\\.",
		"Untap all creatures you control. Untap all creatures $1. You and that player swap all your creatures until end of turn, and those gain haste."],
	["until each creature you control has been chosen", "(?i)choose creatures you control one at a time until each creature you control has been chosen\\. Each of those creatures gets \\+1/\\+1 until end of turn for each creature chosen before it\\.",
		"creatures you control get +1/+1 until end of turn for each one before them in an order you choose."],
	["Repeat this process until all cards exiled this way have been chosen", "Starting with you, each player chooses one of the exiled cards and puts it onto the battlefield tapped under their control\\. Repeat this process until all cards exiled this way have been chosen\\.",
		"Players take turns putting one of those cards onto the battlefield tapped under their control until none is left."],
	["For each tapped nonland permanent target opponent controls", "For each tapped nonland permanent target opponent controls, search that player's library for a card with the same name as that permanent\\. Put those cards onto the battlefield under your control, then that player shuffles\\.",
		"Search target opponent's library for a card to match each tapped nonland permanent they control by name and put those cards onto the battlefield under your control."],
	["search that player's library for all cards with the same name as that card and exile them", "Exile all cards from target player's graveyard other than basic land cards\\. For each card exiled this way, search that player's library for all cards with the same name as that card and exile them\\. Then that player shuffles\\.",
		"Exile target player's graveyard except basic land cards, along with every card of those names from their library."],
	["become unblocked. You may have it block", "Remove (target creature defending player controls) from combat\\. Creatures it was blocking that had become blocked by only that creature this combat become unblocked\\. You may have it block an attacking creature of your choice\\.",
		"Take $1 out of combat with what only it blocked unblocked, and you may have it block an attacking creature of your choice."],
	["from among the nonland cards exiled this way", "from among the nonland cards exiled this way without paying", "from among those cards without paying"],
	["When the creature an opponent controls dies this turn", "Then it fights target creature an opponent controls\\. When the creature an opponent controls dies this turn", "Then it fights target creature an opponent controls. When that creature dies this turn"],
	["creatures without flying they control and pay", "that player may choose any number of tapped (creatures without flying) they control and pay (\\{\\w+\\}) for each creature chosen this way\\. If the player does, untap those creatures\\.",
		"tapped $1 of that player's untap for $2 each as they choose."],
	["and pay {4} for each creature chosen this way", "that player may choose any number of tapped (\\w+) creatures they control and pay (\\{\\w+\\}) for each creature chosen this way\\. If the player does, untap those creatures\\.",
		"tapped $1 creatures of that player's untap for $2 each as they choose."],
	["and pay {U} for each creature chosen this way", "that player may choose any number of tapped (\\w+) creatures they control and pay (\\{\\w+\\}) for each creature chosen this way\\. If the player does, untap those creatures\\.",
		"tapped $1 creatures of that player's untap for $2 each as they choose."],
	["and pay {2} for each creature chosen this way", "that player may choose any number of tapped (\\w+) creatures they control and pay (\\{\\w+\\}) for each creature chosen this way\\. If the player does, untap those creatures\\.",
		"tapped $1 creatures of that player's untap for $2 each as they choose."],
	["choose two cards in your hand drawn this turn", "If you do, choose two cards in your hand drawn this turn\\. For each of those cards, pay (\\d+) life or put the card on top of your library\\.",
		"If you do, two cards of your choice drawn this turn cost you $1 life each or go back on top of your library."],
	["Then look at the exiled cards and put them on top of your library", "Exile any number of cards from your hand face down\\. Put that many cards from the top of your library into your hand\\. Then look at the exiled cards and put them on top of your library in any order\\.",
		"Any number of cards from your hand trade places with as many cards from the top of your library."],
	["Then put the last chosen card into your hand", "Target opponent chooses a card in your graveyard\\. You may pay (\\{\\w\\})\\. If you do, repeat this process except that opponent can't choose a card already chosen for ~\\. Then put the last chosen card into your hand\\.",
		"The card in your graveyard target opponent chooses goes to your hand, and for $1 each time they choose another one instead."],
	["unless they pay that creature's mana cost", "Each player sacrifices the creature they control with the greatest mana value unless they pay that creature's mana cost\\. If two or more creatures a player controls are tied for greatest, that player chooses one\\.",
		"Each player pays the mana cost of the creature they control with the greatest mana value or sacrifices it."],
	["Each player with the highest number loses that much life", "each player secretly chooses a number\\. Then those numbers are revealed\\. Each player with the highest number loses that much life\\. If you are one of those players, put two \\+1/\\+1 counters on ~\\.",
		"each player secretly chooses a number, the highest one costs that much life, and brings two +1/+1 counters on ~ when it's yours."],
	["puts the cards from their hand on top of their library. Search that player's library", "Target opponent puts the cards from their hand on top of their library\\. Search that player's library for that many cards\\. That player puts those cards into their hand, then shuffles\\.",
		"Target opponent's new hand is as many cards as it has, chosen by you from it and their library."],
	["then copy all other activated and triggered abilities you control", "copy all spells you control, then copy all other activated and triggered abilities you control\\. You may choose new targets for the copies\\.",
		"copy everything else of yours on the stack, spells first."],
	["Choose a card name that hasn't been chosen from among", "Choose a card name that hasn't been chosen from among (.+?)\\. Create a copy of the card with the chosen name\\. You may cast the copy\\.",
		"You may cast a copy of a card ~ hasn't given you yet, one of $1."],
	["Choose a second player to draw a card", "choose a player\\. They put two \\+1/\\+1 counters on a creature they control\\. Choose a second player to draw a card\\. Then choose a third player to create two Treasure tokens\\.",
		"a player of your choice puts two +1/+1 counters on a creature they control, a second one draws a card, and a third one creates two Treasure tokens."],
	["Choose five permanents you control", "Choose five permanents you control\\. For each of those permanents, you may search your library for a card with the same name as that permanent\\. Put those cards onto the battlefield tapped, then shuffle\\.",
		"Cards with the same names as five permanents of your choice you control may come from your library onto the battlefield tapped."],
	["If you reveal three cards with different names", "Search your library for three creature cards and reveal them\\. If you reveal three cards with different names, choose one of them at random and put that card into your hand\\. Shuffle the rest into your library\\.",
		"Search your library for three creature cards with different names, one of which goes to your hand at random."],
	["Reveal a card from your hand or the top card of your library. If you reveal a creature card this way", "Reveal a card from your hand or the top card of your library\\. If you reveal a creature card this way, put it onto the battlefield\\.",
		"Reveal a card from your hand or the top card of your library, which goes onto the battlefield when it's a creature card."],
	["didn't attack during your last combat", "choose an opponent at random that ~ didn't attack during your last combat\\. ~ attacks that player this combat if able\\. If you can't choose an opponent this way, tap ~\\.",
		"~ attacks a random opponent it didn't attack during your last combat if able, and is tapped when there is none."],
	["Then that player copies each instant or sorcery card exiled with ~", "Whenever a player casts an instant or sorcery card, exile it\\. Then that player copies each instant or sorcery card exiled with ~\\. For each copy, the player may cast the copy without paying its mana cost\\.",
		"Whenever a player casts a nontoken instant or sorcery spell, that spell joins the cards exiled with ~, and that player may cast copies of all of those without paying their mana costs."],
	["If any of those creatures have power or toughness equal", "(?i)creatures attack one of your opponents, if any of those creatures have power or toughness equal to the chosen number,", "creatures with power or toughness equal to the chosen number attack one of your opponents,"],
	["exiles all cards from their hand face down and draws seven", "Each player exiles all cards from their hand face down and draws seven cards\\. (At the beginning of the next end step, each player discards)",
		"Each player sets their hand aside face down in exile for seven new cards. $1"],
	["Then each player who searched their library this way shuffles", " Then each player who searched their library this way shuffles\\.", ""],
	["It has flying and \"Cumulative upkeep", "creature token\\. It has flying and \"(Cumulative upkeep [^\"]+?)\\.\" When it leaves the battlefield, (.+?)\\.", "creature token with flying, \"$1,\" and \"When ~ leaves the battlefield, $2.\""],
	["If ~ was foretold, return all creature cards of that type", "Return up to two creature cards of the chosen type from your graveyard to the battlefield\\. If ~ was foretold, return all creature cards of that type from your graveyard to the battlefield instead\\.",
		"If ~ was foretold, return all creature cards of the chosen type from your graveyard to the battlefield. If ~ wasn't foretold, return up to two creature cards of the chosen type from your graveyard to the battlefield."],
	["remove all of them from it and create that many", "has five or more charge counters on it, remove all of them from it and create that many", "has five or more charge counters on it, remove all charge counters from it. Create that many"],
	["Then if there are no charge counters on ~, create a Treasure", "Then if there are no charge counters on ~, create a Treasure token and a 1/1 colorless Pilot", "If there are no charge counters on ~, create a Treasure token. If there are no charge counters on ~, create a 1/1 colorless Pilot"],
	["That creature's owner puts it on their choice of the top or bottom", "for each opponent, choose up to one target creature they control with a rejection counter on it\\. That creature's owner puts it on their choice",
		"the owner of up to one target creature an opponent controls with a rejection counter on it puts it on their choice"],
	["if you have a full party, choose target nonland permanent", "choose target nonland permanent an opponent controls\\. Until your next turn, it can't attack or block, and its activated abilities can't be activated\\.",
		"detain target nonland permanent an opponent controls."],
	["If you search your library this way, put ~ on the bottom", " and put it onto the battlefield tapped\\. If you search your library this way, put ~ on the bottom of its owner's library, then shuffle\\.",
		", put it onto the battlefield tapped, then shuffle. If you do, shuffle ~ into its owner's library."],
	["legendary artifact card or legendary land card from a graveyard", "legendary artifact card or legendary land card from a graveyard and put a (\\w+) counter on it", "legendary artifact or land card from a graveyard with a $1 counter on it"],
	["choose target Elemental creature card in your graveyard", "choose target Elemental creature card in your graveyard with toughness less than ~'s toughness\\. Return that card to the battlefield tapped and attacking\\.",
		"return target Elemental creature card with toughness less than ~'s toughness from your graveyard to the battlefield tapped and attacking."],
	["~ has trample as long as you control a Beast, haste", "~ has trample as long as you control a Beast, haste as long as you control a Goblin, first strike as long as you control a Soldier, flying as long as you control a Wizard, and (\"[^\"]+\") as long as you control a Zombie\\.",
		"~ has trample as long as you control a Beast.\n~ has haste as long as you control a Goblin.\n~ has first strike as long as you control a Soldier.\n~ has flying as long as you control a Wizard.\n~ has $1 as long as you control a Zombie."],
	["all permanents you control phase out, and until your next turn", "If the gift was promised, all permanents you control phase out, and until your next turn,", "If the gift was promised, all permanents you control phase out. If the gift was promised, until your next turn,"],
	["Put a +1/+1 counter and a lifelink counter on that creature and", "Put a \\+1/\\+1 counter and a lifelink counter on that creature and a \\+1/\\+1 counter and a lifelink counter on ~\\.",
		"Put a +1/+1 counter and a lifelink counter on that creature. Put a +1/+1 counter and a lifelink counter on ~."],
	["Each of them is a 1/1 Spirit in addition", "Each of them is a 1/1 Spirit in addition to its other types\\.", "They're 1/1 Spirits in addition to their other types."],
	["it becomes a Halfling Rogue with \"", "If ~ is a Scout, it becomes a Halfling Rogue with \"", "If ~ is a Scout, ~ becomes a Halfling Rogue and gains \""],
	["Shuffle your library, then exile the top", "Shuffle your library, then exile the top (\\w+) cards\\.", "Shuffle your library. Exile the top $1 cards of your library."],
	["draw that many cards and add that much", "draw that many cards and add that much (\\{\\w\\})\\. Until end of turn", "draw that many cards. Add $1 for each card discarded this way. Until end of turn"],
	["and you may cast a spell from their hand without paying its mana cost", "If they do, look at that player's hand and you may cast a spell from their hand without paying its mana cost\\. If they don't,",
		"If they do, you look at that player's hand for a spell you may cast without paying its mana cost. If they don't,"],
	["choose a card type, then reveal", "choose a card type, then reveal the top (\\w+) cards of your library\\.", "choose a card type. Reveal the top $1 cards of your library."],
	["you may remove all of them. If you do", "if ~ has one or more \\+1/\\+1 counters on it, you may remove all of them\\.", "if ~ has one or more +1/+1 counters on it, you may remove all +1/+1 counters from it."],
	["from the top of target player's library. Until your next end step", "exile cards equal to its mana value from the top of target player's library\\. Until your next end step, you may play those cards, and mana of any type can be spent to cast those spells\\.",
		"exile the top X cards of target player's library, where X is its mana value. Until your next end step, you may play those cards, and you may spend mana as though it were mana of any type to cast those spells."],
	["a card with that name, then put that card into your hand", "Reveal cards from the top of your library until you reveal a card with that name, then put that card into your hand\\. Exile all other cards revealed this way, and you lose 1 life for each of the exiled cards\\.",
		"Reveal cards from the top of your library until you reveal a card with the chosen name. Put that card into your hand and exile all other cards revealed this way. You lose 1 life for each card exiled this way."],
	["exile ~ and return it to the battlefield under its owner's control at the beginning", "If ~ is on the battlefield, flip a coin\\. If you win the flip, exile ~ and return it to the battlefield under its owner's control at the beginning of the next end step\\. If you lose the flip, sacrifice it\\.",
		"If ~ is on the battlefield, flip a coin. If you lose the flip, sacrifice ~. If you win the flip, exile ~. Return it to the battlefield under its owner's control at the beginning of the next end step."],
	["look at the top card of their library, then exile it face down", "look at the top card of their library, then exile it face down\\. For as long as it remains exiled, you may play it, and mana of any type can be spent to cast that spell\\.",
		"look at the top card of that player's library, then exile it face down. You may play that card for as long as it remains exiled, and you may spend mana as though it were mana of any type to cast that spell."],
	["with lesser power from your graveyard", "you may exile target creature card with lesser power from your graveyard\\. If you do, create a token that's a copy of that card and that's tapped and attacking\\. Exile the token at end of combat\\.",
		"you may exile target creature card of lesser power from your graveyard. If you do, create a tapped and attacking token that's a copy of that card. Exile that token at end of combat."],
	["hat player reveals their hand and ~ deals damage to the player equal to the number of cards of that color", "choose a color(?:, then|\\.) [Tt]hat player reveals their hand and ~ deals damage to the player equal to the number of cards of that color revealed this way\\.",
		"~ deals damage to that player equal to the number of cards of a color you choose in their hand, which they reveal."],
	["You may have the chosen creatures fight each other", "You may have the chosen creatures fight each other\\. Whenever a creature that fought this way dies this turn, you draw a card\\.",
		"You may have them fight each other, and draw a card for each of the two that dies this turn."],
	["You may attach an Equipment you control to that creature", "You may attach an Equipment you control to that creature\\. If you do, unattach it at the beginning of the next end step\\.",
		"You may attach an Equipment you control to that creature until the beginning of the next end step."],
	["exactly four legendary creature cards you own with different names", "(?i)search your library(?: and/or outside the game)? for exactly four legendary creature cards you own with different names, then reveal those cards\\. An opponent chooses two of them\\. Put the chosen cards into your hand and shuffle the rest into your library\\.",
		"Search your library for four legendary creature cards with different names, two of which an opponent sends to your hand and the rest back."],
	["Copy that spell. The copy targets the chosen creature", "if you control one or more other creatures that spell could target, choose one of those creatures\\. Copy that spell\\. The copy targets the chosen creature\\.",
		"copy that spell for another creature of your choice you control that it could target."],
	["starting with the next opponent in turn order, each opponent chooses", "Then starting with the next opponent in turn order, each opponent chooses a creature card in your graveyard that hasn't been chosen\\. Return each card chosen this way to the battlefield under your control\\.",
		"Each opponent picks a different creature card in your graveyard, and those are returned to the battlefield under your control."],
	["Then target opponent does the same. Cards exiled this way", "Draw two cards, then you may exile a nonland card from your hand with a number of time counters on it equal to its mana value\\. Then target opponent does the same\\. Cards exiled this way that don't have suspend gain suspend\\.",
		"You and target opponent each draw two cards and may suspend a nonland card from their hand with time counters equal to its mana value."],
	["For each player, choose a creature card in that player's graveyard", "For each player, choose a creature card in that player's graveyard\\. Put those cards onto the battlefield under your control\\. They're black Zombies in addition to their other colors and types and they gain decayed\\.",
		"Put a creature card of your choice from each player's graveyard onto the battlefield under your control as a black Zombie in addition with decayed."],
	["then that player chooses a creature card in your graveyard", "choose a creature card in an opponent's graveyard, then that player chooses a creature card in your graveyard\\. You may return those cards to the battlefield under their owners' control\\.",
		"you may return a creature card you choose in an opponent's graveyard and one they choose in yours to the battlefield under their owners' control."],
	["That player guesses whether the card's mana value is greater", "choose a card in your hand\\. That player guesses whether the card's mana value is greater than (\\d+)\\. If the player guessed wrong, you may cast the card without paying its mana cost\\.",
		"that player guesses whether a card you choose in your hand has mana value greater than $1, and a wrong guess lets you cast it without paying its mana cost."],
	["that player may pay any amount of mana. ~ deals", "that player may pay any amount of mana\\. ~ deals (\\d+) damage to that player\\. Prevent X of that damage, where X is the amount of mana that player paid this way\\.",
		"~ deals $1 damage to that player, who may pay any amount of mana to prevent that much of it."],
	["choose a planeswalker type. Until end of turn", "choose a planeswalker type\\. Until end of turn, whenever you activate an ability of a planeswalker of that type, copy that ability\\. You may choose new targets for the copies\\.",
		"copy each ability of a planeswalker of a type you choose that you activate this turn, with new targets if you like."],
	["You can't attack that player this turn. You can't sacrifice those", "You can't attack that player this turn\\. (You can't sacrifice those creatures this turn\\.)", "$1 You can't attack that player this turn."],
	["When that creature dies this turn, if you control your commander", "When that creature dies this turn, if you control your commander, you become the monarch\\.", "When that creature dies this turn, you become the monarch if your commander is with you."],
	["draw a number of cards equal to the amount of {E}", "draw a number of cards equal to the amount of \\{E\\}", "draw cards equal to the amount of {E}"],
	["You may play lands and cast spells from that player's hand this turn", "choose target opponent\\. This turn, that player can't cast spells or activate abilities and plays with their hand revealed\\. You may play lands and cast spells from that player's hand this turn\\.",
		"choose target opponent. This turn, that player can't cast spells or activate abilities. This turn, you see that player's hand and may play lands and cast spells from it."],
	["may exile it. If you do, you may play it this turn", "you may reveal the top card of your library\\. Do this only once each turn\\. Whenever you reveal a card with mana value less than the result this way, you may exile it\\. If you do, you may play it this turn\\.",
		"you may reveal the top card of your library and, if its mana value is less than the result, exile it to play it this turn. Do this only once each turn."],
	["flip a coin until you lose a flip. For each flip you won, create a token that's a copy of that creature", "flip a coin until you lose a flip\\. For each flip you won, create a token that's a copy of that creature\\. Those tokens gain haste\\. Exile them",
		"flip a coin until you lose a flip. A token that's a copy of that creature is created for each flip you won. Those tokens gain haste. Exile them"],
	["instant and/or sorcery spells with total mana value 6 or less", "You may cast up to two instant and/or sorcery spells with total mana value 6 or less from your graveyard and/or hand without paying their mana costs\\. If those spells would be put into your graveyard, exile them instead\\.",
		"You may cast up to two instant and/or sorcery spells with total mana value 6 or less from your hand and graveyard for free, exiling them afterwards."],
	["For each blue mana symbol in the mana costs of the revealed cards", "Reveal the top (\\w+) cards of your library\\. For each (\\w+) mana symbol in the mana costs of the revealed cards, target opponent mills a card\\. Then put the cards you revealed this way on the bottom of your library in any order\\.",
		"Reveal the top $1 cards of your library, put them on the bottom, and have target opponent mill a card for each $2 mana symbol in their mana costs."],
	["Untap another target nonland permanent, then it phases out. It can't phase in", "Untap another target nonland permanent, then it phases out\\. It can't phase in for as long as ~ remains tapped\\. When ~ becomes untapped or leaves the battlefield, that permanent phases in\\.",
		"Untap another target nonland permanent. It phases out until ~ becomes untapped or leaves the battlefield."],
	["If a creature is put into exile this way, return each other card exiled with ~", "If a creature is put into exile this way, return each other card exiled with ~ to the battlefield under its owner's control\\.",
		"Each card ~ had exiled before returns to the battlefield under its owner's control once a creature is exiled this way."],
	["If the token isn't a creature, it becomes", "If the token isn't a creature, it becomes (an? \\d+/\\d+ .+? creature in addition to its other types)\\.", "A token that isn't a creature is $1."],
	["you draw a card if they didn't attack you that turn. Otherwise", "you draw a card if they didn't attack you that turn\\. Otherwise, create", "you draw a card or, if they attacked you that turn, create"],
	["When you sacrifice an Aura this way, for each other attacking creature you control", "When you sacrifice an Aura this way, for each other attacking creature you control, create a token that's a copy of that Aura attached to that creature\\.",
		"When you do, each other attacking creature you control gets a token copy of that Aura."],
	["the player casts it without paying its mana cost if able", "that player exiles the top card of their library\\. If it's a land card, the player puts it onto the battlefield\\. Otherwise, the player casts it without paying its mana cost if able\\.",
		"that player exiles the top card of their library and plays it for free if able, a land straight onto the battlefield."],
	["the player casts it without paying its mana cost if able", "that player reveals a card at random from their hand\\. If it's a land card, the player puts it onto the battlefield\\. Otherwise, the player casts it without paying its mana cost if able\\.",
		"that player reveals a card at random from their hand and plays it for free if able, a land straight onto the battlefield."],
	["any number of Aura cards that could enchant it from your graveyard", "you may attach to it any number of Auras on the battlefield and you may put onto the battlefield attached to it any number of Aura cards that could enchant it from your graveyard and/or hand\\.",
		"any number of Auras on the battlefield and Aura cards from your graveyard and hand become attached to ~ as you choose."],
	["creatures you control gain flying until end of turn if a creature you control has flying", "creatures you control gain flying until end of turn if a creature you control has flying\\. The same is true for fear, first strike, double strike, landwalk, protection, trample, and vigilance\\.",
		"creatures you control gain flying, fear, first strike, double strike, trample, vigilance, and every kind of landwalk and protection one of them has until end of turn."],
	["Return that card to the battlefield under its owner's control at the beginning of the next end step. If it enters as a creature", "Return that card to the battlefield under its owner's control at the beginning of the next end step\\. If it enters as a creature, it enters with an additional \\+1/\\+1 counter on it\\.",
		"That card returns under its owner's control at the beginning of the next end step, with an additional +1/+1 counter if it's a creature."],
	["If a land enters this way, it enters tapped", "Return those cards to the battlefield under their owner's control at the beginning of the next end step\\. If a land enters this way, it enters tapped\\.",
		"Those cards return under their owner's control at the beginning of the next end step, lands tapped."],
	## (IbisWords)
	["If a card is put into exile this way, look at the top", "If a card is put into exile this way, look at the top (\\w+) cards of your library, then put one of those cards into your hand and the rest into your graveyard\\.",
		"If you do, look at the top $1 cards of your library. Put one of them into your hand and the rest into your graveyard."],
	["Each of those creatures attacks that combat if able", "Remove all attacking creatures from combat and untap them\\. After this phase, there is an additional combat phase\\. Each of those creatures attacks that combat if able\\. They can't attack you or planeswalkers you control that combat\\.",
		"All attackers leave combat, untap, and attack somebody else in an additional combat phase after this one."],
	["It enters tapped and attacking and gains indestructible until end of turn", "from your hand onto the battlefield\\. It enters tapped and attacking and gains indestructible until end of turn\\.",
		"from your hand onto the battlefield tapped and attacking. It gains indestructible until end of turn."],
	["For each player, one of their piles is chosen by one of their opponents of their choice", "Each player separates all nontoken lands they control into two piles\\. For each player, one of their piles is chosen by one of their opponents of their choice\\. Destroy all lands in the chosen piles\\. Tap all lands in the other piles\\.",
		"One of two piles of each player's nontoken lands, picked by an opponent, is destroyed and the other tapped."],
	["If you do, discard cards equal to that creature's toughness", "At the beginning of your next upkeep, return that card to the battlefield under its owner's control\\. If you do, discard cards equal to that creature's toughness\\.",
		"That card returns under its owner's control at the beginning of your next upkeep, at the price of cards from your hand equal to that creature's toughness."],
	["then exiles the top card of their library. If it's a land card, they put it onto the battlefield", "shuffles it into their library, then exiles the top card of their library\\. If it's a land card, they put it onto the battlefield\\. Otherwise, they may cast it without paying its mana cost\\.",
		"shuffles it into their library, then exiles the top card of it, a land for the battlefield or else a spell they may cast for free."],
	["An opponent separates those cards into two piles. Put all cards from the pile of your choice", "Exile up to (\\w+) target creature cards from graveyards\\. An opponent separates those cards into two piles\\. Put all cards from the pile of your choice onto the battlefield under your control and the rest into their owners' graveyards\\.",
		"An opponent splits up to $1 target creature cards exiled from graveyards into two piles, one of which you put onto the battlefield under your control and the rest into their owners' graveyards."],
	["was spent to cast ~, the creature gains", "was spent to cast ~, the creature gains", "was spent to cast ~, that creature gains"],
	["Choose an order for artifacts, creatures, and lands", "Choose an order for artifacts, creatures, and lands\\. Each player sacrifices one permanent of their choice of the first type, sacrifices two of their choice of the second type, then sacrifices three of their choice of the third type\\.",
		"Artifacts, creatures, and lands are sacrificed in an order you choose, one, then two, then three by each player."],
	["puts all permanent cards they revealed this way onto the battlefield, and puts the rest into their graveyard", "Each player reveals a number of cards from the top of their library equal to the number of nonland permanents they control, puts all permanent cards they revealed this way onto the battlefield, and puts the rest into their graveyard\\.",
		"Each player puts the permanent cards among as many cards from the top of their library as they control nonland permanents onto the battlefield and the rest into their graveyard."],
	["When that permanent enters, return up to one target permanent card with equal or lesser mana value", "Return target permanent card in an opponent's graveyard to the battlefield under their control\\. When that permanent enters, return up to one target permanent card with equal or lesser mana value from your graveyard to the battlefield\\.",
		"Target permanent card in an opponent's graveyard comes back under their control, and then up to one target permanent card of yours that costs no more."],
	["exactly the chosen number of cards with the chosen name", "Choose a nonland card name and a number greater than 0\\. Target player reveals their library\\. If that library contains exactly the chosen number of cards with the chosen name, ~ deals (\\d+) damage to that player\\. Then that player shuffles\\.",
		"Name a nonland card and a number, and target player whose library has exactly that many of them takes $1 damage and shuffles."],
	["You start the bidding with a bid of any number", "Each player may bid life\\. You start the bidding with a bid of any number\\. In turn order, each player may top the high bid\\. The bidding ends if the high bid stands\\. The high bidder loses life equal to the high bid and draws (\\w+) cards\\.",
		"Each player may bid life, starting with any bid of yours, and the high bidder loses that much life and draws $1 cards."],
	["You start the bidding with a bid of 0", "Each player may bid life for control of target creature\\. You start the bidding with a bid of 0\\. In turn order, each player may top the high bid\\. The bidding ends if the high bid stands\\. The high bidder loses life equal to the high bid and gains control of the creature\\.",
		"Each player may bid life, starting with a bid of 0 from you, and the high bidder loses that much life and gains control of target creature."],
	["You start the bidding with a bid of 1", "You and target spell's controller bid life\\. You start the bidding with a bid of 1\\. In turn order, each player may top the high bid\\. The bidding ends if the high bid stands\\. The high bidder loses life equal to the high bid\\. If you win the bidding, counter that spell\\.",
		"You and target spell's controller bid life, starting with a bid of 1 from you, the high bidder loses that much life, and winning counters the spell."],
	["on the chosen creature you control. Then the chosen creatures fight each other", "If you control three or more creatures with different powers, put a \\+1/\\+1 counter on the chosen creature you control\\. Then the chosen creatures fight each other\\.",
		"The creature you control gets a +1/+1 counter, given you control three or more creatures with different powers, and the two fight."],
	["mill a card and choose an opponent at random", "mill a card and choose an opponent at random\\. ~ attacks that player this combat if able\\. Until end of turn, ~ gains indestructible and gets \\+1/\\+1 for each card type among cards in your graveyard\\.",
		"mill a card. Choose an opponent at random. ~ attacks that player this combat if able. ~ gains indestructible until end of turn. ~ gets +1/+1 until end of turn for each card type among cards in your graveyard."],
	["Leave the chosen cards in your graveyard and put the rest into your hand", "Choose up to (\\w+) target cards in your graveyard\\. If you control a (\\w+) planeswalker, return those cards to your hand\\. Otherwise, an opponent chooses (\\w+) of them\\. Leave the chosen cards in your graveyard and put the rest into your hand\\.",
		"An opponent keeps $3 of up to $1 target cards in your graveyard there and the rest return to your hand, or all of them do while you control a $2 planeswalker."],
	["then choose a card exiled this way. Until the end of your next turn, you may play that card", "exile a number of cards from the top of your library equal to its power, then choose a card exiled this way\\. Until the end of your next turn, you may play that card\\.",
		"exile cards from the top of your library equal to its power, one of which you choose and may play until the end of your next turn."],
	["monocolored cards with different names and exile them", "Search your library for up to (\\w+) monocolored cards with different names and exile them\\. An opponent chooses one of those cards\\. Shuffle that card into your library\\. You may cast the other cards without paying their mana costs\\.",
		"Search your library for up to $1 monocolored cards with different names, one of which an opponent shuffles back, and cast the others for free from exile."],
	["Whenever it deals combat damage to a player this turn, exile that many cards", "Whenever it deals combat damage to a player this turn, exile that many cards from the top of your library\\. Until the end of your next turn, you may play those cards\\.",
		"Whenever that creature deals combat damage to a player this turn, exile that many cards from the top of your library. You may play those cards until the end of your next turn."],
	["protection from white if you control a Plains, from blue if", "Until end of turn, creatures you control gain protection from white if you control a Plains, from blue if you control an Island, from black if you control a Swamp, from red if you control a Mountain, and from green if you control a Forest\\.",
		"If you control a Plains, creatures you control gain protection from white until end of turn. If you control an Island, creatures you control gain protection from blue until end of turn. If you control a Swamp, creatures you control gain protection from black until end of turn. If you control a Mountain, creatures you control gain protection from red until end of turn. If you control a Forest, creatures you control gain protection from green until end of turn."],
	["You look at the top", "You look at the top (\\w+) cards of your library, then put one of those cards into your hand and the rest on the bottom of your library in a random order\\.",
		"Look at the top $1 cards of your library. Put one of those cards into your hand and the rest on the bottom of your library in a random order."],
	["Return the other to the battlefield under your control. It gains haste", "Choose up to two target creature cards in your graveyard\\. An opponent chooses one of them\\. Return that card to your hand\\. Return the other to the battlefield under your control\\. It gains haste\\. Exile it at the beginning of the next end step\\.",
		"An opponent sends one of up to two target creature cards in your graveyard to your hand and the other comes back under your control with haste until the next end step."],
	["permanent sacrificed this way and {2} less to cast for each other", "for each permanent sacrificed this way and \\{2\\} less to cast for each other artifact or creature you've sacrificed this turn\\.",
		"for each permanent sacrificed this way.\n~ costs {2} less to cast for each other artifact or creature you've sacrificed this turn."],
	["for each nonland card type, you may cast a spell of that type from among the exiled cards", "You may put a land card from among them onto the battlefield\\. Until end of turn, for each nonland card type, you may cast a spell of that type from among the exiled cards without paying its mana cost\\.",
		"You may put a land card from among them onto the battlefield, and cast a spell of each nonland card type from among them for free this turn."],
	["that creature's controller faces a villainous choice", "Choose up to (\\w+) target creatures you don't control\\. For each of them, that creature's controller faces a villainous choice — That creature becomes a 1/1 white Human creature and loses all abilities, or you create a token that's a copy of it\\.",
		"The controllers of up to $1 target creatures you don't control each face a villainous choice of having it become a 1/1 white Human with no abilities or letting you copy it."],
	["If that permanent is destroyed this way, its controller exiles cards", "Destroy target artifact or creature you don't control\\. If that permanent is destroyed this way, its controller exiles cards from the top of their library until they exile a nonland card, then they may cast that card without paying its mana cost\\.",
		"Destroy target artifact or creature you don't control, whose controller then exiles cards from the top of their library until a nonland card they may cast for free."],
	["The controller of target artifact sacrifices it, then reveals", "The controller of target artifact sacrifices it, then reveals cards from the top of their library until they reveal an artifact card\\. That player puts that card onto the battlefield, then shuffles all other cards revealed this way into their library\\.",
		"The controller of target artifact sacrifices it, then puts the first artifact card from the top of their library onto the battlefield and shuffles the others back."],
	["deal damage to your opponents, exile the top card of each of those opponents' libraries", "deal damage to your opponents, exile the top card of each of those opponents' libraries\\.", "deal damage to an opponent, exile the top card of that player's library."],
	["until your next turn, those permanents can't attack or block and their activated abilities can't be activated", "until your next turn, those permanents can't attack or block and their activated abilities can't be activated",
		"those permanents can't attack, block, or be activated until your next turn"],
	["When you exile a card this way, target creature you control gets +X/+0", "When you exile a card this way, target creature you control gets \\+X/\\+0 until end of turn, where X is that card's mana value\\.",
		"When you exile a card this way, target creature you control gets a boost of the card's mana value in power until end of turn."],
	["When the creature leaves the battlefield this turn, sacrifice ~", "When ~ leaves the battlefield this turn, sacrifice that creature\\. When the creature leaves the battlefield this turn, sacrifice ~\\.",
		"~ and that creature share their fate this turn, each sacrificed once the other leaves the battlefield."],
	["Choose a source you control and flip a coin", "Choose a source you control and flip a coin\\. If you win the flip, the next time that source would deal damage this turn, it deals double that damage instead\\. If you lose the flip, the next time it would deal damage this turn, prevent that damage\\.",
		"Flip a coin for a source you control, whose next damage this turn is doubled if you win and prevented if you lose."],
	["Put the exiled card into your hand if it wasn't cast this way", "If ~ was bargained, you may cast the exiled card without paying its mana cost if that spell's mana value is (\\d+) or less\\. Put the exiled card into your hand if it wasn't cast this way\\.",
		"The exiled card can be cast for free at mana value $1 or less when bargained, else it goes into your hand."],
	["put those cards onto the battlefield instead of putting them into your hand", "and put them into your hand\\. If you search your library this way, shuffle\\. If ~ was kicked, put those cards onto the battlefield instead of putting them into your hand\\.",
		"and put them into your hand, or when kicked onto the battlefield."],
	["then reveal cards from the top of your library until you reveal that many creature cards", "Exile all creatures you control, then reveal cards from the top of your library until you reveal that many creature cards\\. Put all creature cards revealed this way onto the battlefield, then shuffle the rest of the revealed cards into your library\\.",
		"Exile all creatures you control, then put as many creature cards from the top of your library onto the battlefield and shuffle the rest back."],
	["Each player loses a third of their life, then discards a third", "Each player loses a third of their life, then discards a third of the cards in their hand, then sacrifices a third of the creatures they control of their choice, then sacrifices a third of the lands they control of their choice\\. Round up each time\\.",
		"Each player gives up a third of their life, hand, creatures, and lands, rounded up."],
	["except their power is half that creature's power", "Destroy target creature\\. If that creature dies this way, its controller creates two tokens that are copies of that creature, except their power is half that creature's power and their toughness is half that creature's toughness\\. Round up each time\\.",
		"Destroy target creature, leaving its controller two tokens of half its size."],
	["When you lose control of that Equipment this turn", "Choose target creature you control and target Equipment\\. Gain control of that Equipment until end of turn\\. Attach it to the chosen creature\\. When you lose control of that Equipment this turn, if it's attached to a creature you control, unattach it\\.",
		"Target creature you control wears target Equipment, yours until end of turn."],
	["each opponent chooses a different nonland card from among them", "Reveal the top (\\w+) cards of your library\\. Starting with the next opponent in turn order, each opponent chooses a different nonland card from among them\\. Put the chosen cards into your hand and the rest on the bottom of your library in a random order\\.",
		"Reveal the top $1 cards of your library, of which each opponent in turn picks a different nonland card for your hand, the rest going to the bottom in a random order."],
	["If the last card exiled isn't a land card, repeat this process", "Exile the top card of your library\\. Exile the top card of your library\\. Exile the top card of your library\\. If the last card exiled isn't a land card, repeat this process\\. Create a 1/1 red Warrior creature token for each nonland card exiled this way\\.",
		"Exile the top three cards of your library, again and again until the last of them is a land card, for a 1/1 red Warrior creature token per nonland card."],
]


static func sentence(r: OracleIr, s: String) -> bool:
	return _whole(r, s) or _aimed(r, s) or _patched(r, s) or _rest(r, s) or _odd(r, s) or PloverWords.sentence(r, s)


## The cards with an effect of their own.
static func _odd(r: OracleIr, s: String) -> bool:
	var m := _m("^tapped ((?:\\w+ )?creatures(?: without \\w+)?) of that player's untap for (\\{\\w+\\}) each as they choose$", s)
	if m != null:
		var asleep := _things(r, m.get_string(1))
		return not asleep.is_empty() and OracleIr.words_known(asleep) and _add(r, "WAKE_PAID", {"query": asleep, "cost": m.get_string(2)})
	m = _m("^the card in your graveyard target opponent chooses goes to your hand, and for (\\{\\w\\}) each time they choose another one instead$", s)
	if m != null:
		var who := _aim(r, "target opponent")
		return who >= 0 and _add(r, "LORE", {"target": who, "cost": m.get_string(1)})
	if _m("^target opponent's new hand is as many cards as it has, chosen by you from it and their library$", s) != null:
		var them := _aim(r, "target opponent")
		return them >= 0 and _add(r, "JESTER", {"target": them})
	m = _m("^you may cast a copy of a card ~ hasn't given you yet, one of (.+)$", s)
	if m != null:
		var names := Array(m.get_string(1).replace(", and ", ", ").split(", ")).map(func(n: String) -> String: return n.strip_edges())
		return names.size() > 1 and _add(r, "GARTH", {"names": names}) and _add(r, "CAST_EXILED", {"n": 1, "pay": true})
	if _m("^that spell joins the cards exiled with ~, and that player may cast copies of all of (?:those|them|it) without paying (?:their|its) mana costs?$", s) != null and r._event_on == "SPELL_CAST":
		return _add(r, "SPELL_AWAY", {}) and _add(r, "AS_PLAYERS", {"who": "TRIGGER_PLAYER", "link": _next_link(r), "do": [
			{"kind": "COPY_CARD", "params": {"cards": "WITH", "as_seat": true}}, {"kind": "CAST_EXILED", "params": {"any": true, "as_seat": true}}]})
	return false


## Sentences with a target of their own.
static func _aimed(r: OracleIr, s: String) -> bool:
	var m := _m("^(target creature) slips by if it's attacking, or fights without harm if it's blocking$", s)
	if m != null:
		var sly := _aim(r, m.get_string(1))
		return sly >= 0 and _add(r, "ESTARK", {"target": sly})
	m = _m("^put up to one target creature card from each graveyard onto the battlefield under your control$", s)
	if m != null:
		var at := r._targets.size()
		for whose in ["SOURCE_CONTROLLER", "OPPONENT"]:
			if r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "controller": whose, "type": "creature"}) < 0:
				return false
			(r._targets.back() as Dictionary)["optional"] = true
		return _add(r, "RETURN_FROM_GRAVEYARD", {"target": at, "to": "BATTLEFIELD", "under_my_control": true, "each_target": at})
	m = _m("^its controller exchanges it for target permanent of its kind another player controls$", s)
	if m != null:
		var other: int = r._add_target("PERMANENT", {"controller": "ANY", "foe_of_event": true, "kind_of_event": true})
		if other < 0:
			return false
		(r._targets[other] as Dictionary)["picker"] = "TRIGGER_PLAYER"
		return _add(r, "SWAP_KIND", {"target": other})
	## "Target creature or planeswalker an opponent controls that's red or white loses all abilities until end of turn."
	m = _m("^(target .+ an opponent controls) that's (white|blue|black|red|green) or (white|blue|black|red|green) loses all abilities until end of turn$", s)
	if m != null:
		var bland := _aim(r, m.get_string(1))
		if bland < 0:
			return false
		(r._targets[bland] as Dictionary)["query"] = {"all": [(r._targets[bland] as Dictionary)["query"], {"any": [2, 3].map(func(i: int) -> Dictionary: return {"color": OracleIr.COLOR_LETTERS[m.get_string(i).to_lower()]})}]}
		return _add(r, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "lose_all": true, "target": bland, "duration": "END_OF_TURN"})
	m = _m("^(target creature an opponent controls) deals damage equal to its power to each other creature that player controls, then each of those creatures deals damage equal to its power to that creature$", s)
	if m != null:
		var bull := _aim(r, m.get_string(1))
		return bull >= 0 and _add(r, "BRAWL", {"target": bull})
	m = _m("^~'s power becomes the toughness of (target creature blocking or being blocked by ~) minus 1 until end of turn, and its toughness becomes 1 plus the power of that creature until end of turn$", s)
	if m != null:
		var foe := _aim(r, m.get_string(1))
		return foe >= 0 and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN",
			"base_pt": [{"expr": "TARGET_TOUGH", "target": foe, "add": -1}, {"expr": "TARGET_POWER", "target": foe, "add": 1}]})
	## "Prevent the next 3 damage that would be dealt to target creature this turn. Put a +0/+1 counter on it for each 1 damage prevented this way
	## at the beginning of the next end step."
	m = _m("^prevent the next (\\d+) damage that would be dealt to (target creature|any target) this turn and give a (\\S+) counter at the next end step for each 1 prevented$", s)
	if m != null:
		var safe: int = r._add_target("ANY_TARGET", {}) if m.get_string(2).to_lower() == "any target" else _aim(r, m.get_string(2))
		return safe >= 0 and _add(r, "SHIELD", {"n": int(m.get_string(1)), "from": {}, "to": {"target": safe}, "then": [{"effects": [{"kind": "LATER", "params": {"step": "END", "whose": "ANY",
			"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [], "effects": [
				{"kind": "PUT_COUNTER", "params": {"name": m.get_string(3), "n": {"expr": "EVENT_AMOUNT"}, "trigger_object": true}}]}}}]}]})
	## "Target creature you control deals damage equal to its power to that permanent."
	m = _m("^(target creature you control) deals damage equal to its power to that permanent$", s)
	if m != null and r._targets.size() == 1 and str((r._targets[0] as Dictionary)["kind"]) == "PERMANENT":
		var biter := _aim(r, m.get_string(1))
		return biter == 1 and _add(r, "BITE", {"stat": "power", "by": {"target": 1}, "to": [{"target": 0}]})
	m = _m("^the owner of the first of (?:those cards|that card) draws a card at the beginning of the next turn's upkeep$", s)
	if m != null:
		return _add(r, "AS_PLAYERS", {"who": "OWNER_OF_TARGET_0", "link": _next_link(r), "do": [{"kind": "DELAY", "params": {"step": "UPKEEP", "whose": "ANY", "action": "DRAW", "ref": "SELF", "as_seat": true}}]})
	m = _m("^the owner of (target nonland permanent) puts it on top of their library and takes (\\d+) damage, or puts it on the bottom$", s)
	if m != null:
		var gone := _aim(r, m.get_string(1))
		return gone >= 0 and _add(r, "CLASH_OFF", {"target": gone, "n": int(m.get_string(2))})
	m = _m("^take any number of target creature and/or planeswalker cards from graveyards for damage equal to their total mana value$", s)
	if m != null:
		var heap: int = r._add_target("CARD_IN_ZONE", {"zone": "GRAVEYARD", "type_any": ["creature", "planeswalker"], "any_owner": true})
		if heap < 0:
			return false
		(r._targets[heap] as Dictionary).merge({"optional": true, "any_number": true})
		return _add(r, "DEAL_DAMAGE", {"n": {"expr": "AIMED_MV"}, "who": "CONTROLLER"}) \
			and _add(r, "RETURN_FROM_GRAVEYARD", {"target": heap, "to": "BATTLEFIELD", "under_my_control": true, "each_target": heap})
	m = _m("^put (up to \\w+ target basic land cards) from a player's graveyard on top of their library in any order$", s)
	if m != null:
		if not _said(r, "exile %s from a single graveyard" % m.get_string(1)) or _last(r, "GRAVE_CARD_MOVE").is_empty():
			return false
		for fx in r._effects:
			if str(fx["kind"]) == "GRAVE_CARD_MOVE":
				(fx["params"] as Dictionary)["to"] = "LIBRARY_TOP"
		return true
	m = _m("^(target creature) you cast this turn has base power and toughness (\\d+)/(\\d+) until your next upkeep$", s)
	if m != null:
		if not _said(r, "target creature has base power and toughness %s/%s until your next upkeep" % [m.get_string(2), m.get_string(3)]):
			return false
		((r._targets.back() as Dictionary)["query"] as Dictionary).merge({"entered_this_turn": true, "cast_by_you": true})
		return true
	## "Target opponent sacrifices a creature of their choice that attacked or blocked this turn."
	m = _m("^(target (?:opponent|player)) sacrifices an? creature of their choice that attacked or blocked this turn$", s)
	if m != null:
		if not _said(r, "%s sacrifices a creature of their choice" % m.get_string(1)) or _last(r, "SACRIFICE").is_empty():
			return false
		(_last(r, "SACRIFICE")["query"] as Dictionary)["fought_turn"] = true
		return true
	return false


## Sentences that change what the one before them did.
static func _patched(r: OracleIr, s: String) -> bool:
	var m := _m("^each of them takes all of it instead, given (.+)$", s)
	if m != null:
		var split := _last(r, "DAMAGE_DIVIDED")
		var hue := _m("^at least (\\w+) (white|blue|black|red|green) mana was spent to cast ~$", m.get_string(1))
		if split.is_empty() or hue == null or OracleIr._num(hue.get_string(1)) < 1:
			return false
		split["whole_if"] = {"spent_min": {"color": OracleIr.COLOR_LETTERS[hue.get_string(2).to_lower()], "n": OracleIr._num(hue.get_string(1))}}
		return true
	## "X can't be greater than the amount of life you lost this turn."
	m = _m("^x can't be greater than (.+)$", s)
	if m != null:
		var pay := _of_kind(r, ["PAY_OPTIONAL"])
		var most: Variant = r._amount_phrase(m.get_string(1))
		if pay.is_empty() or not str(pay.get("cost", "")).contains("{X}") or not most is Dictionary or not OracleIr.words_known(most):
			return false
		pay["x_max"] = most
		return true
	## "that player sacrifices two of those creatures of their choice instead" (Gideon's Triumph; the condition comes first)
	if _m("^put one pile into your hand and the other into your graveyard$", s) != null and str(_last(r, "SHOWN_PILES").get("split", "")) == "TARGET_0":
		return _add(r, "SHOWN_PUT", {"cards": "PICKED", "to": "HAND"}) and _add(r, "SHOWN_PUT", {"cards": "LEFT", "to": "GRAVEYARD"})
	m = _m("^that player sacrifices two creatures of their choice that attacked or blocked this turn$", s)
	if m != null:
		if not _said(r, "that player sacrifices two creatures of their choice") or _last(r, "SACRIFICE").is_empty():
			return false
		(_last(r, "SACRIFICE")["query"] as Dictionary)["fought_turn"] = true
		return true
	m = _m("^the creature you control gets a \\+1/\\+1 counter given power (\\d+) or greater$", s)
	if m != null:
		if not _said(r, "put a +1/+1 counter on the creature you control"):
			return false
		var put := _last(r, "PUT_COUNTER")
		if not put.has("target"):
			return false
		for i in r._targets.size():
			if str(((r._targets[i] as Dictionary).get("query", {}) as Dictionary).get("controller", "")) == "SOURCE_CONTROLLER":
				put["target"] = i
		put["if_target_matches"] = {"target": int(put["target"]), "query": {"power_min": int(m.get_string(1))}}
		return true
	## "It enters tapped and attacking that player."
	if _m("^it enters tapped and attacking that player$", s) != null:
		var into := _of_kind(r, ["RETURN_FROM_GRAVEYARD"])
		if into.is_empty() or str(into.get("to", "")) != "BATTLEFIELD":
			return false
		into["tapped"] = true
		return _add(r, "JOIN_ATTACK", {})
	## "It's a black Zombie in addition to its other colors and types." (a card that just came back)
	m = _m("^it's an? (white|blue|black|red|green) (\\w+) in addition to its other colors and types$", s)
	if m != null and not _last(r, "FALLEN_BACK").is_empty() and SubtypeDb.is_creature_type(SubtypeDb.canonical(m.get_string(2))):
		return _add(r, "PUMP", {"moved": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
			"change": {"color_add": [OracleIr.COLOR_LETTERS[m.get_string(1).to_lower()]], "creature_add": [SubtypeDb.canonical(m.get_string(2))]}})
	## "If that creature is legendary, instead create two of those tokens that are tapped and attacking."
	if _m("^if that creature is legendary, instead create two of those tokens that are tapped and attacking$", s) != null:
		var made := _last(r, "CREATE_TOKEN")
		if made.is_empty() or int(made.get("count", 0)) != 2:
			return false
		var star := {"of_trigger": {"is": {"legendary": true}}}
		var again := made.duplicate(true)
		again["attacking"] = true
		OracleIr.LateWords._when(r._effects.back(), {"not": star})
		return _add(r, "CREATE_TOKEN", again) and _when(r, r._effects.size() - 1, star)
	## "~ has base power and base toughness each equal to the number of cards exiled this way."
	m = _m("^~ has base power and base toughness each equal to (.+)$", s)
	if m != null:
		var size: Variant = r._amount_phrase(m.get_string(1))
		return size is Dictionary and OracleIr.words_known(size) and _add(r, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT", "base_pt": [size, (size as Dictionary).duplicate(true)]})
	return false


static func _rest(r: OracleIr, s: String) -> bool:
	var m := _m("^choose a nonland card name, then (target player reveals their hand and discards all cards with that name)$", s)
	if m != null:
		var who := _aim(r, "target player")
		return who >= 0 and _add(r, "NAME_CARD", {"filter": {"not_type": "land"}}) and _add(r, "SEARCH", {"whose": "TARGET_%d" % who, "zones": ["HAND"], "show": "REVEAL", "same_name": "NAMED",
			"picks": [{"filter": {}, "any": true}], "all": true, "to": "DISCARD"})
	## "copy that card and you may cast the copy. That copy costs {2} less to cast." (the card just drawn)
	m = _m("^copy that card and you may cast the copy for (\\d+) less$", s)
	if m != null and r._event_on == "DRAWS":
		return _add(r, "COPY_CARD", {"cards": "DRAWN"}) and _add(r, "CAST_EXILED", {"n": 1, "pay": true, "less": int(m.get_string(1))})
	## "They're Zombies in addition to their other types." (the cards that just came back)
	m = _m("^they're (\\w+?)s in addition to their other types$", s)
	if m != null and _last(r, "RETURN_FROM_GRAVEYARD").has("each_target") and SubtypeDb.is_creature_type(SubtypeDb.canonical(m.get_string(1))):
		return _add(r, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "change": {"creature_add": [SubtypeDb.canonical(m.get_string(1))]}, "moved": true, "duration": "PERMANENT",
			"each_target": _last(r, "RETURN_FROM_GRAVEYARD")["each_target"]})
	## "When you exile a nonland card this way, ~ deals damage equal to the exiled card's mana value to any target."
	m = _m("^when you exile an? (.+? card) this way, (.+)$", s)
	if m != null:
		var kind := _cards(r, m.get_string(1))
		var then: Dictionary = r._reflexive(m.get_string(2))
		if kind.is_empty() or then.is_empty() or r._exiled_at() < 0:
			return false
		(then["params"] as Dictionary)["if_exiled"] = kind
		r._effects.append(then)
		return true
	## "You may cast Equipment spells this way without paying their mana costs.", "you may play cards this way without paying their mana costs"
	m = _m("^you may (?:play|cast) (?:cards|(?:(\\w+) )?spells) this way without paying their mana costs$", s)
	if m != null:
		var open := _of_kind(r, ["PERMIT"])
		if open.is_empty():
			return false
		var free := open.duplicate(true)
		free["free"] = true
		if m.get_string(1) != "":
			var like := _cards(r, m.get_string(1) + " card")
			if like.is_empty():
				return false
			free["filter"] = like
			free["cast_only"] = true
		return _add(r, "PERMIT", free)
	## "Copy that spell if it targets a permanent or player ... If you don't copy a spell this way, draw a card."
	if _m("^copy that spell if it targets a permanent or player, otherwise draw a card$", s) != null:
		return _add(r, "COPY_SPELL_N", {"n": 1, "if_cond": _atleast({"expr": "AIMS_THINGS"})}) and _add(r, "DRAW", {"n": 1, "if_cond": {"not": _atleast({"expr": "AIMS_THINGS"})}})
	## "any opponent may tap an untapped creature they control. If they do, ..."
	m = _m("^if they do, (.+)$", s)
	if m != null:
		var tolls := _last(r, "AS_PLAYERS")
		if str(tolls.get("prompt", "")) != "Tap an untapped creature you control?" or tolls.has("then"):
			return false
		var from2 := r._effects.size()
		if not _said(r, m.get_string(1)) or r._effects.size() == from2:
			return false
		tolls["then"] = r._effects.slice(from2)
		r._effects.resize(from2)
		return true
	if _m("^any opponent may tap an untapped creature they control$", s) != null:
		if not _add(r, "AS_PLAYERS", {"who": "EACH_OPPONENT", "first": true, "may": true, "link": _next_link(r)}):
			return false
		var ask := _last(r, "AS_PLAYERS")
		ask.merge({"check": true, "prompt": "Tap an untapped creature you control?", "bot": true, "do": [{"kind": "DO_SOME", "params": {"act": "TAP", "n": 1, "must": true, "query": {"type": "creature", "untapped": true, "controller": "SOURCE_CONTROLLER"}, "as_seat": true}}]}, true)
		return true
	if _m("^shuffle your library, then exile that many cards from the top$", s) != null and str(_of_kind(r, ["PAY_OPTIONAL"]).get("energy", "")) == "ANY":
		return _add(r, "SHUFFLE", {}) and _add(r, "EXILE_TOP", {"n": {"expr": "ENERGY_PAID"}, "link": true})
	## "The next time you attack this turn, untap each creature you control."
	m = _m("^the next time you attack this turn, (.+)$", s)
	if m != null:
		var text := "Whenever you attack, %s." % m.get_string(1)
		return OracleIr.emblem_reads(text) and _add(r, "WATCH", {"text": text, "until": "END_OF_TURN", "once": true})
	## "[If you can't,] tap ~, and an opponent may gain control of a creature you control of their choice for as long as ~ remains on the battlefield."
	m = _m("^(tap ~,? and )?an opponent may gain control of a creature you control of their choice for as long as ~ remains on the battlefield$", s)
	if m != null:
		return (m.get_string(1) == "" or _add(r, "TAP", {"self": true})) and _add(r, "DENIZEN", {})
	## "Until end of turn, ~ becomes a black and green Plant Zombie creature with "~'s power and toughness are each equal to the number of ..."."
	m = _m("^until end of turn, ~ becomes an? (.+?) creature with \"~'s power and toughness are each equal to (.+?)\\.?\"$", s)
	if m != null:
		var big: Variant = r._amount_phrase(m.get_string(2))
		if not big is Dictionary or not OracleIr.words_known(big) or not _said(r, "~ becomes a %s creature with base power and toughness 1/1 until end of turn" % m.get_string(1)):
			return false
		var grown := _last(r, "PUMP")
		if not grown.has("base_pt"):
			return false
		grown["base_pt"] = [big, (big as Dictionary).duplicate(true)]
		grown["live"] = true
		return true
	m = _m("^that player draws a card for each (\\w+) counter on ~ and takes that much damage for them$", s)
	if m != null:
		return _add(r, "DREW", {"who": "TRIGGER_PLAYER"}) and _add(r, "DRAW", {"n": {"expr": "SELF_COUNTERS", "name": m.get_string(1)}, "who": "TRIGGER_PLAYER"}) \
			and _add(r, "DEAL_DAMAGE", {"n": {"expr": "DREW_SINCE", "who": "TRIGGER_PLAYER"}, "who": "TRIGGER_PLAYER"})
	## "[you may have that player gain control of ~ ...] If you don't, convert it."
	if _m("^without that, ~ converts$", s) != null:
		var link := str(_of_kind(r, ["MAY"]).get("link", ""))
		return link != "" and _add(r, "TRANSFORM", {"self": true, "if_not_link": link})
	m = _m("^(~ deals damage to that creature equal to the exiled card's mana value), or you may play that card until end of turn$", s)
	if m != null:
		var way := _next_link(r)
		var from := r._effects.size()
		if not _add(r, "MAY", {"link": way, "prompt": "Have it deal the damage? If you don't, you may play the exiled card this turn."}) or not _said(r, m.get_string(1)):
			return false
		(r._effects.back()["params"] as Dictionary)["if_link"] = way
		return r._effects.size() == from + 2 and _add(r, "PERMIT", {"until": "TURN", "if_not_link": way})
	if _m("^you may attach it to a creature you control, being an equipment$", s) != null:
		var before_it := r._effects.size()
		if not _said(r, "you may attach it to a creature you control"):
			return false
		for k in range(before_it, r._effects.size()):
			((r._effects[k] as Dictionary)["params"] as Dictionary)["if_moved_subtype"] = "Equipment"
		return true
	## "Target opponent looks at the top three cards of your library and separates them into a face-down pile and a face-up pile."
	if _m("^target opponent makes a face-down pile and a face-up pile of the top three cards of your library$", s) != null:
		return r._add_target("PLAYER", {"opponent": true}) >= 0 and _add(r, "SHOW", {"n": 3, "reveal": false, "tally": "shown"}) \
			and _add(r, "SHOWN_PILES", {"split": "TARGET_0", "choose": "YOU", "hidden": true, "tally": "picked"})
	return false


## [the sentence, the effect, its params ("$1": what the first group says, a number when it's one)]
const WHOLE := [
	["^you, then each other player, may pay any amount of life, again and again until no one does, for a 1/1 black rat creature token for each 1 life$", "VERMIN",
		{"spec": {"p": "1", "t": "1", "colors": ["B"], "subtypes": ["Rat"], "keywords": [], "artifact": false}}],
	["^players take turns putting artifact, creature, enchantment, or land cards from their hands onto the battlefield$", "EUREKA", {"filter": {"type_any": ["artifact", "creature", "enchantment", "land"]}}],
	["^remove ~ from combat, unblock what only it blocked, and it can't block this turn$", "UNBLOCK", {}],
	["^that player simultaneously untaps each tapped artifact, creature, and land they control and taps each untapped artifact, creature, and land they control$", "SANDS", {"who": "TRIGGER_PLAYER"}],
	["^each player reveals a card from their hand, and the creature cards with the lowest mana value are put onto the battlefield$", "GAMBIT", {}],
	["^each player keeps a creature with an? (\\w+) counter and sacrifices the rest$", "VOW", {"name": "$1"}],
	["^put a permanent card from the top of your library onto the battlefield for each time ~ has mutated, exiling the others on the way$", "STARRIX", {"n": {"expr": "MUTATED"}}],
	["^a nonlegendary token copy of ~ attacks each other opponent until end of combat$", "SPREAD_OUT", {}],
	["^~ is sacrificed when that token leaves the battlefield$", "TWIN_BOND", {}],
	["^you take the creature it targets for the turn$", "TAKE_AIMED", {}],
	["^that creature's controller trades it for a 0/2 colorless wall artifact creature token with defender at end of combat$", "BASALT",
		{"spec": {"p": "0", "t": "2", "colors": [], "subtypes": ["Wall"], "keywords": ["Defender"], "artifact": true}}],
	["^that player or that planeswalker's controller gains no life this turn$", "NO_LIFE_GAIN", {"who": "CONTROLLER_OF_TARGET_0"}],
	["^counter all spells your opponents control and all abilities your opponents control$", "ANSWER_ALL", {}],
	["^attacking doesn't cause creatures you control to tap this combat if ~ is untapped$", "CALM", {}],
	["^(?:have )?defending player plays? with their hand revealed for as long as ~ remains on the battlefield$", "OPEN_HAND", {"who": "DEFENDER"}],
	["^two creatures of your choice you control get the difference of their powers as \\+1/\\+1s and trample until end of turn, and you draw that many cards$", "SPRY", {}],
	["^(?:then )?exile ~ and those creature cards$", "BURY_COST", {}],
	["^that opponent can't attack you this combat unless they pay \\{1\\} for each card in their hand$", "TOLL_HAND", {}],
	["^two piles of (?:them|it) go to your hand and to your graveyard, as an opponent chooses$", "SPOILS", {}],
	["^(?:you may )?pay that much life again to copy it$", "LIFE_AGAIN", {}],
	["^each player spares a creature, yours first and theirs no stronger, and the other creatures are exiled$", "SUNBURST", {}],
	["^another attacking creature of your choice with lesser power gains double strike until end of turn$", "LESSER", {"target": 0, "keywords": ["Double strike"]}],
	["^the top card of your library is yours to play without paying its mana cost$", "TOP_FREE", {}],
	["^(?:then )?put an? (\\w+) counter on either of (?:them|it)$", "EITHER", {"name": "$1"}],
	["^sacrifice ~ and return a card exiled with it at random to its owner's hand$", "SHUT_PORTAL", {}],
	["^return one of them to the battlefield tapped under its owner's control with an? (\\w+) counter on it$", "ONE_BACK", {"counter": "$1"}],
	["^discarding a card pays for casting that card$", "CLAW", {}],
	["^exile that spell instead of putting it into its owner's graveyard as it resolves$", "FORGED", {}],
	["^copy that spell or ability$", "COPY_ENTRY", {"of": "TRIGGER"}],
	["^that player can't attack you during their next turn$", "PEACE", {"who": "TRIGGER_PLAYER", "only_you": true}],
	["^choose a creature type that hasn't been noted for ~$", "CHOOSE_TYPE", {"auto": true, "fresh": true}],
	["^that opponent may cast the exiled card without paying its mana cost$", "CAST_EXILED", {"cards": "ALL", "who": "OPPONENT"}],
	["^you may cast a spell from each opponent's graveyard without paying its mana cost, exiling it afterwards$", "CAST_EXILED", {"cards": "YARD:EACH_OPPONENT", "any": true, "per_owner": true, "exile_after": true}],
	["^you may cast a legendary spell from your hand, from your graveyard, or from among cards you own in exile without paying its mana cost$", "CAST_EXILED", {"cards": "MINE_ANYWHERE", "n": 1, "filter": {"legendary": true}}],
	["^you may cast an instant or sorcery spell from among cards exiled with ~ that goes to the bottom of its owner's library afterwards$", "CAST_EXILED",
		{"cards": "WITH", "n": 1, "filter": {"type_any": ["instant", "sorcery"]}, "pay": true, "exile_after": "BOTTOM"}],
	["^put the top creature card of defending player's graveyard onto the battlefield under your control$", "TAKE_CARDS", {"pool": "YARD_OF:DEFENDER", "filter": {"type": "creature"}, "n": 1, "top": true, "to": "BATTLEFIELD"}],
	["^two cards of your choice drawn this turn cost you (\\d+) life each or go back on top of your library$", "SYLVAN", {"n": 2, "life": "$1"}],
	["^any number of cards from your hand trade places with as many cards from the top of your library$", "SCROLL_RACK", {}],
	["^each player pays the mana cost of the creature they control with the greatest mana value or sacrifices it$", "TARIFF", {}],
	["^each player secretly chooses a number, the highest one costs that much life, and brings two \\+1/\\+1 counters on ~ when it's yours$", "OGRE", {}],
	["^copy everything else of yours on the stack, spells first$", "ULALEK", {}],
	["^a player of your choice puts two \\+1/\\+1 counters on a creature they control, a second one draws a card, and a third one creates two treasure tokens$", "GLUNTCH", {}],
	["^cards with the same names as five permanents of your choice you control may come from your library onto the battlefield tapped$", "CLARION", {}],
	["^search your library for three creature cards with different names, one of which goes to your hand at random$", "CLANS", {}],
	["^reveal a card from your hand or the top card of your library, which goes onto the battlefield when it's a creature card$", "EITHER_SHOWN", {}],
	["^~ attacks a random opponent it didn't attack during your last combat if able, and is tapped when there is none$", "RAID_ANEW", {}],
	["^(?:have )?the value of x becomes? (\\d+)$", "X_BECOMES", {"n": "$1"}],
	["^you may activate loyalty abilities of ~ twice this turn rather than only once$", "WATCH",
		{"text": "You may activate the loyalty abilities of ~ twice each turn rather than only once.", "until": "END_OF_TURN"}],
	["^separate all creatures each opponent controls into two piles, of which only the one they choose can block this turn$", "SPLIT_UP", {"who": "EACH_OPPONENT", "query": {"type": "creature"}, "then": "MAY_BLOCK"}],
	["^permanents you control that would be put into a graveyard this turn are exiled, and come back at the beginning of the next end step$", "GOES_INSTEAD",
		{"rule": {"from": "BATTLEFIELD", "owner": "ANY", "query": {"controller": "SOURCE_CONTROLLER"}, "to": "EXILE", "tokens": true, "back": true}}],
	["^exile all creature cards in all graveyards that were put there from the battlefield this turn$", "SWEEP", {"zones": ["GRAVEYARD"], "who": "EACH_PLAYER", "query": {"type": "creature", "put_there": "BATTLEFIELD"}}],
]


static func _whole(r: OracleIr, s: String) -> bool:
	for row in WHOLE:
		var m := _m(str(row[0]), s)
		if m == null:
			continue
		## (what blocked ~, not ~ itself)
		if str(row[1]) == "BASALT" and not r._event_partner:
			return false
		var p: Dictionary = (row[2] as Dictionary).duplicate(true)
		for k in p:
			if str(p[k]) == "$1":
				p[k] = OracleIr._num(m.get_string(1)) if OracleIr._num(m.get_string(1)) > 0 else m.get_string(1)
		return _add(r, str(row[1]), p)
	return false


## Amounts, null for others.
static func amount(r: OracleIr, p: String) -> Variant:
	var fell := _m("^the total power of (.+) that died this turn$", p)
	if fell != null:
		var them := _things(r, fell.get_string(1))
		return {"expr": "TURN", "of": "DIED", "who": "ANY", "among": them, "stat": "power"} if not them.is_empty() and OracleIr.words_known(them) else null
	if p.to_lower() == "the amount of mana ~ produced" and r._event_on == "MANA_RESOLVED":
		return {"expr": "EVENT_AMOUNT"}
	return PloverWords.amount(r, p)


## "for each ...", null for others.
static func count(r: OracleIr, p: String) -> Variant:
	## ("slime counters on @31": a permanent by its number)
	var on := _m("^(\\S+) counters? on @(\\d+)$", p)
	if on != null:
		return {"expr": "COUNTERS_AMONG", "name": on.get_string(1).to_lower(), "among": {"ids": [int(on.get_string(2))]}}
	if p.to_lower() == "spell and ability countered this way":
		return {"expr": "NOTED", "key": "answered"}
	return PloverWords.count(r, p)


## Conditions in lower case, {} for others.
static func condition(r: OracleIr, t: String) -> Dictionary:
	if t == "~'s sneak cost was paid this turn":
		return {"every": [{"paid_mode": "sneak"}, {"is": {"entered_this_turn": true}}]}
	if t == "~ is enchanted, equipped, and has a counter on it":
		return {"every": [{"self_state": "enchanted"}, {"self_state": "equipped"}, {"self_any_counter": true}]}
	if t == "its mana cost contains {x}":
		return _atleast({"expr": "MOVED_X"})
	## "if you control a Squirrel or returned a Squirrel card to your hand this way"
	var m := _m("^you control an? (\\w+) or returned an? \\1 card to your hand this way$", t)
	if m != null and not _of_kind(r, ["TAKE_CARDS"]).is_empty():
		var here := _cond(r, "you control a " + m.get_string(1))
		return {"any": [here, {"milled": {"subtype": SubtypeDb.canonical(m.get_string(1))}, "n_min": 1, "taken": true}]} if not here.is_empty() else {}
	return PloverWords.condition(r, t)


## What a trigger waits for, without its "When" or "Whenever", {} for others.
static func header(r: OracleIr, h: String) -> Dictionary:
	if h.to_lower() == "a creature you control enlists a creature":
		return {"on": "ENLISTS", "scope": "ANY", "filter": {"type": "creature", "controller": "SOURCE_CONTROLLER"}}
	if h.to_lower() == "a mana ability of ~ resolves":
		return {"on": "MANA_RESOLVED"}
	return PloverWords.header(r, h)


## Whole lines, [] for others.
static func line(def: CardDefinition, t: String) -> Array:
	## "While an opponent is choosing targets as part of casting a spell they control or activating an ability they control, that player must choose
	## at least one Flagbearer on the battlefield if able."
	if _m("^while an opponent is choosing targets as part of casting a spell they control or activating an ability they control, that player must choose at least one flagbearer on the battlefield if able\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "flagbearer": true})]
	if _m("^rather than the attacking player, you assign the combat damage of each creature attacking you\\. you can divide that creature's combat damage as you choose among any of the creatures blocking it\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "guard_assigns": true})]
	if _m("^if a player would draw a card, they reveal it instead\\. then any other player may pay 2 life\\. if a player does, put that card into its owner's graveyard\\. otherwise, that player draws a card\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "draw_rule": {"who": "EACH", "do": {"kind": "SPELL", "costs": [], "targets": [], "restrictions": [], "effects": [{"kind": "WEIRDED", "params": {}}]}}})]
	## "At the beginning of each player's upkeep, that player chooses target player who has more life than they do and is their opponent. The first
	## player may ..." (the Oaths)
	var m := _m("^at the beginning of each player's upkeep, that player chooses target player (who has more life than they do|who controls more lands than they do|who controls more creatures than they do|who has more cards in hand than they do|whose graveyard has fewer creature cards in it than their graveyard does) and is their opponent\\. the first player may (.+)$", t)
	if m != null:
		return _oath(def, m.get_string(1).to_lower(), m.get_string(2))
	## "Whenever you activate an ability that isn't a mana ability, if life was paid to activate it, ..."
	m = _m("^(whenever you activate an ability that isn't a mana ability), if life was paid to activate it, (.+)$", t)
	if m != null:
		var again := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if again.is_empty():
			return []
		(again[0]["trigger"] as Dictionary)["only_when"] = {"life_paid": true}
		return again
	m = _m("^once each turn, you may cast a spell with mana value less than or equal to (.+?) from among cards exiled with ~ this turn without paying its mana cost\\.?$", t)
	if m != null:
		var elves := _plain(def, "Once each turn, you may cast a spell with mana value less than or equal to %s from among cards exiled with ~ without paying its mana cost." % m.get_string(1))
		if elves.is_empty() or not (elves[0]["static"] as Dictionary).has("play_exiled_with"):
			return []
		(elves[0]["static"] as Dictionary)["this_turn"] = true
		return elves
	m = _m("^(whenever you activate an ability of an artifact or creature that isn't a mana ability), if one or more permanents were sacrificed to activate it, (.+)$", t)
	if m != null:
		var ash := _plain(def, "%s, %s" % [m.get_string(1), m.get_string(2)])
		if ash.is_empty():
			return []
		(ash[0]["trigger"] as Dictionary)["only_when"] = {"fed": true}
		return ash
	m = _m("^whenever a creature you control attacks, if it enlisted a creature this combat, the creature that attacked (gains .+ until end of turn)\\. if that creature's power is (\\d+) or greater, (.+)$", t)
	if m != null:
		return _plain(def, "Whenever a creature you control enlists a creature, it %s. If its power is %s or greater, %s" % [m.get_string(1), m.get_string(2), m.get_string(3)])
	m = _m("^(whenever another permanent you control enters), if it wasn't put onto the battlefield with this ability, you may put a permanent card with equal or lesser mana value from your hand onto the battlefield\\.?$", t)
	if m != null:
		var tree := _plain(def, m.get_string(1) + ", you may put a permanent card with mana value less than or equal to that permanent's mana value from your hand onto the battlefield.")
		if tree.is_empty():
			return []
		(tree[0]["trigger"] as Dictionary)["only_when"] = {"not_by_me": true}
		return tree
	m = _m("^if ~ would deal combat damage to a player, prevent that damage\\. ~'s controller and that player each draw half that many cards, rounded down\\.?$", t)
	if m != null:
		var half := {"expr": "EVENT_AMOUNT", "div": 2}
		return [OracleIr._st({"scope": "NONE", "shield": {"combat": true, "from": {"self": true}, "to": {"player": "ANY"}, "then": [{"effects": [
			{"kind": "DRAW", "params": {"n": half}}, {"kind": "DRAW", "params": {"n": half.duplicate(), "who": "TRIGGER_PLAYER"}}]}]}})]
	m = _m("^you may cast spells from among cards in exile your opponents own with (\\w+) counters on them, and you may spend mana from snow sources as though it were mana of any color to cast those spells\\.?$", t)
	if m != null:
		return [OracleIr._st({"scope": "NONE", "play_exiled_with": true, "counter": m.get_string(1), "not_own": true, "cast_only": true, "any": "SNOW", "condition": {}})]
	if _m("^if you would put one or more counters on a creature or planeswalker you control or on yourself, put that many plus one of each of those kinds of counters on that permanent or player instead\\.?$", t) != null:
		return [OracleIr._st({"scope": "NONE", "counter_repl": {"counter": "", "on": "permanent", "yours": true, "by_you": true, "players": "YOU", "plus": 1, "query": {"type_any": ["creature", "planeswalker"]}}})]
	## "When ~ enters and whenever you play a card with two or more card types, ..."
	m = _m("^when ~ enters and whenever you play a card with two or more card types, (.+)$", t)
	if m != null:
		var out: Array = []
		for head in ["When ~ enters", "Whenever you cast a spell", "Whenever you play a land"]:
			var got := _plain(def, "%s, %s" % [head, m.get_string(1)])
			if got.is_empty():
				return []
			if head != "When ~ enters":
				var trig: Dictionary = got[0]["trigger"]
				var filter: Dictionary = trig.get_or_add("filter", {})
				if str(trig["on"]) == "SPELL_CAST":
					(filter.get_or_add("query", {}) as Dictionary)["types_min"] = 2
				else:
					filter["types_min"] = 2
			out.append(got[0])
		return out
	## "You may reveal the first card you draw each turn as you draw it. Whenever you reveal an instant or sorcery card this way, ..."
	m = _m("^you may reveal the first card you draw each turn as you draw it\\. whenever you reveal an? (.+ card) this way, (.+)$", t)
	if m != null:
		var kind := _cards(OracleIr.new(), m.get_string(1))
		var shown := _plain(def, "Whenever you draw your first card each turn, " + m.get_string(2))
		if kind.is_empty() or not OracleIr.words_known(kind) or shown.is_empty() or str((shown[0]["trigger"] as Dictionary).get("on", "")) != "DRAWS":
			return []
		(shown[0]["trigger"] as Dictionary)["card"] = kind
		return [OracleIr._st({"scope": "NONE", "show_first_draw": true, "shows": kind.duplicate(true)})] + shown
	## "Whenever one or more creatures with power or toughness equal to the chosen number attack one of your opponents, ..."
	m = _m("^whenever one or more creatures with power or toughness equal to the chosen number attack one of your opponents, (.+)$", t)
	if m != null:
		var duel := _plain(def, "Whenever one or more creatures attack one of your opponents, " + m.get_string(1))
		if duel.is_empty() or not (duel[0]["trigger"] as Dictionary).get("filter") is Dictionary:
			return []
		((duel[0]["trigger"] as Dictionary)["filter"] as Dictionary)["chosen_number"] = ["power", "toughness"]
		return duel
	return PloverWords.line(def, t)


## [what is compared, by how much] (TargetingManager `rival`)
const RIVALS := {"who has more life than they do": ["LIFE", 1], "who controls more lands than they do": ["LANDS", 1], "who controls more creatures than they do": ["CREATURES", 1],
	"who has more cards in hand than they do": ["HAND", 1], "whose graveyard has fewer creature cards in it than their graveyard does": ["YARD_CREATURES", -1]}


static func _oath(def: CardDefinition, who: String, what: String) -> Array:
	var got: Array = []
	var hit := _m("^have ~ deal (\\d+) damage to the second player\\.?$", what)
	if hit != null:
		got = _plain(def, "At the beginning of each player's upkeep, that player may draw a card.")
		if got.is_empty():
			return []
		got[0]["effects"] = [{"kind": "AS_PLAYERS", "params": {"who": "TRIGGER_PLAYER", "link": "seat_1", "do": [], "may": true, "bot": true, "prompt": "Have it deal %s damage to that opponent?" % hit.get_string(1),
			"then": [{"kind": "DEAL_DAMAGE", "params": {"n": int(hit.get_string(1)), "target": 0}}]}}]
	elif _m("^reveal cards from the top of their library until they reveal a creature card\\. if the first player does, that player puts that card onto the battlefield and all other cards revealed this way into their graveyard\\.?$", what) != null:
		got = _plain(def, "At the beginning of each player's upkeep, that player reveals cards from the top of their library until they reveal a creature card. They put that card onto the battlefield and the rest into their graveyard.")
		if got.is_empty():
			return []
		got[0]["effects"] = [{"kind": "AS_PLAYERS", "params": {"who": "TRIGGER_PLAYER", "link": "seat_1", "do": [], "may": true, "bot": true,
			"prompt": "Reveal cards until a creature card, and put it onto the battlefield? The others go to your graveyard", "then": got[0]["effects"]}}]
	else:
		got = _plain(def, "At the beginning of each player's upkeep, that player may %s" % what.replace("If the first player does,", "If they do,"))
	if got.is_empty() or not (got[0].get("targets", []) as Array).is_empty():
		return []
	var row: Array = RIVALS[who]
	got[0]["targets"] = [{"id": 0, "kind": "PLAYER", "count": 1, "picker": "TRIGGER_PLAYER", "query": {"rival": {"of": row[0], "by": row[1]}}}]
	return got
