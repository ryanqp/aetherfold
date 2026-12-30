class_name CombatState
extends RefCounted

var attacker_ids: Array[int] = []
var defending_player_id: int = -1
## attacker object id -> defending player id. Empty means every attacker uses defending_player_id.
var defenders: Dictionary = {}
## attacker object id -> the planeswalker or battle it attacks (its defender is who defends that: AttackTargets). None: it attacks the player.
var attacked: Dictionary = {}
## Attackers that attack together (Bands): lists of object ids.
var bands: Array = []
## attacker object id -> Array of blocker object ids, in damage assignment order.
var blockers: Dictionary = {}
## True once the defending player has declared blockers this combat (even "no blocks").
var blocks_declared: bool = false:
	set(now):
		blocks_declared = now
		if not now:
			unblocked_told = false
## "Whenever ~ attacks and isn't blocked" was looked at for this combat.
var unblocked_told: bool = false
## The defending player is putting creatures into piles instead (Camouflage): nobody declares blockers.
var piling: bool = false
## Combat damage the attacking player divided by hand: "attacker:pass" -> {blocker id (or the defending player's target id): amount}.
var damage_plans: Dictionary = {}
## "Each opponent can't block with more than one creature this combat.": the most creatures that may block, -1 for no such limit.
var block_cap: int = -1
## Damage passes finished so far this combat (0, 1 after first strike, 2 when done) and whether there are two of them.
var damage_passes_done: int = 0
var damage_split: bool = false
## Players get to act between the two (CR 510.4); false when something runs the whole combat damage at once.
var by_steps: bool = false
## Who had first or double strike as the first of the two began: only double strikers among them deal damage again (CR 510.4).
var struck_first: Array = []


## `id` joins the attack, attacking what `like` attacks (CR 508.4, 702.49c); like the first attacker when that isn't attacking.
func join(id: int, like: int = 0) -> void:
	if not attacker_ids.has(id):
		attacker_ids.append(id)
	defenders[id] = int(defenders.get(like, defending_player_id))
	if int(attacked.get(like, 0)) != 0:
		attacked[id] = int(attacked[like])


## `id` stops attacking.
func leave(id: int) -> void:
	attacker_ids.erase(id)
	defenders.erase(id)
	attacked.erase(id)


## `blocker_id` is out of combat. What it was blocking stays blocked (CR 509.1h): 0 stands for a blocker that isn't there any more.
func drop_blocker(blocker_id: int) -> void:
	for k in blockers:
		var by: Array = blockers[k]
		if by.has(blocker_id):
			by.erase(blocker_id)
			if by.is_empty():
				by.append(0)


func was_blocked(attacker_id: int) -> bool:
	return blockers.get(attacker_id) is Array and not (blockers[attacker_id] as Array).is_empty()
