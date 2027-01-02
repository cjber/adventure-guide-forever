# Changelog

What changed in each release, in the terms someone levelling a character would notice. Dates are UTC.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). The entries are prose rather than bare
Added/Fixed lists: what matters about a release is why the guide now sends you somewhere different.

Each version's entry is also its release notes on GitHub, CurseForge and Wago. Older entries are kept
verbatim rather than rewritten as the addon moves. API changes other addons' authors need go under an
optional `### For addon authors` subsection after a version's player bullets.

## [1.14.5] - 2027-01-02

### Changed

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Fixed

- **Zone stories keep their chapter while you work on a quest in your log.** An accepted story quest now shows its chapter on the journey card, the step tooltip, and the tracker while in progress, matching the map tooltip.

## [1.14.4] - 2026-12-30

### Changed

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Fixed

- **The step you are heading for stays first when the guide updates it.** Crossing a zone line, fighting, or reloading no longer swaps your current hand-in behind a nearer stop when the game adds or drops its quest waypoint.

## [1.14.3] - 2026-12-29

### Fixed

- **Your chosen journey stays selected on login.** When Questie finishes loading while the guide is still planning your route, the guide now waits for the updated plan instead of clearing your saved journey or starting a different one.
- **Your route comes back after a fight.** Entering combat right after a login or reload no longer keeps your active route from resuming once the fight ends.

## [1.14.2] - 2026-12-29

### Fixed

- **A Scholomance quest no longer appears too early.** With the newest QuestieDB, the guide suggested Dawn's Gambit before you had finished Betina Bigglezink.
- **Mount Hyjal keeps its place.** A quest with no recorded level no longer pushes its whole zone down the list of places to go next.

## [1.14.1] - 2026-12-24

### Fixed

- **Quests no longer appear before the quest that unlocks them.** The tooltip names the quest you need to take or finish first.
- **The next area stays put.** Taking up a quest no longer sends you to town first for a pickup that was already on offer.
- Mount Hyjal now appears under quest destinations for levels 55 to 60, thanks to KumoKairo for the report.
- **With a full quest log, the optimised route keeps its first step when you move.** A new pickup no longer jumps ahead of the town you were heading for.
- Clean up my log counts the same quests as ready to hand in as the card above it: a finished quest handed in across the sea now counts as elsewhere.

## [1.14.0] - 2026-12-18

<!-- discord-image: docs/evidence/questie-tracker-menu.png -->

### Added

- **Choose quests from Questie's tracker.** Right-click a quest title to add its objectives and hand-in to your Adventure Guide route. The *My selected quests* journey lets you follow just the quests you pick. Thanks to Enel on peon.gg for the request.
- **Patch notes in Addon Gazette.** With Addon Gazette installed, Adventure Guide Forever's release notes show in game after each update. Without it nothing changes.

### Fixed

- Ruins of Lordaeron dungeon journeys include their quests with QuestieDB 1.1.15. Thanks to a CurseForge player for the report.
- The guide keeps child quests with their active parent and directs holders of the Potion of Demonslaying writ to Archmage Xylem for hand-in.
- Walking to Brill keeps your current Deathknell objective first. Work for a quest you still need to pick up waits for its town visit.

## [1.13.12] - 2026-12-15

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.13.11] - 2026-12-14

### Fixed

- **Zephras Isle is now a quest destination in the guide.** Its quests appear under Quest destinations as a level 3 to 12 zone, like every other zone. Above those levels, turn on Show outgrown zones and dungeons to see it. Thanks to t0mj4nk1ns on Discord for the report (#1094).
- The guide counts the trip to the isle as a crossing, by the Alliance skyship from Dalaran or the Horde zeppelin from Thunder Bluff, so suitable zones closer to you still come first (#1094).
- Quests meant only for the Skyborne are no longer offered to the other races of their side. A Skyborne still sees them (#1096).

## [1.13.10] - 2026-12-13

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.13.9] - 2026-12-13

### Fixed

- The world map opens with less of a hitch when your quest log is full. The guide and its quest-giver pins read your whole quest log again for each redraw as the map opened; they now share the one read the route was planned from.
- The guide stops suggesting a quest once you finish another quest that closes it.

## [1.13.8] - 2026-12-11

### Fixed

- **The tracker shows the time left on a timed quest.** The step for a quest with a timer now carries the game's own countdown bar, so you can see how long remains without the quest log or the game's tracker. Thanks to t0mj4nk1ns on Discord for the report (#1078).

## [1.13.7] - 2026-12-11

### Changed

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Fixed

- **Follow-up quests of a chain you can only take one way stay closed once you pick the other way.** With the latest QuestieDB, quests such as the warlock's Devourer of Souls follow-ups are no longer suggested after you start the other city's version of the chain.

## [1.13.6] - 2026-12-10

### Changed

- **Quest data is refreshed to QuestieDB 1.1.12.**
  - The Shaper's Terrace now has a dungeon card, with its six quests.
  - The Tier 0.5 class quests start from Mokvar in Orgrimmar and Deliana in Ironforge.
  - The Azshara and Timbermaw Hold quest lines now unlock in order rather than all at once.
  - The Lord Valthalak amulet quests show only for the classes that can take them.

### Fixed

- **A quest both factions can take now sends you to your own faction's quest giver.** When a quest has a giver in each capital, the guide points at the one in yours instead of the other faction's city.

## [1.13.5] - 2026-12-09

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.13.4] - 2026-12-09

### Changed

- Thanks to t0mj4nk1ns on Discord for the outgrown zone report (#1038).
- QuestieDB is asked for the version this guide was written for, so a QuestieDB update that changes its data can no longer break the guide silently.

### Fixed

- RestedXP item buttons keep their count, cooldown and click action during combat. The range marker returns when combat ends.
- **My tracked quests starts from where you are.** Choosing the journey plans from your current location, and your manual order survives a zone change when the client changes how it reports a hand-in. Thanks to BulletProof187 for the report.

## [1.13.3] - 2026-12-06

### Fixed

- **Show outgrown zones now shows outgrown zones.** With the setting on, zones whose quests have all turned grey, such as your starting zone, are offered again. Before, only outgrown dungeons came back (#1038).
- **A dungeon's quests no longer send you to the dungeon's zone.** Gnomeregan's quests from Orgrimmar offered a Horde character a trip to Dun Morogh. Dungeon quests stay on their dungeon's own card.

## [1.13.2] - 2026-12-06

### Fixed

- **RestedXP target and item buttons stay under the guide.** When the quest tracker above grew or collapsed, the buttons under Adventure Guide's tracker section stayed at their old place on screen, over another section. They now move with the section (#1035).
- **RestedXP's own Active Targets and item windows hide again while Adventure Guide shows its buttons.** RestedXP renamed both windows, so they had been showing as a second copy of the same buttons.

## [1.13.1] - 2026-12-05

### Fixed

- **Quests you accept stay on the quest tracker.** With *Track the journey's quests* on, a newly accepted quest the journey did not name was taken off the tracker. A quest you accept now stays tracked whatever the journey works on, and the journey still takes off only the quests it tracked itself. Thanks to Enel3008 for the report (#1029).

## [1.13.0] - 2026-12-05

<!-- discord-image: docs/screenshots/panel.png -->

### Added

- **Move a route step with a click, from a controller or a mouse.** Right-click a step and choose *Move this step*, then click where it should go; rows it cannot reach stay dimmed, and the cog carries Stop and Back to suggested order at the top. Requested on CurseForge by vladsnz (#679).

### Fixed

- **The nearest stop leads after a loading screen into another zone.** A boat, portal or hearth that lands you in a different zone on the same continent now plans the route from where you arrive, as crossing the sea already did, so a nearby stop comes before the one you were heading to. Reported by BulletProof187 (#1025).

## [1.12.28] - 2026-12-05

### Fixed

- **Turn-ins only no longer sends you to quests you have not finished.** When its last hand-in is done, the card ends the way Stop does: the tracker shows no step and the route does not start itself again after a reload until you choose a card. While a chosen card is missing from a rebuild, the guide waits for it instead of borrowing another card's steps. Thanks to Enel3008 for the report (#1012).
- **Your custom order stays with the right town visit.** A new stop at the same town no longer takes the position you saved for a continuing stop. Thanks to sirbobbydanger for the report (#997).

## [1.12.27] - 2026-12-04

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.26] - 2026-12-04

### Fixed

- **The guide keeps the right stops after your current step.** Walking into another quest area no longer moves it ahead of stops you were due to visit first (#1015).

## [1.12.25] - 2026-12-04

### Fixed

- **The route starts from where you land after crossing the sea.** The stop you are sailing for stays your next step while you are still on the way, and once you arrive on another continent the nearest stop leads, in both route modes, thanks to BulletProof187 for the report (#1013).

## [1.12.24] - 2026-12-03

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.23] - 2026-11-29

### Fixed

- **A dungeon journey queues its pickups before the visit.** The quests you finish inside the instance now come after the pickups outside, with the entrance last.

## [1.12.22] - 2026-11-29

### Fixed

- **A dungeon journey picks up the dungeon's other quests before you go in.** Once you hold a quest for an instance, its remaining quests are no longer held back by your level ceiling, so Corruption of Earth and Seed is offered at Nijel's Point before Maraudon instead of only after the run has levelled you.

## [1.12.21] - 2026-11-29

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.20] - 2026-11-27

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Changed

- The Thanks page lists more players. More of the people whose reports and ideas shipped are now thanked by name in game.

## [1.12.19] - 2026-11-26

### Changed

- Quest data is refreshed to QuestieDB 1.1.6 and client build 1.60.1.71139: the guide now knows where to pick up the level 60 mount quests An Epic Ride and Swift as the Wind, Kum'isha's Endeavors and Call of Fire in Orgrimmar, and two quest chains now show how many chapters they have. (#975)
- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.18] - 2026-11-26

### Added

- Turn on Show RestedXP tracker to see RestedXP's guide window while Adventure Guide follows its steps, thanks to Gnatz_0815 for the idea (#949).

### Changed

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Fixed

- The Adventure Guide map tab shows when DaylightUI's quest journal is on, thanks to poisenloaf for the report (#956).
- On a quest with a single objective that needs an item collected first, such as Samuel's Remains, the guide sends you to the item before the place you use it, when it knows where to find the item (#970).
- With EllesmereUI's Custom Quest Tracker on, the Forever tracker sits under that quest list and moves with it again.

## [1.12.17] - 2026-11-26

### For addon authors

- Another addon can hold the guide's world-map pins back while it draws its own: `AdventureGuideForever.API.SuspendMapPins(owner)` hides them and `ResumeMapPins(owner)` brings them back once the last owner has resumed. The hold lasts the session and is never saved (API minor 8, #966).

## [1.12.16] - 2026-11-25

### Changed

- Tracker text stays readable and shadowed when EllesmereUI shrinks the tracker fonts, from ForeverCore 1.17.3.

## [1.12.15] - 2026-11-25

### Changed

- Ships with the same shared code as your other Forever addons, so they keep working together.

### Fixed

- Riverglades counts as a quest destination like every other zone. It was missing from the bundled map and zone data, so quests there never appeared under Quest destinations and could not be recommended, even though the client files the zone under its own map at levels 36-44 (#946).
- More quests are paced. QuestieDB's Forever records leave some quests without an XP value, and the guide could not plan around a quest it could not value; those now read the XP the Forever server answers, from the Polestar project's published forever-db (#950).
- A QuestieDB update can no longer quietly drop a quest's place, prerequisite, breadcrumb, exclusivity or XP, or a library book's locations: the daily data refresh now compares the quest data before and after the update and fails on a loss, showing the published database's answer for each (#950).
- The Guide tab now opens above a UI skin's journal page. With DaylightUI enabled, its journal frame covered the guide in the shared quest-log slot, so clicking the tab showed nothing. The guide now raises itself above whatever the slot holds each time it opens (#956).
- Pressing Stop now hides the adventure section in the quest tracker until you choose another journey (#959).

## [1.12.14] - 2026-11-23

- **Riverglades quests show up.** Quests in Riverglades now appear under Quest destinations and can be recommended, as a level 36 to 44 zone (#946).
- **A quest giver beside you in town comes first.** The guide measured a town stop from the town's own point rather than from its quest givers, so a pickup or ready hand-in a few steps away could be passed over for something farther off (#944).
- Quest data is refreshed to QuestieDB 1.1.5.

## [1.12.13] - 2026-11-22

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.12] - 2026-11-22

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.11] - 2026-11-22

### Changed

- Game data refreshed for client build 1.60.1.71037 and QuestieDB 1.1.4. The guide rebuilds its saved quest catalogue once at the next login.

## [1.12.10] - 2026-11-21

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.9] - 2026-11-21

### Changed

- The game's blue quest area now shows for the story step you are on. "Follow your current quest" selects that step's quest in your log as soon as the step starts, not only once you walk into its area, so the map and minimap draw its area. It does not add the quest to your tracker, and it never replaces a quest you selected yourself (#920).

### Fixed

- Stop searching for a route when you reach its destination (thanks Enel3008).
- Handing in a quest no longer unselects your zone story or drops its route. The next quest of a chain was briefly missing while Questie caught up with the hand-in, which ended the story until a /reload (#918).

## [1.12.8] - 2026-11-21

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.7] - 2026-11-21

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.6] - 2026-11-20

### Fixed

- **RestedXP's next two steps say what they are.** The two grey "Next:" lines under the step you are on read only "Step 2" and "Step 3" for most RestedXP guides, because RestedXP gives few of its steps a title. Each line now shows what that step asks, the way RestedXP's own window lists it. Thanks to the player on CurseForge who reported it (#903).
- Ships with ForeverCore 1.15.8, the same shared code as your other Forever addons, so they keep working together.

## [1.12.5] - 2026-11-20

<!-- forever-core-sync -->

- After an update, the tracker shows your route as soon as you log in instead of sitting on "Loading quest data..." for up to a minute or more. The guide plans from the quest data it kept from last time while the new data loads in the background.
- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.4] - 2026-11-20

### Fixed

- The tracker no longer stays on "Loading quest data..." with no route. After the latest ForeverCore update, Adventure Guide started after the game's login signal it was waiting for, so with Questie installed it never read the quest data and never planned a route. It now starts whenever its files load. The same fix restores taking over a RestedXP or Polestar guide and the What's new note at login. Thanks to the players on Discord who reported it (#892).
- Ships with ForeverCore 1.15.6, the same shared code as your other Forever addons, so they keep working together.

## [1.12.3] - 2026-11-20

### Fixed

- No error at login without a separate ForeverCore. 1.12.2 carries its own ForeverCore, and with no separate one installed it raised `Core.lua:1306: attempt to index field 'QuestieOptions'` at login and skipped part of its startup. Adventure Guide now finishes loading every file before it starts. Thanks to the player on Discord who reported it (#886).

## [1.12.2] - 2026-11-20

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.12.1] - 2026-11-20

<!-- discord-image: docs/screenshots/tracker.png -->

### Fixed

- **A journey you start in Shortest Path survives a /reload.** When you start a Shortest Path journey over the guide's route, the guide's route now stays paused after a /reload, so Shortest Path brings your journey back. Click the guide's card or tracker title to resume its route (#878).
- **Attach to quest tracker is in the Tracker settings.** On, the shared Forever tracker sits under the quest tracker; off, it moves to the left of it. The row reads the same in every Forever addon (cjber/forever-core#910).
- **/agf says why Adventure Guide Forever stopped.** While Adventure Guide Forever cannot start, typing /agf repeats the line naming the fix instead of reading "Unknown command".
- **No error at login with an older ForeverCore installed.** With a separate ForeverCore 1.15.3 installed, logging in raised a Lua error and part of the settings page was missing. The page now loads in full; the Attach to quest tracker row appears once ForeverCore is updated or removed.
- **The settings page survives a startup error.** If part of Adventure Guide Forever fails to start, its settings page still appears (cjber/forever-core#922).
- **Searching the guide is faster.** Search reuses folded quest titles and ranks only the titles that hold every word you type, so the results keep up with typing (#843).
- **The first login's quest catalogue builds with less waste.** A quest that hands over nothing which runs out no longer builds and sorts an empty list of expiring items, so the one-off catalogue build at a first login does less work per quest.
- **ForeverCore 1.15.4 comes with the guide.** With Questie's tracker on, the Forever column sits under Questie's list and follows it, instead of covering it (cjber/forever-core#866).

### Changed

- **Adventure Guide Forever carries ForeverCore inside itself.** It now works with ForeverCore turned off or uninstalled, and your ForeverCore settings carry over. You no longer need to install ForeverCore separately. If you have it installed, you can keep it or remove it (cjber/forever-core#801).

### Removed

- **Sync Together is gone, and the guide sends nothing to other players.** The cog menu's *Sync with* checklist and the "For you" and "Everyone" lines on each stop are removed, along with the hidden party messages behind them. *Favour quests your party has* stays: it now reads only what your own client shows about your party's quests (#834).

## [1.12.0] - 2026-11-19

<!-- discord-image: docs/screenshots/tracker.png -->

### Fixed

- **Choosing a journey never untracks your quests.** A journey or a RestedXP guide now only adds the quests it works on to the objective tracker and takes those off again once it moves on; every quest you tracked yourself stays tracked. Quests an earlier version took off the tracker come back after you update. The settings read *Track the journey's quests* and *Track the RestedXP guide's quests*, and the tracker's hidden count and *Show all quests* are gone, since nothing is hidden any more (#865).
- **Accepting a quest no longer makes the Forever column jump.** While a journey leads, a quest you accept no longer pushes the column down for a moment and back (#860).
- **Questie's tracker stays on.** When you turn Questie's tracker on in Questie, it stays on. "Turn off Questie's tracker" is now off unless you tick it (#858).
- **The route keeps to your quest level setting.** A quest in your log above *Maximum quest level above yours* no longer leads the route or any card, so a level 20 character at +2 is never sent to a level 25 quest's objectives. Its hand-in still shows once it is done, and the quest comes back as you level up into range (#846).
- **The guide's list reaches the bottom of the window.** With no Stop button or paused line below it, the last card is no longer cut off by an empty footer (#863).
- **Less work while you walk.** The tracker's guide section no longer redraws on every quest log or watch-list update. It redraws only when the step or route it shows changes (#836).
- **No work on other addons' item loads.** The upgrade arrow on quest rewards no longer re-reads the rewards each time any addon loads an item. It waits only for the reward and worn items it still needs (#844).
- **Town pickups keep their order.** Rebuilding the planned route with nothing changed no longer swaps a town's pickups when the route runs past ten steps (#852).
- **ForeverCore 1.15.3 comes with the guide.** The tracker's right-click menus open at the cursor and look like the game's own, Lock the tracker is on every tracker menu, right-clicking a tracker line opens its entry's menu, and the tracker column follows the quest tracker as it collapses, expands or empties (#850).

### Changed

- **RestedXP tips and the next two steps in the tracker.** With a RestedXP guide followed, the tracker now shows the tips RestedXP's own step window shows for the step under way, in grey, and names the next two steps instead of one (#870).
- **Continue lists zones only.** Expanding Continue no longer mixes single quest chains in among the zones. A story you chose still shows as its own card, and a character with no zone left still sees its dungeon preparation chains (#864).
- **Quest data for client build 70959.** With QuestieDB 1.1.3, The Restless Dead now starts in Chill Breeze Valley, State Secrets shows its level, and new quests in Azshara, Silverpine Forest and Eastern Plaguelands appear on the route (#868).

## [1.11.0] - 2026-11-18

<!-- discord-image: docs/screenshots/panel.png -->

### Fixed

- **Zones you are already questing in keep their card.** A zone whose remaining quests are all in your log now gets its own card with those quests, instead of only showing them under Clean up my log (#820).
- **Quest data loads faster, and no longer crawls at low frame rates.** With Questie, the quest data built at the first login after an update was ready in about 26 seconds at 76 fps, against 43 seconds on 1.10.3 at 86 fps. At 20 fps it took about 28 seconds, where 1.10.3 had not finished after 90 (#839).
- **The guide's quest data is right when Questie loads late.** If Questie finished loading while the guide was still reading quests, the guide could keep outdated quest data until the next login.
- **A turned-off ForeverCore is named as the problem.** With ForeverCore turned off, Adventure Guide Forever now says so at login, instead of naming every other Forever addon as out of date. (cjber/forever-core#816)
- **The addon compartment entry says why Adventure Guide Forever stopped.** While Adventure Guide Forever cannot start, clicking its entry repeats the line naming the fix instead of raising a Lua error.

### Changed

- **The Forever quest list is gone.** Your quests show in the game's own quest tracker again, or in your quest addon's. The guide's section stays in the Forever column, which sits to the left of the game's tracker. Drag a heading to move it, and right-click one for Lock the tracker. Nothing to change in your settings. (cjber/forever-core#792)
- **Clearer Chinese warnings when ForeverCore needs attention.** Thanks to moshoutegong for the Simplified and Traditional Chinese corrections (#801, #802).
- **Tracker menus hold journey actions and tracker settings.** Right-click any block title or the section heading to open them. End journey remains available while paused.
- **Shorter AddOns list name.** The addon is listed as Adventure Guide Forever, like the rest of the family (#819).
- **The tracker settings follow the new tracker.** The "Attach to quest tracker" setting is gone, because the column is pinned beside the game's tracker. "Lock the tracker" stays.
- **Updates are published on CurseForge and GitHub.** Wago publishing has ended, so install and update from CurseForge. (cjber/forever-core#649)

### Removed

- **The minimap button is gone.** Open the guide with `/agf`, Alt-G, its world-map tab or the AddOn compartment (#823).
- **No more hints for my other addons.** The Forever addons page and the install and enable hints for other Forever addons are gone.

## [1.10.3] - 2026-11-17

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.10.2] - 2026-11-16

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.
- The guide now loads without ForeverCore and says on screen what to do when ForeverCore is missing, turned off or out of date. If it says ForeverCore is missing, choose Reinstall on ForeverCore in the CurseForge app.

- **Taking a quest no longer drops another one in the same town.** When the route sent you to pick up several quests at one place, accepting one of them could make another disappear from the route and restart your waypoints. The rest of the town's pickups now stay exactly where they were (#786).
- **This is the last update published on Wago.** Future updates come from CurseForge only. If you installed this addon through Wago or the WowUp Wago source, install it from CurseForge to keep getting updates; your settings stay.

## [1.10.1] - 2026-11-16

<!-- forever-core-sync -->

- This is the last update published on Wago. Future updates come from CurseForge only. If you installed this addon through Wago or the WowUp Wago source, install it from CurseForge to keep getting updates; your settings stay.
- Ships with the same shared code as your other Forever addons, so they keep working together.
- Quest data refresh: QuestieDB 1.1.2 gives Praise in Redridge Mountains a giver, makes Defending the Dead lead into The Broodmother, and stops Bruised Pride and Lion Hides and Vrang's Game from starting stories of their own. Ketharas no longer offers four Moonglade quests, so the guide stops suggesting them, and a few objective spots moved, so some routes change.

## [1.10.0] - 2026-11-16

<!-- discord-image: docs/screenshots/turnins.png -->

- **Choose Turn-ins only to hand in completed quests.** This journey routes completed quests with known hand-in locations, without adding objectives or new quests. Clean up my log still includes work in progress and pickups along the way. Thanks to Kyorri and Zerhathos for the idea (#772).

- **Timed quests stay ahead of optional pickups.** Nearby work for a quest you have not accepted no longer holds up A Hunter's Challenge or another urgent quest. The guide still takes you back to hand it in while its timer is running. Thanks to InfamousMunky for the report (#709).

- **A book you have already picked up no longer stays at the top of the Library route.** After you loot a book, the item waits in your bags until you visit the librarian, and the guide could keep pointing at the empty shelf for the rest of the session. It now treats a book you carry, in your bags or your bank, as collected and moves on to the next one. Thanks to InfamousMunky for the report (#767).

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.9.0] - 2026-11-13

<!-- discord-image: docs/screenshots/chosen.png -->

- **A dungeon card counts every quest for the dungeon.** The number under a dungeon's name now counts every quest filed under it: the ones to pick up now, the ones that open after another step, and the ones you pick up inside. The full guide marks a quest with no giver outside as picked up inside, so The Hall of Thanes now shows An Ancient Grudge (#536).
- **The tracker's hidden count says "1 quest is hidden", not "1 quests are".** Hovering the guide's tracker header while the journey hides exactly one quest now uses a one-quest line in every language, and two or more keep the plural line (#752).
- **Russian players no longer see empty boxes between parts of a line.** The guide now separates those parts with a bullet, which the Russian client's font draws, instead of a middle dot it does not. Found from a report by XaksFlaX on GitHub (cjber/shortest-path-forever#838).
- **The Library books card stays after a /reload.** The card appeared on the first login after an update and was gone on every login or /reload after that, for every player. It now stays, and collect steps keep their item colours after a reload too. Thanks to iPulse for the report on CurseForge (#756).
- **Stop stays stopped after a /reload.** Stop cleared the route for the session only, so a reload started the offered journey again even though the setting's tooltip says Stop clears it until you choose a journey again. The stop is now kept on the character, and choosing a journey, or pressing Go, clears it. Thanks to iPulse for the report on CurseForge (#757).
- **Keep the game's own quest markers on the map.** A new setting, on by default, hides the game's quest markers at your route's stops, so each quest reads once. Turn it off to keep them, and the map's blue quest areas, beside the route pins, from the guide's cog menu under **Show map pins** or from *Options*, *Map*. Thanks to MrOxiMoron for the request (#764).
- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.8.0] - 2026-11-13

<!-- discord-image: docs/screenshots/sync_picker.png -->

- **Party members running the guide can share one journey.** Tick one or more of them under **Sync with** in the guide's cog menu, and the route plans the quests anyone you are synced with still needs, so you can do them together instead of catching up alone. Every stop says who it is for, "Everyone", "For you", or the names of the members who need it, on its own line so a long list is never cut, and the line under the guide's title names who you are synced with. A ticked member who leaves the party is unticked, and the party message now carries each player's completed quests too. Sync needs only Adventure Guide Forever (#617).
- **A Library books journey collects the books for you.** The overview's new Library books section lists the books lying in your faction's territory and the contested zones, smaller zones first, and ends at the librarian who takes them. Right-click the card to switch between Horde and Alliance territory. A book the game cannot place says its location is unknown instead of pointing nowhere, books you have already done are left out, and the library's reward quests show as the card's level (#706).
- **Quest data refresh:** QuestieDB 1.1.0 adds its quests, givers and chains, and some routes change with it. New quests at Booty Bay, Gadgetzan, Azshara and the Plaguelands now appear; Lost in Battle leads to Her Name Is Olgra, Blackrock Blockade to Tharil'zun, and the Great Cat Spirit trip to Moonglade waits for its breadcrumb; a rogue-only lockpicking quest is no longer offered to other classes. The guide also knows 11 more quests that belong to a dungeon, from Blackfathom Deeps to The Hall of Thanes.
- **A smaller saved catalogue:** A quest you hand in where you picked it up is stored once, so the copy the guide reads at login is smaller. The first login after this update rebuilds it once.

## [1.7.9] - 2026-11-12

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.8] - 2026-11-12

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.7] - 2026-11-12

- **The guide's target button keeps its own row under the step.** The tracker lays its section out again whenever the guide or a quest changes, and the second layout dropped the room reserved for the step's small target button, so the button sat a row lower and covered the Journey line of the addon below the guide's section. It now keeps its place. Reported on Discord by lanprite (cjber/shortest-path-forever#787).
- `/agf` help no longer lists the retired leaderboard and sharing commands (#727).
- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.6] - 2026-11-12

- **World map quest pins no longer blink at journey stops.** A quest the game draws on the map while the guide already marks its stop stays hidden through quest log updates instead of showing for a frame each time.

## [1.7.5] - 2026-11-12

- **Quest tooltips:** Story tooltips now show successor quests with a `Then` label and each quest's own difficulty colour.
- **Journey cards:** The misleading progress ring is gone, and the optional setting for showing outgrown zones and dungeons keeps older candidates available when wanted.
- **Local activity:** Shared leaderboard and sharing controls are no longer registered, while local activity statistics remain available.

## [1.7.4] - 2026-11-12

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.3] - 2026-11-11

- **The guide tab and header show the compass again.** The map scroll with a red cross no longer replaces it.

## [1.7.2] - 2026-11-11

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.1] - 2026-11-11

- **The players who helped are on the Thanks page.** Settings, Forever addons, Thanks lists everyone whose report or idea shipped in Adventure Guide Forever, ranked by how much they gave. (#667)

<!-- forever-core-sync -->

- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.7.0] - 2026-11-11

<!-- discord-image: docs/screenshots/tracker.png -->

- **The tracker shows only your journey's quests, and gives the rest back.** While a journey leads, the quests it works on are tracked and every other quest leaves the objective tracker; the quests you had tracked are kept on the character and come back when the journey stops leading, you choose another, or you turn the new setting off. A small grey count beside the tracker section's title says how many are hidden, its tooltip explains why, and **Show all quests** in the title's right-click menu turns the setting off. A quest you track or untrack by hand while the journey leads stays as you left it. A leading RestedXP guide keeps working as it did (#682).
- Ships with the same shared code as your other Forever addons, so they keep working together.

## [1.6.5] - 2026-11-11

- **Tells you which addon to update.** If another Forever addon you have installed is older than this one and stops it starting, the message now names that addon, so you know exactly what to update.
- **The guide takes you to Encroaching Gnolls before Show of Force.** In Redridge Mountains it sent the player to
  Deputy Feldon for Show of Force while Encroaching Gnolls, the quest that sends you to him, was still open, and he
  did not offer it until that quest was turned in. The guide now holds Show of Force until Encroaching Gnolls is
  done (Discord, jixxor., #642).
- **The guide stops offering Daily Delivery once Young Crocolisk Skins is under way.** Einar Stonegrip's errand in
  the Wetlands leads to James Halloran, and the game stops offering it as soon as his Young Crocolisk Skins is taken
  or done. QuestieDB carried no link between them, and the guide now follows the one it supplies itself, so it no
  longer sends you to Einar for a quest he has already handed on (#629).
- **The hunter starting chains close each other as they should.** The Goldshire Taming the Beast chain and the Dwarf,
  Night Elf and Skyborne first quests carry no exclusive links in QuestieDB, and the guide's own correction was being
  skipped for any quest Questie still judged available, so it could offer Goldshire to a hunter already on another
  race's chain. A corrected link now decides availability, as intended when the correction was added (#491, #629).

## [1.6.4] - 2026-11-11

- **Works again after updating.** Updating to the last version could leave the addon switched off in the game's AddOns list with "ForeverCore: missing", because the update did not bring Forever Core with it. Forever Core now comes inside this addon's download again, from CurseForge, Wago or GitHub alike, so updating is all it takes (cjber/shortest-path-forever#731).

## [1.6.3] - 2026-11-11

- **A guide stop is no longer weighed by a mob level its mobs do not have.** QuestieDB's Forever data spells an NPC level it does not know as 9999, and the guide read that as a real level, so a stop whose mobs have no known level was planned as if they were far above yours. Anything at or past that sentinel now counts as no level, which is what it means.
- **The minimap button and Alt-G open the guide whenever the quest log is there.** Pressing one with the world map closed opened nothing and printed a line asking you to expand the quest sidebar, which was about to appear anyway: the guide read the map before the game had shown it, and the map shows a frame later. It now waits for the game to show the map and opens on the sidebar you actually have, and reopening the map after closing it refreshes the guide instead of leaving the last page up. The line about the sidebar now appears only when you really collapsed it or maximized the map, and says which button brings the quest log back. Reported on CurseForge by user_dy05dlq98afee0w0 (#664).

### For addon authors

- **The guide's API is listed with every other Forever addon's.** `AdventureGuideForever.API` now hands itself to `ForeverCore.APIKit.Publish`, so another addon finds it through `ForeverCore.APIKit.Addons()` on ForeverCore 1.3.2 or later, with the same `version` and `minor`. Nothing a caller reads changed, and an older core loads as before.
- The tracker section is built by ForeverCore's `TrackerSection.Create`, measures its ongoing steps with `TrackerSection.Room`, and draws its block header tooltip with `TrackerLine.SetHeaderTooltip`, so the addon's own copies of that plumbing are gone.

## [1.6.2] - 2026-11-11

- **Forever Core now installs alongside it.** Forever Core is on CurseForge, so the CurseForge app installs and updates it with this addon instead of the addon carrying its own copy. On Wago, install Forever Core from its own page.

## [1.6.1] - 2026-11-11

<!-- discord-image: docs/screenshots/menu.png -->

- **The tracker's menu can end a journey, and Choose another journey always does something.** There was no way to cancel a paused journey from the tracker, and Choose another journey opened nothing when the map's quest sidebar was collapsed. The menu now offers End journey whenever a journey is chosen, paused or not, instead of Stop only while it guides, and says to expand the quest sidebar when the guide cannot open. Right-clicking a step's title in the tracker opens the same menu (#641).

## [1.6.0] - 2026-11-10

<!-- discord-image: docs/screenshots/panel.png -->

- **The guide wears its map icon everywhere.** Its tab beside the quest log and the guide's header now show the same map icon as the minimap button and the Forever Leaderboards tab (#603).
- **The guide opens a little faster the first time.** It no longer prepares the journey cards an overview without a chosen journey never shows (#564).

### For addon authors

- **Another addon hears when the guide's cards change, and a bad limit says why.** `AdventureGuideForever.API` (minor 7) adds a `suggestions` change to `Subscribe`, reported the frame after a card appears, goes, moves, reorders or changes its level, kind, map or place, and `NextStops` and `Suggestions` now return `nil, "invalid"` for a `limit` that is not a whole number of zero or more rather than a bare `nil`. A caller that checks only the first value keeps working.

## [1.5.0] - 2026-11-10

- **Needs Forever Core.** The shared tracker column, bug report and leaderboards now come from one Forever Core addon, which comes in the same download, so every Forever addon's tracker scale, lock and position stay in step. Your tracker settings carry over.
- **The step the guide shows now stays after a /reload too.** A reload started the route from scratch, so a journey at "Pick up: Encroaching Gnolls" could come back with a distant objective first. The guide now remembers the step it was holding and keeps it at the top until you finish or skip it. Reported in testing (#631).
- **Without QuestieDB, the guide tells you to install it.** The line under the cards now says QuestieDB is missing rather than leaving the list empty, and a QuestieDB or AtlasLoot version without a part the guide reads is skipped with a note instead of a Lua error (#621).

### For addon authors

- `AdventureGuideForever.API` (minor 6) now says why a read has no answer: `CurrentStop`, `NextStops` and `Status` return `nil, "loading"`, `nil, "disabled"` or `nil, "none"`, `Suggestions` returns `nil, "loading"`, and `Subscribe` runs on `ForeverCore.APIKit.Hub` with the same `stop`, `journey` and `status` changes. A read that has an answer is unchanged, so a caller that checks only the first value keeps working.

<!-- discord-image: docs/screenshots/panel.png -->

## [1.4.7] - 2026-11-10

- **A stop up a tower or down in a crypt now says so.** A quest giver on a raised floor looked like it stood on the ground, so the guide could read "34 yd" while you stood underneath Scout Riell at the top of Sentinel Hill's tower. A stop at an NPC or object with a single spawn now passes its height to Shortest Path, which from 1.26.0 marks the stop with the map's own up or down arrow and says "Above ground level" or "Below ground level" in its tooltip (#613).

## [1.4.6] - 2026-11-10

- **The guide no longer sends you to Alterac Mountains for Ira's Dagger.** QuestieDB lists Bath'rah the Windwatcher there as one of the Duskwood quest's starters, so the guide sent you to him for a pickup he does not give. The quest starts from the dagger that drops in Duskwood, so it waits until you loot one. Reported on GitHub by starkovsky (#591).
- **Opening the guide's options or the map no longer brings up a blocked-action error naming this addon.** The client refused the map and the Options panel when the guide asked for them on the player's behalf, and blamed AdventureGuideForever; both now open through the client's own route, so the error is gone. (cjber/forever-core#333)
- **The guide no longer changes its next step just because you moved.** Walking to a city to train, or anywhere else, could re-plan the story from where you stood and make another quest from your log step 1, with no hint why. The step the tracker shows now stays until you finish or skip it, and a re-plan only reorders the stops after it; when nothing is held yet, an objective area you are standing in leads. A town's nearer giver or a fight's end no longer restarts the route Shortest Path already walks when its stops are the same. Reported on CurseForge by methabolic. (#554)

## [1.4.5] - 2026-11-10

- **A journey card chooses the guide even when the map will not open.** With the world map open, a click on a journey card turned the map before it chose the journey, so a build where the map opener raised lost the click and no guide could be selected at all. The click now chooses first and only the map turn is protected, so the guide is selected whatever the map does. (#590, #599)

## [1.4.4] - 2026-11-10

### Fixed

- **The guide opens again on the map instead of doing nothing.** On a build that lacks `CreateSecureDelegate` the map opener errored, so with the world map open a click on a journey card was lost before the journey was chosen. The opener now skips the map turn and reports it, and the card still chooses the journey. (#592)
- **Your guild's classes show on the Leaderboards window again.** `GetNumGuildMembers` returns the member count and the online count, and the second value reached `tonumber`'s base argument, so building the guild part raised "base out of range" and no guild row got a class colour or icon. (#587)

## [1.4.3] - 2026-11-09

### For addon authors

- **Another guide addon can see each stop's quests and pause the route.** `AdventureGuideForever.API` minor 5 gives every stop `kind`, `pickupQuests`, `turninQuests` and `objectiveQuests`, and adds `Status()`, `Pause()` and `Resume()`. A companion can now read which quests a stop picks up, hands in or works on, step aside while its own guide runs, and hand the player back without losing the chosen journey. `Subscribe` reports the new `status` change too. (#583)

## [1.4.2] - 2026-11-09

- **Dungeon cards now put the quests that lead into the dungeon first.** Choosing the Deadmines put Oh Brother's objectives ahead of The Defias Brotherhood hand-in in Lakeshire, so the step that opens the next part of the chain waited behind the dungeon's own quests. The card now shows the hand-ins and objectives that open another of the dungeon's quests first, then the rest, and still sends you to the entrance last. (#574)

## [1.4.1] - 2026-11-09

- **A quest giver's tooltip on the world map now colours each quest like your quest log.** Hovering a "!" listed every quest it offers in plain gold, so one you had outlevelled looked worth taking. Each line now shows the quest's level in the quest log's difficulty colour, with the group tag when the quest has one. (#567)
- **The *What's new after an update* setting has its own name again.** In 1.4.0 its label showed the update's news instead. (#570)

## [1.4.0] - 2026-11-09

<!-- discord-image: docs/screenshots/panel_four.png -->

- **Dungeon journeys gather every quest chain before sending you in.** Choosing the Deadmines used to show "Go to entrance" with only the next step of each chain beside it, so you could walk in without The Defias Brotherhood's final part, Red Silk Bandanas or Destruction in Deadmines. The card now walks each chain that leads into the dungeon back to the step you can take now, including chains that start with two quests at once, keeps the entrance for last and says how many of the dungeon's quests you would leave behind. Each chain shows as its own group with how far along you are, apart from the single quests. (#557)

## [1.3.2] - 2026-11-09

- **The zone you are questing in is always on the list.** Once the guide had a story in one zone, walking to another zone and taking its quests left that zone off Quest destinations entirely: a Night Elf who moved from Darkshore to Westfall saw Redridge, Loch Modan and The Barrens, but never Westfall. The zone you stand in now gets its own "Head to" card whenever the story is elsewhere. (#552)
- **Adventure Guide and Queston Forever no longer fight over the world map's quest pages.** Both addons draw a page in the map's quest log, and each left its page up when the other's tab was chosen, so the map opened on whichever page was built last and one could cover the other. Choosing either addon's tab now closes the other's page first, and the map keeps the page you picked. Reported on Discord by kragmars. (#542)
- **The guide's target and item buttons work when clicked.** With RestedXP's Active Targets window open, expanding the guide entry showed the step's item and target buttons in place of it, but a click did nothing. They now run their item or target action, and RestedXP's windows still come back when the buttons hide. Thanks to eliasbusato for the report (#550).

## [1.3.1] - 2026-11-09

- **Opening the map no longer breaks its quest pins.** After the guide turned the map to a zone, opening it could make the game block its own quest markers and report a blocked action blamed on the guide. The guide now asks the game to open and turn the map instead of doing it itself, so the map's quest pins stay the game's own. (#534)
- **The tracker's journey complete glow no longer raises an error.** Turning in the last quest of a journey lit the tracker's "Journey complete" header, and the game's fanfare then looked for a fade on a line that did not have one, so each journey's end could fill BugGrabber with an error. The guide's lines are now the animated ones the game pairs with that header, so the glow plays as it should. (#539)

## [1.3.0] - 2026-11-09

- **The guide's quest log tab now comes from Forever Core's shared quest log tabs.** With Shortest Path's Nearby services tab installed there is one Quests tab, the tabs keep a fixed order, and one panel is open at a time (#477).

## [1.2.4] - 2026-11-09

- **One marker per journey quest.** While the guide shows a journey on the world map, the game's own quest icon for each quest at a numbered stop is hidden, so a stop no longer reads twice. Quests outside the journey keep theirs.
- **Go works with Naowh's Journeys.** With Naowh's Journeys turning map pins into journeys, the guide's waypoint became Naowh's journey and the guide thought its route had stopped. It now counts that journey as its own guidance: Stop ends it, and the next step's waypoint takes over from it. (#304).

## [1.2.3] - 2026-11-09

- **Walking into your step's area no longer takes the marker from another guide.** Focusing the quest for the area you stand in used to stop the game's navigation marker wherever another addon or the player had put it, so Shortest Path's arrow drew a second marker beside the quest's. It now puts the super-tracked waypoint back, whoever placed it. Reported on CurseForge by vladsnz (cjber/shortest-path-forever#531).
- **The Forever Leaderboards period menu works with a gamepad.** With the gamepad interface on, a press on it steps through this week or all time, for your guild and group or for players you've met, instead of opening a game menu that later had the client block `SetPreferredGamepadInteractTarget()` (cjber/forever-core#267).

## [1.2.2] - 2026-11-08

- **The Forever addons page opens with a gamepad.** With the gamepad interface on, the Forever addons settings page can be entered from the Options list (cjber/tweaks-forever#382).

## [1.2.1] - 2026-11-08

- **The controller keeps working after closing the map with the guide open.** Closing the world map while the guide tab showed ran the guide's own code inside the game's close, which could leave the controller's interact action blocked. The guide now hears the map close after the game has finished it. (#493).
- **OpenMap's seamless map shows the whole route.** With OpenMap stitching the world map together, the guide drew only the stops in the zone the map sat on. Stops in the zones around it now draw too, numbered as on their own map. (#514).

## [1.2.0] - 2026-11-08

- **The tracker can have a background.** Right-click any section's title in the Forever tracker and pick *Tracker background*: Off, or the game's tooltip fill at 25, 50, 75 or 100%, so quest text stays readable over bright ground. The choice is shared by every Forever addon in the column (cjber/forever-core#246).
- **The controller keeps working after the world map and a guide menu opened from it close.** Closing either could leave the game's interact action blocked and sometimes freeze the client. The guide now lets the game finish closing the map before it takes its own hover and tooltip down, so the controller's actions stay the game's. (#493).
- **The Dungeons list knows Forever's new dungeons.** The Hall of Thanes, Ruins of Lordaeron and the rest of the party dungeons the client lists now appear with their own level range, so a level 17 Alliance character is offered The Hall of Thanes instead of only the old Classic instances. The ranges come from the client's own dungeon data, so every dungeon card also follows the client when a range differs from the old hand-kept list (#504).
- **A Darkshore route no longer starts the Master's Glaive chain in the middle.** "It's All Fun and Games Until..." at the Twilight Tome in the south waited for nothing, so the route offered it before the chain's first quest, "Cave Mushrooms", in Auberdine. The Forever record now carries its missing link to "The Twilight Camp", so the chain is taken from its first quest (#496).
- **Hiding Questie's icons no longer leaves the world map without quest givers.** Questie draws its own there only while its hide/show switch and its map icon and available quest icons are on, so once they are off the guide draws its own under "Show quest givers on the map" instead. (#505)
- **The guide hands its next stop to Waypoint UI.** With Waypoint UI installed and Shortest Path Forever absent, Go now gives Waypoint UI the stop's name, map and point, so its own arrow and pin steer to each step as the route moves on, and they go when the guide stops. The game's waypoint still marks the next stop when neither addon is there. Thanks to sampconrad for the report (#482).
- **An area no longer leads when the mobs there are too high for you.** The route judged a step by the quest's own level, so Fruit of the Sea at level 17 looked fine for a level 15 character even though its crab spots carry level 18 mobs. A stop now counts as above your "Maximum quest level above yours" ceiling when the highest mob level at the spots it sends you to is past it, so the area waits behind work you can do now. A town pickup still reads the quest's own level. Reported in game in Darkshore (#490).
- **Zones are recommended for the quests they hold, not for being on the same continent.** A level 15 night elf in Darkshore was pointed at The Barrens, a Horde zone with a couple of neutral quests, ahead of Loch Modan, a full Alliance zone at the same levels, because the boat to the other continent cost more rank than the whole of either zone's work. Travel now costs the same at most whether it is a walk or a boat, so the quests waiting in a zone decide the ranking and the journey only breaks ties. Taking a quest up along the way also no longer trades away the pickup the first stop already offers. (#492).
- **Your calling no longer offers a hunter a second Taming the Beast chain.** The Goldshire chain is an alternative to the Dwarf, Night Elf and Skyborne chains, but the quest data had no exclusivity between them, so a Night Elf who had finished the Teldrassil chain was still offered the Goldshire one. The card now also leads with the nearest class quest you can take rather than the lowest ID. (#491).
- **A folded list now says how many more cards it hides.** A collapsed header such as Quest destinations showed only its first card and a small "+", so the rest were easy to miss. A row under the last visible card now reads "6 more: click to show", and a click opens the header in place without moving the panel or your scroll position. Reported in game (#494).
- **A zone journey you chose stays chosen after a `/reload`.** The choice was saved, but the first build after login could recommend no new pickup in that zone yet, so the guide dropped the card and fell back to Clean up my log. The chosen zone now keeps the quests already in your log as its steps, so it stays on screen and the route stays with it (#503).

## [1.1.18] - 2026-11-08

- **Your route no longer walks past near-level work to a quest several levels above you.** A stop where every quest is past your "Maximum quest level above yours" setting, with no ready hand-in, now waits behind the stops you can work on now, so a green quest and a ready hand-in lead a red, optional quest already in your log. Within each tier the rest of the order is unchanged. Thanks to starkovsky for the report (#474).
- **The report keeps errors from earlier sessions.** An error the guide caught before the last `/reload`, a blocked action or a Lua warning was forgotten when the client reloaded, so it could not be copied into a report once it was gone. The report now lists them under their own heading, with when each was first and last seen and the version, build and locale it happened on, and keeps the 50 most recent. It also carries the guide's recent log lines, the steps that led up to a bug, and `/forever debug` turns on detailed lines for the session (cjber/forever-core#204, cjber/forever-core#206).

## [1.1.17] - 2026-11-08

- **A town visit shows every NPC and object it covers on the map.** The numbered stop still marks where the visit begins, and a small quest mark now sits on each giver or object the visit includes, so a hand-in away from the town's NPCs, such as Buzzbox 411 in Darkshore, shows where it actually is. Hovering one names the NPC or object and the quests done there.
- **A stop where you hand a quest in no longer shows the game's quest icon on top of it.** The guide now tells Shortest Path which quests each stop hands in, so the game's own question mark steps aside there instead of sitting over the numbered stop (#475, cjber/shortest-path-forever#484).

## [1.1.16] - 2026-11-08

- **The Forever addons settings page no longer leaves a stray name behind for other addons to trip over.** Its check box came from a Blizzard template under an unnamed page, so the label landed on a global another addon or the game could read as its own. The page is named now (cjber/forever-core#208).

## [1.1.15] - 2026-11-08

- **The guide's quest data is a release fresher.** The bundled quest catalogue moves to QuestieDB v1.0.12, so quests and givers it had missed are known again: three more chains now read as a numbered story, and the Crossroads offers a sixth pickup in the Barrens opening. A few hub coordinates moved by a yard, so a route through them can order its steps slightly differently.

## [1.1.14] - 2026-11-07

- **The map's tabs touch the frame.** The Quests tab and the Adventure Guide tab on the right of the world map now sit flush against the map frame, with no dark strip between them.

## [1.1.13] - 2026-11-07

- **Gold numbered markers.** Route steps on the world map, the minimap and in the guide wear gold numbered rings with the number drawn into the art, so every number sits centred and crisp. Later steps dim so the next one stands out.

## [1.1.12] - 2026-11-07

- **The Forever Leaderboards tab wears a game icon.** The Adventure Guide tab in Forever Leaderboards now shows the game's own map icon instead of the addon's logo, so it sits beside the Overall trophy without a second gold frame. The TOC, minimap and the rest of the guide keep the addon's icon. (cjber/forever-core#180)

## [1.1.11] - 2026-11-07
- **A low-level quest in your log no longer hides a nearby giver.** Pickups offered along the way to the quests you carry were sized by how many quests the log held, so adding a quest the route never works, such as a grey delivery, could push a town and its giver off the card. Only the steps the route actually takes count now, and a pickup it already chose stays when you take another quest up.
- **A locked tracker stays quiet until you hover it.** With *Lock the tracker* on, the Forever column's grip no longer shows the long "tracker is locked" sentence all the time, where it overlapped whatever sat below and ran off screen at an edge. The grip stays blank until the pointer is over it, and the sentence is in its tooltip. Thanks to MrFIXlT for the request (cjber/forever-core#193).

## [1.1.10] - 2026-11-07
- **Leaderboards show full names.** The Forever Leaderboards rows and tooltips show a player's first name and surname, such as "Dirtyjoke Lovetties", instead of one run-together word or the first name alone. (cjber/forever-core#179)

## [1.1.9] - 2026-11-07
- **The Forever Leaderboards window opens.** `/flb` and `/forever` no longer raise a Lua error on first open: the list's rows now have a fixed height (cjber/forever-core#174).

## [1.1.8] - 2026-11-07
- **The quest turn-in leaderboard is part of the shared Forever Leaderboards window.** `/agf leaderboard` and `/agf stats` open that window on the Adventure Guide tab, where you can switch between this week's progress and the all-time total, see your own row pinned in place and read the player-reported values without a line of chat. `/agf` and `/flb` open the window too, and the unit tooltip shows the player's overall place across every installed Forever addon. Sharing stays on unless you turn it off, and the window's Share my progress box, `/agf share off` and the settings checkbox all switch it.

## [1.1.7] - 2026-11-07
- **The addon list now describes the guide as an adventure.** Its tooltip names zone stories, journeys you pick on the map and a route walked to each hand-in, instead of calling it a levelling guide.

## [1.1.6] - 2026-11-06
- **You appear once on leaderboards with a two-part name.** A Forever name like Hel Io no longer shows twice, once as you and once as a reported player with the same value.

## [1.1.5] - 2026-11-06
- **Targeting a quest giver no longer raises a Lua error.** The guide tried to star the NPC a step talks to whenever you targeted them, and the client refuses that call to addons even out of combat, so it played an error sound each time. The guide no longer tries; the arrows beside the nameplate and the target button under the tracker stay as they were.

## [1.1.4] - 2026-11-06
- **Story toasts no longer raise a Lua error.** Before the first story toast, the guide now loads the game's achievement window the way the game does before it shows its own achievement toast, so the toast's shield has the code it needs.

## [1.1.3] - 2026-11-06
- **The minimap button now looks like the LibDBIcon buttons of other addons.** It wears the same tracking border, round background and hover glow as the Questie, RXP and AtlasLoot buttons on the rim, with the guide's own icon on top.
- **The guide wears the game's own art.** Journey progress bars are the client's reputation and skills bar, the step rows are the Who list's rows, objectives that collect or use something wear the quest log's own objective mark, and the extra glow layers over step buttons, the current target and map rings are gone, so the guide looks like it came with the client.

## [1.1.2] - 2026-11-06
- **Arrows on both sides of the quest giver's nameplate.** A pair of arrows now bobs inward from either side of the nameplate, so the NPC to talk to stands out from any angle, and the right one leaves room for Field Guide's tier mark.
- **A looted quest item now finishes its stop.** When an objective's count reaches what the quest asks for, the stop's count follows it and the journey moves on to the turn-in, even if the game reports the count a beat before it marks the objective and quest complete.
- **Cleaning up a quest no longer trips a blocked action.** Choosing a grey or elsewhere quest from the carry card's cleanup menu opens it on the world map through the game's own map opener, so the client no longer raises ADDON_ACTION_BLOCKED.
- **The guide button moved to the minimap.** The Adventure Guide button no longer sits in the micro menu, where it widened the row past the experience bar. It now sits on the minimap rim: drag it around the rim to choose its place, press Alt-G or use `/agf`, and turn it off with the Minimap button checkbox in Settings > AddOns > Adventure Guide. If you had turned the old micro menu button off, the minimap button starts hidden too. Blizzard's own Adventure Guide button stays where the game puts it, since the guide no longer has a micro menu button to put in its place.
- **The kill marker is the game's own skull.** An objective step that is all kills wears the same skull the game puts over a high level target, the targeting frame's current art, instead of the old red-eyed texture. It is drawn at the client's own size beside the other marks.

## [1.1.1] - 2026-11-06
- **The quest giver arrow sits beside the nameplate.** The arrow drew a pale square behind it and hung over the nameplate's top, where the client puts its own quest and exclamation markers, so the two overlapped at every distance. It is now the bare arrow, anchored to the left of the health bar, clear of those markers.

## [1.1.0] - 2026-11-06
- **The tracker names the chapter you are on.** A story journey now shows one quiet line under its heading, such as Chapter 3 of 7: The Zhevra, so you can see where the chain stands and which quest it is on. The line moves on as you hand chapters in.
- **Clean up my log.** The journey for the quests you carry now always counts what you could hand in, what has gone grey and what you cannot finish here, and its tooltip lists every quest in each group. Right-click its card for the same list, then choose a grey or elsewhere quest to open it on the world map and select it in your quest log, where you can abandon it yourself. The guide never abandons anything for you.
- **Finishing a zone moves on to the next one.** When a zone journey ends after you hand in its last quest, the guide picks the next zone for your level and, if it was already walking you, starts the new route. A Route setting, on by default, turns this off so you can choose for yourself.
- **Quest givers are easier to spot.** While a step talks to a quest giver or turn-in NPC, a small arrow bounces over their nameplate and a target button under the tracker selects them and, when you play solo, stars them if they carry no mark of their own. Friendly nameplates need to be on; the tracker says so once. A Route setting hides the highlight.

## [1.0.24] - 2026-11-06
- **The daily data refresh works again, so the guide keeps up with new game builds.** QuestieDB renamed the files it publishes at v1.0.11, and the refresh stopped at the first one it could not find, so a new game build could pass without the bundled quest data moving with it. The refresh now finds the Forever file by name and pins that name beside its tag and checksum.

## [1.0.23] - 2026-11-06
- **The tracker column steps aside for EQ Objective Tracker.** EQ Objective Tracker hides the game's quest tracker and draws its own list in that same slot, so its quests and this addon's tracker section drew over each other and neither could be read. The section now asks EQOT where its list is through EQOT's public API and re-places itself below, above or beside it after every redraw, and reads EQOT's own frame the same way when that API is not there. Turn EQOT off and the column goes back where it was.

## [1.0.22] - 2026-11-05
- **Story levelling and quest routes: the guide now says what it is for.** The TOC title, README heading and store summary carry a subtitle, and the store copy leads with the two things the guide is for, zone story journeys read as chapters and Quests in your log emptying your log, before the route through the rest. The README and CurseForge galleries open on a chosen story journey.
- **The RestedXP line is true again.** Since 1.0.21 the tracker shows the game's own item and target buttons for the current step, so the copy no longer says RestedXP keeps its own item and target windows.

## [1.0.21] - 2026-11-05
- **RestedXP's step items and targets wear the game's own buttons.** While Adventure Guide steers a RestedXP guide, the tracker shows a native quest item button for each usable item of the current step, with its cooldown, count, range marker and key binding, and a button for each talk or kill target that selects it with one click; the current target shows its portrait and is marked. RestedXP's own item and target windows stay hidden until you stop, and any change waits for combat to end.

## [1.0.20] - 2026-11-05
- **Every step line reads like the game's tracker.** Quests in your log, zone journeys and town stops now colour quest names gold, NPCs by their side, items by quality, and zones, in the tracker, the guide, the overview and map pin tooltips. One shared renderer feeds them and RestedXP's own steps, so the styling lives in one place.

## [1.0.19] - 2026-11-05
- **Right-click the tracker header to attach, detach or lock it.** The section header in the quest tracker now opens a small menu with Attach to quest tracker and Lock the tracker, the same switches as in the settings, so moving the section no longer needs a trip to the options.

## [1.0.18] - 2026-11-05
- **Quests in your log leads until you pick another journey.** A new or returning character who has not chosen a journey now starts on Quests in your log, with its card first in the guide. RestedXP guides stay selectable cards, but only take over when you choose one; a guide RestedXP loads by itself no longer replaces the default route.
- **Quests in your log picks up quests on your way.** While your quest log has room, the card now offers a few quests whose giver, objectives and hand-in all sit on or near the route you are already running. It takes the smallest detours first, sizes the offers to the slots you have free, and stops after a handful, so a 40-quest log gains a few quests on the way instead of a second list. With no slot left, the card suggests nothing new.
- **Questie's first-run question no longer hides the game's quest areas.** Questie asks new players which objective marks to show, and its Questie and pfQuest answers turn off the game's blue quest areas. While that question is still unanswered, Adventure Guide answers it with Questie's own Blizzard option, so the areas stay on. If you already chose, the tracker says the quest areas are hidden, and one click turns them back on.
- **One card per RestedXP guide.** A guide RestedXP lists in two groups, such as a zone's speedrun and dungeon routes, no longer shows a second "Choose guide" card beside the one you are running.
- **A progress bar for RestedXP guides.** The guide's card shows a bar with the steps done, and the tracker shows "Step 95 of 188" with the tracker's own bar under the guide's title.
- **Questie's tracker steps aside for this one.** While the Adventure Guide section shows, Questie's own quest tracker is off, so your quests are not listed twice. Turn off "Turn off Questie's tracker" in Settings > AddOns > Adventure Guide Forever > Objective tracker to give Questie its tracker back.
- **The guide is ready sooner after you log in.** Building the quest list from QuestieDB now takes about half the time, so "Loading quest data..." clears twice as fast, and updating Adventure Guide Forever no longer throws away the saved list: only a new game build, a QuestieDB update or a change to how the list is made rebuilds it.
- **A RestedXP guide shows its step straight away.** While the quest list is still loading, the tracker shows the guide's current step instead of the loading line, and fills in its quests once the list is ready.
- **`/agf timing` says where the login went.** It prints when Questie was ready, whether the saved quest list was used or rebuilt (and why), how long that took and when the first route appeared, for a report about a slow login.
- **The quest list is read again when Questie reports ready late.** A list read before Questie finished starting is no longer saved or reused, so its corrections always reach the guide.
- **RestedXP steps complete again while Adventure Guide steers the guide.** RestedXP only finishes a step from its own guide window, which Adventure Guide keeps hidden, so turning in or accepting a quest left the step open and it had to be skipped by hand. The guide now gives RestedXP's own step checks the quest events it already sees, so its steps advance on their own while its window stays hidden.
- **A step skipped ahead stays skipped.** Skipping a step RestedXP had not reached only lasted until `/reload`, which brought the guide back to it. Adventure Guide keeps that skip on the character and passes the step over again, even when RestedXP starts on it after a reload.

## [1.0.17] - 2026-11-05

- **Shortest Path guides RestedXP steps again.** When RestedXP hid the step before the one it shows, the step the guide shows next was kept as a preview, so the tracker gave a walk time while nothing guided you there. A guide RestedXP loads late at login, while it imports purchased guides, also stays your chosen journey instead of being swapped for a zone.
- **The tracker says when your route is paused.** "Route paused. Click the title to resume." sits under the walk time, and a RestedXP step's walk names the NPC it is for, or its zone, instead of "Step 96".
- **A RestedXP guide tracks only its own quests.** While you follow one, the objective tracker lists just the quests its current and ongoing steps name, and the quests you tracked yourself come back when you stop. Turn it off with "Track only the RestedXP guide's quests".

## [1.0.16] - 2026-11-05

- **RestedXP steps read like the game's own tracker.** Enemies show red, friendly NPCs green, items in their quality colour and quest names gold, each line gets the matching quest, item, flight or inn icon, and the line you are working on stands out. Progress reads "3/7 Small Spider Leg" and long lines wrap in full instead of ending in "...".
- **The guide section shrinks in place instead of jumping beside the tracker.** The current step shows in full, ongoing steps take one line each and skip what the Quests section or the current step already shows, and when room runs out the rest fold into "+N more steps". The Walk to line is dropped while Shortest Path guides you there.
- **The quest area highlights again while following a RestedXP guide.** Standing in a step's quest area selects that quest, so the minimap draws its area, and Shortest Path now gets the quest and area for guide steps too.
- **The Adventure Guide micro-menu button stays inside the micro menu.** Blizzard's buttons slid aside past the menu's own edge, so the row ran over the action bar beside it. The menu now grows by the addon buttons, and the action bar and bags beside it move aside, as they do for Blizzard's own buttons.
- **Pressing the micro-menu button no longer logs an error.** Every press logged "attempt to concatenate field 'textureName'" in Blizzard's micro menu code.
- **One arrow on a RestedXP guide.** With Shortest Path Forever installed, RestedXP's own arrow stays hidden while Adventure Guide steers its guide, and Shortest Path's compass and arrow point at the current step instead, so you no longer see two arrows. Without Shortest Path, RestedXP's arrow is still the guide's arrow. Choosing RestedXP's own window brings its arrow back.
- **No more "You haven't seen" hints.** The guide no longer suggests unexplored areas of the zone you stand in. The hint for a new land Forever added at your level stays.

## [1.0.15] - 2026-11-05

- **The Forever addons settings page ends with a Ko-fi link.** If the addons help you, its Copy link button shows the address, ready to paste into your browser. Nothing is locked behind it, and it shows nowhere else.

## [1.0.14] - 2026-11-05

- **Long menus scroll instead of running off the screen.** The guide's choice and group menus, the skipped quests list, the loot and drops lists and the overview's skip menu show about twenty rows at a time and scroll the rest, so every entry stays reachable on any screen. The addon's own context menu caps its height and scrolls too. The shared settings page also drops a dropdown helper nothing called.

## [1.0.13] - 2026-11-05

- **Hover a step marker to see the step.** The numbered markers on the minimap now show a tooltip naming the step: its number, what to do there as the tracker words it ("Talk to Iverron", "Turn in Iverron's Antidote"), done lines greyed, and the quest. World map markers for a RestedXP guide step show the same lines instead of the bare step title. Clicking the minimap still pings it as before.

## [1.0.12] - 2026-11-05

- **The settings page opens without an error.** Its title asked the game for a font Forever does not have, which logged a Lua error each time the page was built; it now uses the font the game's own settings pages title with.
- **The Adventure Guide micro-menu button gets its own slot.** With Field Guide Forever also installed, the two buttons sat on the same spot, so one hid the other, and either covered the game's own button beside Game Menu or Collections. Each Forever button now has a slot of its own, and the game's buttons move aside to make room.

## [1.0.11] - 2026-11-05

- **RestedXP's arrow points the way again.** Choosing the guide for a RestedXP guide hid RestedXP's own direction arrow along with its windows, so only the game's small waypoint marker was left and the way to the step was easy to lose. The arrow now stays where you put it and points at the step the guide shows; it steps aside only while you have chosen another journey, and Shortest Path's own arrow gives way to it, so one arrow leads. With TomTom installed, its arrow still shows only for waypoints set in it.
- **Skip for now works on every RestedXP step.** Skipping a step still ahead in the guide did nothing, and a skip in combat was dropped. A step ahead is now passed over when the guide reaches it, as RestedXP does with its own skips, and a skip asked for in combat is made as soon as the fight ends.

## [1.0.10] - 2026-11-05

- **The objective tracker column stays still as you enter and leave combat.** All Objectives and your quests keep their place at the top, and the Forever sections always follow below them, so nothing swaps order, jumps or loses a line when a fight starts or ends.
- **"Story complete" uses the game's achievement toast.** Finishing a quest chain now shows the same toast the game shows for an achievement, in its usual place above the action bars, headed "Story complete" and naming the chain. Two show at once and the rest wait their turn; right-click one to dismiss it.
- **No more key binding warnings at login.** The game loads the Adventure Guide key binding file on its own, so the addon no longer lists it a second time, which logged five "Unrecognized XML" warnings every login.

## [1.0.9] - 2026-11-05

- **No more "C stack overflow" errors.** The micro-menu button hooked the game's micro-menu update again on every refresh, so each update ran one layer deeper until the game menu, the map and the micro buttons threw errors and the frame rate dropped. It now hooks once.
- **Bigger step markers on the minimap.** The numbered RestedXP step markers are a third larger, with larger numbers, so they read at a glance.

## [1.0.8] - 2026-11-04

- **Quest and zone data now name the 1.60.1.70790 build.** Quest geometry, zone art and the Forever-only quest diff are regenerated from the new Forever client build, and the README scenes are re-rendered from it. The regenerated values match the previous build, so no guide step changes.

## [1.0.7] - 2026-11-04

- **Quest rewards that beat what you wear are marked.** The quest giver's detail and reward window draw the game's own green upgrade arrow on a reward the game shows usable, that fits your class's armour type, that carries no primary stat your class never uses, and that has a higher item level than the weaker item it would replace. Weapons follow the game tutorial's own upgrade rules. Setting *Mark reward upgrades* (Interface, on by default); with Pawn loaded nothing is marked, and the README says so.

- **Quest rewards that beat your gear are marked.** When a quest giver offers rewards to choose from, the game's green upgrade arrow marks each one you can use that beats what you wear in that slot: your class's armour type, a main stat your class uses and a higher item level. Nothing is chosen for you, and with Pawn installed Pawn marks them instead.

## [1.0.6] - 2026-11-04

- **Data regenerated against the 1.60.1.70755 build.** The guide's zone data, route geometry, zone art and the Questie source pin are rebuilt from the new Forever client build. The regenerated values match the previous build, so the routes and pins you see do not move.

## [1.0.5] - 2026-11-04

- **Map pins stay clear of the gamepad map controls.** Route rings, quest givers and reveal pings use their own map layer, keeping zooming and navigation available. Pins hide during combat and return on the map currently shown.

## [1.0.4] - 2026-11-04

- **RestedXP’s item and target buttons stay available.** Following its guides here keeps its quest-item and targeting windows in their own positions, with their RestedXP settings. Thanks to Gnatz_0815 on CurseForge for the idea (#237).

## [1.0.3] - 2026-11-03

- **Shared reports keep distinct errors separate.** Errors with the same opening text keep their own counts, and BugGrabber entries already captured by the addon appear once.

- **Unfocusing a map pin stops its guidance.** The guide leaves your pin and new quest focus alone instead of treating an unfocused pin as a running route. Its own objective highlighting preserves navigation already running.

### For addon authors

- **Peer-stat readers can observe another addon without owning its sender.** The vendored Forever Core transport includes independent read-only subscriptions and the expanded bounded subject schemas (cjber/forever-core#49).

## [1.0.2] - 2026-11-03

- **A quest turn-in leaderboard for your guild and groups.** `/agf leaderboard` (or `/agf stats`) ranks the quest turn-ins Adventure Guide has seen your character make against the totals your guild and group members running the addon report. Their numbers are what they report, not verified, and someone who has not reported is shown as unknown. Your own row always shows. Sharing stays on by default; turn it off with `/agf share off` or in Settings > AddOns > Adventure Guide and nothing is sent or shown from others, while your own progress and history stay. Totals heard before this version carry over, and a choice to share nothing is kept.

- **Controls use the Forever asset set.** Buttons use the native gold-bordered family, and CI rejects legacy loose chrome in runtime UI and screenshot renderers.

### For addon authors

- **`API.Leaderboard(limit)`** (minor 4) returns the same ranked quest turn-ins as fresh tables (docs/api.md).

- **RestedXP's arrow goes when its windows do.** Choosing the guide used to leave RestedXP's own direction arrow on
  screen while its windows, item window and map lines were hidden, so two arrows pointed at the same step. The arrow
  now hides and comes back with the rest of them.

## [1.0.1] - 2026-11-03

- **The guide's game data is re-pinned to the 1.60.1.70753 build.** Nothing the guide sends you to changed with this build, so no quest, zone, pin or route moves: the data now carries the build you are running and the map cache revision that goes with it.

## [1.0.0] - 2026-11-02

- **The first stable release, ready for the WoW: Forever launch.** Adventure Guide Forever 1.0 works as 0.22.14 did: the guide, its routes, the map pins and the tracker are unchanged. The version number now marks the addon as ready for everyday play, and the chat line after the update says so in every shipped language.

## [0.22.14] - 2026-11-02

- **The report and issue windows read in every shipped language.** The twelve phrases behind `/agf report`, `/agf issue` and their window were still English in German, Spanish, Korean, Portuguese, Russian and both Chinese files; they are translated now, so nothing in either window falls back to English. `tools/typecheck.sh` runs the locale check with `--release` from now on, so an English line added without its translations fails the change that adds it.

## [0.22.13] - 2026-10-30

- **Quest, geometry, zone-art and Forever data re-pinned to client build 1.60.1.70707.** The quest, geometry, zone-art and Forever tables come from the newer build; regenerating against it produces no player-visible change, so the recorded build and every pinned value move together.

## [0.22.12] - 2026-10-28

- **Quest, geometry, zone-art and Forever data re-pinned to client build 1.60.1.70685.** The quest, geometry, zone-art and Forever tables come from the newer build; regenerating against it produces no player-visible change, so the recorded build and every pinned value move together.

## [0.22.11] - 2026-10-28

- **Quest, geometry, zone-art and Forever data re-pinned to client build 1.60.1.70658.** The generators now read and record the newer Forever build from wago.tools, so the guide's zones, town areas and routes stay keyed to the build the client ships. Regenerating against this build produces no change to the bundled rows, so nothing a player sees changes.

## [0.22.10] - 2026-10-27

- **Quest, geometry, zone-art and Forever data regenerated for client build 1.60.1.70630.** This build adds 14 flight
  points and 15 map areas to Forever, and the guide's zones, town areas and routes follow them. The data rides on
  QuestieDB v1.0.9 and Classic Era 1.15.9.70576, and QuestieDB v1.0.9 also corrects quest text the guide shows. The
  generators now read the newest Forever build from wago.tools' `wowf` product as well as `wow_classic_beta`: wago
  lists 1.60.1.70630 only under `wowf`, and the pin check had been reading only `wow_classic_beta`, so the daily
  refresh reported itself already current and skipped regeneration.

## [0.22.9] - 2026-10-26

- **The guide now ships the suite's dead-code gate, and an internal build hook nothing called is gone.**
  `tools/deadcode.py` scans the addon for namespace members no code reads, Lua files no TOC loads and media
  nothing references, and runs as its own CI job; adopting it removed `ns.Rebuilding()`, the leftover accessor
  the rebuild benchmark used to read. Nothing changes in game.

## [0.22.8] - 2026-10-26

- **The guide's search now runs on the same shared text matching as every other Forever addon.** It folds and ranks search text through Forever Core's one shared fold (`Core/Text.lua`, `ns.Text.Fold` and `ns.Text.Rank`) instead of its own copy, so an accented quest title is found the same way wherever you search in the suite. Nothing changes in game. Forever Core's settings-page chrome (`UI/SettingsPage.lua`) is vendored byte for byte for the shared-code drift gate; the guide keeps its own settings page.

## [0.22.7] - 2026-10-25

- **An Adventure Guide button now sits on the micro menu bar.** It opens the guide with a click or Alt-G, can take over Blizzard's own tome so the old
  button opens this guide, and follows the placement choice in the addon's settings.

## [0.22.6] - 2026-10-24

- The report keeps the same error details, now captured by Forever Core alongside the other shared report code.

## [0.22.5] - 2026-10-24

- **Report and issue text selects when focused.** Ctrl+C now copies the full report or issue link from either text box.

## [0.22.4] - 2026-10-24

- **The optimised route stays put when your log is nearly full.** A town's quest the log had no room for no longer holds back the visit to hand in that town's other quests, so the route no longer switches between two versions on every rebuild.

## [0.22.3] - 2026-10-23

- **The Forever addons link box selects its address without a Lua error.** Focusing the read-only box handed the client's own `isUserInput` flag to `HighlightText` as its start argument, so it raised *bad argument #2 to '?' (outside of expected range -2147483648 to 2147483647)* and left the address unselected. It now selects the whole address the way the game asks, from the shared link box the Forever addons all carry (#269).

## [0.22.2] - 2026-10-23

- **Report a bug or request a feature from the game.** `/agf issue` (also `/agf bug` and `/agf feature`) opens a composer: write what went wrong, pick Bug or Feature request, and the window hands you a ready-made GitHub issue link, selected so Ctrl+C and a paste opens the new issue with your words and the addon's system report already filled in. Copy report still puts the same text in your hands for Discord.

## [0.22.1] - 2026-10-23

- **The objective tracker hands itself back cleanly in Edit Mode.** Entering Edit Mode now releases the native objective frame anchor and detaches the guide column before Blizzard moves the tracker, and leaving Edit Mode puts the column back. Previously the two fought over the anchor and the tracker could end up clamped in the wrong place.

## [0.22.0] - 2026-10-22

- **Quest activity totals record correctly and can be shared.** The sharing setting now appears, and quest turn-ins are recorded for your character.

### For addon authors

- **Addon authors can read local quest activity totals.** Version 1 minor 3 of the API reports turn-ins observed for this character, with an aggregate row and per-quest rows for personal journals and milestones. These SavedVariables stay local; the addon does not broadcast them or call them realm-first records.

## [0.21.5] - 2026-10-22

- **A quest item in your bags clicks normally while the tracker is loaded.** The guide's tracker sections used to be handed to the game's own tracker manager, which marked the bag item click path insecure, and a click on an item in your bags could be turned into a blocked action while the Forever column was up. Each addon now parents its own sections and never calls the native manager, so the click path stays secure. Already released in SkillUp Forever 0.18.12 and Shortest Path Forever 1.21.10.

## [0.21.4] - 2026-10-21

- **The guide spends less time loading your character.** Its saved Questie catalogue used to repeat the same field names in every quest, town and NPC record; it now stores those names once and uses compact numeric keys, rebuilding the expanded tables after loading. Existing saves are rebuilt once. Thanks to jechten, Jechten and Naburiel for the reports on CurseForge and GitHub issue #166.

## [0.21.3] - 2026-10-21

- **The game's All Objectives header stays in its own frame.** The guide's tracker column used to lift Blizzard's *All Objectives* header out of the objective tracker and hang it above the Forever rows; the game re-anchors it on every tracker update, so the two fought and left a stranded header with a blank band under it. Nothing of ours touches that header any more - no re-anchor, no show or hide, no reserved gap - so the column starts cleanly under the header and stays there through refreshes. Already released in Shortest Path Forever 1.21.8.

## [0.21.2] - 2026-10-21

- **The tracker no longer errors out when another Forever addon adds its own section.** With SkillUp Forever loaded, the two addons' tracker sections are sorted together, and a section that carries no ordering of its own was compared against ones that do, so the layout pass died with `attempt to compare nil with number` on every refresh. Sections that carry an order keep it, sections without one follow them in the order they were added, and the column draws every time. Found in the shared tracker host, reported against Shortest Path Forever by Torpdotorgx on CurseForge.

## [0.21.1] - 2026-10-21

- **Sections that grow in combat no longer get cut off.** While you were in combat, a section that gained lines, such as a new quest objective or a scenario step, was drawn inside the height the column had before it grew, so the new lines stayed clipped until the fight ended. The column now measures the taller content and keeps that height for the rest of the fight, and a collapsed native tracker header no longer leaves a blank gap at the top of the column.

## [0.21.0] - 2026-10-20

- **Lock the tracker where you put it.** Detach the Forever column, drag it where you want it, then tick *Settings*, *Objective tracker*, *Lock the tracker*: the grip stops moving the column and hovering it says the tracker is locked instead of offering to move it. It is off by default, it only ever suppresses our own drag handler, so turning it on or off in combat cannot taint or move anything, and an existing character's settings gain the switch without losing their place. Thanks to Alex21xx for the request.

## [0.20.2] - 2026-10-20

- **A RestedXP guide no longer breaks the route.** With the RestedXP guide loaded, the guide's own card had no overview header to sit under, so every rebuild failed with *guide has no overview header* and the guide stopped keeping up with your progress. That card now sits under Continue with the rest of your route, and a card of a kind the guide does not know falls back there rather than taking the rebuild down with it. Thanks to CodeHoax for the report and the error text.

## [0.20.1] - 2026-10-20

- **Questie's quest tracker can be moved again.** With a Forever section in the tracker, Questie's quest list and the game's own quest tracker could no longer be dragged, and could vanish. A frame of ours sat between UIParent and Questie's list, and Questie's own drag code reads the list's corners and then clears its points mid-gesture, so a layout pass of ours landing in that window left it nothing to read. Nothing of ours is anchored to the list any more: it is watched through its own show, hide, drag-stop and size calls, the column holds its place while you drag or resize it, and it reflows once when you let go. Thanks to procque and Fareed on CurseForge, and to the Questie team for the report that named the cause in Questie/Questie#8076.

## [0.20.0] - 2026-10-20

- **Objectives send you to the main camp of normal mobs.** When an objective's mobs or drops can be found in more than one place, the guide now sends you to the biggest camp rather than a lone spawn or a small cluster nearby, with the marker in the middle of the camp. It passes over a camp of elites for one of normal mobs on the same map, even if those are a few levels higher, and keeps the elites only when there's nothing else. "Next spot" moves between separate camps. Thanks to Polestar for the idea.

## [0.19.0] - 2026-10-20

- **Quest items that run out go first.** Some quest items vanish from your bags after a while, like the Rendered Spores Apothecary Zamah wants in Thunder Bluff within 45 minutes. While you carry one, the guide puts that quest's hand-in (or its objectives, if it isn't done yet) at the top of the route and says *before Rendered Spores runs out*. Thanks to Polestar for the idea.

## [0.18.1] - 2026-10-19

- **Steps say when you'll want a group.** A step's tooltip and its lines in the objective tracker now say why it needs company: *Dungeon:* or *Raid:* with the instance's name, *Group of 3* when your quest log suggests a group size, or *Elite: group advised* for other elite quests. The group icon on the step stays as it was. The idea came from Polestar.
- **A warning before a quest closes another.** Some quests shut others off for good once you take them. When a giver offers one, the guide now says in chat which quests you'd lose, before you click Accept, once per quest. Turn off *Warn before a quest closes another* in Route settings if you'd rather not hear it. If Polestar's own warning is on, the guide leaves it to Polestar. The idea came from Polestar.

## [0.18.0] - 2026-10-18

- **Plays better in a party.** When you're grouped, quests someone in your party also has count as a little nearer, so the route leans towards what you can do together without locking you into an order, and a pickup a party member already has says *someone in your party has it* so you can ask for a share. Party members running Adventure Guide tell each other which quests they have through a hidden addon message, at most once every 15 seconds and never in combat. It's on by default; turn off *Favour quests your party has* in Route settings to stop it. The idea came from Polestar.

## [0.17.1] - 2026-10-17

- **The tracker sections now move clear of Questie's quest list.** With Questie's tracker on, its list was drawn over the Forever sections. They now sit below Questie's list, or above or beside it when there isn't room, and follow it when it moves, grows or hides; your quest tracker keeps its own place. Thanks to deathmvp1 for the report and berserkerlxl for finding the cause.

## [0.17.0] - 2026-10-17

- **Steps aside while Polestar is guiding.** If you have Polestar installed and one of its guides running, Adventure Guide no longer starts its own route or draws map marks over it. The tracker says *Polestar is guiding you*; click that line, or Go on a journey, to take over again. Turn off *Step aside while Polestar is guiding* in Route settings to keep both running.

## [0.16.1] - 2026-10-17

- **Data checked against Forever 1.60.1.70450.** The bundled maps, zones and quest data are unchanged apart from the build they name, so the quest catalogue is rebuilt once at your next login.

## [0.16.0] - 2026-10-16

- **In your language.** The guide is now in German, French, Spanish (Spain and Latin America), Brazilian Portuguese, Russian, Korean and Chinese (simplified and traditional), using the game's own words for the quest log, quest givers, flight paths and the objective tracker. It's machine translated, and corrections are welcome through the translation issue form. Quest, NPC and place names come from the game or QuestieDB as before, and a few town names from the guide's own data stay in English.

## [0.15.0] - 2026-10-16

- **A Forever addons page in the settings.** Settings > AddOns > Adventure Guide has a new *Forever addons* page. It lists my five Forever addons and, for each of the others, says whether it's on, turned off or not installed, with a *Copy link* button that shows its address to copy. Its *Suggest my other Forever addons* box replaces *Suggest companion addons*; if you had that turned off, it stays off.

- **Suggestions for my other addons are quieter.** They are grey now and show only for an addon you don't have, where it would help: a route step for Shortest Path Forever, a trainer for your next profession rank for SkillUp Forever, which plans the cheapest route there, and a dungeon card with no known entrance for Tweaks Forever. Each one's menu offers the address, with *Don't suggest this again* (never in combat). While suggestions are on, a dungeon card still says to enable Tweaks Forever when it's installed but turned off; with them off, no suggestion shows anywhere.

- **The README credits the people and addons behind Adventure Guide Forever.** The players who reported bugs or asked for features, and Polestar, which inspired some features, are named, and THIRD_PARTY.md has the full list.

### For addon authors

- **`AdventureGuideForever.API.Suggestions(limit)` and `API.StartSuggestion(id)`** let another addon list the guide's cards (up to five, in the panel's order, as `{id, title, level, kind, map, x, y}`) and start one as the guide's own Start does. `API.minor` is 2; `version` stays 1. See docs/api.md.

## [0.14.1] - 2026-10-16

- **"Next spot" moves between an objective's camps.** When a step's objective can be done at more than one camp on the map, right-click the step and choose "Next spot" to go to the nearest camp you haven't passed over, including from a camp someone has just cleared. Before, it only moved between the different objectives of one step, so a quest with a single kill or collect objective never offered it. Standing at any of the camps of the step you're on now counts as being in its area. A step that groups objectives done in different places still moves between those places.

## [0.14.0] - 2026-10-16

- **Objectives send you to mobs nearer your level.** When an objective can be done in more than one place and the first place's mobs are 3 or more levels above you, the guide sends you to the next place on the same map whose mobs aren't. If there's no such place, it keeps the first.

- **"Next spot" works while you're standing in the area.** When a step covers objectives in more than one spot nearby, right-click it where you stand and choose "Next spot": the arrow leads you to the nearest spot you haven't passed over, and the area is yours again once you get there. Walk back to a spot you passed over and the arrow leads on again. After the last spot it goes round again.

- **The quest tracker goes back to its own place when the guide has nothing to show in it.** With nothing in the Forever section, or All Objectives collapsed, the quest tracker returns to where Edit Mode (or your UI addon) put it, and you can move it again. Before, it could stay stuck mid-screen or over the minimap.

- **The guide's tracker section stays current in combat.** Collapsing All Objectives mid-fight hides it straight away, and its steps keep updating until combat ends.

- **Data checked against Forever 1.60.1.70425.** The patch adds two areas, Hyjal Crater and Sunken Hollow, and nothing else in the bundled data changed. The quest catalogue is rebuilt once at your next login.

## [0.13.0] - 2026-10-16

- **The guide learns when a quest giver doesn't have a quest.** If the guide sends you to pick up a quest and the NPC's quest list doesn't include it (Forever removed or changed some quests), the guide says so in chat, drops it from the route, and its search explains "The giver didn't offer it". It tries again after your next level-up, or after a hand-in that could open the quest up.

- **"Next spot" for objectives with more than one camp.** Right-click an objective step that has more than one place to do it, and "Next spot" moves the arrow to the nearest place you haven't passed over yet. It isn't offered while you're standing in the area, and it forgets the places you passed over when you /reload.

- **Start a locked quest's chain from the search.** When a quest you search for is locked behind others, its tooltip now names the earliest quest in its chain that you can take now, and a shift-click adds that quest to your route.

- **The guide's quest search puts the best match first.** It used to list every title containing what you typed in alphabetical order and stop at ten, so the quest you meant could be cut off. Now an exact title comes first, then titles that start with your words, then titles with a word starting that way, then the rest; within those, quests you can take now come first, then those that best suit your level. You can type the words in any order, and "dun garok" finds "Dûn Garok".

- **`/agf report` gives you something to paste into a bug report.** It opens a small window with the text already selected: your addon and game versions, your character, the stop the guide is showing and why, the quest data version, your other addons, and the last few errors the guide caught this session. Press Ctrl+C and paste it. It fits in one message, and you don't need a /reload or a saved-variables file.

- **`/agf where` for reporting a wrong stop.** It shows the stop the guide is on, with its quest IDs and why it was chosen, ready to copy. The GitHub issue page now has a "Wrong stop" form that asks for it, plus a form for pasting a translation, and the README says how to help without writing code.

- **The guide follows Shortest Path the moment its journey changes.** With a Shortest Path new enough to announce its changes, the guide hears straight away when a journey ends, moves on or is replaced, instead of waiting for the game's waypoint events. Older Shortest Path versions work as before.

- **The arrow stops flipping between two quest givers standing near each other.** In a town visit the arrow always pointed at whichever giver was nearest, so walking between two of them could swap the Shortest Path waypoint back and forth. It now stays on the giver it's pointing at until another one is about 35 yards closer, or you've finished with the first.

- **Suggestions right after a level-up use your new level.** The game can briefly report your old level after the level-up, and the guide sometimes rebuilt in that gap, so the new suggestions were a level behind until something else changed. It now goes by the level the level-up itself reported.

- **Quests with two kill or two collect objectives keep the right one on the route.** When the quest log listed them in a different order from the quest data (The Guns of Northwatch, for one), the guide paired them up by position. Kill Smythe first and his area stayed on the route while Fairmount's dropped off. It now matches each objective by the NPC or item it names, and only uses position when there's no name to go on.

- **Hovering an NPC in combat or an instance can no longer raise an error.** The "Adventure guide" line on a unit's tooltip read the unit's ID straight away, but the game can keep that ID hidden from addons. The guide now checks first and quietly leaves its line out when it can't read the ID, and it leaves protected tooltips alone.

- **Killing and looting for a quest costs less.** Every kill or quest item used to re-plan the whole route, even when all that changed was a count like 3/10. Now a count-only change just updates the numbers, and the full re-plan waits for something that matters: an objective finishing, a quest completing, or a quest added or dropped.

### For addon authors

- **`AdventureGuideForever.API.Subscribe(callback)`** calls back the frame after the current stop or the followed journey changes, once per burst, with `{stop = true, journey = true}` as they apply. `API.minor` is 1; `version` stays 1. See docs/api.md.

## [0.12.2] - 2026-10-15

- **Finished quests catch up without a /reload.** The guide read your finished quests once per session and then only counted the ones you handed in, so a quest the game closed some other way (a breadcrumb or the other branch of a chain) stayed on the route until you reloaded. It now reads them again after each hand-in and at every loading screen, and if the game has no answer at login it keeps asking instead of staying on "Loading".

- **Your quests stay below the Forever tracker with EllesmereUI and other UI suites.** When the game, Edit Mode or a UI addon put the quest tracker back in its saved spot, the Forever sections waited for the next quest event to restack, so your quests sat over them until then. The column now follows the quest tracker as soon as it moves, still without touching the game's own tracker code.

- **A detached tracker with nothing to show leaves the screen.** Its "Forever tracker" title hides with the empty column and comes back, where you left it, as soon as a section has something to show.

- **Less work while looting and on the map.** Picking up coins no longer asks for your trainable spells once per coin, and refreshing the world map's quest-giver pins reuses the quest log the route was planned from.

- **Data checked against Forever 1.60.1.70374.** The bundled maps, zones and quest data are unchanged apart from the build they name, so the quest catalogue is rebuilt once at your next login.

## [0.12.1] - 2026-10-13

- **Tracker stays put when Edit Mode places it by its centre or bottom.** Attaching to the quest tracker no longer pushes it down the screen when it has been moved away from the default top-anchored spot.

- **How the Forever addons work together.** The README and store page list each of the other Forever addons and what it adds when installed alongside this one.

- **Current Forever client data.** The guide is built against Forever build 1.60.1.70338 and rebuilds its quest catalogue for QuestieDB 1.0.6, which adds the new Deadmines and Scarlet Monastery quests.

## [0.12.0] - 2026-10-09

- **Resume RestedXP from Shortest Path.** Its Resume guide action returns to the active RestedXP journey through Adventure Guide when integrated navigation is enabled.

- **Keep Blizzard's tracker methods intact.** The shared Forever tracker responds to objective and player events without wrapping native layout methods.

- **Keep route updates smooth during quest-log changes.** A queued route rebuild now stays frame-sliced while the tracker refreshes, so the current route remains visible until the new one is ready.

- **Current quest and map data.** The guide includes the latest Forever client data for newly added quests and map areas.

## [0.11.1] - 2026-10-08

- **Quest text stays on screen when the Forever tracker is smaller.** The native quest column and its header keep their full width at the edge of the screen.

- **Shorter addon descriptions.** The README and store pages explain the features directly and keep the author and licence credits.

- **Shared tracker scaling.** Adventure Guide follows the tracker scale selected in Shortest Path Forever.

## [0.11.0] - 2026-10-07

- **Choose where to display RestedXP guides.** A one-time prompt explains which windows and markers Adventure Guide replaces. Keep RestedXP or use Adventure Guide, and change the choice later in AddOns settings.

- **Quest objectives stay below the Forever tracker after reload.** The shared tracker no longer resizes Blizzard's quest container, which could move it over the addon sections.

- **Compact step menus.** Step actions use small menu rows instead of a column of red buttons. Nearby map stops share stacked rings on the world map and minimap.

- **RestedXP guides in the Adventure tab.** Read guide instructions and objectives in the map sidebar and tracker, select guides and control their steps. RestedXP handles progression while Shortest Path Forever handles travel. The guide shares existing journey cards, steps and map pins with Adventure Guide recommendations. The map previews ten steps with grouped markers, while the quest tracker shows the current step, the next step and ongoing objectives.

## [0.10.2] - 2026-10-07

- **Data checked against Forever 1.60.1.70245.** The bundled game data is unchanged.
- **Data updates keep the saved catalogue in sync.** The refresh workflow updates its revision and checks it before opening a pull request.

## [0.10.1] - 2026-10-06

- **Shared quest stops show all their work.** Nearby objectives share a visit with each quest's current progress shown beneath it in the tracker and map tooltip. Counts update during combat, completed work drops out, and quests placed by the client stay in the visit. Objectives on different maps remain separate.

## [0.10.0] - 2026-10-06

- **Bosses and loot on the map.** Right-click a dungeon card to browse AtlasLoot bosses and their drops with native item tooltips.

- **Useful dungeon order.** Level suitability comes first, then quests in your log and travel to the first stop. Recently unlocked quests no longer push high-level dungeons ahead.

- **Journeys keep their full route.** Time-limit controls and estimated session budgets are removed. Saved time limits no longer hide quest steps.

- **One map guide.** The standalone window and its key binding are removed. Continue shows two choices and other sections one until expanded. Quests in your log includes the current story and is the default suggestion.
- **Steady quest-log routes.** Accepting another quest keeps the current first stop while adding the new work to your route.
- **Quicker reloads.** Reuse the Questie catalogue when addon source and data are unchanged.
- **Dungeon information stays with the quest route.** Dungeon journeys include available prerequisite chains. Automatic interior maps live in Tweaks Forever.

- **Readable map badges.** Quest marks return to their original size. Kill objectives use the native skull instead of the long attack cursor.

- **Choose your quest difficulty.** A level slider defaults to quests no more than two levels above yours, avoiding orange and red recommendations. Accepted quests stay visible.
- **Keep preparing for your dungeon.** Accepting its quests no longer removes the dungeon journey. It includes available preparation quests and uses a known entrance when an accepted objective has no location.

- **More useful choices.** Suitable dungeons appear together, including Deadmines and Wailing Caverns. A quest visit in a zone above your level follows normal questing zones and explains the level range.
- **Smoother rebuilds.** Route planning checks its frame budget between adventure cards and presents only the finished result. The cold QuestieDB catalogue also uses shorter slices; completed routes remain atomic.
- **Three guide pages.** Journeys holds your adventure and useful suggestions, Activities groups dungeon, profession and PvP browsing, and Progress shows completion. Old page selections carry across.
- **Stories worth finishing.** A proven final story hand-in shows a named completion popup once per character, including with the tracker hidden.
- **A clearer story tracker.** Your chosen journey is the section heading, with action icons for the current stop and up to two upcoming stops. The preview follows your current route position, and a ready hand-in no longer repeats its status beneath the action.
- **Class spell training is optional.** Spell reminders and automatic trainer visits are off by default. Enable them in the Route settings when you want them; talent and profession hints keep working independently.
- **Useful suggestions beside your journey.** Journeys brings your adventure, training and profession hints together. See why each suggestion fits, start its route or browse other things you can do. Browsing leaves your current journey intact.
- **Training hints follow you around town.** Moving between city districts refreshes the trainer and profession hints without rebuilding your quest route. A hint dismissed or moved since it was drawn cannot start navigation to its old destination.
- **Game data for Forever build 1.60.1.70235, tested against QuestieDB 1.0.5.** The new QuestieDB lists Forever's added quests in Westfall, Moonglade's Great Cat Spirit and more, and when your quest log is full a route that leaves out a town's quest no longer drops the walk back to hand in the rest.

## [0.9.0] - 2026-10-05

- **Quest progress stays in step with Shortest Path.** An objective count changing at the current stop refreshes the journey's text, without sending you back to an earlier stop.

- **See what to do next.** The guide leads with your next task and its reason, offers a Start action, and keeps other adventures underneath.

- **An objective area shared by several quests shows the game's own quest area.** Shortest Path Forever now draws the client's quest area on the map for a stop, and the guide names every quest an area covers, not only an area with a single quest, so a merged area gets the same outline and the same arrival check.
- **Every header of the guide's overview fits the panel, and a group turns pages.** With a few zones open to you the list ran off the bottom of the map panel, and Dungeons and Battlegrounds sat below the fold. Each group now shows as many cards as the panel has room for and its header carries the spellbook's page arrows for the rest, so Continue, Zones, Dungeons and Battlegrounds are all in sight at once.
- **A card says what level its place is.** A zone or dungeon card shows its level range at the right of its title, and a battleground the level it opens at, in the colour the game gives a quest of that level: yellow suits you, green is easy, orange is a stretch.
- **Icons keep their shape.** A note above the cards, a step's badge and a profession's icon could show a cropped corner of their picture after the same slot had drawn a different kind of icon, and a few rings and marks were a pixel off square. Every icon is now drawn at its own shape, and the overview's spacing is even: a card's icon sits centred, and each group has room above its header.
- **Following a zone's story no longer breaks the panel for some characters.** On a character whose race the quest data has no entry for, choosing a zone story raised an error on every refresh and left the panel half drawn. The story's quest list treats that character like any other.
- **The group holding the card you follow has no fold button.** That group always stays open so its card is never lost; its header used to show a button that did nothing but quietly save a fold for later.

## [0.8.0] - 2026-10-05

- **A ready hand-in beside you comes first, and a broad objective area counts as reached.** Standing in the Valley of Trials with Simple Parchment ready and Frang a few steps away, the guide still headed for an objective hundreds of yards off, and it walked you to the middle of an area you were already standing in. A ready hand-in or a pickup within a short walk now leads over a farther step, and an objective area counts the ground between its objectives as reached: the tracker says you are in the area, with no walking leg.
- **A dungeon's interior map opens from its entrance, with the game's own floor selector.** A dungeon the guide offers is pinned at its entrance on the world map, and clicking the pin opens that instance's interior without going there first; a dungeon's Maps control in the guide opens the same view. An instance with several Atlas maps chooses its wings and floors from the game's own dropdown, which returns to the floor you last looked at for the rest of the session. Both are absent without Atlas and its Classic module, and the guide shows its usual empty state instead of erroring.
- **Inside a quest's area, the guide shows the area instead of pointing at it.** While you work inside the objective area of the step the guide is on, the world map shows the area's outline in yellow, the minimap turns the game's own quest area gold, and the ring and the dots leading to its middle are gone, because they only told you to go where you already are. Stepping out brings them back.
- **Lower-level work comes first.** A zone and the quests inside a stop rank by one level preference: work at your level or one or two below is best, each level above costs twice its distance, and each level further below costs one, so a zone you have just outgrown, such as Darkshore at 21, stays on offer instead of being buried by the higher zones, and a starting zone kept afloat by one near-level quest does not outrank a zone that fits.
- **A stop is the named place it stands in.** Quest givers are grouped into one stop when they stand in the same named area of the map, the areas the world map reveals as you explore, and the stop takes that area's name in your game's language: Goldshire, Razor Hill, Maestra's Post. A whole city is one stop, so its inn and trainers count as here anywhere inside it.
- **Quest data is ready as soon as you log in.** The guide composed the whole QuestieDB catalogue, some 4,000 quests and their givers, at every login and `/reload`, and the tracker showed "Loading quest data..." for a few seconds while it did. It now keeps that catalogue in the character's saved data and reuses it while QuestieDB, the game build, the language and the character are unchanged, rebuilding only when one of them moves. The saved catalogue is taken up at once, so the route is on the tracker from the start instead of after Questie is ready.
- **Long lines in the guide's menus and on a walk are no longer cut short.** A menu widens to its longest entry, and a line too long for the screen still shows its whole text in a tooltip. A walk inside the zone you are already in names the stop you are heading for instead of the zone under your feet.
- **The tracker reads in game order.** The game's All Objectives header leads the shared column, the Forever sections follow it, and your quests stay below them. In combat the game keeps its quest list in its own slot, so the header and quests stay together and the Forever sections sit directly below them, keeping the tracker to one column.
- **A step's badge says what the work is.** An objective step wears the sword for something to kill, the bag for something to collect and the gear for something to use, in place of the plain yellow dot; a step that mixes them keeps the dot.
- **A town stop is named by its town in Shortest Path Forever.** The journey list read "Journey to Visit Stormwind City: Pick up 3" and "Walk to Visit Stormwind City: Pick up 3"; it now reads "Journey to Stormwind City" and "Walk to Stormwind City".
- **The route's next stop stands out on the map.** Its numbered ring is lit the way the game lights the quest it tracks, and the later stops keep the plain ring.
- **The overview groups its cards under quest log headers.** The long list of journey cards is now grouped under collapsible headers like the quest log's own: Continue, Zones for your level, Dungeons and Battlegrounds. A group with no card draws no header, each header remembers whether you left it open, and the group holding the route the guide follows stays open.

- **The class trainer line names a trainer of your side.** For a class and race pairing Forever adds, such as an Alliance shaman, the line could point at the other side's trainer, for example one in Stonard. A trainer who serves only the other side is no longer offered.
- **A quest the route cannot finish is no longer handed in early.** When the quest data placed only some of a quest's objectives, the route could still return to hand it in, so a town said "2 to hand in" with only one ready. A quest like that now waits with your log until it is really done, and the next build offers its turn-in.
- **The tracker comes back after Edit Mode is put away.** Opening a settings or keybind panel from Edit Mode hid the guide's tracker column and left it hidden until a reload. It now returns as soon as the Edit Mode panel goes away.
- **An objective the game does not count no longer shows a bare 0.** For an objective kind the quest log gives no count for, the tooltip showed a line like "2/0". It now uses the guide's own count for that objective, and shows no count at all when the data has none either.
- **Quest data loads sooner after a login or a reload.** The build read a quest giver's place from QuestieDB, then asked again which side it serves and whether it keeps an inn; it now reads each one once and lets the objective pass share the spawns it already has.
- **A plain quest giver is no longer called a class trainer.** When the bundled trainer list did not name the giver of a class quest, the quest's class was stamped on it, so the calling card said "Your class trainer has a task" for someone like Harry Burlguard or Islen Waterseer. A giver counts as a trainer only when QuestieDB's own NPC flags mark it as one.
- **A chain with one prerequisite now shows its total.** QuestieDB files a lone prerequisite as one of several alternatives, so a chain containing one was shown as a chapter with no total. A single alternative now reads as the one quest it requires, so those chains show "Chapter 2 of 8" instead of a bare chapter.
- **The guide no longer offers quests your character cannot take.** A quest gated behind a profession rank or a reputation standing is read from QuestieDB with its requirement, so a route no longer sends you to a pickup the game would refuse.
- **The guide works for the Skyborne.** A Skyborne character got an "integer overflow" error whenever the guide planned or the map opened, and the guide stayed on "Loading quest data". Their race is now read the way QuestieDB records it, and their side's quests are theirs.
- **The guide's map data matches the current game build.** The maps, flight masters and Forever's own lands the guide carries are read from client build 1.60.1.70205. The Stormwind flight master sits where the game now has it, and the guide no longer plans steps on the Alterac Valley battleground map, which the game no longer lists as a zone.
- **A route settles the first time it is drawn.** With a nearly full quest log, a route could put a hand-in last, then move it up to second a moment later with nothing changed. The order you first see is now the one it keeps.
- **Bosses and loot move to Adventure Guide for Classic.** The Dungeons tab no longer lists bosses, their abilities or loot, and no longer wears the Encounter Journal's art. It keeps the instance list, each dungeon's quests with their detail and pre-quest chains, Prep, Plan to run, Go to entrance and the Atlas interior maps with their floor selector, in the window's own look. Where those pages were, one Bosses and loot control opens Adventure Guide for Classic, the recommended companion for a dungeon's bosses and loot, and stays disabled with a hint naming that addon when it is not installed or enabled.
- **The story finishes the zone it is in.** While the zone the story led with still has work, the guide keeps leading with it instead of swapping to the zone the ranking likes a little better that level, and it does not go straight back to a zone it just left. The choice survives a reload, so the lead no longer flips back and forth between two zones.
- **Every list in the window scrolls like the game's own.** The dungeon catalogue, its quests and the other lists were drawn with a hand-rolled scroll frame that hid rows by hand; they now use the client's own scroll box and thin minimal scrollbar, so a row is made only while it is on screen and the list reads like the Encounter Journal. Headings, row names and the featured titles take the Journal's own fonts and colours, and a page the client has no art for shows a plain dark tile instead of a question mark.

## [0.7.1] - 2026-10-04

- **A boss's level no longer runs into its loot.** In a dungeon's Loot view, the level under each boss's name was drawn over the first item beneath it. The boss heading is now tall enough for both lines, and the Bosses view still jumps to the right place in the list.
- **View loot opens at the boss you picked.** From the Bosses view, *View loot* on a boss far down the list stopped short and showed an earlier boss's items. It now opens the Loot view at that boss's heading.

## [0.7.0] - 2026-10-03

- **Quest data loads sooner after login and a reload.** While "Loading quest data..." was up, the guide asked QuestieDB where the same creature or object is found once for every quest that needs it, tens of thousands of times in all. It now asks once for each, under a third of the reading, so the journeys and the tracker fill in sooner.
- **A detached tracker keeps clear of your quests.** With Attach to quest tracker off, the Forever column could open on top of the quest list. Until you drag it, it now sits beside the quest tracker, level with its top; once dragged, it stays where you put it.
- **A journey card follows your own order.** After you reordered a journey's stops, its card kept naming the stop that used to come first, such as "Turn in: The Adventurer and 1 more stop". The card now names the stop your order starts with.
- **A dungeon's entrance reads the same from the first moment.** The Dungeons tab showed one entrance position, then a slightly different one a moment later once the dungeon's details had loaded. It now shows the QuestieDB position straight away, and a dungeon journey's card and its Go to entrance button use that same position. Tweaks Forever still supplies an entrance QuestieDB does not list.
- **The Bosses view says when AtlasLoot is installed but not running.** With AtlasLoot in the AddOns folder but turned off or marked out of date, an empty Bosses view asked you to install it. It now asks you to enable or update it, and says so plainly when AtlasLoot is running and lists no encounters for that dungeon.
- **Bosses appear when AtlasLoot loads late.** If the Dungeons tab was opened during a fight, or before AtlasLoot had loaded, the Bosses and Loot views stayed without AtlasLoot's encounters until the next reload. They now fill in as soon as the fight ends or AtlasLoot loads.
- **Towns, trainers and innkeepers follow the installed QuestieDB.** Where a quest giver's town is, where a trainer, battlemaster or innkeeper stands and which side each serves used to come from a list packed with the guide and made for Classic Era. They are now read from QuestieDB, so places that exist only in Forever count as towns and its trainers and inns are found where they stand in this game.
- **A mount seller is no longer taken for an innkeeper.** Eight mount sellers, such as Katie Hunter in Eastvale, and one other character were listed as innkeepers, so the hearthstone hint could send you to one of them to set your home. Only real innkeepers are used now.

## [0.6.8] - 2026-10-03

- **A stuck Questie no longer holds the guide.** If Questie loaded but never finished starting on a character, the guide sat on "Loading quest data..." for the whole session, with an empty tracker and empty journeys. After a minute it now reads the quest data on its own, so quests in your log are guided again. New pickups are recommended once Questie is running.
- **Dungeon quests in a dungeon's side areas count as its quests.** A quest that Questie files under one of a dungeon's other area names was treated as an ordinary zone quest, so it was missing from that dungeon's journey and quest list. It is now filed under the dungeon, like the enemies of the same area.
- **Dungeon loot no longer shows a slot code.** In the Dungeons tab, a drop that cannot be equipped, such as an item that starts a quest, showed the game's internal text INVTYPE_NON_EQUIP_IGNORE in its details. That text is now left out.

## [0.6.7] - 2026-10-03

- **Dungeons show their real level range.** The Dungeons tab showed some dungeons as a single level written twice, such as Level 13-13, because the game answers with one level for them. It now shows the dungeon's recommended range, such as Level 13-18 for Ragefire Chasm.

## [0.6.6] - 2026-10-02

- **The tracker fills in seconds, not most of a minute.** After logging in or reloading, the guide read the quest catalogue so gently that the tracker sat on "Loading quest data..." for 40 seconds or more. It now takes a few seconds.
- **Opening the map from the guide no longer breaks it in combat.** After the guide opened the world map or turned it to another zone, opening the map in a fight could raise a blocked-action warning and lose its quest markers until a reload. The guide now asks the game to open the map itself. With the quest list collapsed or the map maximized, the guide opens in its own window. Show quest and a click on a step whose quest is in your log now open the map on that quest's zone and select the quest, instead of opening its details page.
- **The guides stay put in a fight.** In combat the game stretches its quest tracker and nudges it back on screen, which shoved the Forever sections sideways across the screen until the fight ended. They now stay stacked above the quest list.
- **A damaged save no longer breaks the guide.** A hand-edited saved file with a bad "Not interested" entry or window position is now ignored, instead of raising an error in the Skipped menu or when the window opens.
- **Setting names fit the settings panel.** Five were cut off with an ellipsis; they are shorter now and their tooltips carry the detail.
- **Other addons can follow the guide.** `AdventureGuideForever.API` tells an addon which stop the tracker shows and the stops after it, with each town's hand-in and pickup counts. See `docs/api.md`.
- **Boss rows jump to the right loot.** Clicking a boss in the Dungeons tab now scrolls its loot list to that boss's drops, instead of stopping short once the list has section headings.
- **Scaling quests show your level.** A quest that scales to you appears in the full guide at your level with the right difficulty colour, where it used to read "[-1]" in grey.
- **Completion zones always have a name.** A zone the client cannot name falls back to the guide's own zone name, and is left out when there is none, instead of showing a map number.

## [0.6.5] - 2026-10-01

- **Session estimates follow your speed.** Without Shortest Path installed, local travel estimates account for mounts and slows, keeping the last readable speed when combat hides it.

- **Keep guides clear of quests in combat.** Companion sections stay clear when the quest list grows during a fight. Detaching restores the quest tracker’s original Edit Mode position.

## [0.6.4] - 2026-09-30

- **Move the shared tracker.** Turn off Attach to quest tracker in Settings to drag all Forever sections together. The position survives `/reload`.
- **The addon's files now follow the guide's own parts.** The planner, integrations and UI live in separate folders, while the game still loads them in the same order.

## [0.6.3] - 2026-09-30

- **The tracker names your story, and every pin finds its way back.** The tracker now shows which journey it is following above the current step, and clicking that line, or right-clicking a numbered map pin past the first, sends you back along the story from its first step. While Questie is still reading its quest data, the guide holds your route and shows a quiet loading line instead of first building one from your log and swapping it out when the real quests arrive.
- **Raids share the dungeon tab.** Onyxia's Lair and the other raid instances the client carries sit beside the dungeons, split into the announced Forever raids and the rest, each row showing its group size. Bosses and loot still come from AtlasLoot or the game's encounter journal, and nothing lists a boss the addon does not ship.
- **Stand in the area, not beside it.** When you are inside the objective area the guide is sending you to, it selects that quest and stops telling you to walk there or marking the spot, even when the same area also holds a quest you have yet to pick up. The marker now sits on the objective itself rather than on the area's edge, and the route no longer moves on to the next area while the one you are in still has objectives left.
- **Your nearest stop first.** The route is now just the nearest action at every step: the closest town to pick quests up in, the closest place to work the quests you are carrying, or the closest turn-in when one is ready. A town's work is finished before the guide moves on, so the list no longer jumps back and forth, and it never sends you back to a stop it has already placed.
- **Pick how the route is ordered.** The nearest-action order is the default, and a new "Optimised route (beta)" checkbox on the Add-ons page switches back to the older order, which leads with a story's chapter, finishes a town's work before leaving it and keeps its earlier suggestions steady. It is experimental, so the simple order stays the default.
- **A trainer hint never crashes the guide.** A Tweaks Forever reply the addon cannot place (a spell with no level) is left out of the next-step hint, like an unknown fee, instead of raising during a rebuild such as a settings change.
- **Find every option in one place.** The Add-ons page now opens a clear Adventure Guide index with Route, Map, Objective tracker and Interface pages, so settings are easier to find without changing the quick switches beside the guide.
- **Keep your story through a reload.** The guide now waits for QuestieDB to finish loading before rebuilding and restarting a saved journey, so the story you chose does not fall back to quests in your log or reset to Home.

- **Arrival cues stop at your objective area.** The quest route stays active while you work, with no direction back to the point you have already reached. Leaving the area brings directions back.
- **Adventure Guide for Classic is optional.** Open its full dungeon and raid journal from the Dungeons tab when it is installed and enabled.

- **Development disclosure.** This release was developed with AI assistance. Changes were reviewed and checked with automated tests, linting and type checks; live verification remains ongoing.

## [0.6.2] - 2026-09-29

- **Always use the newest quests.** Quest data now comes from your installed QuestieDB and nothing else: every quest it knows, including ones outside the guide's old bundled list, and new quests after a Questie update. The addon no longer ships a quest list of its own, so a missing quest can only mean Questie is missing it too.
- **Dungeons and raids come from AtlasLoot.** Bosses and loot come from AtlasLoot, or the game's own encounter journal where AtlasLoot has none. The guide no longer ships its own boss list to disagree with them.
- **Sharper maps from the game.** Map, zone, instance and skill names are read from your client where it can answer, with the bundled route geometry kept for what the client cannot provide (zone level ranges, boats and zeppelins, dungeon entrances, zone art).
- **Trainer hints for every class.** With Tweaks Forever, the guide finds your class trainer even for the extra class and race combinations Forever adds, and a class quest's giver is recognised as its trainer.

## [0.6.1] - 2026-09-29

- **Do less work when suggesting quests.** Route rebuilds reuse quest lists for your level and faction, including dungeon suggestions; your progress and availability are still checked on each rebuild.
- **Keep tracking in one column.** Adventure Guide and companion addons sit above your quests and move together when sections expand or collapse. During Edit Mode, addon sections hide while you position the native quest tracker, then return above it.
- **Identify the quests behind each stop.** Related quests keep their names, levels and difficulty colours in the tracker while Shortest Path handles navigation.
- **Wait for the quest interaction.** With the updated Shortest Path, arriving near a quest giver or objective keeps the route visible until your quest progress changes.
- **See the next ten actions.** Routes continue across successive quest loops, with active steps above alternative destinations. Short routes show clearly labelled upcoming quests; locked quests never become navigation targets.
- **Keep the work between pickup and turn-in.** QuestieDB objective icons are decoded correctly, preserving objective locations even when the icon value is zero. Unknown requirements are left unclaimed until the quest log supplies them.
- **Keep nearby routes visible.** Standing near a town or inside an objective area no longer shortens the route handed to Shortest Path or clears the guide's waypoint.
- **Stay stacked in combat.** The native quest tracker is protected in a fight and returns to its own slot, so the guide's column moves above it instead of overlapping.

## [0.6.0] - 2026-09-28

- **Keep town tracker steps concise.** Pickup and turn-in checklists no longer repeat the same NPC names in a separate summary. Story and resume explanations remain visible.

- **Avoid the remaining guide menu crashes.** The extra hints, settings and right-click actions use the guide’s own menus, with scrolling and nested Back navigation, instead of the native menu path that asserts in Forever build 70009.
- **Keep map updates safe during combat.** Guide pins wait until combat ends and then refresh the current map; delayed map pings also recheck combat. Pickup markers use a per-map quest index while checking your current progress on each redraw.

- **Browse dungeon interiors in the guide.** The Maps tab reads installed Atlas Classic WoW maps and legends, including separate wings and entrances. Maps have separate framed artwork and readable legends. While inside a supported dungeon, its interior also opens on the main map, with Back to map to return to the ordinary view. Atlas and its Classic WoW module are optional; the guide does not bundle their artwork or invent maps when they are absent.

- **See beyond the current quest lap.** View full guide shows ten rows per page: your next actions followed by the area's quest outline. Follow-ups to your active quests come first, with prerequisite quests before their successors. Later quests show their level and difficulty; they become route actions only when Questie confirms availability.

- **Open the guide as a normal window.** Adventure Guide now uses the game’s panel placement by default. Enable Float window in Settings to move it independently. Tweaks Forever’s Windows tab in Edit Mode can move, scale and reset either mode; switching modes waits until combat ends.
- **Match hover to the card.** Clickable cards highlight their own border, following its shape and size instead of drawing an oversized panel-shaped overlay.

## [0.5.0] - 2026-09-28

- **Open the guide as a normal window.** Adventure Guide now uses the game’s panel placement by default. Enable Float window in Settings to move it independently. Tweaks Forever’s Windows tab in Edit Mode can move, scale and reset either mode; switching modes waits until combat ends.
- **Match hover to the card.** Clickable cards highlight their own border, following its shape and size instead of drawing an oversized panel-shaped overlay.

## [0.4.3] - 2026-09-28

- **Avoid the session picker crash.** The No limit control now opens an addon-owned list of session lengths, bypassing the native menu creation path that crashes Forever build 70009. Choose a length, click outside, or press Escape to close it.

## [0.4.2] - 2026-09-28

- **Keep new quest turn-ins on the route.** Completed quests use the game's map marker when no next waypoint or QuestieDB record exists, including Dawn in the Mountains. Standalone turn-in tooltips show the known level and difficulty colour.
- **Make route stops easier to read.** Warm gold rings replace the dim blue tint, and later stops keep their contrast and quest-action badges.

## [0.4.1] - 2026-09-28

- **Separate addon tracking from Blizzard’s layout.** Addon sections now use their own frame pools and sit beside the quest tracker, avoiding the shared tracker registration implicated in Edit Mode aura errors.
- **Check the client integration in CI.** Regression checks run against pinned Forever tracker source and reject native tracker registration.

## [0.4.0] - 2026-09-28

- **The full QuestieDB catalogue.** Quests, giver positions, objective locations and XP now come from the installed provider, without limiting it to the guide's old quest list. Questie checks live pickup availability; the game supplies progress. Enable QuestieDB and Questie for quest recommendations.
- **One set of quest markers.** Questie owns background markers when loaded, including its hide/show switch. The guide keeps its route rings, and Tweaks keeps the native styling.
- **Consistent gold card hover.** Journey and completion cards use the map panel’s warm gold highlight, including cards with tooltips.
- **More useful boss lists.** Gold encounter names, difficulty-coloured levels, encounter classification and known loot counts make the list easier to scan. Click an encounter with recorded drops to open its loot group; native encounter descriptions appear on hover when available.
- **Clear missing-data states.** Missing or incompatible providers no longer silently substitute a smaller quest catalogue. Provider startup, failures, new quest IDs and marker ownership have regression coverage.

## [0.3.3] - 2026-09-28

- **Clickable cards light up on hover.** Completion zones and journey cards show their subtle highlight above the map art, so it is clear which cards you can select. Trainer and other suggestions also highlight; static information cards stay unchanged.

## [0.3.2] - 2026-09-28

- **Bosses without listed loot stay visible.** AtlasLoot still supplies encounter details and loot, while the bundled database fills missing bosses such as Oggleflint and Bazzalan in Ragefire Chasm.

## [0.3.1] - 2026-09-28

- **Boss lists work without extra addons.** A small verified Classic encounter baseline covers every dungeon. Native journal records and optional AtlasLoot enrich it; quest and loot databases remain optional.

## [0.3.0] - 2026-09-28

- **Easier work before harder detours.** Route estimates account for above-level objectives and the counts still left to finish, while keeping useful green and yellow quests available.

- **Every useful destination is visible.** The home view scrolls through all offered journeys, and the window pages through them. Recommendations use your current level and keep useful green and yellow quests, including Redridge and Loch Modan at level 19.
- **Quest routes read more clearly.** Quests in your log replaces Loose ends, with an explanation in its tooltip. Blue route rings keep their pickup, objective or turn-in badge even when several stops overlap.
- **Loot shows its rarity and type.** Item names use their rarity colour, with equipment type, slot and required level underneath. Missing boss records explain the optional AtlasLoot source.

- **Show on map opens the map and marks the spot.** Dungeon givers, prep steps and entrances now open the right zone and pulse the destination. Hovering a map control lights its pin; combat keeps the route without opening the map.

- **Dungeon loot is grouped by boss, with trash at the end.** Items appear once, world drops and junk stay out, and AtlasLoot supplies its boss order when installed. The Today strip's extra suggestions use a small text control.

- **The dungeon guide is easier to read.** Quests your faction, race or class cannot do stay out of the list. Planning is a checkbox, quest rows are tighter, and the details and Today hints have room to breathe.

## [0.2.4] - 2026-09-27

- **Dungeon plans survive without available prep quests.** Planning a run is saved separately from choosing its quest route. AtlasLoot encounters load through its locale-independent difficulty identifier.
- **Tracker initialization avoids native method hooks.** Load-order tests and complete Lua coverage checks now run before publishing.

- **A route keeps its place after a rebuild.** Hand-ins still free space before the same town's pickups, and the next town's work waits for its own lap.

- **Quest givers stay on the right map where zones overlap.** Nalpak and Ebru now point to the Wailing Caverns cave in The Barrens, with the same correction applied to other affected givers and trainers.

- **Plan a dungeon from the guide.** The Dungeons tab lists quests, earlier steps and entrance requirements, with a link to the dungeon journey. QuestieDB adds rewards, enemy ranks and drops when installed; unknown requirements never become pickup suggestions.

## [0.2.3] - 2026-09-27

- **The window names the zone you're in even where the game has no name for it.** The line under the title falls back to the guide's own zone and map names, as search already did.
- **A quest objective the data places off its map is never a step.** A quest under way whose objective area lay outside its zone could send a route off the edge; that objective is now left out, as it already was for new quests.
- **The objective tracker's heading follows a translation.** It uses the guide's name, so a translated title shows there too.
- **The *Include dungeons by default* tooltip says when it applies:** the first time you log in on a character with the guide installed.

## [0.2.2] - 2026-09-27

- **Clicking the journey you already chose in the window no longer restarts it.** The route stays on the stop you'd reached, as it does on the map; a paused route resumes.
- **Wanderer mode means no waypoints on the Professions tab too.** A trainer or vendor step no longer sets one when clicked, and its tooltip stops offering to.
- **A zone you've finished says so.** The Completion tab's Next steps read "No completion categories are available here." once everything was done; it now reads "Nothing left to do here."
- **A quest giver's tooltip always names its quests.** A quest the game hadn't loaded yet showed as "[12]" with no title.
- **The zone you're standing in stays your story when its quests lead into its dungeon.** Dungeon quests counted for picking zones but not for keeping the one you're in.
- **A quest QuestieDB can't say is for your race or class isn't offered.** An unreadable restriction used to count as none.

## [0.2.1] - 2026-09-26

- **Art keeps its shape.** Icons, pictures and row backgrounds are drawn at their own proportions instead of squeezed to fit: the Legacy icon on a Completion card is round in its ring again, step rows and progress bars repeat their middle rather than stretching it, and a card's picture is cropped to the card. Hovering a window card now lights it with a faint blue.

## [0.2.0] - 2026-09-25

- **Ready for translation.** Every line the guide writes itself now lives in one file, so a translation is one copied template in the Locales folder on GitHub. Anything not yet translated stays in English.
- **The guide tells you which companion addon fills a gap.** A route step's tooltip says to install Shortest Path Forever for walked routes and boat times, and the Professions and Completion tabs name SkillUp Forever and Legacy Forever. When one is installed but turned off, it says to enable it instead. *Suggest companion addons* in the settings hides these lines.
- **One line in chat after an update** says what changed, the first time you log in on the new version. Never on a first install; *Tell me what's new after an update* turns it off.
- **Completion says what it can't check yet in words.** A fresh character's flight paths read "Flight paths  1 not known yet" rather than "0/0 · 1 pending", and the zone's line says how to find out, in Legacy Forever's own words: "Open a flight master on this continent to check these."

## [0.1.1] - 2026-09-25

- **An empty progress bar stays in its card.** The PvP tab's rank points bar at 0, and a Completion zone with nothing done yet, drew their bar across the whole window; they now show an empty bar where it belongs.

## [0.1.0] - 2026-09-25

- **The first release: a few journeys to choose from on the world map, each with a reason, and a short route for the one you pick.** I wanted the game to suggest what to do next without handing me a fixed guide.
- **An Adventure Guide tab on the world map's quest log** offers up to six journeys: finish the quests you carry, follow a zone's story, or head to the next zone with enough quests for your level. The chosen journey shows its steps, up to nine, so you choose where to go rather than being handed a list. The same journeys open in their own window with `/agf`.
- **The map's journey cards fit on one page.** Compact full-width rows keep titles and details on one line, with the full text on hover. Smaller maps offer a link to the Adventure Guide window for the remaining journeys; the overview no longer scrolls.
- **Zone stories read as chapters.** A chain shows "Chapter 2 of 4" only when the quest data proves how long it is, and never names a later chapter, so the story is not spoiled. Finishing a story of known length glows the tracker once and plays the game's stage-end sound.
- **Choosing a journey starts its route.** The map turns to the journey's zone and hands its steps to Shortest Path Forever as one journey, or sets the game's own waypoint without it, or when Shortest Path can't plan the trip. A setting makes choosing preview only; Go in a step's menu starts from there.
- **A stop is a town.** Everything to hand in and pick up in one place is one step, "Lakeshire, Redridge" with "2 to hand in, 4 to pick up", and Shortest Path takes you to the giver nearest the stop before. Its tooltip lists each NPC's quests with their level, in the quest log's difficulty colours. Hand-ins come first, then quests about to turn grey, then those nearest your level.
- **Cards tell you the cost of a choice.** With Shortest Path Forever each card shows the minutes to its first stop ("11 min", or "11 min by boat" where it fits), its first town and how many stops follow, and a group tag when any of its quests needs a group. Hover a card for all of it. The guide asks for one estimate a frame, and none in combat.
- **Stop only removes what the guide set.** A waypoint you placed or moved yourself survives Stop, even after a `/reload`. The Stop button goes as soon as Shortest Path ends the journey or you clear the waypoint yourself.
- **A journey lasts until you finish it.** The card you chose stays through a new quest, a level-up or travel: head to Redridge and it becomes the Redridge story on arrival. The route follows the journey as towns empty or you're taken elsewhere, comes back after a `/reload` or login, and says "Journey complete" in the tracker when your last hand-in ends it. If you clear the route in Shortest Path or another journey replaces it, the footer says so, and a click on the card or the tracker title resumes it.
- **Routes cross the sea at most once.** Steps are ordered by distance, a far turn-in never pushes out a nearby pickup, and a quest to hand in on another continent waits at the end with "Hand in when you're in Stormwind City".
- **Search shows why a quest isn't offered.** Type three letters or more and each match lists what the data says it needs, ticked when you meet it: level, earlier quests, race, class or faction.
- **An Adventure Guide section in the objective tracker** shows the current step, how you'll travel there with Shortest Path Forever ("Fly to Sentinel Hill · 6 min"), and the step after. Click its title to start the route; tracking the route's quests is a separate, opt-in setting. Right-click for Go, Skip for now or another journey. After a login, when step 1 is still the step you stopped on, it says "Where you left off".
- **Clicking a quest from your log** in the guide or the tracker opens Blizzard's own quest details, never in combat.
- **Dungeon quests only when you ask.** Turn on *Dungeons* in the guide's settings menu and a card offers the dungeon with the most quests you can take, routed to their quest givers. Raids are never suggested. Quests already in your log always show, whatever the filters.
- **Visit your class trainer** appears above the steps when Tweaks Forever says you have new spells to train. It names the nearest suitable trainer's town when the data places one, and clicking it routes there. A chosen journey passing that town can add a training stop.
- **The map stays yours.** With the tab closed the guide draws nothing on the world map. Route pins and a "!" over every quest giver with a quest you can take now are opt-in under *Show map pins* and *Show quest givers*.
- **Skip for now** hides a step until your next `/reload`; *Skipped (n)* under the steps brings one back.
- **The window has PvP and Completion tabs.** PvP shows your rank, the points to the next and its reward, and the battlegrounds open at your level with the nearest battlemaster. Completion reads Legacy Forever: how much of your zone and the next ones you've done, and the next three things to do there. Without Legacy the tab greys and says so.
- **Pick how long you've got.** A dropdown over the steps takes No limit, 15, 30 or 60 minutes, and shortens the route using rough travel and quest-time estimates, with "About 25 min" under it.
- **Put the steps in your own order.** Drag one onto another, or right-click for *Do this next*, *Do this sooner* or *Do this later*. Moves that would break the route are greyed out, the card says "Your order", and *Back to suggested order* undoes it.
- **A town lists its quest givers** under its step, ticked as you finish with each; right-click the town to skip one. Each step's ring shows what it is: a "!" to pick up, a "?" to hand in, the objective mark, a trainer or a battlemaster. A town the route comes back to keeps one map ring with "+1".
- **Go to entrance** on a dungeon card takes you to the way in when Tweaks Forever knows it. The window's Today line shows three and "+2 more" when there's more, including setting your hearth.
- **The window opens with Shift-J** the first time, when nothing else has that key, and a line in chat says so. Change it under *Key Bindings*.
- **The Professions tab reads SkillUp Forever:** your next recipes in their difficulty colours with the training fee, the next steps and the reagents to buy. With two crafting professions a picker switches between them; without SkillUp the tab greys and says why.
- **Other things to do show above the steps.** "You have 2 talent points to spend" while any are; a profession rank at its cap, naming the next rank's trainer, or a free profession slot; "You haven't seen" an area of the zone yet; and, when your rested XP is low, a route that ends "Rest at the inn here".
- **No quest three or more levels up is offered.** At 19 in Redridge the story no longer sends you into a Blackrock camp for a level 25 quest. The map's "!" still shows those givers, as the game does.
- **A breadcrumb is offered only until you take the quest it leads to,** and its card says so.
- **QuestieDB supplies the quest data when it is loaded,** on its own or with Questie. The bundled data fills what it leaves out, and nothing from Questie ships with the addon.
- **A quest the data can't check is never suggested,** and a step never points at a place the data doesn't have. Quest and zone names come from the game, in your language.
