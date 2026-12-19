# Capping_Edit

The `addons/Capping_Edit` directory contains a customized Retail build of **Capping** (`v12.1.30`, originally by Funkeh / TotalPackage), restyled to match Blizzard's native Midnight Retail UI while preserving Capping's battleground timer, queue timer, score prediction, clickable reporting, auto turn-in, and AceDB profile functionality.

Upstream: https://github.com/BigWigsMods/Capping

## Native Blizzard UI references

- **Timer bars**: `Blizzard_EncounterTimeline/EncounterTimelineTimerEvent.xml`, `Blizzard_EncounterTimeline/EncounterTimelineTemplates.xml`, and `Blizzard_CooldownViewer/CooldownViewer.xml` (`CooldownViewerBuffBarItemTemplate`).
- **Unlocked mover header**: `Blizzard_DamageMeter/DamageMeterSessionWindow.xml` and `Blizzard_DamageMeter/DamageMeterSettingsDropdownButton.xml`.
- **Options window & controls**: `PortraitFrameTemplate` (portrait-free via `ButtonFrameTemplate_HidePortrait`), opaque `InsetFrameTemplate`, `MinimalScrollBar` + `ScrollUtil`, `MinimalSliderWithSteppersTemplate`, `WowStyle1DropdownTemplate`, `UIPanelButtonTemplate`, `UICheckButtonTemplate`, `InputBoxTemplate`, `ColorPickerFrame:SetupColorPickerAndShow`, and the Retail `Settings` API.

## Custom changes

- **Native Retail timer bars** (enabled by default via `Native Blizzard Bar Style`):
  - Uses Blizzard's `UI-HUD-CoolDownManager-Bar` fill atlas, `UI-HUD-CoolDownManager-Bar-BG` recessed frame, and `UI-HUD-CoolDownManager-Bar-Pip` leading-edge spark on active bars.
  - Frames bar icons with `UI-HUD-CoolDownManager-Mask` and `UI-HUD-CoolDownManager-IconOverlay` at native proportions (`240x24`, `19px` bar track, `4px` spacing, `12pt` text).
  - Replaces raw primary RGB bar defaults with cohesive Retail faction and timer colors (Alliance blue, Horde crimson, warm encounter gold-amber, cool queue steel-slate) while preserving custom user colors on migrated profiles.
  - Cleans up all native textures and icon masks on `LibCandyBar_Stop` before bars return to the shared `LibCandyBar-3.0` pool.
  - Toggling `Native Blizzard Bar Style` off restores classic LibSharedMedia texture/border/background customization.
- **Native HUD mover bar**: replaces the translucent green anchor rectangle with Blizzard's `ui-damagemeters-header-bar` header, gold title, native settings gear button, quick lock button, and standard game tooltip.
- **Built-in native Retail Options window**: folds configuration directly into `Capping_Edit` (removing the separate `Capping_Options` AceGUI dependency) with 6 native tabs (`General`, `Bars`, `Text & Icon`, `Colors`, `Features`, `Profiles`), live `Test` / `Lock Anchor` / `Reset Tab` toolbar buttons, `CAP1:` profile import/export, Escape-to-close, and a native **Options → AddOns → Capping** category.

## Installation

1. Exit World of Warcraft completely.
2. Extract `Capping_Edit.zip` so `Capping_Edit/Capping_Edit.toc` sits directly inside your WoW Retail `Interface/AddOns` directory.
3. Enable `Capping_Edit` in the AddOn List.

### Commands

- `/capping` — open the native options window.
- `/capping test` — spawn sample Queue, Other, Alliance, and Horde bars for live styling and positioning.
- `/capping lock` — toggle anchor lock/unlock.
- `/capping reset` — reset bar anchor position to screen center and unlock.

## Replacing an existing Capping installation

`Capping_Edit` is a drop-in replacement for `Capping` and `Capping_Options`. Do **not** enable `Capping` / `Capping_Options` and `Capping_Edit` at the same time — they share `CappingFrame`, `CappingSettings`, and `/capping`.

To keep your existing profiles and positions:

1. Exit WoW completely.
2. Back up your existing `Capping` and `Capping_Options` folders and `WTF/Account/<account>/SavedVariables/Capping.lua`.
3. Copy `WTF/Account/<account>/SavedVariables/Capping.lua` to `Capping_Edit.lua` in the same `SavedVariables` directory (keeping the original as a backup). SavedVariables global names (`CappingSettings`) remain unchanged.
4. Remove the original `Capping` and `Capping_Options` folders from `Interface/AddOns`, install `Capping_Edit`, and launch WoW.

## Validation & limitations

- Automated Lua 5.1 compilation and behavior checks run via `python tools/test_capping.py` (with `lupa`), covering all 45 Lua files, native bar artwork/proportions, shared `LibCandyBar` pool cleanup and recycling, mover bar actions, all 6 options tabs, strict template contracts (`MinimalSliderWithSteppersTemplate`, `WowStyle1DropdownTemplate`, `ColorPickerFrame:SetupColorPickerAndShow`), Blizzard Settings registration, and legacy SavedVariables migration.
- Headless checks do not replace live-client visual inspection in WoW Retail; check `/capping test` and `/capping` in game at your UI scale to confirm final appearance.
- Retail Midnight 12.1.5+ is the primary target for native atlases; classic/custom mode remains available via the `Native Blizzard Bar Style` toggle.

## Attribution and rights

Original addon by **Funkeh** with credits to **TotalPackage** (`BigWigsMods/Capping`). Upstream lists `All Rights Reserved: You are free to fork and modify on GitHub, please ask us about anything else.` Original authorship, embedded library licenses, and upstream changelog ([CHANGELOG.md](CHANGELOG.md)) are preserved. No new license is applied to upstream code.
