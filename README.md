# Threat Indicator

<img src="docs/icon.png" width="96" align="right" alt="icon">

A thin, rounded threat bar under (or over) the health bar of every enemy nameplate you have threat on. Green, yellow, red, with the zones marked on the bar, so you see danger coming before it arrives.

Made for **World of Warcraft: Forever 1.60.1** (interface 16001) and the default Blizzard nameplates.

![preview](docs/preview.png)

*Top row: damage / healer view. Second row: tank view. Bottom: one bar up close.*

## What it shows

- **A bar only on enemies you have threat on.** Everything else stays clean.
- **The fill is your threat**, where 100% is the moment the enemy turns to you. The game works out the 110% melee / 130% ranged rule itself, so the number is right wherever you stand.
- **Three colour zones** (thresholds are yours to set) or a **smooth gradient**.
- **Zones visible ahead of the fill.** The empty part of the bar is faintly shaded in each zone's colour, with divider lines at the thresholds, so you can see how close you are to the dangerous part.
- **Three colour directions:**
  - *always green → red*: damage and healers. Red means the enemy is on you.
  - *always red → green*: tanks. Green means the enemy is held on you.
  - *by role* (default): tanks get red → green, damage and healers get green → red. The role is detected (group role, spec, stance or form) or set by hand.
- **Tanks:** the bar turns yellow while your hold is insecure (someone is catching up) and green once it is secure. This can be turned off.
- **Tanks see the whole pack, not just the target.** On every enemy you hold, the bar shows your margin over the closest player in the group: full = nobody near, shorter as someone catches up, pulsing when they are about to take it. The colour stays the "on you" colour, the same as on your target. Enemies fighting your group that you have no threat on get an empty, pulsing bar. Both can be turned off.
- **Warning pulse.** Damage and healers see it from a threat % you choose until the enemy turns to them. Tanks see it on every enemy they have lost.
- **Threat % as text** (optional). On your target and focus, while you hold the enemy, it shows your lead over the next player.

## Settings

`/ti` (or `/threatindicator`) opens the settings window with a live preview. It is also under Esc → Options → AddOns → Threat Indicator.

| Tab | What you can change |
|---|---|
| General | on/off, colour direction, role, only in combat, only in a group, hide on enemies that are on you, skip trivial (grey) enemies, refresh rate |
| Colors | 3 zones or gradient, gradient steps, where the middle and the last zone start, all three colours, background, zone shading and its strength, divider lines (width, colour), the tank's insecure-hold colour |
| Size & position | under or over the health bar, gap, sideways shift, width (% of the health bar and extra pixels), height (auto = health bar / 1.5, or fixed), draw level |
| Look | capsule or rectangle, cylinder (3D) or flat fill, glass highlight and its strength, border (width, colour), soft shadow (on/off, size, shift, colour), opacity, spark at the fill edge, smooth fill animation |
| Text & effects | threat %, text position, font size, outline, text colour, lead on target, warning pulse (threshold, colour) |
| Profiles | switch, create (as a copy of the current one) and delete profiles; export the profile as one line, import a line into this profile or as a new one |

### Profiles and sharing

Each character remembers its own profile, so a tank and a healer on the same account can each keep their own look. Your settings fit in one line such as `TI1:colorMode=g2r;widthPct=27:1a2b3c4d`: only what differs from the defaults is written, and a checksum catches a line that got cut. Paste it into the Profiles tab (or `/ti import <line>`) to load it, or share it with a friend.

Tick "Samples on real nameplates" (or type `/ti test`) to draw sample bars on the enemies around you and tune the look without a fight.

| Command | What it does |
|---|---|
| `/ti` | settings window |
| `/ti test` | sample bars on nameplates on/off |
| `/ti on`, `/ti off` | turn the addon on / off |
| `/ti reset` | reset every setting |
| `/ti profile` | list profiles; `/ti profile <name>` switches to it or creates it |
| `/ti export` | opens the Profiles tab with the export line selected, ready to copy |
| `/ti import <line>` | imports a line into the current profile |
| `/ti debug` | a short report for bug reports (client API, hidden values, the target's reading and the colour it should have) |

## How it works on Forever

In combat Forever may hand threat values to addons as hidden ("secret") values: addon code cannot compare them or do arithmetic on them. Threat Indicator never tries to:

- The fill is a `StatusBar` that gets the value as it is.
- The colour is picked by "gates": a `StatusBar` with a tiny range (`threshold − 0.001 … threshold`) is either full or empty, and a clip frame along its fill edge opens the layer of that colour. The game makes the comparison.
- Visibility, the warning pulse and "is it on you" work the same way (gates and `SetAlphaFromBoolean`).
- The text is written by `SetFormattedText`.
- The zone marks are status bars set to the thresholds, so no width is ever measured.

When the values are readable (out of combat, test mode, the preview), the colour is worked out in Lua and set directly. The gate idea comes from [Threat Box](https://github.com/jonlipin/threat-box) (MIT).

Nothing is written onto Blizzard's nameplate frames: the addon's own frames are only anchored to the health bar (`UnitFrame.HealthBarsContainer.healthBar`). Forbidden nameplates are skipped. If the client ever blocks something the addon does, it says so in chat and keeps a note in its saved data.

### Still to check in game

1. `/ti debug` in combat with an enemy targeted: which values are hidden (`secret`), and whether `SetAlphaFromBoolean`, `SetClipsChildren` and fill interpolation exist.
2. Enemy nameplates in dungeons: the bar should appear (`refused plates` in the report should be 0).
3. Colours and fill in combat while the values are hidden.
4. Tank detection (`tank: true` in the report).

## Development

```
luajit tests/run_tests.lua          # tests (a mock client with secret values)
luajit tools/make_textures.lua      # rebuild the bar textures in Media/
luajit tools/make_icon.lua          # rebuild the icon and the CurseForge avatar
luajit tools/render_preview.lua     # docs/preview.png from the textures
bash tools/package.sh               # dist/ThreatIndicator-<version>.zip
```

MIT License.
