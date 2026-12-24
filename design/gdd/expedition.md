# Expedition (the roguelike mode)

Code: `src/trail.gd` (rules), `src/trail_screen.gd` (pages). Numbers and words: `assets/data/trail.json`.

## Overview
A run is a chain of circles. A circle is a map of seven rows with ways that branch and never cross; the player picks the
next place each time. The last row is the master of the circle. After him: go deeper or go home with the loot.

## Player Fantasy
"One more step." A build grows out of trophies found on the way, and greed argues with wounds that do not heal by themselves.

## Detailed Rules
- Places: fight (2 waves, choice of 3 trophies), strong enemy (a marked one with guards, 3 rare trophies), trader (4 trophies,
  bandages, new goods), meeting (6 of them, answers with a price or a risk), campfire (heal, improve a trophy, burn a curse),
  stash, master (3 legends, heals 35%, crystals).
- Health, trophies, skulls and coins are carried from fight to fight. Weapons are chosen once, before the run.
- Skulls are the money of the run only: kills and victories bring them, the trader and the meetings take them.
- The run is saved after every step and can be gone on with days later. Leaving a fight through the pause keeps the wounds.

## Formulas
- depth = circle * 7 + row. Enemy health = max(1, story * part) * (1 + hp_growth * depth) * circle_hp ^ circle; blows the same with
  dmg_growth and circle_dmg. `story` is the strength of the furthest open stage, as in the other side modes.
- Trophies of one kind add up: damage * (1 + sum), blows taken * max(armor_min, 1 - sum).
- Price = cost[grade] * (1 + cost_step * circle). Rare instead of common: luck[0] + luck[1] * circle.
- Coins home = coins picked up * pay (0.2), after a defeat pay_lost (0.1) and half of the crystals.

## Edge Cases
- A meeting never kills (at least 5% health is left) and never leaves debts; an answer that cannot be given is grey.
- When every trophy of a grade is taken the next best grade is offered; with nothing left the run simply goes on.
- An event may spring an ambush: a strong enemy at once, with his trophies.
- All places of a circle come from one downloaded part of the game, so little is fetched on the way.

## Dependencies
Arena (crowds, names), Stage (rules of a fight), Meta (saved in `trail`), Packs, Elements (burn, ice), account table `wave`.

## Tuning Knobs
`circle_hp`, `circle_dmg`, `hp_growth`, `dmg_growth`, `part`, `budget*`, `skulls`, `cost`, `pay`, `gems`, effects of every trophy.

## Acceptance Criteria
Measured with `tools/play_campaign.gd ... mode=rogue` (a middling bot that never goes home): 1-2 circles at the start of the
story, 2-3 in the middle, 4-5 at the end; 2-12 minutes of fighting. Unit tests `_test_trail`, `_test_boons`.
