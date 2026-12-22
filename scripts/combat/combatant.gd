extends RefCounted
## One champion or enemy, in or out of battle.
##
## Base stats come from data/champions.json or data/enemies.json. HP carries
## between fights during a run; block, statuses and cooldowns reset each fight.

const Rules = preload("res://scripts/combat/rules.gd")

var id: String = ""
var display_name: String = ""
var rarity: int = Rules.Rarity.COMMON
var attack: int = 0
var defense: int = 0
var health: int = 0
var speed: int = 3
var attack_type: int = Rules.AttackType.FORCE_MELEE
var weapon_property: int = Rules.WeaponProperty.NONE
var crit_chance: float = Rules.DEFAULT_CRITICAL_HIT_CHANCE
var prestige: int = 0
var bonus_health: int = 0
var art: String = ""
var flavor: String = ""

## Enemy-only: a snowgap skill this enemy may use instead of a plain hit.
## {"category": Rules.SkillCategory.*, "level": 1..3, "value": float, "title": String}
var skill: Dictionary = {}
var skill_cooldown: int = 0

## Boss / arena multipliers on top of the base stats.
var attack_multiplier: float = 1.0
var defense_multiplier: float = 1.0
var hp_multiplier: float = 1.0
var is_boss: bool = false

var hp: int = 0

# Per-fight state
var block: int = 0            ## Flat damage removed from each incoming hit until the next enemy action ends.
var attack_bonus: int = 0     ## Added to this combatant's next hit (Rally cards, Power Strike).
var stunned_turns: int = 0    ## Skips this many of its own actions.
var trapped: bool = false     ## Ensnaring: skips its next action.
var disarmed_turns: int = 0   ## Fights as Hand-to-Hand with no weapon property.
var poison_turns: int = 0
var poison_min: int = 0
var poison_max: int = 0
var bleed_turns: int = 0      ## Maim
var bleed_min: int = 0
var bleed_max: int = 0


static func from_dict(d: Dictionary):
	var c = load("res://scripts/combat/combatant.gd").new()
	c.id = str(d.get("id", ""))
	c.display_name = str(d.get("name", c.id))
	c.rarity = int(d.get("rarity", 0))
	c.attack = int(d.get("attack", 0))
	c.defense = int(d.get("defense", 0))
	c.health = int(d.get("health", 0))
	c.speed = int(d.get("speed", 3))
	c.attack_type = int(d.get("attack_type", 0))
	c.weapon_property = int(d.get("weapon_property", 0))
	c.crit_chance = float(d.get("crit_chance", Rules.DEFAULT_CRITICAL_HIT_CHANCE))
	c.prestige = int(d.get("prestige", 0))
	c.art = str(d.get("art", ""))
	c.flavor = str(d.get("flavor", ""))
	var s = d.get("skill", null)
	if s is Dictionary and not s.is_empty():
		c.skill = {
			"category": int(s.get("category", 0)),
			"level": int(s.get("level", 1)),
			"value": float(s.get("value", 0.0)),
			"title": str(s.get("title", "")),
		}
	c.hp = c.max_hp()
	return c


## Turns this enemy into an act boss with snowgap's Legend Boss multipliers.
func make_boss() -> void:
	is_boss = true
	hp_multiplier = Rules.BOSS_HP_MULTIPLIER
	attack_multiplier = Rules.BOSS_ATTACK_MULTIPLIER
	defense_multiplier = Rules.BOSS_DEFENSE_MULTIPLIER
	hp = max_hp()


func max_hp() -> int:
	return int(round(Rules.effective_max_health(health, prestige, bonus_health) * hp_multiplier))


func eff_attack() -> int:
	return int(round(Rules.prestige_scaled(attack, prestige) * attack_multiplier))


func eff_defense() -> int:
	return int(round(Rules.prestige_scaled(defense, prestige) * defense_multiplier))


func eff_attack_type() -> int:
	return Rules.effective_attack_type(attack_type, disarmed_turns > 0)


func eff_weapon_property() -> int:
	return Rules.effective_weapon_property(weapon_property, disarmed_turns > 0)


func is_alive() -> bool:
	return hp > 0


func take_damage(amount: int) -> int:
	var dealt := clampi(amount, 0, hp)
	hp -= dealt
	return dealt


func heal(amount: int) -> int:
	var healed := clampi(amount, 0, max_hp() - hp)
	hp += healed
	return healed


func reset_fight_state() -> void:
	block = 0
	attack_bonus = 0
	stunned_turns = 0
	trapped = false
	disarmed_turns = 0
	poison_turns = 0
	poison_min = 0
	poison_max = 0
	bleed_turns = 0
	bleed_min = 0
	bleed_max = 0
	skill_cooldown = 0


func can_prestige() -> bool:
	return prestige < Rules.MAX_PRESTIGE


## Raises Prestige by one and keeps the same share of HP missing as before.
func add_prestige() -> void:
	if not can_prestige():
		return
	var old_max := max_hp()
	prestige += 1
	hp += max_hp() - old_max


func status_text() -> String:
	var parts := PackedStringArray()
	if block > 0:
		parts.append("Block %d" % block)
	if attack_bonus > 0:
		parts.append("+%d dmg" % attack_bonus)
	if stunned_turns > 0:
		parts.append("Stunned")
	if trapped:
		parts.append("Trapped")
	if disarmed_turns > 0:
		parts.append("Disarmed %d" % disarmed_turns)
	if poison_turns > 0:
		parts.append("Poison %d" % poison_turns)
	if bleed_turns > 0:
		parts.append("Bleed %d" % bleed_turns)
	return ", ".join(parts)


func summary_line() -> String:
	var line := "%s  %s · %s · SPD %d" % [display_name, Rules.RARITY_NAMES[rarity], Rules.ATTACK_TYPE_NAMES[eff_attack_type()], speed]
	if eff_weapon_property() != Rules.WeaponProperty.NONE:
		line += " · " + Rules.WEAPON_PROPERTY_NAMES[eff_weapon_property()]
	if prestige > 0:
		line += " · Prestige %d" % prestige
	return line
