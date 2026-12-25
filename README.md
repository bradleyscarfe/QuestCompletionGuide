# The Quest One

Called Quest Completion Guide until 2026-12-23.

A WoW Forever addon for finishing every quest on one character. It also has a
guide for every dungeon quest and one for levelling fast. It will show every quest you still have
on the map and in a list, then walk you through them so no breadcrumb is
missed, every chain is finished, every drop item is collected, and every
leftover quest item can be destroyed once its quest is done.

Dungeon, raid, class, profession and seasonal quests can each be turned on or off.

## Using it

- `/quest` opens the guide setup, the one place a guide is started (`/qcg`, from the addon's old name, does the same). Its steps:
  1. The kind of guide:
     - Completionist: zone by zone, every quest, no breadcrumb skipped. The one described below.
     - Dungeon quests: every quest of the dungeons you choose, with the chains that unlock them wherever those are.
       Other quests only where the way passes them. A dungeon waits until you are the level for its quests.
     - Levelling: quests only, picked for XP per hour, the way there counted in. It leaves out what isn't worth its
       time: far trips for one quest, long chains, mobs well above you. When another zone is clearly better it finishes
       what you have taken and moves on. It ends at the highest level.
  2. Options, kept for each kind of guide: elite and group quests, the auction house, skipping quests you have
     outlevelled (grey ones that no other quest needs), rares, and exploring the zone.
  3. For a dungeon guide, which dungeons. They are ticked to begin with, raids aren't.
  4. Where to begin, with the best for your level first: for the completionist the zones with the most to do around your
     level, or any zone, dungeon, class or profession from the list; for levelling the zones that give the most XP per
     hour, as reckoned; for dungeons the ones closest to your level. Levelling and dungeon guides go on to the next by themselves.
  Nothing is kept of how far a guide was: it is worked out from your quests as they are now.
- You can have several guides open, each with a tab at the top of the guide window: as many zones as you like, and one levelling
  and one dungeon guide. The + after the tabs starts another in the setup; choosing a zone that is open already goes to its tab.
  Click a tab to go on with that guide: the route, the maps, the compass and the automation all go by the tab you are on.
  The X on a tab closes it, and so does a middle-click. When they don't all fit, the arrow after the tabs lists every one.
- `/quest quests` opens the quest list, the first page of the settings window. It is only for looking: every quest your character can ever do, completed ones too. It
  follows the zone you are in; the zone field picks another zone or "All zones". Click "Level" or "Quest" to sort it. Hover a
  quest for where it starts, what it needs, its chain, quest items and rewards. Click it for a waypoint to the giver. Its
  search, and what its last button lets it show, change nothing in the guide.
- `/quest options` opens the settings, in the same window: the menu at its left has the quest list, the options of your
  guide, the quest types for the guide and the maps (dungeon, raid, class, profession, seasonal, PvP, repeatable), the
  automation, the compass with the radar, the maps, and whether the windows are dark or light (that loads the interface
  again). A click anywhere on a setting's line turns its switch. The button beside its X opens the guide setup, which has
  one for the quest list and one for the settings, and so has the guide: the first icon under its tabs.
- Automation, each its own switch in the settings; hold Shift while you talk to someone to do it yourself:
  - Accept quests: those that are steps of the guide you have open, now or later on. Not one of several to choose from
    until you pick it, one that flags you for PvP, or one somebody shares with you.
  - Turn in quests: those that are steps of the guide you have open. Not repeatable ones, ones that cost money, or one that must stay in your log for another quest.
  - Choose the reward (off to begin with, as it can't be undone): the biggest upgrade by item level among what your class
    wears, or if there is none, what sells for the most. The chat says what was taken.
  - Go through gossip: when there is only one thing to say, or only one for a quest. Not in dungeons.
  - Take flights: at a flight master, to where the guide goes next. It opens the flight map when the guide needs to see it.
- Under the tabs the guide counts its quests that are done, also those that lead there from other zones. A quest counts
  once it is handed in. Levelling only says how many are worth doing here now.
- A step is one thing: one person to talk to, one object to use or one place to go. The name is
  the step's header, with a line for each quest to take or hand in there. Only objectives you
  kill, loot or gather for at the same time share a step. Those whose mobs are along the way to
  the next person are a step beside that one, "On the way" or "While you're here"; what isn't
  finished by the time the route leaves those mobs becomes a step of its own.
- The world map and the minimap show the current step, with what is on the way or to do while you're there, and
  nothing of the steps after it: the area to search in see-through gold, with the guide's icon in a gold circle, or only the
  circle where one person, mob or object is. The circle is where the game itself has the quest. What is on the way has a dark
  circle (white in light) and a fainter area; the compass and the radar go by the step itself. A rare or a place to discover shows only when the
  step has it, a rare with the way it patrols. Point at one for what to do there; click for a waypoint.
  "Current step" in the settings (or `/quest area`) turns it off.
- Uncovering the zone's map and checking for its rares are steps too, "Discover Skull Rock" and "Look for
  Morgaine the Sly", part of the route like the quests. A place is done when the game has it
  uncovered. A rare is done for good when you kill it, or for now once you have looked in up to three of the places
  it can be; Re-plan looks again for those you didn't find. Hover a rare for what it drops. Any rare that
  comes near, killed before or not, is listed first under the compass or the radar, with a silver dragon around its
  portrait, whatever the step is ("Rares on the radar" in the settings). What is more than
  three levels above you waits. "Rares in the guide" and "Explore the zone" in the settings turn those steps off.
- Walk among the mobs of a later step and it joins the step you're on, until you leave them.
- The steps you're shown stay as they are unless something you did opens, closes or
  drops a quest, or a new route is clearly better (shorter, or more in level order).
- Leave for another zone or log out, and the guide goes on where you left off when you come
  back: the route and the last step you did are kept for each character and zone.
- A failed quest comes back as a step: abandon it, take it again, do it again.
- No quest is lost: a quest that would close another one (a breadcrumb into it, an earlier
  errand) isn't a step until that one is done, and until then the list says what to do first.
  The same goes for timing: a quest only given while another is in your log, or only until
  another is handed in, gets its place before that one is handed in.
- The skip button at the top skips the step you're on. That leaves its quests, and those that need them,
  out of the guide; put them back at the bottom of the guide, or just take them in the game. Skipping a
  trip only drops the trip. When an elite or group quest shares a step with others it has a skip button of
  its own. An elite the data doesn't know is remembered once you target it. Without "Elite and group
  quests" in the settings they are all left out.
- Where quests close each other (the same quest from several people, or two ways to go on),
  the step says "Choose one" with who gives each. Click one to have the route use it, or
  just take one in the game. When one of them leads to more quests, the step says how many,
  and of the ones you can take now that one is the default. Your pick is kept for each character.
- A step has a line and an icon for every action: talk,
  accept, turn in, travel, buy, destroy. Objectives start with a summary of who to
  kill and what to loot, then a line each with the game's own count, like the
  quest tracker. A finished line goes; one of several kills or items to collect keeps a tick until the rest are done. Hover a line for the quest.
- Every guide, zone or dungeon, is made by the same rules, for what is switched on in the settings:
  1. The auction house first, when something the quests need can be bought there and the option is on. The step's tooltip has the list.
     Skip it, or close the auction house, and it is gone.
  2. Then what other zones have for this one: quests given out there that lead here or take place here, and
     breadcrumbs. As many as the quest log holds.
  3. Then the zone, the lowest level first, in the order that takes the least time: a level counts as
     60 yards, so a quest comes early only where that saves enough. Flights and boats count as the time they take.
     The route leaves the zone only for what brings you back to finish a chain.
  4. Last, the hand-ins and other steps in other zones that nothing here waits for.
  Quests you are too low for stay out until you can take them. A zone's guide leaves out the quests that are only given
  inside a dungeon, unless you have them already: those are in the dungeon's guide. Someone whose place isn't known comes
  last in each part, with all that waits for them.
- The first route is there at once; a better one is looked for in the background, and taken if it is found
  before you have done a step. Re-plan starts over from the auction house.
- Pick-ups and hand-ins within 100 yards of each other are one step, and so are
  objectives at the same camp. A step goes once everything in it is done.
- Clean up: quest items still in your bags that no quest needs any more are listed
  to destroy. Click one to destroy it, a stack for each click. Only true quest items, never gear or trade goods.
- A compass at the top of the screen points to the current step, with its distance; its card turns with
  you, so straight ahead is up. To an area it points to the nearest side of it, and inside the area the
  maps show it becomes a radar. What the step is after that comes near you is listed under it with its
  portrait and how near it is: anything with a nameplate, what you target or point at, things you can interact with, and
  rares the game marks on the minimap. It finds mobs by their nameplates, so it keeps enemy
  nameplates on, as far as the game lets them reach, from when you log in (in the settings; turning it off puts them
  back as you had them). The five nearest are listed, nearest first, until they are dead or out of
  range, and a click on one targets it. Out of a fight a click on the radar looks for the step's mobs by
  name, without a nameplate or the mouse on them: it targets one of each kind that is near and lists it. Clicking a quest, a map pin or a line of the guide that names
  nobody points the compass there instead, until you arrive or click its marker on the world map. `/quest
  compass` turns it on or off.
- Click a line that names an NPC or mobs to target the nearest of them. On a later step, with
  nobody near, the compass points there instead. Right-click a line to point the compass there.
  In combat the game doesn't allow targeting from the lines.
- Buttons at the end of the guide use the step's quest items, and items that start a
  quest. When the guide is longer than its window they stay at the bottom while the rest scrolls. In combat they work but can't change, so the bar and the window's size catch up when
  the fight is over.
- Travel is a step too: where a flight, boat, zeppelin or the tram beats walking,
  the guide adds it, from the flight point nearest you to the one nearest the next
  stop, using only flight paths you know. The compass points at the flight
  master, and the step goes when you land.
- The game shows which flight paths you know only on the flight map of a flight master, for that continent. The guide
  remembers it for each character. Until it has seen the one of a continent, a trip there says "Open the flight map" at the
  nearest flight master, and is planned again with what is on it. Flight paths you don't know are steps of the guide:
  "Learn the flight path", for those of its zone and any you come past. They can be skipped like other steps.
  In another zone than the step's, going there is the step also when you walk.
- The world map shows a pin on every quest giver with a quest you can take now.
- `/quest map` turns the pins on or off; `/quest status` (what the addon sees), `/quest sync` reads your completed quests again.

Quests you can't take are hidden on the maps and in the guide:
other classes and races, professions you haven't learned (or not at the skill
needed), quests above your level, quests that ask for reputation, Legacy Points
or riding you don't have, and holiday quests while their holiday isn't
on the calendar. When you talk to a quest giver and a quest isn't on offer, it is
hidden too, until it is offered, your next level or `/quest sync`. In the guide, a quest whose prerequisite you can't take yet is
left out too; it shows up once you can.

In the quest list a zone's quests are grouped by how far you are with them: in your quest log, available, waiting on another
quest, can't be taken yet, can no longer be done (a breadcrumb you skipped, or a quest closed by another one you took; off
until you let the list show them) and completed. The first two have normal text, the others quieter text.

## Status

- [x] Step 1: quest database (`Data/`, built by `tools/build_db.py`)
- [x] Step 2: list and map views (first version, in testing)
- [x] Step 3: completion guide (in testing)
- [x] Step 4: windows and widgets

See `docs/data-sources.md` for where the data comes from and
`docs/data-report.md` for coverage and every disagreement between sources.

## The widgets

The windows are built with widgets of their own, in `Widgets/`: windows, lists, tables, switches, menus, tooltips. They are
written by hand; each file says at its top how it is used. `Widgets/Config.lua` has the colours, for dark and for light, the
fonts and their sizes. `UI.lua` holds the little the widgets need from their addon. Colours are read when something is made,
so the other set needs a reload.

The pictures are drawn by scripts, all white so the game can colour them: `tools/media/make_look.py` makes the icons (from
`tools/media/icons`), the corners, circles and fonts, `make_dial.py` the compass and the radar. The logo is
`make_logo.py`, the rares' dragon `make_dragon.py`.

## Testing offline

`lua5.1 tools/test/run.lua` loads the addon with a stub WoW API and drives the
list, tooltips and map pins. `python3 tools/test/preview.py m1452 out.png` draws the guide (add a scenario
and `TheQuestOneSettings` for the settings and the quest list, and `THEME=light` before it for light) to look at without the game.
`tools/test/formula.lua` checks the route of every guide against the rules above, `tools/test/zones.lua` plays every
guide to the end, `tools/test/modes.lua` plays the dungeon and levelling guides from level 1 to 60,
`tools/test/whole.lua` one character through the whole game, `tools/test/tabs.lua` opens, changes between and closes several guides, `tools/test/flights.lua` tries which flight paths you know, and `tools/test/talk.lua` tries the automation with quest
givers and flight masters; how to run each is at its top.

## Licence

GPLv3. The quest data is derived in part from QuestieDB by the Questie team
(GPLv3) and AllTheThings (MIT); see `docs/data-sources.md`.
Text is set in [Roboto, Roboto Mono and Roboto Serif](Widgets/Media/Fonts/Roboto-OFL.txt), used under the SIL Open Font License.
Most icons are [Material Symbols](https://fonts.google.com/icons) by Google, used under the [Apache License 2.0](tools/media/icons/MaterialSymbols-LICENSE.txt).
