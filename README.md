# WildMeter

> **[Download WildMeter 0.1.0 - Latest Stable](https://github.com/uncle-bone/WildMeter/releases/download/v0.1.0/WildMeter-0.1.0.zip)** ([release notes](https://github.com/uncle-bone/WildMeter/releases/tag/v0.1.0))

**Latest stable release: WildMeter 0.1.0 for WoW Forever 1.60.1 (interface 16001).** The package contains one install folder, `WildMeter`.

WildMeter is a standalone addon for World of Warcraft Forever. It controls the presentation of Blizzard's live damage meter without replacing its data collection. Blizzard's `C_DamageMeter` API and UI remain the data source and the renderer for protected combat values.

## What's new in 0.1.0

- WildMeter is now a standalone addon with its own saved settings (`WildMeterDB`). It started as the WildMeter module in WildSpark.
- Apply saved presentation settings to Blizzard's live damage meter: bar style, number display, class colors, icons, bar height, bar spacing, text scale, window alpha and background alpha.
- Open the WildMeter window with `/wm` or `/wildmeter`.
- Choose the metric and session for the next popout, open a second native meter window, show or hide the Blizzard meter, and reset settings.
- Guard Forever's secret specialization icon values in the native meter entry getters.
- Lua 5.1 syntax check passed. Live in-game behavior was not tested.

## Install

1. Download the ZIP and extract it.
2. Copy the `WildMeter` folder into your Forever client's `Interface/AddOns` folder. Do not install the ZIP file itself.
3. Restart the client or run `/reload`.
4. Enable WildMeter in the AddOns list.

If WildSpark is installed, disable its old WildMeter module or remove the old copy so only one WildMeter runs.

## Commands

- `/wm` or `/wildmeter` - open or close the WildMeter window.
- `/wm popout` - open the selected metric and session in a second Blizzard meter window.
- `/wm show` - show or hide Blizzard's damage meter.
- `/wm reset` - restore the default WildMeter settings.
- `/wm help` - print the command list.

## Limits

- WildMeter needs Blizzard's damage-meter API (`C_DamageMeter`) and the `DamageMeter` frame. If the client session does not provide them, the window shows that the API is unavailable and the meter buttons are disabled.
- WildMeter does not parse the combat log. It does not calculate, sort or replace combat values. Blizzard renders the protected values.
- Popouts use Blizzard's native secondary session windows. A popout needs one free meter window slot.

## Third-party notice

WildMeter adapts the Forever damage-meter category mapping and integration approach from Details! Damage Meter by Tercioo. The upstream license states "All rights reserved". See [`WildMeter/THIRD-PARTY-NOTICE.md`](WildMeter/THIRD-PARTY-NOTICE.md), which is included in the release ZIP.
