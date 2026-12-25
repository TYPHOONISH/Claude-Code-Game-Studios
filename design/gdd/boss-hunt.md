# Boss hunt

Code: `src/hunt.gd` (the fight), `src/hunt_screen.gd` (board, file, approach, what stands over the fight).
Numbers and words: `assets/data/hunt.json`. Tests: `_test_hunt`. Story: VESPERROT-HUNT.


## Titans (the user's word, 2026-12-25; replaces the walking bosses in this mode)

> "Голову видно на фоне, а 3D руки будут тебя бить... боссы, которые занимают всю локацию, и ты там уничтожаешь первую руку, потом вторую руку, а потом уже голову... Ты бегаешь, уворачиваешься там от рук, от плевков."

- Head, shoulders and chest stand BEHIND the arena (18 units wide, about one picture); two arms reach from the shoulders to the floor. `src/titan.gd` (rules), `src/titan_art.gd` (picture), numbers `titan` in `assets/data/hunt.json`.
- Order: both arms (28 % of his health each, whichever first), then the head (44 %), which cannot be hurt before. Each broken arm changes the arena, takes its blows away and drops a medkit.
- A hand in the air takes 1.0, a hand lying on the floor after a blow 2.0; the head 1.2 and 2.0. The word over the fight says what to do: get away, dash through, hit it while it lies.
- Blows: `slam` (ring that follows him for the first 20 % of the warning), `sweep` (the arm rakes 72 % of the floor: dash through it), `spit` (rings, the first one leaves a puddle), `breath` (half of the arena, the edge is safe), `columns` (every other strip, then the others), `brood`, `bite` (the head itself, after both arms).
- Everything but the sweep can be left on foot within its warning; the unit test walks out of each blow from three places.
- Every other supply crate heals.
- Bot at skill 0.6 / 0.85: butcher 50 % / 100 % in 110 to 130 s; the later ones are meant to be harder.
- The old fight against a walking boss stays for the campaign: a stage with `"hunt": id, "small": true`.

## Overview
The mode "Охота на боссов": one huge boss, one fight, one arena. The player picks a target on the hunt board, reads the
file of the infected, prepares weapons, walks up to the hunting ground and takes the boss apart. It is a test bed: every
boss here can be put into the story by one line of data.

## Player fantasy
A hunter who has studied the beast. The victory comes from standing in the right place, not from quick fingers.

## Rules
1. **Left, right and dash** (the dash came back on the user's word, 2026-12-25). Five plates over the fight, one for each part, and the glowing parts themselves can be tapped: the rounds go there until the part breaks. A dotted line from the gun, a cross-hair, the part's name and its damage factor always show where the next round goes.
2. **Distance** from the middle of the boss: near (under 3 units), middle (3 to 6.2), far. Damage of the player by zone:
   100 %, 125 %, 80 %. Every blow shows its danger band on the ground before it lands; walking out of it is always possible.
3. **Parts.** Head: the most damage; without it he aims longer. Far arm: without it the blows of that arm are gone.
   Working arm: without it near blows do 40 %. Back: double damage, reached only from behind. Chest: almost closed,
   open for 180 % after his blow, when he staggers and when a part breaks. A torn part takes 3.5 % of his health, makes him
   stagger for 2.4 s and drops a medkit or ammo.
4. **Phases** at 66 % and 33 %: he cannot be hurt for 2.6 s, looks different, gets new blows and shorter pauses, and the
   arena changes: a wall comes down and closes a side, ceiling falls, fire, smoke, growth that slows the hero.
5. **The end** is shown in slow motion for 3 s, part after part, before the results.
6. **Camera** leans in before a strong blow, at a change of phase and at the end; it is calm the rest of the time.

## The four
| Boss | Class | What to learn |
|---|---|---|
| Мясник Третьего Цеха | C | Hook from afar, cleaver at close range; the cleaver sticks in the floor |
| Кочегар Последнего Рейса | B | Heat at the middle distance; it is cooler right next to him |
| Король Под Корнями | A | Rushes past the hunter and shows his back; roots strike where he stands |
| Звонарь Конца | S | Three tolls, three rings, the order must be remembered |

## Formulas
- Health = `hp` (7400) x boss `hp` x stage `hp` x (1 + 0.3 x victories over him).
- Damage = blow `dmg` x stage `dmg` x (1 + 0.14 x victories). In the mode the stage numbers are those of the player's place in the story.
- Bounty = `coins` x (1 + 0.35 x victories) x (1 + 0.1 x torn parts); crystals without the last factor. After 5 victories: 30 % of the coins, no crystals, no plans.
- Crystals: 3, 6, 10, 18 for the four; all five paid victories over each bring about 315 in all (100 crystals are sold for 0.99 $).
- A lost hunt pays 30 % of the bounty x the share of his health taken away, no crystals.
- Trophy: each boss beaten once gives +2 % damage in the hunt.
- Measured with the bot (`tools/play_campaign.gd ... mode=bosses boss=king`, skill 0.6): 60 to 107 s a fight at stages 0 to 478.

## Edge cases
- Ammo: a crate every 13 s, so a long fight is never lost to an empty magazine.
- In the robot the dash button fires its rockets.
- Tapping the back from the front says to go behind him.
- The pause leads back to the board without a reward.
- Parts that burst in the end animation are not paid.
- Co-op "bosses" keeps the old six fights in a row.

## Into the story
A stage `{"id": ..., "hunt": "king", "hp": 5.0, "dmg": 2.0}` becomes a hunt; place, air, name and wave come from the boss
and may be overridden in the stage. Story rewards apply, victories in the mode do not make it harder.

## Tuning knobs
Everything in `hunt.json`: `near`, `mid`, `zone`, `hp`, `gap`, `phases`, `parts`, `stagger`, `break_dmg`, `supply`, `ranks`, each boss's `moves` and `arena`.

## Acceptance
- Each boss has at least 4 blows, at least 2 changes of the arena and a blow tied to the far arm; walking alone is enough against every blow, the dash is a second chance.
- A boss takes 60 to 80 % of the height of the picture.
- Before release: four ORIGINAL models (now the bodies of known enemies), see `design/art/boss-models-plan.md`.
