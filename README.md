# Destroza Grinding

**Website:** https://d3stroza.github.io/Destroza_Grinding/ shows all spots on a world map, with pictures of the mobs, loot, routes to import into the addon, consumables and enchants. It runs the addon's own files in the browser, so the points are the same (`index.html`, `web/`).

Level by grinding in **WoW Forever**: the addon knows your level and faction, shows the best mob camps for you, sets a waypoint to the exact place and always has alternatives ready.

- **Spots:** 234 camps from level 5 to 60, for Alliance, Horde or both. The list follows your level; **-** / **+** looks ahead to other levels.
- **Go there:** map waypoint and a small tracker with your values. `/dgrind next` takes the next alternative when a camp is taken.
- **Gold estimate:** for nearly every spot, from the mobs' loot tables and your auction house prices (Naowh Forever or a built-in price list). It names the drops behind it and keeps rare luck apart. Sort the list by **Gold** to see the best paying spots for your level. Not in it: ore, herbs, chests, skinning, and green gear above its vendor price.
- **Tracker values:** choose what you want to see: time running, XP per hour, gold per hour, time to level, kills to level, XP per kill, kills per hour, XP to level, level progress. The pause button stops the time, nothing counts until you click again. The round arrow restarts the measuring. The tracker can also stay on without an active spot.
- **Map:** the Spots tab has a big map in the middle: wheel zooms, drag moves, right-click goes out to the whole continent, a click on a zone opens it. Every spot is a pin with its points; the selected one shows its area and where each kind of mob stands. Unexplored parts are shown if Naowh Forever: Quality of Life is installed.
- **Details:** the mobs as 3D models with level and share, loot with icons and prices, quests, your measurements, and the sum behind the points.
- **One spot, not five:** camps side by side are joined to one spot with all their mobs.
- **How the mobs fight:** "Melee" marks camps without casters and shooters, "Calls help" camps whose mobs call others to you; both give points. Icons mark ranged attackers, heals, crowd control, and curses, diseases and poisons that matter for your class; the details name mob and spell. Ranged attackers and heals cost points. The spells come from Classic data, so WoW Forever may differ.
- **Mobs above and below your level:** every kind of mob counts by its own level. Lower ones die faster (8% more kills an hour for each level below you, up to 3 levels), which makes up for most of the lower XP. Fights against higher ones are slower and need more breaks, because of misses and resists (1/2/3 levels: -12/-34/-65% kills an hour). The details say "Relaxed", "Some breaks" or "Hard". Camps where more than 5% of the mobs are 3 or more levels above you are left out, unless you switch on "+ 3 levels above" in the filters.
- **Search:** finds spots by name, mob or zone, for all levels and whatever the filters say.
- **Filters:** show only Skinning (beasts), Mining (ore veins inside the area) or Cave (caves, mines and dens), and also + 3 levels above and + Elites. Sort by best, gold or nearest, or list only your favorites.
- **Points:** the XP per hour of a spot compared with the best one in the list (100), nothing on top. Hover for the reasons: XP per kill, kills per hour, and bonuses. The kills per hour are your own measured pace, limited by what the camp has; 250 an hour is the maximum for mobs of your level, a bit more for lower ones. Full melee, calls for help and caves give 25% more kills an hour, heals 25% less, and ranged attackers cost half their part of the camp. Squishy mobs give up to 25% more, tanky ones up to 25% less: health and armor come from Classic data, corrected by the health of your targets where the game shows it. Open quests are shown but do not count. AoE spots have a pace of their own, and where you have measured a spot your own XP per hour counts. "~" marks an estimate.
- **Bonus and penalty buttons:** green ones add to the kills an hour (Melee, Calls, Cave, Dense, Squishy), red ones take away (Ranged, Heals, Scattered, Tanky). Click one to leave it out, then it is grey. Layer changes and AoE pulls are in the Options.
- **Cards:** every buff is a card in its own colour (the same as in Raid Prep of Destroza Crafts) with a bar for what is in your bags. Buffs that are off are small buttons at the bottom.
- **Next upgrade:** the Consumables tab says in how many levels a better item for a buff comes, so you do not buy too many. Elixirs with crit are never taken twice, since their crit does not add up.
- **Campfire and dummies:** the Consumables tab also lists the campfire, the best camp buff your professions can place, and for engineers Target Dummies with what their loot brings an hour.
- **Finds the spot by itself:** start killing the mobs of a spot while the window or the tracker is open, and it becomes your active spot (Options).
- **Favorites:** click the star of a spot. "Favorites" in the sort menu lists only these, also the ones for later levels. Right-click a spot for favorite, route, cave and hide.
- **Dungeons:** for boosted runs, where only quests give XP: the quests of 28 dungeons with their XP, the ones needed before, the follow-ups and how much of your level a run brings. The map shows who gives a quest, the red cross takes one out of the sum.
- **Route:** a bar shows the levels up to 60. Click a part and choose the spot for these levels right below, drag the borders to move a change, or let the addon suggest a route. A level-up tells you when the next stop is due, and **>** on the tracker takes you there. Routes can be saved under a name and loaded on every character of the account, or sent to another account as text. Plan for another character by setting its start level and faction.
- **Quests for these mobs:** each spot lists the quests that want its mobs, with their state, drop chance and the way to the quest giver. Click one for a waypoint to the quest giver.
- **Measured XP per hour:** kills are measured and saved for each spot, without quest XP and without the rested bonus. Options: leave out breaks of more than 3 minutes (default) or count in real time.
- **Gold per hour:** your loot at auction house prices (last scan of Naowh Forever or Auctionator, minus the 5% cut) or vendor prices, for the session and for each spot.
- **Consumables:** what you can use at your level and role, how many for your play time (2 hours by default), what you have and what it costs. Counts with your Legacy talent Gourmand.
- **Enchants:** the best enchant, armor kit or scope per slot within your price limit, for your own gear or an alt.
- **Shopping List:** puts missing consumables and enchanting materials on Naowh Forever's Shopping List.
- **Area:** the active spot is drawn as a golden area on the minimap and on the world map (the game's or Forever World Map). Options switch both off.
- **Your own spots:** "+ Save my place" adds the camp you stand in (target a mob first for its level).
- **Level-up:** a chat line tells you when another spot has become better.

Commands: `/dgrind` (or `/grinding`), `/dgrind go`, `/dgrind next`, `/dgrind stop`, `/dgrind pause`.
Minimap button: left-click opens the window, right-click shows or hides the tracker. While the tracker is hidden nothing is measured.

## Installation

Extract the ZIP to `World of Warcraft/_forever_/Interface/AddOns/`, so that `AddOns/Destroza_Grinding/Destroza_Grinding.toc` exists.

## Where the spots come from

- Spawns, mob levels and flight masters: [QuestieDB](https://github.com/Questie/QuestieDB) (WoW Forever data). A spot is the middle of a camp, mobs within 60 yards count.
- Quests, quest givers and drop chances: also QuestieDB. Only quests that players have been seen with in WoW Forever; quests that need a profession or reputation are left out.
- Consumables: levels from QuestieDB, effects read from the game, durations and stacking rules from [nohitjerome.com](https://nohitjerome.com/wow-forever/tools/consumes/).
- Enchants: texts from the game client, armor kits and scopes from nohitjerome.com, materials from Naowh Forever's recipe data. The ranking uses estimated stat weights; Fiery Weapon and Crusader count with an estimated average.
- Respawn times and loot tables: [cmangos classic-db](https://github.com/cmangos/classic-db), spot-checked against Wowhead's WoW Forever drop counts. `tools/make-loot.py` builds the loot data.
- Hyperspawn and "fast respawn" reports, place names: public WoW Forever guides (timesaver.gg, rankedboost.com, theforeverguides.com, pixelnitro.com, nohitjerome.com) and Blizzard's hotfix notes.
- Measured XP and gold per hour, and 17 spots: Corealis' run from 1 to 60 by grinding only, in the video [ONLY Grinding to 60 Was 59 Hours Faster](https://youtu.be/tpdWCh2w6T8) by NOHITJEROME. One player's numbers with his class and gear, so take them as a comparison between spots.
- Many of the first spots: mostly from [We Counted Every Quest to Find a Faster Way to 60](https://youtu.be/KmqVpsyboiA) by NOHITJEROME, matched with the spawn data. **Player tip**: from the comments below it.

## Good to know

- Levels and respawn times are Classic values. WoW Forever changed some of them, so the order of the list is an estimate; your measured XP per hour is the real number.
- Riverglades is missing in the spawn data. Its spots are marked **Position approx.** and come from player sightings.
- Hyperspawns are player reports. Blizzard changes respawns with hotfixes.

## Patch notes
All changes are listed in [CHANGELOG.md](CHANGELOG.md).
