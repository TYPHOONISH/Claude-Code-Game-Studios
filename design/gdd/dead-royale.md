# Dead Royale ("Мёртвый город")

**Overview.** Online battle royale: 12 players, twelve linked places, one survivor, about 13 minutes. The server counts everything (`server/royale.js`), the phone sends wishes and draws (`src/royale.gd`, `src/royale_look.gd`, `src/royale_screen.gd`). All numbers of both: `assets/data/royale.json`.

**Player fantasy.** Alone in a dead city; every minute a choice: go for the weapon or stay unseen, fight or leave, use the passage now or wait.

**Rules**
- Matchmaking waits 15 s; bots take the free places, and no text in the game speaks of it (the user's rule). Everybody starts with the same pistol, **alone in a place of his own**; for the first 45 s (`bots.home`) nobody who fills the match leaves his. A place is 72 units long (19 s on foot).
- The map is a grid of four by three: Cemetery, Funfair, Mall, Port / Hospital, City, Metro, Factory / Laboratory, Military base, Sewers, Petrol station; two or three ways out of each.
- Weapons (three pockets), ammunition, armour, medkits and grenades are in chests; tables and rarity per place. Nothing found is kept after the match.
- Passages are things one walks to (gate, tunnel, bridge, door, metro). The server checks reach, pause and infection.
- Infection takes the places one by one in a random order that never cuts the rest in two (`Match.plan`): safe, warning, infected, critical; at the end the last place shrinks.
- **The match is about people; the infected are an addition.** They live in `director.lair.places` (4) places drawn at the
  start of a match (the more dangerous a place, the likelier), marked with a skull on the map. A lair holds
  `lair.n` of them, no more than `lair.most` at once, and more of the rare chests; whoever kills them all (and the nest)
  clears it for good. Elsewhere they come only with the infection of the zone (`director.zone`), a horde or the mutant.
- Events: supply drop, radio, infected convoy, wandering mutant, horde.
- Cover stops rounds and breaks. Standing, one shoots over it; crouching or lying one is hidden behind it. Low bodies are slower and seen from less far.
- **Fog of war.** Down behind a cover (within `cover.veil` 1.8) nobody past it sees him, and he sees no player past it, until he rises, goes round, or somebody comes within 1.6. A shot gives him away for `body.loud` 3 s. A broken cover hides nobody. The server does not send whoever is not seen, so the phone cannot tell. The phone darkens what lies past the cover, shows СКРЫТ, and leaves a "?" for 3 s where somebody was lost from sight. The infected stay visible as dim shapes: they are heard. Bots follow the same rule, and look for 5 s (`bots.recall`) where they lost somebody.
- Two matches: **auto aim** (the game turns and aims) and **own aim** (the fire button is a stick; past 0.62 of its radius the gun fires; a round into the head does x1.6). They never mix.

**Formulas.** Speed = 3.75 x [1, 0.5, 0.22] by stance x weapon x 0.45 while healing. Rounds hit the first body whose height contains `muzzle + slope x distance`. Bots and infected hurt a player x(0.35 -> 1 over 240 s). Bots wear each other down x `frail` x lerp(0.05, 0.4, ((t-60)/780)^2), so a match lasts.

**Edge cases.** Cut off: 22 s to come back to the same body, else the match goes on without him. Pause does not stop the match. Leaving is a death. More than 45 letters a second: the server hangs up (the phone sends at most 25).

**Dependencies.** Hero, weapons and enemies of the main game, `Packs`, the room server (Durable Object `Royale`).

**Tuning knobs.** `zone.times` (one for every place but the last), `bots.home`, `bots.roam`, `director`, `bots.mercy`, `bots.soft`, `places.*.table`, `aim`, `cover`, `pay`.

**Acceptance.** `node tests/unit/royale/match.test.mjs`; `node tests/integration/vesperrot/royale.js ws://...`; `tests/integration/vesperrot/royale_player.gd` plays a match with the real game without script errors.

**Loading.** The curtain waits only for the enemies and the place one stands in; the neighbours and the rest arrive during the match.

## The street is read at a glance

- No picture in the street lies over another (`tools/make_royale_floors.py` lays it out by the real widths, a unit test checks); only under a deck there is room for one or two small things.
- Over a barricade and a pipe hangs the picture of the button that gets past it, in the button's colour: yellow is the jump, blue the slide. Near it: the word, and an arrow the way he will go. The button itself sends out rings when he faces the thing.
- Boxes and cars one can get onto carry the sign of the jump.

## Rounds

- Every chest holds a gun, a pack of rounds and one more thing; whoever falls leaves a pack of rounds.
- A gun one already has gives its rounds and its quality instead of a second pocket.
- A new gun takes an empty pocket, then the pocket of an empty gun, then the hands. An empty gun is thrown away.
- The others walk through safe places they have not seen until `bots.gather` seconds before the last circle; only then do they go where it will be. Whoever has nothing to shoot with moves on.
- Measured over 30 matches: the first pistol makes about 30 % of the kills (it was 49 %), four minutes in the living are in 4 places (it was 2).

## Heights, the jump and the slide

Every place has two decks (3.3 units; ladder or lift), a cellar (hatch), things to jump on, one barricade (jump over it) and
one pipe (slide under it). `tools/make_royale_floors.py` writes them into `assets/data/royale.json` (`floors`, `bars`).

- Ladder 2.5 units a second, hatch 2.6, lift 3.9 (`climb`); nobody shoots on the way. A cage comes to whoever stands near.
- Jump: 1.3 s between two (`jump.every`); it carries over low attacks and onto boxes, cars, vans. Slide: 2.5 s between two
  (`dash.every`), under pipes and high attacks. The pauses keep it tactical.
- Whoever stays longer than `director.deep` seconds in a cellar of a lair or of an infected place gets a hound: a hiding place, not a home.
- Pictures: sheet `leap` of every look (`tools/make_hero.py`): three of climbing seen from behind with the weapon across
  the back, over the edge, knees bent, leap, fall, slide. A look without the sheet falls back to the legs of a stride.

## Pace of a match (2026-12-26)

- Quiet at the start lasts `bots.home` 20 s; the first people meet after about 40-50 s. The infection closes in at `zone.times`.
- Two who do not finish each other part after `bots.bout` seconds, unless a person is in the place: a fight with a player goes on.
- Whoever moves on weighs the neighbours (`bots.choose`): places not seen yet, thinly peopled ones, and what the city talks about (`lure`).
- Shots where at least two people are show the place on everybody's map, at most once per `body.noise` 8 s.
- Events are held near people (`events.near`), never in a place about to be infected; the crate is announced `events.drop.fall` 25-30 s before it lands.
- Once a match, at `events.hot.at` seconds, a legendary chest appears and all the city is told where. A gun out of it is legendary.
- A slide begun under a pipe always goes on to the other side, and then the hero stands up by himself. Only whoever lay down with the button crawls.
- Everything that can be done here (take, open, climb, pass on, hide, radio) is one round button at the right, with its name beside it; a second, smaller one appears if there are two things. Its place stays faintly visible.

## Depth of the world (2026-12-26)

Picture only: nobody's place, shot, collision or message is touched. Data `assets/data/depth.json`, code `src/world_3d.gd` (`deep`), `src/foreground.gd`.

- Far: niches in the walls that stand back with real flanks, a second row of buildings, a longer floor, mist before the far end.
- Fight: as it was, in full light; the cellar entrance is sunk into the ground in the perspective of the street.
- Near: things hang from the upper edge, lie at the lower edge and now and then a pillar runs from edge to edge. They are nearer to the eye, so they are larger, darker, a little out of focus and go by faster.
- A near thing fades to `fade.*` as soon as it would hide somebody in sight or the name over a way out. Whoever is hidden does not make it fade: that would give him away.

## Living places

Picture and sound only: nothing here changes the map, the depth, the controls, the rules or what the phones tell each other. Nothing is hung on a wall that is not painted there. First place: the factory; the others wait for the user's word. Code `src/alive.gd`, data `assets/data/alive.json`.

- **By itself:** the painted furnace breathes, throws sparks and smokes, its warning lamps blink, a ladle that rides and pours, lamps and hooks that swing, two lamps with a bad contact.
- **Answers the fight:** rounds throw sparks from iron; glass, cabinets and tanks behind the street break after 4 rounds that go past or by a blast within 6 units, and stay broken till the end of the match; a blast swings the chains and lets the lights sink; dust falls where the infected come out, and rises as they run.
- **Far away, one every 9-17 s:** a crow, a flash with a late thud, a siren, a dip of the current, a breath of steam. They bear no mark, are dark and quiet, so that nobody takes them for a goal.
- **Limits:** 48 flying bits in all, used again and again, fewer on slow phones; only what is near the eye is counted and drawn.
- There are no pillars before the street any more: they stood before it and behind its things at once, and rode along with every jump.
