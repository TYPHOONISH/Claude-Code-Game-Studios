// PROTOTYPE - NOT FOR PRODUCTION
// Question: Весело ли 2–3 минуты двигаться, стрелять и копить комбо против волн мутантов с разным поведением?
// Date: 2026-12-11
// Every tuning value lives here, each with value, min, max and step. The game reads them live
// through tune.<name> (index.html); the tweak panel, an add-on, writes them back here.
// Values start from a run-and-gun's usual ranges: a first fight is easy, the third wave is the
// first real trouble, and the sector boss ends the mission. Units are in the comments.
const T = (value, min, max, step) => ({ value, min, max, step });
window.CONFIG = {
  seed: 1, // every gameplay random call reads rng(), seeded from this (or ?seed= in the address)
  volume: T(0.5, 0, 1, 0.05),

  // ---- Hero ----
  hp_max: T(100, 40, 300, 5),          // hit points
  speed: T(300, 120, 520, 10),         // px/s walking
  dash_speed: T(980, 500, 1600, 20),   // px/s during the dash
  dash_time: T(0.17, 0.08, 0.4, 0.01), // s the dash lasts (the hero cannot be hit)
  dash_cd: T(1.1, 0.3, 4, 0.05),       // s before the next dash
  hurt_inv: T(0.7, 0.2, 2, 0.05),      // s of protection after being hit

  // ---- Weapons (damage is per bullet or hit; ammo is a whole run's stock) ----
  pistol_dmg: T(14, 4, 60, 1),
  pistol_rate: T(0.27, 0.08, 1, 0.01),   // s between shots
  rifle_dmg: T(9, 3, 40, 1),
  rifle_rate: T(0.09, 0.04, 0.5, 0.01),
  rifle_ammo: T(120, 30, 400, 10),       // bullets at the start of a mission
  shotgun_dmg: T(9, 3, 30, 1),           // per pellet
  shotgun_pellets: T(6, 2, 12, 1),
  shotgun_rate: T(0.75, 0.3, 2, 0.05),
  shotgun_ammo: T(24, 6, 80, 2),
  shotgun_range: T(330, 150, 600, 10),   // px a pellet flies
  katana_dmg: T(42, 15, 120, 1),
  katana_rate: T(0.42, 0.15, 1.2, 0.01),
  katana_range: T(130, 60, 240, 5),      // px in front of the hero
  grenade_dmg: T(75, 20, 200, 5),
  grenade_radius: T(180, 80, 320, 10),   // px
  grenade_start: T(3, 0, 9, 1),          // grenades at the start of a mission
  grenade_fuse: T(0.85, 0.3, 2, 0.05),   // s from the throw to the blast

  // ---- Enemies (hit points, walking speed px/s, damage to the hero) ----
  walker_hp: T(30, 10, 120, 5),
  walker_speed: T(72, 30, 160, 2),
  walker_dmg: T(8, 2, 30, 1),
  sieve_hp: T(24, 8, 120, 2),            // M-03 "Решето": fast and fragile
  sieve_speed: T(135, 60, 260, 5),
  sieve_dmg: T(11, 3, 40, 1),
  brute_hp: T(260, 80, 800, 10),         // M-04 "Краснух": slow, strong, hits the ground
  brute_speed: T(58, 25, 130, 2),
  brute_dmg: T(24, 6, 70, 1),
  brute_radius: T(190, 90, 340, 10),     // px of the ground blow
  thread_hp: T(120, 40, 400, 5),         // M-07 "Нитевод": four damage states
  thread_speed: T(95, 40, 200, 5),
  thread_dmg: T(9, 3, 30, 1),
  boss_hp: T(1100, 400, 3000, 50),       // sector boss
  boss_speed: T(66, 30, 140, 2),
  boss_dmg: T(30, 10, 80, 1),
  boss_radius: T(270, 120, 420, 10),

  // ---- Mission and challenge ----
  waveSize: T(1, 0.5, 3, 0.1),           // multiplies the number of plain zombies a wave brings
  combo_window: T(2.6, 1, 6, 0.1),       // s between kills to keep the combo going
  par_time: T(170, 60, 400, 5),          // s for the time star
  star_hp: T(0.6, 0.2, 0.95, 0.05),      // share of health left for the health star
  star_combo: T(10, 4, 40, 1),           // best combo for the combo star

  // ---- Economy ----
  coin_value: T(2, 1, 10, 1),            // coins a kill drops, before the combo bonus
  hp_drop: T(0.12, 0, 0.5, 0.01),        // chance a kill drops a medkit
  hp_heal: T(25, 5, 80, 1),
  ammo_drop: T(0.22, 0, 0.6, 0.01),      // chance a kill drops ammo
  star_bonus: T(30, 0, 120, 5),          // coins per star
  upgrade_cost: T(25, 5, 120, 5),        // coins for a weapon's first upgrade; each next costs more
  upgrade_gain: T(0.2, 0.05, 0.6, 0.05), // share of damage added per upgrade level
};
