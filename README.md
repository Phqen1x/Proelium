# Proelium: A Roguelike Card Game

Lead a party of three champions through a run of arena fights. Every turn you
play action cards from a deck you build as you go. The battle rules come from
snowgap's battle system (rarity stat budgets, damage bands, the attack-type
triangle, speed rolls, crits, skills, weapon traits), rebuilt in Godot.

**Status: three-act prototype.** Three acts of about 15 map stops each, each
ending in a boss. Acts 2 and 3 add arena events and a shop. Arenas, champions, enemies and card art are 3D models built for
this project, and
champion, enemy, card and event names are working names until the game's world
is settled.

## Run it

You need **Godot 4.7** (the standard build, not .NET). Download it from
<https://godotengine.org/download>.

### Installing Godot 4 on Ubuntu

Ubuntu's `apt install godot3` only offers Godot 3, which can't open this
project. Install the official Godot 4 build from the Godot releases on GitHub
instead:

```sh
cd /tmp
curl -LO https://github.com/godotengine/godot/releases/download/4.7.1-stable/Godot_v4.7.1-stable_linux.x86_64.zip
curl -LO https://github.com/godotengine/godot/releases/download/4.7.1-stable/SHA512-SUMS.txt
grep 'Godot_v4.7.1-stable_linux.x86_64.zip' SHA512-SUMS.txt | sha512sum -c -   # should print OK
sudo mkdir -p /opt/godot
sudo unzip -o Godot_v4.7.1-stable_linux.x86_64.zip -d /opt/godot
sudo ln -sf /opt/godot/Godot_v4.7.1-stable_linux.x86_64 /usr/local/bin/godot
godot --version                                   # 4.7.1.stable.official...
```

If `unzip` is missing, `sudo apt install unzip` first. For a newer 4.x release,
swap the version number in the three file names. On a server with no screen,
the tests below still run with `--headless`.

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
godot --headless --path . -s tests/ui_smoke.gd     # a bot plays 12 runs through the real screens, all acts
godot --headless --path . -s tests/balance_sim.gd -- 300   # 300 runs with no UI; prints clear rates and fight lengths
```

`run_tests.gd` exits non-zero if anything fails. The rules tests are a port of
snowgap's `tests/test_battle_rules.py`.

## How a run works

1. **Pick a leader** from three Common champions. Two Uncommon champions join at
   random. You start with a 10-card deck.
2. **The map.** Choose a path up through fights, elites, rest spots and recruit
   nodes to the boss. Every act has at least one elite. Acts 2 and 3 also
   have arena events and at least one shop.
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
4. **Rewards.** Win a fight: take one of three cards, and gold (12 to 20 a
   fight, 30 to 40 an elite, 60 to 75 a boss; a quarter more in Act 2, half more in Act 3). Win an
   elite: also train a champion (Prestige +1, stats x1.1). Rest: heal everyone
   30% or train one champion. Recruit: swap a party member for a stronger
   champion.
5. **Boss.** Each act's boss uses snowgap's Legend Boss multipliers (HP x2,
   Attack and Defense x1.5) in a hazard arena: Act 1's fire grows by 1 a round,
   Act 2's crowd and Act 3's
   floor by 2. Beat the Act 1 or 2 boss to take a boss card reward, heal
   everyone 50% and go on. Beat Act 3's boss to win.
   Lose every champion and the run ends.

### What's new in Act 2

- **Tougher enemies.** Uncommon and Rare regulars, Legendary elites with weapon
  traits (Maim, Dual Wield, Ensnaring), and an Illustrious boss, The Undefeated,
  on The Grand Stage. Two new elite arenas: Spike Pit and Narrow Gate.
- **Shop.** Five cards for sale (35, 55, 85 or 130 gold by rarity; the Rare
  slot is sometimes Legendary), remove one card (50 gold, +25 each time), and
  heal everyone 25% (40 gold). Each service once a visit.
- **Arena events.** Five placeholder events, each a choice: a sponsor's deal,
  an abandoned armory, a healer's tent, a sparring ring, and an optional
  Exhibition Bout in the Spike Pit that pays 50 gold and a card.
- **New cards.** Rending Cut (bleed), Purge (cure), Counterstance, Adrenaline
  (+1 energy), and three Legendary cards that only show up from Act 2:
  Executioner's Swing, Whirlwind and Iron Oath.
- **New recruits.** Act 2's recruit stops offer Legendary and Illustrious
  champions: Ironheart, Stormbow, Ashen Paragon and Titan, plus Act 1's
  Legendaries.

### What's new in Act 3

- **Enemies.** Legendary regulars, Illustrious elites (Colossus, Heir of Blades,
  Pit Oracle), and The Sovereign in the Hall of Crowns.
- **Arenas and events.** Blood Moon Court (elite arena), and two new events: The
  Royal Box and The Old Champion. Act 2's events also appear.
- **Cards and recruits.** Kingslayer, Last Stand and Royal Remedy (Legendary),
  and two Illustrious recruits, Oathkeeper and Nightfletch.

Champions knocked out in a fight you win get back up with 10% HP.

## Project layout

```
project.godot
scenes/main.tscn              one Control; the UI builds itself in code
scripts/combat/rules.gd       pure formulas ported from snowgap battle_rules.py
scripts/combat/combatant.gd   a champion or enemy and its in-fight state
scripts/combat/deck.gd        draw pile, hand, discard
scripts/combat/battle.gd      one fight: rounds, cards, enemy actions, hits
scripts/run/act_map.gd        branching act map, per act
scripts/run/run_state.gd      a whole run: party, deck, gold, map, rewards, shop, events, acts
scripts/run/game_data.gd      loads data/*.json
scripts/ui/main.gd            every screen
scripts/ui/map_view.gd        draws the map
data/champions.json           champions, leader/starter/recruit pools
data/enemies.json             enemies; per act, encounter tables and HP scaling per pool
data/actions.json             action cards and the starter deck
data/arenas.json              arena hazards and which acts use them
data/events.json              arena events and their options
assets/models/                .glb fighters, arenas, weapons and props, with report.json
tools/blender/                scripts that build the models and card art
art/CREDITS.md                where each image came from and its licence
tests/                        test runner and tests
```

Gameplay lives in `scripts/combat` and `scripts/run` with no UI code, so it can
be tested headless. Every random roll goes through a seeded
`RandomNumberGenerator`; the same seed replays the same run.

## 3D assets

`CLAUDE.md` sets the rules. The models are generated from code:

```sh
pip install bpy                              # Blender 5.x as a Python module
python tools/blender/build_assets.py         # assets/models/**/*.glb
python tools/blender/render_art.py           # art/cards/*.png
godot --headless --path . --import
```

Champions and enemies need the CC0 Human Base Meshes bundle, unzipped from
<https://download.blender.org/demo/asset-bundles/human-base-meshes/>:

```sh
python tools/blender/build_fighters.py --base path/to/human_base_meshes_bundle.blend
```

`assets/models/report.json` lists each model's triangle count, material count
and path. The arenas are scenery with no collision, since nothing in the game
moves through them.

## Adding content

- **A champion or enemy:** add an entry to `data/champions.json` or
  `data/enemies.json`. The data tests check that Attack + Defense + Health fits
  the rarity budget (Common 100 up to Illustrious 300), Speed is 1 to 5,
  Hand-to-Hand stays Common or Uncommon, and weapon traits follow snowgap's
  rules.
- **A card:** add an entry to `data/actions.json`. Effects: `strike`, `block`,
  `heal`, `stun`, `poison`, `attack_bonus`, `swap`, `disarm`, `draw`, `bleed`,
  `cleanse`, `energy`. Rarity 3 (Legendary) cards only appear from Act 2.
- **An event:** add an entry to `data/events.json` with `acts` and two or more
  options. Option effects: `gold`, `hurt_all`, `heal_all`, `card`,
  `remove_card`, `prestige`, `fight`. Every event needs one free option.
- **An act:** add its pools under `acts` in `data/enemies.json`, its recruits
  in `data/champions.json`, its arenas' `acts`, map weights in
  `scripts/run/act_map.gd` and reward odds in `scripts/run/run_state.gd`, then
  raise `FINAL_ACT` in `scripts/run/game_data.gd`.
- **Card art:** see `art/CREDITS.md`. An image at `art/cards/<id>.png` replaces
  the placeholder automatically (events use `art/cards/event_<id>.png`). Record
  its source and licence first.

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
  (100 + Health) was tuned for one-on-one duels. Act 1 bosses keep full HP.
  Later acts scale less, or scale up (Act 3 elites get 1.2x and its boss 1.65x),
  because parties are much stronger by then.
- Guard blocks 6 per hit (snowgap's Uncommon defense boost range); Shield Wall
  keeps snowgap's 10.
- Poison and bleed tick only on the front fighter, so swapping out is a way to
  wait them off.

## Balance so far

`tests/balance_sim.gd` plays whole runs with a simple bot that plays the first
card it can afford. Over 600 runs it clears Act 1 in 82%, Act 2 in 60% of the
runs that reach it, and Act 3 in 56% of the runs that reach it, so it wins about
a quarter of all runs. Real playtests should decide how hard each act ought to
be.

## Not in this prototype yet

Relics, unlocks between runs, the story campaign, save and load, sound,
real art, Steam features, and balance work beyond a first pass.
