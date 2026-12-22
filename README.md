# Proelium: A Roguelike Card Game

Lead a party of three champions through a run of arena fights. Every turn you
play action cards from a deck you build as you go. The battle rules come from
snowgap's battle system (rarity stat budgets, damage bands, the attack-type
triangle, speed rolls, crits, skills, weapon traits), rebuilt in Godot.

**Status: first-act prototype.** One act, about 15 map nodes, ending in a boss.
All art is placeholder, and champion, enemy and card names are working names
until the game's world is settled.

## Run it

You need **Godot 4.7** (the standard build, not .NET). Download it from
<https://godotengine.org/download>.

```sh
git clone https://github.com/Phqen1x/Proelium
cd Proelium
godot --path .            # plays the game
godot -e --path .         # opens the editor
```

In the editor, press F5 to play.

### Tests

```sh
godot --headless --path . --import             # first time only, builds the .godot/ cache
godot --headless --path . -s tests/run_tests.gd    # rules, battle, map and data tests
godot --headless --path . -s tests/ui_smoke.gd     # a bot plays 12 runs through the real screens
```

`run_tests.gd` exits non-zero if anything fails. The rules tests are a port of
snowgap's `tests/test_battle_rules.py`.

## How a run works

1. **Pick a leader** from three Common champions. Two Uncommon champions join at
   random. You start with a 10-card deck.
2. **The map.** Choose a path up through fights, elites, rest spots and recruit
   nodes to the boss. Every act has at least one elite.
3. **Fights.** Each round:
   - Poison, bleed and the arena hazard hit both front fighters.
   - The enemy shows its intent (attack, or a named skill).
   - Speed roll: d10 + Speed for each front fighter. If the enemy wins, it acts
     right away.
   - You draw 5 cards and have 3 energy.
   - End turn. If the enemy hasn't acted, it acts now.

   Block lasts until the end of the enemy's next action, so a Guard played after
   a lost speed roll still protects you next round. Swap cards change who is at
   the front, which changes the type matchup.
4. **Rewards.** Win a fight: take one of three cards. Win an elite: also train a
   champion (Prestige +1, stats x1.1). Rest: heal everyone 30% or train one
   champion. Recruit: swap a party member for a stronger champion.
5. **Boss.** The act boss uses snowgap's Legend Boss multipliers (HP x2, Attack
   and Defense x1.5) in an arena whose fire grows every round. Beat it to win
   the prototype. Lose every champion and the run ends.

Champions knocked out in a fight you win get back up with 10% HP.

## Project layout

```
project.godot
scenes/main.tscn              one Control; the UI builds itself in code
scripts/combat/rules.gd       pure formulas ported from snowgap battle_rules.py
scripts/combat/combatant.gd   a champion or enemy and its in-fight state
scripts/combat/deck.gd        draw pile, hand, discard
scripts/combat/battle.gd      one fight: rounds, cards, enemy actions, hits
scripts/run/act_map.gd        branching act map
scripts/run/run_state.gd      a whole run: party, deck, map, rewards
scripts/run/game_data.gd      loads data/*.json
scripts/ui/main.gd            every screen
scripts/ui/map_view.gd        draws the map
data/champions.json           champions, leader/starter/recruit pools
data/enemies.json             enemies, encounter tables, HP scaling per pool
data/actions.json             action cards and the starter deck
data/arenas.json              arena hazards
art/CREDITS.md                where each image came from and its licence
tests/                        test runner and tests
```

Gameplay lives in `scripts/combat` and `scripts/run` with no UI code, so it can
be tested headless. Every random roll goes through a seeded
`RandomNumberGenerator`; the same seed replays the same run.

## Adding content

- **A champion or enemy:** add an entry to `data/champions.json` or
  `data/enemies.json`. The data tests check that Attack + Defense + Health fits
  the rarity budget (Common 100 up to Illustrious 300), Speed is 1 to 5,
  Hand-to-Hand stays Common or Uncommon, and weapon traits follow snowgap's
  rules.
- **A card:** add an entry to `data/actions.json`. Effects: `strike`, `block`,
  `heal`, `stun`, `poison`, `attack_bonus`, `swap`, `disarm`, `draw`.
- **Card art:** see `art/CREDITS.md`. An image at `art/cards/<id>.png` replaces
  the placeholder automatically. Record its source and licence first.

## What carried over from snowgap, and what changed

Carried over as written: rarity stat budgets, per-rarity damage bands, the 2/3
attack-budget rule, defense mitigation capped at 35%, the type triangle (1.3x and
0.7x), crits (15%, 1.5x the band ceiling), the d10 speed roll, Dual Wield,
Ensnaring, Maim, Disarm (33% for 3 rounds), Heal as a percentage of expected
incoming damage, poison levels, skill cooldowns (3, Poison 5), Prestige x1.1 per
level, and the Legend Boss multipliers.

Changed for the roguelike:
- Boost cards and skills became a deck of action cards with an energy cost.
- Regular enemies have their HP scaled down by encounter pool
  (`pool_hp_multiplier` in `data/enemies.json`), because snowgap's HP formula
  (100 + Health) was tuned for one-on-one duels. Bosses keep full HP.
- Guard blocks 6 per hit (snowgap's Uncommon defense boost range); Shield Wall
  keeps snowgap's 10.
- Poison and bleed tick only on the front fighter, so swapping out is a way to
  wait them off.

## Not in this prototype yet

Acts 2 and 3, the shop, relics, unlocks between runs, the story campaign, save
and load, sound, real art, Steam features, and balance work beyond a first pass.
A simple bot that plays the first card it can beats Act 1 in roughly 6 to 8 runs out of 10, so real
playtests should decide how hard Act 1 ought to be.
