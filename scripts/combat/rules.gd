extends RefCounted
## Pure battle formulas, ported from snowgap's `common/battle_rules.py` and the hit
## resolution in `services/battle_math.py` (`_one_hit`).
##
## No UI, no scene tree, no global state. Every random roll takes a
## RandomNumberGenerator so tests can seed it and get the same result every time.
##
## Use it from other scripts with:
##     const Rules = preload("res://scripts/combat/rules.gd")
##     Rules.max_health(50)

enum Rarity { COMMON, UNCOMMON, RARE, LEGENDARY, ILLUSTRIOUS }

## FORCE_MELEE > DEXTEROUS_MELEE > LONG_RANGE > FORCE_MELEE, and all three beat
## HAND_TO_HAND, which beats nothing. Names are snowgap's; rename them once the
## new world is settled.
enum AttackType { FORCE_MELEE, DEXTEROUS_MELEE, LONG_RANGE, HAND_TO_HAND }

enum WeaponProperty { NONE, DUAL_WIELD, ENSNARING, MAIM }

enum SkillCategory { NONE, HEAL, ATTACK_BOOST, DEFENSE_BOOST, STUN, POISON }

const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Legendary", "Illustrious"]
const ATTACK_TYPE_NAMES := ["Force Melee", "Dexterous Melee", "Long Range", "Hand-to-Hand"]
const WEAPON_PROPERTY_NAMES := ["", "Dual Wield", "Ensnaring", "Maim"]

# ---------------------------------------------------------------------------
# Tunables (same values as snowgap)
# ---------------------------------------------------------------------------

const SUPER_EFFECTIVE_MULTIPLIER := 1.3
const WEAK_MULTIPLIER := 0.7

const CRITICAL_HIT_MULTIPLIER := 1.5
const DEFAULT_CRITICAL_HIT_CHANCE := 15.0

const DUAL_WIELD_CHANCE := 0.25
const ENSNARE_CHANCE := 0.25
const MAIM_CHANCE := 0.25
const MAIM_BLEED_TURNS := 3
const MAIM_BLEED_MIN := 3
const MAIM_BLEED_MAX := 7
const DISARM_SUCCESS_CHANCE := 0.33
const DISARM_TURNS := 3

const MIN_SPEED := 1
const MAX_SPEED := 5
const SPEED_DIE_SIDES := 10

## Attack + Defense + Health may not add up to more than this, per rarity.
const RARITY_STAT_POINTS := {
	Rarity.COMMON: 100,
	Rarity.UNCOMMON: 150,
	Rarity.RARE: 200,
	Rarity.LEGENDARY: 250,
	Rarity.ILLUSTRIOUS: 300,
}

## Per-hit damage band (low, high) before type matchup and mitigation.
const RARITY_DAMAGE_RANGE := {
	Rarity.COMMON: [10.0, 16.0],
	Rarity.UNCOMMON: [12.0, 20.0],
	Rarity.RARE: [16.0, 24.0],
	Rarity.LEGENDARY: [20.0, 30.0],
	Rarity.ILLUSTRIOUS: [26.0, 40.0],
}

## Putting this share of the rarity budget into Attack reaches the top of the band.
const ATTACK_BUDGET_SHARE_FOR_MAX_DAMAGE := 2.0 / 3.0

## The most Defense can shave off one hit.
const MAX_DEFENSE_MITIGATION := 0.35

## Boost card value ranges (Attack and Defense share one table).
const BOOST_STAT_VALUE_RANGE := {
	Rarity.COMMON: [2, 4],
	Rarity.UNCOMMON: [3, 6],
	Rarity.RARE: [5, 9],
	Rarity.LEGENDARY: [7, 12],
	Rarity.ILLUSTRIOUS: [10, 16],
}
const BOOST_HEALTH_VALUE_RANGE := {
	Rarity.COMMON: [8, 15],
	Rarity.UNCOMMON: [12, 20],
	Rarity.RARE: [18, 28],
	Rarity.LEGENDARY: [25, 38],
	Rarity.ILLUSTRIOUS: [35, 50],
}

const MAX_PRESTIGE := 5
const BASE_STAT_PRESTIGE_MULTIPLIER := 1.1

const MAX_SKILL_LEVEL := 3
const SKILL_LEVEL_MULTIPLIERS := {1: 1.0, 2: 1.35, 3: 1.75}
const HEAL_PERCENT_CONFIG := {1: 115.0, 2: 150.0, 3: 200.0}
## Poison per level: [turns, min damage, max damage]
const POISON_LEVEL_CONFIG := {1: [3, 2, 5], 2: [3, 4, 9], 3: [4, 6, 10]}
const DEFAULT_SKILL_COOLDOWN_TURNS := 3
const POISON_SKILL_COOLDOWN_TURNS := 5

## Snowgap's Legend Boss defaults, used for each act's boss.
const BOSS_HP_MULTIPLIER := 2.0
const BOSS_ATTACK_MULTIPLIER := 1.5
const BOSS_DEFENSE_MULTIPLIER := 1.5

## attacker type -> defender types it is super-effective against
const _SUPER_EFFECTIVE_AGAINST := {
	AttackType.FORCE_MELEE: [AttackType.DEXTEROUS_MELEE, AttackType.HAND_TO_HAND],
	AttackType.DEXTEROUS_MELEE: [AttackType.LONG_RANGE, AttackType.HAND_TO_HAND],
	AttackType.LONG_RANGE: [AttackType.FORCE_MELEE, AttackType.HAND_TO_HAND],
	AttackType.HAND_TO_HAND: [],
}


# ---------------------------------------------------------------------------
# Damage
# ---------------------------------------------------------------------------

static func type_multiplier(attacker_type: int, defender_type: int,
		bonus: float = SUPER_EFFECTIVE_MULTIPLIER, penalty: float = WEAK_MULTIPLIER) -> float:
	if defender_type in _SUPER_EFFECTIVE_AGAINST[attacker_type]:
		return bonus
	if attacker_type in _SUPER_EFFECTIVE_AGAINST[defender_type]:
		return penalty
	return 1.0


## Max HP is 100 * (1 + Health / 100), kept in snowgap's literal form.
static func max_health(health_stat: int) -> int:
	return int(100 * (1 + health_stat / 100.0))


static func prestige_scaled(stat: int, prestige: int) -> int:
	var p := clampi(prestige, 0, MAX_PRESTIGE)
	return int(round(stat * pow(BASE_STAT_PRESTIGE_MULTIPLIER, p)))


## Max HP at a Prestige level, plus any flat Bond health bonus added before
## the stat turns into an HP pool (same order as snowgap).
static func effective_max_health(health_stat: int, prestige: int = 0, bonus_health: int = 0) -> int:
	return max_health(prestige_scaled(health_stat, prestige) + bonus_health)


static func average_attack_roll(attack_stat: int, rarity: int) -> float:
	var band: Array = RARITY_DAMAGE_RANGE[rarity]
	var budget: int = RARITY_STAT_POINTS[rarity]
	var attack_share := 0.0
	if budget > 0:
		attack_share = minf(1.0, (float(attack_stat) / budget) / ATTACK_BUDGET_SHARE_FOR_MAX_DAMAGE)
	return band[0] + (band[1] - band[0]) * attack_share


static func attack_roll(attack_stat: int, rarity: int, rng: RandomNumberGenerator, jitter: float = 1.0) -> float:
	return average_attack_roll(attack_stat, rarity) + rng.randf_range(-jitter, jitter)


## Defense cuts a hit by up to MAX_DEFENSE_MITIGATION, scaled by how much of the
## defender's own rarity budget went into Defense.
static func mitigate(raw_damage: float, defense_stat: int, defender_rarity: int) -> float:
	var budget: int = RARITY_STAT_POINTS[defender_rarity]
	var defense_share := 0.0
	if budget > 0:
		defense_share = minf(1.0, float(defense_stat) / budget)
	return raw_damage * (1.0 - defense_share * MAX_DEFENSE_MITIGATION)


## What the opponent's plain hit would average against the defender. Heal uses it.
static func estimate_incoming_damage(opponent_attack_stat: int, opponent_rarity: int, opponent_type: int,
		defender_defense_stat: int, defender_rarity: int, defender_type: int) -> float:
	var raw := average_attack_roll(opponent_attack_stat, opponent_rarity) * type_multiplier(opponent_type, defender_type)
	return mitigate(raw, defender_defense_stat, defender_rarity)


static func rolls_critical_hit(chance_percent: float, rng: RandomNumberGenerator) -> bool:
	return rng.randf() * 100.0 < chance_percent


## A crit's base hit is the rarity band's ceiling times the multiplier.
static func critical_hit_damage(rarity: int, multiplier: float = CRITICAL_HIT_MULTIPLIER) -> float:
	var band: Array = RARITY_DAMAGE_RANGE[rarity]
	return band[1] * multiplier


## Turn order for a round: d10 + Speed each, ties go to a coin flip.
## Returns [first_side_won, roll1, roll2].
static func roll_speed(speed1: int, speed2: int, rng: RandomNumberGenerator) -> Array:
	var roll1 := speed1 + rng.randi_range(1, SPEED_DIE_SIDES)
	var roll2 := speed2 + rng.randi_range(1, SPEED_DIE_SIDES)
	if roll1 > roll2:
		return [true, roll1, roll2]
	if roll2 > roll1:
		return [false, roll1, roll2]
	return [rng.randf() < 0.5, roll1, roll2]


static func effective_attack_type(attack_type: int, disarmed: bool) -> int:
	return AttackType.HAND_TO_HAND if disarmed else attack_type


static func effective_weapon_property(weapon_property: int, disarmed: bool) -> int:
	return WeaponProperty.NONE if disarmed else weapon_property


# ---------------------------------------------------------------------------
# Skills
# ---------------------------------------------------------------------------

static func clamp_skill_level(level: int) -> int:
	return clampi(level, 1, MAX_SKILL_LEVEL)


static func heal_percent(level: int) -> float:
	return HEAL_PERCENT_CONFIG[clamp_skill_level(level)]


static func calculate_heal_amount(level: int, estimated_incoming_damage: float) -> int:
	return maxi(0, int(round(estimated_incoming_damage * (heal_percent(level) / 100.0))))


static func skill_level_multiplier(level: int) -> float:
	return SKILL_LEVEL_MULTIPLIERS[clamp_skill_level(level)]


## [turns, min damage, max damage]
static func poison_level_stats(level: int) -> Array:
	return POISON_LEVEL_CONFIG[clamp_skill_level(level)]


static func skill_cooldown_turns(category: int) -> int:
	return POISON_SKILL_COOLDOWN_TURNS if category == SkillCategory.POISON else DEFAULT_SKILL_COOLDOWN_TURNS


# ---------------------------------------------------------------------------
# Validation (used by the data tests so every champion obeys the budgets)
# Each returns "" when valid, else a message.
# ---------------------------------------------------------------------------

static func validate_stat_points(attack: int, defense: int, health: int, rarity: int) -> String:
	var budget: int = RARITY_STAT_POINTS[rarity]
	var total := attack + defense + health
	if total > budget:
		return "Attack + Defense + Health = %d, which exceeds the %d points allotted to %s cards." % [total, budget, RARITY_NAMES[rarity]]
	return ""


static func validate_speed(speed: int) -> String:
	if speed < MIN_SPEED or speed > MAX_SPEED:
		return "Speed must be between %d and %d." % [MIN_SPEED, MAX_SPEED]
	return ""


static func validate_attack_type_for_rarity(attack_type: int, rarity: int) -> String:
	if attack_type == AttackType.HAND_TO_HAND and rarity > Rarity.UNCOMMON:
		return "Hand-to-Hand can only be assigned to Common or Uncommon cards."
	return ""


static func validate_weapon_property(weapon_property: int, attack_type: int, rarity: int) -> String:
	if weapon_property == WeaponProperty.NONE:
		return ""
	if rarity < Rarity.LEGENDARY:
		return "Weapon properties can only be assigned to Legendary or Illustrious cards."
	if weapon_property == WeaponProperty.DUAL_WIELD and attack_type != AttackType.DEXTEROUS_MELEE:
		return "Dual-wield can only be assigned to Dexterous Melee cards."
	if weapon_property == WeaponProperty.ENSNARING and attack_type != AttackType.LONG_RANGE:
		return "Ensnaring can only be assigned to Long Range cards."
	return ""


static func boost_value_range(boost_stat: String, rarity: int) -> Array:
	if boost_stat == "health":
		return BOOST_HEALTH_VALUE_RANGE[rarity]
	return BOOST_STAT_VALUE_RANGE[rarity]
