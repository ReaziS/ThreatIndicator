# CurseForge project page

Paste into the project settings on CurseForge. Not part of the addon.

- **Name:** Threat Indicator
- **Summary:** A rounded threat bar under every enemy nameplate: green, yellow, red, with the danger zone marked. Tank mode included.
- **Category:** Combat (also: Unit Frames)
- **Game version / flavor:** 1.60.1, Forever
- **License:** MIT
- **Source:** https://github.com/ReaziS/ThreatIndicator
- **Avatar:** `docs/curseforge/avatar.png` (400×400, made by `tools/make_icon.lua`)
- **Screenshot:** `docs/preview.png`

---

## Description

**Threat Indicator** puts a thin, rounded threat bar under the health bar of every enemy you have threat on, for **WoW Forever**. One glance at the pack tells you which enemy is safe, which is getting close, and which is already on you.

### Features

- **A bar on every enemy you have threat on**, and nothing on the rest.
- **Your threat as a fill**, where 100% is the moment the enemy turns to you. The game handles the 110% melee / 130% ranged rule, so it is right wherever you stand.
- **Green, yellow, red.** Three zones with thresholds you choose, or a smooth gradient.
- **See the danger coming.** The empty part of the bar is faintly shaded in the zone colours, with divider lines where yellow and red begin.
- **Tank mode.** Colours run the other way for tanks: red while an enemy is not on you, green once you hold it, yellow while your hold is insecure. Pick *by role* (detected automatically), always green → red, or always red → green.
- **Tanks see every enemy, not just the target:** on each enemy you hold, the bar shows how close the rest of the group is to taking it; enemies fighting your group that you never touched get an empty, pulsing bar.
- **Warning pulse** before you pull aggro (damage / healers), or on every enemy you have lost (tanks).
- **Optional threat % text**, with your lead over the next player on your target and focus.
- **Works in combat on Forever**, where the game hides exact threat numbers from addons: the bar hands them to the game to draw instead of reading them.

### Make it yours

Everything is in one window with a live preview (`/ti`):

- under or over the health bar, gap, sideways shift, width, height (by default 1.5× thinner than the health bar);
- rounded capsule or rectangle, 3D cylinder or flat fill, glass highlight, border, soft shadow, opacity, spark, smooth animation;
- every colour, the zone thresholds, zone shading and divider lines;
- show only in combat, only in a group, hide on enemies that are on you, skip trivial enemies;
- profiles per character, and a one-line export / import to back up or share your setup.

Type `/ti test` to put sample bars on the enemies around you and tune the look without a fight.

### Commands

- `/ti` (or `/threatindicator`): settings
- `/ti test`: sample bars on nameplates
- `/ti on` / `/ti off`: turn it on or off
- `/ti reset`: back to defaults
- `/ti profile [name]`: list, switch to or create a profile
- `/ti export`, `/ti import <line>`: share your settings as one line
- `/ti debug`: a short report to attach to bug reports

### Good to know

- Made for the default Blizzard nameplates. Other nameplate addons are not supported yet.
- The game gives the % lead text only for your target and focus; on other enemies you hold, the bar's length comes from the group's threat instead.
- While WoW Forever hides threat numbers in combat, the tank margin and the untouched-enemy bars need readable numbers: when they are hidden, held enemies show a full bar coloured by the hold status.
- Found a problem? Open an issue on GitHub with the output of `/ti debug`.
