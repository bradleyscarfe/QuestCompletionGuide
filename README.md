# Quest Completion Guide

A WoW Forever addon for finishing every quest on one character: not a
levelling guide, a completion guide. It will show every quest you still have
on the map and in a list, then walk you through them so no breadcrumb is
missed, every chain is finished, every drop item is collected, and every
leftover quest item can be destroyed once its quest is done.

Dungeon, raid, class, profession and seasonal quests can each be turned on or off.

## Status

- [x] Step 1: quest database (`Data/`, built by `tools/build_db.py`)
- [ ] Step 2: list and map views
- [ ] Step 3: completion guide
- [ ] Step 4: Quartermaster widgets

See `docs/data-sources.md` for where the data comes from and
`docs/data-report.md` for coverage and every disagreement between sources.

## Licence

GPLv3. The quest data is derived in part from QuestieDB by the Questie team
(GPLv3) and AllTheThings (MIT); see `docs/data-sources.md`.
