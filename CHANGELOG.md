# Changelog

## Unreleased

### New name

- The addon is now called The Quest Pod, like The Pod that it needs. Before, it was The Quest One.
- Its folder is now `TheQuestPod`, beside the old `TheQuestOne`. Delete the old one, or the game loads both.
- The game keeps settings by folder. To keep yours, close the game, copy `TheQuestOne.lua` in `WTF\Account\<your account>\SavedVariables\` to `TheQuestPod.lua`, and in the copy change `TheQuestOneDB` to `TheQuestPodDB`.
- `/quest` works as before, and so does `/qcg`.

### The Pod

- The Quest Pod now needs The Pod, the addon with what my addons share. Install it beside this one and restart the game. The windows look the same.
- Settings: they are in one options menu for all of the addons, under The Quest Pod, with the quest list. `/quest options`, `/quest quests` and the buttons open it as before, and your settings stay as they are.
- Dark or light: under General in that menu, now for all of the addons at once. Light stays on if you had it on. There is also a switch for the animations.
- Guide setup: it opens from the Guide page of the settings, instead of from a button beside the X.

### Playtest changes (Dec 25)

- All windows: a new look in flat navy and gold, without gradients, shadows and thin gold lines. Corners are round again, and square where things touch. Text is in Roboto, window names and headings in Roboto Serif, and all icons are redrawn as thin outlines.
- Light and dark: both looks are in the addon, and it starts dark. Pick one under General in the settings. It asks first, because the interface has to reload.
- Title bars: taller, with the window's name bigger and the icon buttons in one size, the X included.
- Buttons: one filled gold button in a window, for the main thing to do. The others are only words.
- Lists: a small gap between the lines instead of stripes and rules. What is chosen is blue. Scroll bars are thinner, and only there when there is more to see.
- Tooltips: our own look instead of the game's, with what stands in the way of a quest in red. A quest's tooltip also has its money and experience, and which part of its chain it is. The game's own tooltip stays on items you can use.
- Guide: the window is 424 wide and up to 640 high. The open guide's tab has a gold name with a line under it, and only that tab has an X.
- Guide progress: "22 of 36 quests done" stands above a thin bar in two pieces. A levelling guide still has no bar.
- Guide steps: a person's name or a step's title stands above its card. "Accept", "Kill" and "Turn in" are quiet, and the name after them stands out. What to do now is a blue line. What you can't do yet has its reason in red and isn't blue.
- Guide objectives: when a step has several things to kill or gather, a finished one stays in the list with its count, such as 8/8, without a tick.
- Guide choices: "Choose one. Taking it closes the others." is the title above the quests to pick from. The one you picked is blue, with "Picked" and a check. "Skip group quest" is a text button under the line.
- Guide shopping and skipped quests: the titles are now "Buy before you start" and "2 quests skipped".
- Quest item buttons: in a card of their own at the end of the guide, closer together, with the count in a small box. When the guide is longer than its window they stay at the bottom while the rest scrolls.
- No guide open: only the message and the settings button show under the tabs.
- Guide setup: the window is 624 by 640, with the current step in gold. The kinds of guide are one list with bigger icons. Back is at the left as words, Next and Start guide at the right in gold.
- Guide setup, dungeons: a table you can sort by name, level or quests done, with the raids in a group of their own. "Choose all" now chooses the raids too, and "Clear all" clears everything.
- Guide setup, where to begin: "Any other zone" replaces "Or choose any zone".
- Settings: the window is 1080 by 640. Every setting has a switch at the right instead of a check box, and what it does stands under its name. A click anywhere on the line turns it. Your settings stay as they are.
- Quest list: a table you can sort by level or by name. "Available", "Completed" and the others fold with a click, and Completed starts folded. Quests you can do are in normal text and the rest is quiet, instead of a colour for each status. The count of quests done is at the bottom.
- Quest list, what to show: one menu of check boxes, "Quest types" and "Also show". "Can no longer be done" is off in a new installation; what you chose before stays.
- Compass: a flat face with a grey ring, small marks and one gold hand. The glow and the triangle at the top are gone. The distance is in a round label under it, and the line with the name of your own waypoint is gone.
- Radar: rings, a cross and the sweep in the same style. "None near" and "Turn on enemy nameplates" are in the same kind of label.
- Mobs under the compass and the radar: they keep their portraits, now with a grey ring, and rares keep the silver dragon. The name is in a round label, now with how far away the mob is, such as "within 30 yd".
- Maps: markers are a little bigger, with a thin line around them. Gold is the current step. Areas to search are see-through gold instead of blue, with an outline for the current step and fainter for what is on the way. A rare's patrol line is dark in the dark look and white in the light one.

### Playtest changes (Dec 24, second patch)

- All windows: the guide, the settings with the quest list, and the guide setup have square corners again. The thin gold lines on the window corners are square too.
- Inside the windows: cards, headings, list rows, menus, buttons, search and dropdown fields, check boxes and the settings menu are square. The gold lines at the ends of a gold button fit its square corners.
- Guide: the tabs, the title and bottom bands and the progress bar are square.
- Scroll bars: the handle is square.
- Still round: the compass, the radar, the circles on the maps, the portraits under the compass and the logo.

### Playtest changes (Dec 24)

- Settings: all settings are in one window, with the logo and a menu at the left: Quests, Guide, Quest types, Automation, Compass and Maps. `/quest options` opens it. Every switch is still there and stays the way you set it. "Kinds of quests" is now called "Quest types".
- Quest list: it is the first page of that window, called Quests, and no longer a window of its own. `/quest quests` opens it there. The list is wider. The zone picker, search, filters, hover details and click for a waypoint work as before.
- Guide setup: it stays its own window. Its list button opens the Quests page and its gear opens the settings. The settings window has a button beside the X that opens the setup.
- Logo: the new logo also shows in the game's addon list.
- Compass: it has one hand, which points to the next step. The darker opposite hand and the thin line inside the ring are gone, and the middle has a soft, slightly lighter glow.
- Radar: it has the same ring and glow as the compass, without the triangle at the top. The compass keeps its triangle.
- Rares: the silver dragon goes around the outside of the tan border, so the whole border shows. It is flat, with a slight gradient from light silver at the top to a little darker at the bottom. A rare's row is slightly taller.
