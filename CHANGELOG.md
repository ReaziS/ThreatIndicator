# Changelog

## 0.2.1

- Tank: every enemy that is on you now shows the "on you" colour, whether it is your target or not (0.2.0 turned it yellow once the target was cleared). How close the group is shows in the bar's length and the pulse only.
- /ti debug lists each enemy with a bar, with what it reads and who is closest.

## 0.2.0

- Tank: on every enemy you hold (not only the target), the bar shows your margin over the closest player in the group; yellow when they get near, pulse when they are about to take it.
- Tank: enemies fighting your group that you have no threat on get an empty, pulsing bar.
- Both in General, on by default.

## 0.1.0

First version.

- A rounded threat bar under (or over) the health bar of every enemy nameplate you have threat on.
- Colours in 3 zones or a smooth gradient; green -> red, red -> green, or by role (tanks get red -> green).
- Tank: middle colour while the hold is insecure, green when secure.
- Zones visible ahead of the fill: a faint shade of each zone on the empty bar and divider lines at the thresholds.
- Warning pulse, threat % text (with your lead on target and focus), spark at the fill edge, smooth fill.
- Soft shadow around the bar (size, shift and colour adjustable, can be turned off).
- Profiles: one per character, create / switch / delete, and a one-line export / import string. Settings saved by an earlier build move into the "Default" profile.
- Settings window with a live preview and five tabs; samples on real nameplates (/threatindicator test).
- Works while WoW Forever hides threat numbers in combat: the game draws and compares them.
