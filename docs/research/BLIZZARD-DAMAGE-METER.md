# Blizzard's in-game damage meter: research notes

Researched 2026-12-22 for the new WildMeter addon. Target: WoW Forever 1.60.1 (interface 16001, client build 1.60.1.71542, commit `d3c9f5a2632e742b0314bd01ac547abf30d4b8f5`).

Nothing in this document was tested in the live game client. Sections mark what is Blizzard documentation, what is Blizzard UI source code, and what is third-party research.

Sources:

- Forever 1.60.1 API dataset in the local `wow-addon-api` tool (Blizzard generated documentation, builds 71542; cites the same `Gethe/wow-ui-source` commit `d3c9f5a26...`).
- `Blizzard_DamageMeter` UI source at that commit: `Interface/AddOns/Blizzard_DamageMeter/` (`DamageMeter.lua`, `DamageMeterEntry.lua`, `DamageMeterSessionWindow.lua`, `DamageMeterSourceWindow.lua`, `DamageMeter.xml` files, `DamageMeterConstants.lua`, `Camelot/DamageMeterEntryOverrides.lua`).
- Forever secret-value research: `ericosg/wow-forever-addons` `kb/research/secret-values-and-restrictions.md` (2026-11-25, build 71037).
- Blizzard news post "Combat Philosophy and Addon Disarmament in Midnight" (2025-11-13).
- `uncle-bone/FWoW-Research` (`research/addon-development/FOREVER-ADDON-ENGINEERING-HANDBOOK.md` and other addon-development notes). The FWoW-Research data export has no damage-meter dataset; its API export (`data/api.jsonl`) only lists `C_DamageMeter` as a name.
- Third-party meter code and notes: Recount `Tracker_DamageMeter.lua`, TomoDamageMeter CurseForge notes, Details! CurseForge notes, `Amadeus-/WoWAddonDevGuide` (treat its claims with care).
- The previous WildMeter module in WildSpark (last code at commit `a115ab10`), archived here at `archive/imported-wildmeter-0.1.0/`.

---

## 1. Short answer for WildMeter

Blizzard's built-in damage meter is an addon named `Blizzard_DamageMeter`. It reads a C API, `C_DamageMeter`, and draws its own windows. The C API also loads on WoW Forever (`camelot`), not only on retail (`standard`).

During combat, the C API returns **secret values** to addon code. All addon code is tainted, so WildMeter cannot compare, add, sort, take the length of, or use a secret value as a table key. This is the "hidden in combat" limit that other meters hit.

A live in-combat meter is still possible, because of how the API is built:

1. `C_DamageMeter.GetCombatSessionFromType(sessionType, damageMeterType)` returns `combatSources` **already sorted** (highest first). The array index is a plain number.
2. Some fields are **never secret**: `classFilename`, `isLocalPlayer`, `deathRecapID`, `classification`, `sourceCreatureID`, `sourceDisplayType`. They drive icons, colors, row order, and "is this me" logic.
3. Secret values can be **passed straight into display widgets** that accept secrets from tainted code: `FontString:SetText`, `FontString:SetTextToFit`, `FontString:SetFormattedText`, `StatusBar:SetValue`, `StatusBar:SetMinMaxValues`, `Region:SetAlphaFromBoolean`, `Texture:SetTexture`.
4. Formatting helpers accept secrets: `..`, `string.format`, `AbbreviateLargeNumbers`. The result is a secret string, which goes straight into `FontString:SetText`.
5. **After combat** the same functions return plain values. Then WildMeter can sort, compute percentages, sum, store snapshots, and keep history.

So: restyle and show live values by piping secrets into widgets; do math only when values are not secret. Do not hide rows in combat. Show them in API order.

---

## 2. What `Blizzard_DamageMeter` is

Source facts (Blizzard UI code, Forever commit):

- Folder: `Interface/AddOns/Blizzard_DamageMeter`.
- TOC: `## AllowLoadGameType: standard, camelot`, `## LoadSavedVariablesFirst: 1`, `## SavedVariablesPerCharacter: DamageMeterPerCharacterSettings`, `## Dependencies: Blizzard_EditMode`.
- Files:
  - `DamageMeterConstants.lua`
  - `DamageMeterEntry.lua`, `DamageMeterEntry.xml`
  - `Camelot/DamageMeterEntryOverrides.lua` (Forever only: `ShouldShowClassification()` returns false)
  - `DamageMeterSettingsDropdownButton.lua/.xml`
  - `DamageMeterSourceWindow.lua/.xml` (the per-source spell breakdown window)
  - `DamageMeterSessionWindow.lua/.xml` (the main list window)
  - `DamageMeter.lua/.xml` (the `DamageMeter` frame, settings API, window management)
- Constants: `DAMAGE_METER_DEFAULT_BAR_HEIGHT = 25`, `DAMAGE_METER_DEFAULT_BAR_SPACING = 4`, text size multiplier `0.01`, transparency multiplier `0.01`.
- Saved per character: `DamageMeterPerCharacterSettings.windowDataList`, `windowDataList` entries carry `damageMeterType`, `sessionType`, `sessionID`.
- Max session windows: `MAX_DAMAGE_METER_SESSION_WINDOWS = 3` (one primary plus up to two secondaries created by `ShowNewSecondarySessionWindow`).
- Enable CVar: `DAMAGE_METER_ENABLED_CVAR` (checked by `DamageMeterMixin:ShouldBeShown()`; the meter does not show while that CVar is false, even if `C_DamageMeter` itself is available).
- Visibility: `DamageMeterMixin.visibility` uses `Enum.DamageMeterVisibility` (`Always`, `InCombat`, `Hidden`, `InGroup`). The primary window's position and size are owned by Edit Mode; secondary windows can be moved and resized.

`DamageMeterMixin` (on the global `DamageMeter` frame) calls into `C_DamageMeter` and exposes settings:

- Window management: `GetWindowDataList()`, `GetSessionWindow(index)`, `ForEachSessionWindow(func, ...)`, `GetPrimarySessionWindow()`, `GetMaxSessionWindowCount()`, `GetCurrentSessionWindowCount()`, `CanShowNewSecondarySessionWindow()`, `ShowNewSecondarySessionWindow()`, `GetAvailableSecondaryWindowDataIndex()`, `GetAvailableSecondarySessionWindowIndex()`, `GetSessionWindowData(window)`, `HideSessionWindow(window)`, `HideAllSessionWindows()`, `CanHideSessionWindow(window)`, `CanMoveOrResizeSessionWindow(window)`.
- Per-window settings: `SetSessionWindowDamageMeterType(window, type)`, `GetSessionWindowDamageMeterType(window)`, `SetSessionWindowSessionID(window, sessionType, sessionID)`, `SetSessionWindowLocked(window, bool)`, `SetSessionWindowNonInteractive(window, bool)`, `SetSessionWindowMinimized(window, bool)`.
- Display settings: `SetUseClassColor`, `SetBarHeight`, `SetBarSpacing`, `SetTextScale`/`SetTextSize`, `SetWindowAlpha`/`SetWindowTransparency`, `SetShowBarIcons`, `SetStyle`, `SetNumberDisplayType`, `SetBackgroundAlpha`/`SetBackgroundTransparency`, with matching getters.
- Visibility/lifecycle: `ShouldBeShown()`, `UpdateShownState()`, `RefreshLayout()`, `SetIsEditing(bool)`, `IsEditing()`.

Event handling in the Blizzard window:

- `DamageMeter.lua` listens to `PLAYER_IN_COMBAT_CHANGED`, `PLAYER_LEVEL_CHANGED`, `GROUP_JOINED`, `GROUP_LEFT`, a `CVarCallbackRegistry` callback for the enabled CVar, and `VARIABLES_LOADED`.
- Each session window registers `DAMAGE_METER_COMBAT_SESSION_UPDATED`, `DAMAGE_METER_RESET`, `DAMAGE_METER_CURRENT_SESSION_UPDATED` while shown.
- On `DAMAGE_METER_COMBAT_SESSION_UPDATED(type, sessionID)`, Blizzard's comment says two events are dispatched: one for the overall session and one for the current session with its `sessionID`. The window processes one of them to avoid double work.
- On `DAMAGE_METER_CURRENT_SESSION_UPDATED`, only a window on the `Current` session type refreshes.
- On `DAMAGE_METER_RESET`, the window rebuilds and discards scroll position.

How the live window refreshes:

- `DamageMeterSessionWindowMixin:Refresh(retainScrollPosition)` calls `GetCombatSession()` -> `C_DamageMeter.GetCombatSessionFromType(sessionType, damageMeterType)` (or `FromID` for historical sessions; or a fake Edit Mode session table while editing).
- `BuildDataProvider(combatSession)` loops `ipairs(combatSession.combatSources)`, sets helper fields on each source (`maxAmount`, `sessionTotalAmount`, `index = i`, `showsValuePerSecondAsPrimary`, `suppressIcon`, `suppressValuePerSecond`, `damageMeterType`), and inserts it into a `CreateDataProvider()` for the ScrollBox.
- The engine returns `combatSources` already sorted by amount. Blizzard does not call `table.sort` on them.
- A pinned "local player" row is shown when the player's row is outside the visible scroll range (`EnsureLocalPlayerPresent`, `ShowLocalPlayerEntry`).
- The session timer uses `C_DamageMeter.GetSessionDurationSeconds(sessionType)` in `OnUpdate` only when needed.
- Rows are `DamageMeterEntryTemplate` buttons (StatusBar with `UI-HUD-CoolDownManager-Bar` texture, icon frame, Name and Value fontstrings). Each row is one source (or one spell in the source breakdown window).
- Clicking a source row opens `DamageMeterSourceWindow`, which calls `C_DamageMeter.GetCombatSessionSourceFromType(sessionType, damageMeterType, sourceGUID, sourceCreatureID)` and lists `combatSpells`. A row with a `deathRecapID` opens `OpenDeathRecapUI(deathRecapID)` instead.
- Entry mixins (`DamageMeterEntryMixin` and subclasses) format values with `AbbreviateLargeNumbers(value)`, `Round`, `string.format` using global `DAMAGE_METER_ENTRY_FORMAT_*` strings, and set `StatusBar:SetMinMaxValues(0, maxValue)` / `SetValue(value)`. Blizzard runs untainted, so it also computes percentage (`value / sessionTotalAmount`) for the `Complete` number mode.
- `UpdateIcon()` calls `GetIconAtlasElement()` / `GetIconTexture()`. `DamageMeterSourceEntryMixin:GetIconAtlasElement` compares `self.specIconID ~= 0` and `#self.classFilename`. `DamageMeterEntryMixin:GetIconTexture` compares `self.specIconID == 0`. On Forever, `specIconID` is a secret value, so these comparisons error when a tainted addon triggers them. This was the source of the old WildSpark WildMeter taint errors. The archived WildMeter module guards those mixin getters (see section 7).

Row helpers on the entry mixins (useful to copy as design ideas, not to call on Blizzard frames):

- `GetIcon`, `GetStatusBar`, `GetStatusBarTexture`, `GetName`, `GetValue`, `GetBackground`, `GetBackgroundEdge`, `GetBackgroundRegions`.
- `UpdateIcon`, `UpdateName`, `UpdateValue`, `UpdateStatusBar`, `UpdateStatusBarColor`, `UpdateStyle`, `SetBarHeight`, `SetTextScale`, `SetShowBarIcons`, `SetStyle`, `SetNumberDisplayType`, `SetBackgroundAlpha`.
- `DamageMeterSourceEntryMixin`: `Init(combatSource)`, `GetIconAtlasElement`, `GetNameText`, `GetValueText`, `GetStatusValue`, `GetMaxStatusValue`, `ShouldShowBarIcons`.
- `DamageMeterSpellEntryMixin`: `Init(combatSpell)`, `GetSpellID`, `GetIconTexture`, `GetNameText`, `GetUnitNameText`, tooltip `SetSpellByID(spellID)`.
- Forever override: classification icons are hidden (`ShouldShowClassification() -> false`).

There are also globals used by Blizzard's window code that WildMeter should not depend on unless present in the client: `DAMAGE_METER_ENABLED_CVAR`, `DAMAGE_METER_ENTRY_FORMAT_MINIMAL/COMPACT/COMPLETE/COMPLETE_NO_PARENTHESIS`, `DAMAGE_METER_SOURCE_NAME`, `DAMAGE_METER_CATEGORY_*`, `DAMAGE_METER_TYPE_*`, `DAMAGE_METER_STATUS_BAR_*_COLOR`, `DAMAGE_METER_SPELL_ENTRY_*`.

---

## 3. Forever 1.60.1 API reference (`wow-addon-api` build 71542)

### 3.1 `C_DamageMeter` functions

| Function | Arguments | Returns | Secret metadata |
| --- | --- | --- | --- |
| `C_DamageMeter.IsDamageMeterAvailable()` | none | `isAvailable` (bool), `failureReason` (string) | none |
| `C_DamageMeter.GetAvailableCombatSessions()` | none | array of `DamageMeterAvailableCombatSession` | none |
| `C_DamageMeter.GetCombatSessionFromType(sessionType, type)` | `DamageMeterSessionType`, `DamageMeterType` | `DamageMeterCombatSession` | `SecretWhenInCombat`, `SecretArguments = AllowedWhenUntainted` |
| `C_DamageMeter.GetCombatSessionFromID(sessionID, type)` | number, `DamageMeterType` | `DamageMeterCombatSession` | `SecretWhenInCombat`, `SecretArguments = AllowedWhenUntainted` |
| `C_DamageMeter.GetCombatSessionSourceFromType(sessionType, type, sourceGUID?, sourceCreatureID?)` | session type, meter type, optional GUID and creature ID | `DamageMeterCombatSessionSource` | `SecretWhenInCombat`, `SecretArguments = AllowedWhenUntainted` |
| `C_DamageMeter.GetCombatSessionSourceFromID(sessionID, type, sourceGUID?, sourceCreatureID?)` | session ID, meter type, optional GUID and creature ID | `DamageMeterCombatSessionSource` | `SecretWhenInCombat`, `SecretArguments = AllowedWhenUntainted` |
| `C_DamageMeter.GetSessionDurationSeconds(sessionType)` | `DamageMeterSessionType` | `durationSeconds` (number, nilable) | `SecretArguments = AllowedWhenUntainted` |
| `C_DamageMeter.ResetAllCombatSessions()` | none | none | none |

Forever-documented events:

| Event | Payload | Notes |
| --- | --- | --- |
| `DAMAGE_METER_COMBAT_SESSION_UPDATED` | `type` (`DamageMeterType`), `sessionID` (number) | Unique event. Fires for a completed or changed combat session. |
| `DAMAGE_METER_CURRENT_SESSION_UPDATED` | none | Unique event. The current session changed. |
| `DAMAGE_METER_RESET` | none | Unique event. All sessions were cleared. |

Other relevant events from the client: `PLAYER_REGEN_DISABLED` (combat start), `PLAYER_REGEN_ENABLED` (combat end), `PLAYER_IN_COMBAT_CHANGED` (used by `DamageMeter.lua`), `ADDON_RESTRICTION_STATE_CHANGED(type, state)` (see section 5).

### 3.2 Enumerations

`Enum.DamageMeterType` (Forever build 71542):

| Value | Name |
| --- | --- |
| 0 | `DamageDone` |
| 1 | `Dps` |
| 2 | `HealingDone` |
| 3 | `Hps` |
| 4 | `Absorbs` |
| 5 | `Interrupts` |
| 6 | `Dispels` |
| 7 | `DamageTaken` |
| 8 | `AvoidableDamageTaken` |
| 9 | `Deaths` |
| 10 | `EnemyDamageTaken` |

`Enum.DamageMeterSessionType`: `Overall = 0`, `Current = 1`, `Expired = 2`.

`Enum.DamageMeterStyle`: `Default = 0`, `Thin = 1`, `Bordered = 2`, `FullBackground = 3`.

`Enum.DamageMeterNumbers`: `Minimal = 0`, `Compact = 1`, `Complete = 2`.

`Enum.DamageMeterVisibility`: `Always = 0`, `InCombat = 1`, `Hidden = 2`, `InGroup = 3`.

`Enum.DamageMeterSourceDisplayType`: `None = 0`, `Ally = 1`, `Enemy = 2`.

`Enum.DamageMeterSpellDetailsDisplayType`: `SpellCasted = 0`, `UnitSpecificSpellCasted = 1`, `SpellAffected = 2`, `Deaths = 3`, `EnemyDamageTaken = 4`.

`Enum.DamageMeterStorageType`: `Damage = 0`, `HealingAndAbsorbs = 1`, `Absorbs = 2`, `Interrupts = 3`, `Dispels = 4`, `DamageTaken = 5`, `AvoidableDamageTaken = 6`, `Deaths = 7`, `EnemyDamageTaken = 8`.

`Enum.DamageMeterCombineSessionType`: `None = 0`, `ChallengeMode = 1`, `Arena = 2`, `ArenaMultiRound = 3`.

`Enum.DamageMeterOverrideType`: `Ignore = 0`, `AllowFriendlyFire = 1`, `RedirectSourceToOwner = 2`, `RedirectSourceToAuraCaster = 3`, `IgnoreForAbsorbSpell = 4`.

### 3.3 Structures and field secrecy

`DamageMeterAvailableCombatSession`: `sessionID` (number), `name` (cstring), `durationSeconds` (number, nilable).

`DamageMeterCombatSession`:
- `combatSources` (array of `DamageMeterCombatSource`)
- `maxAmount` (number, default 0)
- `totalAmount` (number, default 0)
- `durationSeconds` (number, nilable; method name in docs is spelled `durationSeconds` in the LUA files and shown as `durationSeconds` in the Forever tool output; Blizzard's own session timer code reads `combatSession.durationSeconds`)

`DamageMeterCombatSource` (Forever 1.60.1 metadata):

| Field | Type | Secrecy in Forever 1.60.1 |
| --- | --- | --- |
| `sourceGUID` | WOWGUID, nilable | ConditionalSecret |
| `sourceCreatureID` | number, nilable | not marked secret |
| `name` | cstring | ConditionalSecret |
| `classFilename` | cstring | NeverSecret |
| `specIconID` | fileID | SecretValue (Forever docs) |
| `totalAmount` | number | secret when the call is secret |
| `amountPerSecond` | number | secret when the call is secret |
| `isLocalPlayer` | bool | NeverSecret |
| `deathRecapID` | number | NeverSecret |
| `deathTimeSeconds` | number | secret when the call is secret |
| `classification` | cstring | NeverSecret |
| `sourceDisplayType` | `DamageMeterSourceDisplayType` | secret when the call is secret |
| `factionGroup` | cstring, nilable | not marked secret |

Note: the retail `live` mirror of the same file lists `specIconID` as `NeverSecret`, but the Forever 1.60.1 dataset marks it `SecretValue`, and the old WildSpark WildMeter code confirmed spec icon IDs are secret on Forever. Treat `specIconID` as secret on Forever.

`DamageMeterCombatSessionSource`:
- `combatSpells` (array of `DamageMeterCombatSpell`)
- `maxAmount` (number)
- `totalAmount` (number)

`DamageMeterCombatSpell`:
- `spellID` (number)
- `totalAmount` (number)
- `amountPerSecond` (number)
- `creatureName` (cstring)
- `overkillAmount` (number)
- `isAvoidable` (bool)
- `isDeadly` (bool)
- `combatSpellDetails` (`DamageMeterCombatSpellUnitDetails`)

`DamageMeterCombatSpellUnitDetails`:
- `unitName` (cstring)
- `unitClassFilename` (cstring, NeverSecret)
- `classification` (cstring, NeverSecret)
- `isPet` (bool)
- `isMob` (bool)
- `amount` (number)
- `specIconID` (fileID, NeverSecret in the retail live mirror; treat as possibly secret on Forever)

---

## 4. How Forever's secret system applies to the meter

Sources: Forever API metadata plus `ericosg/wow-forever-addons` secret-value research (build 71037) and Blizzard's Midnight addon-disarmament posts.

### 4.1 Core rules

- Secret restrictions are active on Forever. Test with `C_Secrets.HasSecretRestrictions()`.
- All addon code is tainted. There is no way for an addon to become untainted, so "AllowedWhenUntainted" secret arguments are never available to us.
- A secret value can be stored, passed to Lua functions, concatenated, formatted with `string.format`/`..`, and passed to APIs marked `SecretArguments = AllowedWhenTainted`.
- Tainted code cannot do arithmetic, comparisons, `#`, table key use, indexing a secret, calling a secret, or `if` on a secret boolean.
- Results of allowed string operations on secrets stay secret. A secret passed to a widget setter makes that widget carry a secret aspect; the matching getters then return secrets too.
- SavedVariables drop secret values (they are written as `nil`). Sanitize with `scrubsecretvalues` / `issecretvalue` before saving.
- Combat log: `COMBAT_LOG_EVENT_UNFILTERED` / `COMBAT_LOG_EVENT` registration errors on Forever. `CombatLogGetCurrentEventInfo` is not available to addons. Do not design WildMeter around the combat log.

### 4.2 Helper functions

`issecretvalue(v)`, `hasanysecretvalues(...)`, `canaccessvalue(v)`, `canaccessallvalues(...)`, `canaccesssecrets()`, `issecrettable(t)`, `canaccesstable(t)`, `scrubsecretvalues(...)`, `secretwrap(...)` (test helper), `type(v)` (returns the real type), `C_Secrets.*`, `C_RestrictedActions.IsAddOnRestrictionActive(type)`, `C_RestrictedActions.GetAddOnRestrictionState(type)`.

`Enum.AddOnRestrictionType`: `Combat = 0`, `Encounter = 1`, `ChallengeMode = 2`, `PvPMatch = 3`, `Map = 4`, `Chat = 5`.

### 4.3 Widget setters verified for Forever 1.60.1 build 71542

From the local `wow-addon-api` dataset:

| API | Metadata in Forever 71542 | Side effect |
| --- | --- | --- |
| `FontString:SetText(text)` | `SecretArguments = AllowedWhenTainted` | adds `Enum.SecretAspect.Text` |
| `FontString:SetTextToFit(text)` | `AllowedWhenTainted` | adds `Text` aspect |
| `FontString:SetFormattedText(fmt, ...)` | `AllowedWhenTainted` (per secret-value research) | adds `Text` aspect |
| `FontString:SetTextColor(r,g,b,a)` | `AllowedWhenTainted` | adds `VertexColor`, `Alpha` |
| `StatusBar:SetValue(value, interpolation?)` | `AllowedWhenTainted` | adds `Enum.SecretAspect.BarValue` (interpolation must be plain) |
| `StatusBar:SetMinMaxValues(min, max)` | `AllowedWhenTainted` (same API group; verify call in game) | adds `BarValue` |
| `TextureBase:SetTexture(asset)` | `AllowedWhenTainted` | texture may be a secret fileID |
| `Region:SetAlphaFromBoolean(bool, alphaIfTrue, alphaIfFalse)` | per secret-value research | adds `Alpha` |
| `Button:SetText(text)` | `AllowedWhenUntainted` - NOT for us | - |
| `FontString:SetTextScale`, `SetTextHeight`, `SetWidth`, `SetPoint`, `SetHeight` with secret numbers | `AllowedWhenUntainted` - NOT for us | - |

Formatting:

- `AbbreviateLargeNumbers(number, options?)` -> string, `SecretArguments = AllowedWhenTainted`; the result is a secret string when the input is secret.
- `..` and `string.format` on secret values are allowed; results are secret strings. The old claim that `pcall(string.format, ...)` "extracts" a secret as a normal string is not supported by Blizzard's documentation (the string stays secret) and must not be relied on.

### 4.4 What this means in practice

Inside combat, for each source row WildMeter can:

- know its position (`i` from `ipairs`) and whether it is the local player (`source.isLocalPlayer`, plain);
- know its class (`source.classFilename`, plain) -> class color and class atlas;
- show the name (`source.name`, secret string) directly: `nameFontString:SetText(source.name)`;
- show the amount (`source.totalAmount`, secret number): `valueFontString:SetText(AbbreviateLargeNumbers(source.totalAmount))` or `string.format("%s", source.totalAmount)` -> pass to `SetText`;
- draw the bar: `bar:SetMinMaxValues(0, session.maxAmount); bar:SetValue(source.totalAmount)`. Both numbers can be secret;
- use `source.specIconID` (secret on Forever) only by passing it to `Texture:SetTexture`; do not compare it to `0`;
- use `source.deathRecapID ~= 0` (plain) for death rows and `OpenDeathRecapUI`;
- show the session timer if `GetSessionDurationSeconds` returns plain numbers (verify).

Inside combat, WildMeter cannot:

- sort rows (already sorted by the API), compute percentage share, convert amounts to numbers, compare amounts, compare names, or decide "show only > X";
- call `table.sort`, use source names or secret GUIDs as table keys, or take `#` of a secret string (`#source.name` errors);
- auto-size a frame from a fontstring that holds secret text (`GetStringWidth()` becomes secret);
- anchor other frames to a secret-bearing widget (secret anchors propagate down);
- rely on Blizzard's entry mixin getters that compare `specIconID` (see section 7).

Outside combat (after `PLAYER_REGEN_ENABLED`, or when `issecretvalue(value)` is false):

- all fields become plain; WildMeter can sort, compute shares, sum totals, store history, format normally, build "after fight" summaries.

---

## 5. Practical design notes for the new WildMeter

Goal: "show all live information during combat instead of hiding it".

Recommended approach: own display frames fed directly by `C_DamageMeter`.

1. Poll/refresh on events: `DAMAGE_METER_COMBAT_SESSION_UPDATED`, `DAMAGE_METER_CURRENT_SESSION_UPDATED`, `DAMAGE_METER_RESET`, plus `PLAYER_REGEN_ENABLED` for the readable post-combat pass. Blizzard's own window does not poll with OnUpdate; it refreshes on those events and keeps a ScrollBox.
2. For each refresh: `local session = C_DamageMeter.GetCombatSessionFromType(sessionType, meterType)`; call it only when `C_DamageMeter.IsDamageMeterAvailable()` is true. `combatSources` is sorted. Build rows in order. Never `table.sort` in combat.
3. Keep rows as pooled plain frames; each row: StatusBar (bar), icon Texture, name FontString, value FontString. Use `BarTexture` atlas `UI-HUD-CoolDownManager-Bar` and background `ui-damagemeters-bar-shadowbg` for a Blizzard-like look, or own textures.
4. Use only secret-accepting setters in the live path (section 4.3). Guard every value with `issecretvalue` when deciding whether logic is allowed:
   ```lua
   local amount = source.totalAmount
   bar:SetMinMaxValues(0, session.maxAmount)
   bar:SetValue(amount)
   value:SetText(AbbreviateLargeNumbers(amount))
   if issecretvalue(source.name) then
       name:SetText(source.name)
   else
       -- out of combat: truncate, color, compare, cache, etc.
   end
   ```
5. Colors from `source.classFilename` (plain): `RAID_CLASS_COLORS[source.classFilename]`. Creatures have an empty classFilename; use `sourceCreatureID ~= nil` and a creature color.
6. Icons: class atlas via `GetClassAtlas(source.classFilename)` when the class is known; on Forever `specIconID` is secret, so either skip it or pass it straight to `Texture:SetTexture(source.specIconID)` (no comparisons). If calling Blizzard's own `DamageMeterEntryMixin` getters from tainted code, install the guard from the archived WildMeter first.
7. Spell breakdown: clicking a row calls `C_DamageMeter.GetCombatSessionSourceFromType(sessionType, meterType, sourceGUID, sourceCreatureID)` (GUID may be secret; pass it back as is if the API allows - docs say secret arguments allowed only when untainted, so test this in game; if forbidden, use the source's plain `sourceCreatureID`, or look the row up via the session table only when values are plain). Each `combatSpells` entry has plain `spellID` (for `C_Spell.GetSpellName(spellID)` and `C_Spell.GetSpellTexture(spellID)`) and secret amounts.
8. Do not force Blizzard's native meter to refresh from tainted code to get data. The old WildMeter module did that and hit secret-value taint errors inside Blizzard's own getters. Read the API directly instead; if the user also wants Blizzard's native window restyled, leave that to Blizzard's Edit Mode and only use its safe settings API, or better, provide our own window.
9. Second windows: if needed, Blizzard's `DamageMeter:ShowNewSecondarySessionWindow()` and `SetSessionWindowDamageMeterType` / `SetSessionWindowSessionID` exist, but they mutate Blizzard's saved window list and trigger native refreshes. Prefer WildMeter's own windows.
10. Use `C_Secrets.HasSecretRestrictions()` and feature-detect `issecretvalue`; keep a fallback path for clients without secret values (then all logic is allowed out of combat too).
11. Test out of combat with `secretwrap(42)` to simulate secrets, and with the restriction-testing CVars listed in the secret-value research (they do not persist across restarts).
12. Do not store secrets in `WildMeterDB`. Snapshot only after values are plain.

Open points that need a live client test:

- Which exact events fire during a fight (per hit, per second, on target change) and how often the current-session event fires.
- Whether values are secret in the open world as well as in instances, and whether an active keystone/encounter restriction changes it.
- Whether `GetSessionDurationSeconds` returns a plain number in combat.
- Whether `GetCombatSessionSourceFromType` accepts a secret `sourceGUID` from addon code in combat (docs say `AllowedWhenUntainted` for secret arguments; if it errors, pass `sourceCreatureID` or call it only with plain data).
- Whether `specIconID` returns a usable fileID through `Texture:SetTexture` when secret.
- The real `failureReason` text from `IsDamageMeterAvailable()` and how the enabled CVar interacts with it.

---

## 6. What other meters do

- Recount has a `Tracker_DamageMeter.lua` built on `C_DamageMeter` for WoW 12.0+. It keeps raw secret values only for UI text, builds synthetic non-secret numbers from the sorted `combatSources` index for bar scaling/sorting, and refreshes from the same API events. This confirms that "API order + direct secret display" is the workable pattern.
- TomoDamageMeter (CurseForge) uses `C_DamageMeter` and the secret model, no combat-log parsing, with short-lived snapshots for history.
- Details! notes say Blizzard's secret restrictions strip/re-seal data inside instances, and that some data becomes readable when the restriction lifts outside instances. Its live updates on Forever rely on the same native API.
- The previous WildSpark WildMeter module did not draw rows; it only changed Blizzard's native meter settings and hit taint errors (sections 2 and 7).

---

## 7. What the archived WildMeter 0.1.0 already learned (reference)

The archived module (`archive/imported-wildmeter-0.1.0/WildMeter/WildMeter.lua`, from WildSpark commit `a115ab10`) documents two real Forever problems:

1. Forever marks `DamageMeterEntryMixin.specIconID` as a secret value. Blizzard's stock getters compare it to `0` without an `issecretvalue` guard, so any tainted addon-triggered refresh can raise a Lua error. The archive installs guards on `DamageMeterEntryMixin.GetIconTexture`, `DamageMeterSourceEntryMixin.GetIconAtlasElement`, and `DamageMeterSpellEntryMixin.GetIconAtlasElement` / `GetIconTexture`. If the new WildMeter ever calls those mixins, keep the guards.
2. Calling Blizzard's meter `Set*` methods from an addon on Forever can make Blizzard's next native refresh run tainted and error on secret values. The last WildSpark state therefore stopped changing Blizzard's meter setting and showed guidance text only.

The new design avoids both by rendering our own rows and never calling Blizzard's native refresh.

---

## 8. Source links

- DamageMeter generated API docs (Forever commit): https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterDocumentation.lua
- DamageMeter constants docs: https://github.com/Gethe/wow-ui-source/blob/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_APIDocumentationGenerated/DamageMeterConstantsDocumentation.lua
- Blizzard damage meter UI: https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns/Blizzard_DamageMeter
- Forever secret-value research: https://github.com/ericosg/wow-forever-addons/blob/main/kb/research/secret-values-and-restrictions.md
- Blizzard: "Combat Philosophy and Addon Disarmament in Midnight": https://worldofwarcraft.blizzard.com/en-us/news/24246290/combat-philosophy-and-addon-disarmament-in-midnight
- Recount `C_DamageMeter` tracker: https://github.com/Resike/Recount/blob/main/Tracker_DamageMeter.lua
- FWoW-Research addon handbook: https://github.com/uncle-bone/FWoW-Research/blob/main/research/addon-development/FOREVER-ADDON-ENGINEERING-HANDBOOK.md
