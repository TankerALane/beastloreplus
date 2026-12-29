# Changelog

## 1.0.8 (2026-12-29)

- Fixed a Lua error (Finder.lua:91) that stopped the Ability Finder from opening or refreshing since 1.0.6.
- More data shared by other Beast Lore Plus users is bundled (13 tames):
  - New: Rabid Shardtooth (Winterspring) teaches Bite 8 and Swipe 5. Frostsaber Pride Watcher
    (Winterspring) teaches nothing.
  - Now confirmed in game: Giant Moss Creeper (Bite 4, Web 2), Young Paletusk (Charge 4), Sootfur
    (Bite 5) and Ombassa (Dash 2).
  - Ornery Galestrider is listed in Zephras Isle.
  - The database now has 451 beasts, and Beast Lore lines cover 197 beasts in 18 families.

## 1.0.7 (2026-12-18)

- More data shared by other Beast Lore Plus users is bundled (43 tames):
  - Corrected: Plains Prowler (Riverglades) teaches Bite 5, not Bite 6. Jungle Stalker and Young Jungle
    Stalker teach Savage Rend 3, not 2. Winterspring Owl teaches Dive 3 and Mine! 4, and Winterspring
    Screecher teaches Claw 8 and Mine! 5. Vuldren Alpha teaches nothing.
  - Newly found: Silt Crawler also teaches Pinch 3, Angerclaw Mauler also teaches Swipe 4, and Hyjal Bear
    teaches Swipe 4.
  - Now confirmed in game: Shadow Panther, Giant Grizzled Bear, Ursius, Ta'shkal, Mature Paletusk,
    Freshwater Crocolisk, High Plains Buzzard, Roving Tallstrider and Vale Screamer.
  - Teach nothing: Vicious Gray Bear, Highland Strider, Vilebranch Wolf Pup, Giant Ashenvale Bear,
    Needles Cougar, Frostsaber, Shardtooth Mauler, Ornery Galestrider and Shadowgale Shriekling.
  - The database now has 449 beasts, and Beast Lore lines cover 175 beasts in 18 families.

## 1.0.6 (2026-12-02)

- Beast Lore Plus now works on every class. Non-hunters can't cast Beast Lore, so hovering a beast
  shows what it teaches right away, with the dots of one of your hunters ("Pet Abilities — for
  Tarahawk"). Hunters are remembered account-wide when they log in; the most recently played one is
  used, or pick another with **Dots for** in the options. The Ability Finder shows that hunter's dots
  and uses its level for "Can learn now".
- New options: **Show Beast Lore Plus on non-hunter characters** (on by default, account-wide) and
  **Turn off Beast Lore Plus on this character** (hides the tooltip lines and the minimap button).
- `/blp debug` lists your hunters and which one the dots are for.
- **Map pins, for all your characters.** `/blp pin <label>` saves a pin where you stand, or Alt+click
  the world map to save one there. Pins show on the world map with their label, and a legend lists
  the pins inside the map you're looking at: a pin in The Barrens shows on Kalimdor and The Barrens,
  not on Ashenvale or Eastern Kingdoms. Click a pin (or its legend row) to set the game's map pin and a
  TomTom arrow; right-click to rename or delete. `/blp pins` lists them, and an option hides them.
- More data shared by other Beast Lore Plus users is bundled:
  - Confirmed in game: Drywallow Snapper (Bite 5 only, not Claw 5), Bloodfen Screecher (Savage Rend 3),
    Scorpashi Lasher (Scorpid Poison 2), Shadowgale Ursera (Claw 2) and Low Plains Buzzard (Claw 5).
  - New: Savannah Prowler (The Barrens) teaches nothing.
  - Beast Lore lines now cover 97 beasts in 16 families (adds Bird of Prey, Boar, Crocolisk, Gorilla
    and Turtle).

## 1.0.5 (2026-11-30)

- Data from other players running Beast Lore Plus (tames and Beast Lore lines they shared over the
  addon channel) is now bundled:
  - Confirmed in game: Sparkleshell Snapper (Bite 5), Pesterhide Snarler (Tendon Rip 2) and
    Prideclaw (Cower 1).
  - New: Ironfur Bear also teaches Swipe 3, and Grizzled Ironfur Bear teaches Swipe 3.
  - Sparkleshell Tortoise and Salt Flats Scavenger teach nothing.
  - Seven more tames match the data.
  - Beast Lore lines now cover 80 beasts in 11 families (adds Crab and Hyena).
- `tools/import_lore.py` now also adds tames from the saved file (your own and those shared by others)
  to `tools/data/ingame_tames.json`.

## 1.0.4 (2026-11-29)

- Where the game hides units from addons (secret values, e.g. inside some instances), Beast Lore Plus
  cannot tell which beast you target. Casting Beast Lore there now lists the tameable beasts the
  database has for that dungeon, with what each teaches and your status dots. The diagnostic log
  records it, and `/blp debug` shows what is hidden.
- Data: Elder Gray Bear (Swipe 2), Wildthorn Venomspitter (Web 2) and Bloodwing Bat (Sonic Blast 2)
  confirmed in game, plus four more tames matching the data. Beast Lore lines bundled for 63 beasts in
  9 families (adds Bat, Raptor and Spider).

## 1.0.3 (2026-11-21)

- Fix: with "Show Beast Lore details without casting Beast Lore" on, the tooltip no longer flickers or
  jumps on mouseover; the lines are added at once instead of a frame later.
- Specialization / Diet added on mouseover: label in yellow, value in white.
- Ability Finder: **Pet** family filter. Pick a family (or "My pet", which follows the pet you have out)
  to see only the abilities it can learn. Family lists are from two agreeing sources
  (`tools/data/families.json`); Cower and trainer abilities count for every family.
- Ability Finder: the legend shows the yellow dot (higher rank known, this one not).
- Ability Finder: a "Learned by" line under the heading lists the pet families that can learn the
  selected ability.
- Data: Swoop (Claw 1) and Ghostpaw Alpha (Bite 4, Furious Howl 2) confirmed in game; Beast Lore lines
  bundled for Bear and more beasts.

## 1.0.2 (2026-11-21)

- Data: in-game tames are now the complete ability list for that beast. Prairie Wolf Alpha teaches only
  Bite 2 (no Furious Howl); Hecklefang Stalker and Sunscale Lashtail teach nothing; Fleeting
  Plainstrider (Cower 1, Dust Cloud 1), Washte Pawne (Lightning Breath 3), Silithid Creeper, Ornery
  Plainstrider and Greater Thunderhawk confirmed in game. Beasts that teach nothing say "No known
  abilities" without the "Tame it to help confirm!" hint.
- Bundled Specialization / Diet for Carrion Bird, Cat, Tallstrider, Wind Serpent and Wolf.
- Ranks are tracked one by one: learning a higher rank does not teach the lower ones. A lower rank you
  don't have shows a new **yellow** dot ("you have a higher rank, but not this one"). Beast Training only
  lists the current pet family's abilities, so this applies once Beast Training has listed that ability;
  until then lower ranks stay green. Green now means "you know this rank".
- Option **Show Beast Lore details without casting Beast Lore** (off by default). When on, hovering a
  beast shows the Beast Lore lines seen the last time you cast Beast Lore on it (Tameable,
  Specialization, Diet), or "Tameable" for beasts in the database, followed by Pet Abilities.
  Specialization and Diet are remembered per creature family, so a beast you never lored shows those
  of its family once you have cast Beast Lore on any beast of that family.
- Specialization and Diet come from three places: your own Beast Lore casts, the bundled
  `Data/Lore.lua` (lines seen in game, added each release), and other Beast Lore Plus users, who share
  what their Beast Lore casts show (used once 2 different hunters agree). Shown in Blizzard's default
  tooltip yellow. Beasts known to be untameable say "Cannot Be Tamed".
- `/blp export` lists the Specialization and Diet seen for each family and each beast.
- Fix: when the game's "You have learned a new spell" message has no rank (Forever sends
  "[Lightning Breath]" for Rank 2), the rank now comes from your pet instead of assuming Rank 1, so the
  dot no longer shows orange until you open Beast Training.

## 1.0.1 (2026-11-21)

- Data: entries where a beast would teach a higher rank than its level allows (below every teacher
  of the rank before) are removed, e.g. Savannah Patriarch as Cower (Rank 4).
- Ability Finder: **Level** box (defaults to your level) with **Can learn now** (hide beasts above the
  level) and **Already learned** (show ranks you know), replacing "Only upgrades for me". Beasts above
  the level are dimmed when shown.
- Ability Finder: click a beast to set a map pin where it spawns, plus a TomTom arrow when TomTom is
  installed. Spawn points come from Questie's database when Questie is installed, otherwise from where
  you last targeted that beast; with neither, the world map opens on its zone.
- Ability Finder: the list no longer looks empty after a filter shortens it while scrolled down.
- Ability Finder: the search box placeholder fits the box (full hint on mouse-over).
- Ability Finder: results are grouped under a header per ability and rank (icon, pet level, TP,
  beast count), with a gap between groups; click a header to show only that rank.
- Ability Finder: rank buttons you already know are greyed out.
- Ability Finder: rank buttons only appear for ranks with beasts under the current filters (e.g.
  "Can learn now" at level 27 hides Claw 5), and abilities with nothing to show are dimmed.
- Ability Finder: sorts **nearest first** by default (Zone column; click again for farthest), the zone
  menu lists zones nearest first, the active sort column shows an arrow, and the sort is remembered.
- Ability Finder: typing a search shrinks the ability list to matching abilities; level, toggles and
  zone only grey abilities out.

## 1.0.0 (2026-11-21)

First release for WoW Forever (1.60.1).

- Beast Lore shows a **Pet Abilities** section: each ability and rank the beast teaches, with a
  green / orange / red / grey status dot for this hunter. Abilities that an in-game tame confirmed
  are tagged "confirmed in game". Beasts with no known abilities say so, with a hint to tame one
  until two hunters have confirmed it.
- Per-character learned-ability tracking from Beast Training (Forever's pet trainer window, including
  the new family abilities) and from "You have learned a new spell" messages, so Beast Training only
  needs opening once per character.
- **Ability Finder** window: search, rank filter, zone filter, sort, "Only upgrades for me".
- Minimap button (LibDBIcon) and options panel.
- **Community confirmation:** fresh tames are recorded and shared (guild + hidden channel); gaps are
  filled after 3 different hunters agree; disagreements with bundled data are kept as conflicts.
- `/blp export` (tames, conflicts, gap reports and confirmations, ready for a GitHub issue),
  `/blp capture` (record the pet you have out), `/blp debug`.
- Bundled database: 32 pet abilities (including Forever's family abilities such as Savage Rend,
  Tendon Rip, Pinch and Web) and 436 beasts, with confirmed / unverified tags.
