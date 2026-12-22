# WildMeter

> **[Download WildMeter 1.0.1 - Latest Stable](https://github.com/uncle-bone/WildMeter/releases/download/v1.0.1/WildMeter-1.0.1.zip)** ([release notes](https://github.com/uncle-bone/WildMeter/releases/tag/v1.0.1))

**Latest stable release: WildMeter 1.0.1 for World of Warcraft Forever (interface 16001).** The package contains one install folder, `WildMeter`.

WildMeter is a live damage meter and threat meter for World of Warcraft Forever (interface 16001). It uses Blizzard's damage meter API (`C_DamageMeter`) instead of the combat log, so it shows live data during combat instead of hiding it.

## Downloads

Install the `WildMeter` folder from the ZIP into your `Interface/AddOns` folder. Do not install the ZIP file itself.

Release: https://github.com/uncle-bone/WildMeter/releases/tag/v1.0.1

Download: https://github.com/uncle-bone/WildMeter/releases/download/v1.0.1/WildMeter-1.0.1.zip

All releases: https://github.com/uncle-bone/WildMeter/releases

## What it does

- **Damage meter window** with the look of Details! Damage Meter: dark translucent window, class-colored bars, class icons, white shadowed text, title bar buttons and a live session timer.
- **Every Blizzard meter type**: Damage Done, DPS, Healing Done, HPS, Absorbs, Interrupts, Dispels, Damage Taken, Avoidable Damage Taken, Deaths, Enemy Damage Taken.
- **Sessions**: Current, Overall, and past sessions from Blizzard's available session list.
- **Live in combat**: the rows use the order that Blizzard's API already sorts, and values go straight into the bars and text. WildMeter does not sort or do math on secret values in combat.
- **After the fight**: values become readable, so rows also show percent share and the spell details window works.
- **Spell details**: click a row to see its spell list with icons, bars and values. In combat, if the source ID is secret, the window opens by itself when combat ends.
- **Death recap**: click a death row in the Deaths view to open the Blizzard death recap.
- **Threat meter window** modeled on Details! Tiny Threat: group members' threat on your target, role icons, class colors or threat colors, absolute mode, pull bars when values are readable, focus target option and update speed.
- **Readable out of combat, alive in combat** by design. Nothing is hidden or turned off in combat.

## Install

1. Download `WildMeter-1.0.1.zip`.
2. Extract the `WildMeter` folder into `World of Warcraft/_retail_/Interface/AddOns/` (or your Forever AddOns folder).
3. Restart the game or type `/reload`.

## Commands

Type `/wm` or `/wildmeter`.

| Command | Action |
| --- | --- |
| `/wm` | Show or hide the damage meter |
| `/wm show` / `/wm hide` | Show or hide the damage meter |
| `/wm reset` | Reset all Blizzard combat sessions |
| `/wm type <name>` | Change meter type (`damage`, `dps`, `healing`, `hps`, `absorbs`, `interrupts`, `dispels`, `damagetaken`, `avoidable`, `deaths`, `enemydamagetaken`) |
| `/wm session overall` / `/wm session current` | Change the session |
| `/wm lock` / `/wm unlock` | Lock or unlock window move and resize |
| `/wm threat` | Turn the threat meter on or off |
| `/wm threat always` | Also show the threat meter out of combat |
| `/wm threat focus` | Track the focus target instead of the target |
| `/wm threat class` | Use class colors on threat bars |
| `/wm threat absolute` | Show absolute threat percentages (110% melee, 130% ranged) |
| `/wm threat pull` | Turn pull bars on or off |
| `/wm threat speed <0.1-3>` | Set the update speed in seconds |
| `/wm threat lock` / `/wm threat unlock` | Lock or unlock the threat window |
| `/wm status` | Show current settings and API status |
| `/wm help` | Show the command list |

Window controls: drag the title bar to move a window, drag the bottom-right corner to resize it, use the mouse wheel to scroll rows, and close a window with the X button.

## Secret values in combat

WoW Forever marks damage meter and threat values as secret during combat. WildMeter follows the secret value rules:

- Secret text and numbers go only into widgets that accept them (`FontString:SetText`, `StatusBar:SetValue`, `StatusBar:SetMinMaxValues`).
- No sorting, adding, comparing or table keys with secret values.
- Percent share, spell details and sorting of the threat window run only when the values are plain.

## Not included

- WildMeter does not parse the combat log and does not store fight history beyond what Blizzard's API gives.
- WildMeter does not change Blizzard's own damage meter window. You can use both at the same time.

## Links

- Addon folder: [`WildMeter/`](WildMeter/)
- Release: https://github.com/uncle-bone/WildMeter/releases/tag/v1.0.1
- Download: https://github.com/uncle-bone/WildMeter/releases/download/v1.0.1/WildMeter-1.0.1.zip
- Research notes on Blizzard's damage meter and Forever secret rules: [`docs/research/BLIZZARD-DAMAGE-METER.md`](docs/research/BLIZZARD-DAMAGE-METER.md)
- Old imported WildMeter 0.1.0 code from WildSpark (reference only, not the new addon): [`archive/imported-wildmeter-0.1.0`](archive/imported-wildmeter-0.1.0)

## Test status

Lua 5.1 syntax check and mock API tests passed. Live in-game behavior was not tested by the author.
