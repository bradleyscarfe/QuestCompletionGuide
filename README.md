# Quest Completion Guide

A WoW Forever addon for finishing every quest on one character: not a
levelling guide, a completion guide. It will show every quest you still have
on the map and in a list, then walk you through them so no breadcrumb is
missed, every chain is finished, every drop item is collected, and every
leftover quest item can be destroyed once its quest is done.

Dungeon, raid, class, profession and seasonal quests can each be turned on or off.

## Using it

- `/qcg` opens the quest list. It follows the zone you are in; the zone button
  picks another zone or "All zones". Hover a quest for where it starts, what it
  needs, its chain, quest items and rewards. Click it for a waypoint to the giver.
- The Filters button turns quest types (dungeon, raid, class, profession,
  seasonal, PvP, repeatable) on or off, and chooses whether completed, not yet
  available and missed quests are listed.
- Pick a zone or dungeon in the quest list, then press Guide: the guide window
  lists every quest you have left there in order, after
  the prerequisites and breadcrumbs that start elsewhere (shown in orange).
  Each step is its own section, with a line and an icon for every action: talk,
  accept, turn in, travel, buy, destroy. Objectives start with a summary of who to
  kill and what to loot, then a line each with the game's own count, like the
  quest tracker. The step you're on is highlighted, and finished actions get a
  tick. Hover a line for the quest; click it for a waypoint.
- The guide's steps are pick up, each objective, and turn in. The route is planned
  for the least travel: whole chains first, then every other quest fitted in where
  the route already passes, each objective at whichever mob camp costs least, then
  single steps moved to cheaper places, keeping the quest log under 20. Re-plan
  works it out again from where you stand.
- Steps within 100 yards of each other are one stop: pick up, hand in and do
  everything there at once. A step goes once
  everything in it is done.
- Clean up: quest items still in your bags that no quest needs any more are listed
  to destroy. Click one to destroy it, a stack for each click. Only true quest items, never gear or trade goods.
- An arrow (our own) points to the guide's next step, with its distance, and the
  world map marks the spot. Drag the arrow to move it; right-click drops your own waypoint and returns to
  the next step. `/qcg arrow` turns it on or off. Clicking a quest or a map pin
  points the arrow there instead.
- Travel is a step too: where a flight, boat, zeppelin or the tram beats walking,
  the guide adds it, from the flight point nearest you to the one nearest the next
  stop, using only flight paths you have discovered. The arrow points at the flight
  master, and the step goes when you land.
- The world map shows a pin on every quest giver with a quest you can take now.
- `/qcg map` turns the pins on or off; `/qcg status` (what the addon sees), `/qcg sync` reads your completed quests again.

Quests you can't take are hidden everywhere unless you ask for them in Filters:
other classes and races, professions you haven't learned (or not at the skill
needed), quests above your level, and holiday quests while their holiday isn't
on the calendar. In the guide, a quest whose prerequisite you can't take yet is
left out too; it shows up once you can.

Quest status: available (yellow), in your log (blue), not yet (grey: a
prerequisite or level is missing), missed (red: a breadcrumb you skipped, or a
quest closed by another one you took), completed (green).

## Status

- [x] Step 1: quest database (`Data/`, built by `tools/build_db.py`)
- [x] Step 2: list and map views (first version, in testing)
- [ ] Step 3: completion guide
- [ ] Step 4: Quartermaster widgets

See `docs/data-sources.md` for where the data comes from and
`docs/data-report.md` for coverage and every disagreement between sources.

## Testing offline

`lua5.1 tools/test/run.lua` loads the addon with a stub WoW API and drives the
list, tooltips and map pins.

## Licence

GPLv3. The quest data is derived in part from QuestieDB by the Questie team
(GPLv3) and AllTheThings (MIT); see `docs/data-sources.md`.
