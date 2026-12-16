# CritterDeck

**CritterDeck** is an original, clean-room, standalone World of Warcraft Retail (**Midnight 12.1.5+**) battle-pet suite designed to look and behave like a native part of the default Retail UI. It combines Rematch-class team and queue management, Xu-Fu strategy importing and standalone battle script execution, built-in Battle Pet Breed IDs, and PetTracker-style zone progress, wild battle alerts, and World Map integration in one addon.

## Features

* **Blizzard Pet Journal Integration (Day 1) & Standalone Mode:**
  * Docks directly inside `Collections -> Pet Journal` (`Shift+P`) via a native `CritterDeck` checkbox in the Pet Journal bottom bar, matching Blizzard's `LeftInset` / `PetCardInset` proportions (`y = -60` to `y = 26`) so the circular portrait, pet counter, and native header spell buttons stay unobstructed and `CollectionsJournal` is never resized.
  * One-click **Undock** opens a movable, resizable, portrait-free Retail standalone window (starts closed on login and UI reload).
* **Team Management & Active 3-Pet Loadout:**
  * Active Team strip above the loadout with one-click **Edit**, **Notes**, and **Script** buttons (opening a dedicated, movable **Team Notes & Script** window decoupled from the Pet Card).
  * Active 3-slot loadout cards styled with Blizzard's native `PetJournal-BattleSlot-Active` texture, pet family embossing, rarity-colored icon borders, native `PetJournal-HealthBar` / `PetJournal-ExpBar` bars, native 2-choice ability flyout dropdowns (with locked-level overlays, full `PetJournalPrimaryAbilityTooltip`, and right-click quick-swap), and full native pet drag-and-drop (`C_PetJournal.PickupPet`) to action bars, loadout slots, and the leveling queue across the Pet List, Loadout, Pet Card, Queue, and Zone Tracker (plus Shift-click chat linking and battle-stone targeting).
  * Full **Save / Edit Team Dialog** with custom team groups, per-slot modes (Specific Pet, Leveling, Random by family, Ignored), target NPC binding, and leveling queue HP/XP/expected-damage preferences.
  * Grouped team browser and pre-populated **Trainer Targets** regional directory (built from Blizzard's `AreaPOI` / `UiMap` DB2s) with native 25-unit gold category headers, hover team previews, target-change floating prompt, favorites, win/loss tracking, and smart breed-preferring team loading.
  * Isolated secure utility buttons for **Revive Battle Pets**, **Battle Pet Bandage**, **Safari Hat**, and **Magical Pet Treats**.
* **Xu-Fu & Rematch v4/v5 Import / Export:**
  * Imports single or bulk Rematch v5 base-32 strings (including breed-tagged pet codes, `ZL` leveling slots, `ZI` ignored slots, `ZR:<type>` random slots, `P:` leveling preferences, and `N:` notes) as well as legacy Rematch v4 decimal strings.
  * Automatically extracts embedded `-----BEGIN PET BATTLE SCRIPT-----` ... `-----END PET BATTLE SCRIPT-----` blocks into the team's battle script while keeping strategy notes clean.
  * Exports CritterDeck teams back to Rematch v5 / Xu-Fu compatible strings.
* **Standalone Xu-Fu Battle Script Engine:**
  * Clean-room parser and evaluator for the full Xu-Fu / `tdBattlePetScript` DSL (`ability`/`use`, `change`, `standby`, `catch`, `quit`, `test`, nested `if/endif`, `&`, `|`, `!`, `~`/`!~`, and 38 battle conditions).
  * Hardware-event-driven **Run Next Step** Battle HUD button and keybinding (`CritterDeck: Run Next Battle Script Step`) with live next-action preview and pop-out strategy notes.
* **Built-In Battle Pet Breed IDs:**
  * Clean-room breed deduction (`B/B`, `P/P`, `S/S`, `H/H`, `H/P`, `P/S`, `H/S`, `P/B`, `S/B`, `H/B`) backed by `Data/BreedData.lua`, generated reproducibly from Blizzard's live DB2 tables (`BattlePetBreedState`, `BattlePetSpeciesState`, `BattlePetBreedQuality`) via `tools/build_breed_data.py`.
  * Displays current breed, `[Owned]` / `[New Breed]` status, and all available Level 25 Rare breed stat comparisons across the Pet List (with hover tooltips), Loadout, Pet Card, cage/battle-pet tooltips (via a native `TooltipBackdropTemplate` companion panel), bag/vendor/AH item & world-unit tooltips (`TooltipDataProcessor`), and live pet battles.
* **Zone Wild Pet Tracker, Battle HUD & World Map Integration:**
  * Collapsible floating **Zone Wild Pets** tracker showing current-zone rarity progress and missing/upgradeable wild pets (with weather/season notes parsed live from Blizzard's `C_PetJournal` data).
  * Complete in-battle HUD: dedicated top-center **NEW / UPGRADE / NEW BREED** wild alert banner, breed badges on all 6 Blizzard `PetBattleFrame` unit frames, `PetBattleUnitTooltip` breed companion panel, Shift-draggable 2×3 **Enemy Ability & Cooldown Strip** with speed comparison, auto-showing **Battle Strategy Notes** card, and a 6-pet **Enhanced Battle Switcher**.
  * Native World Map integration: hooks Blizzard's `MENU_WORLD_MAP_TRACKING` filter dropdown, places a circular Pet Paw button inside `WorldMapFrame:GetCanvasContainer()` (compatible with default World Map and Leatrix Maps), toggles a collapsible, content-fitting, draggable in-map Zone Wild Pets overlay (with zone pet battle level and click-to-isolate pins & waypoints), renders **244 maps / 402 wild species / 11,779 clustered spawn pins** + **266 weather/location notes** + **57 official DB2 Pet Tamer & Stable pins** at Blizzard's native `PIN_FRAME_LEVEL_PET_TAMER` layer, and auto-records new wild sightings on battle, mouseover, and target (`UPDATE_MOUSEOVER_UNIT` / `PLAYER_TARGET_CHANGED`) with Blizzard and optional TomTom waypoints.

## Installation

1. Download `CritterDeck.zip` from the latest release.
2. Extract the archive and place the `CritterDeck` folder directly into your WoW Retail `Interface/AddOns/` directory so that `Interface/AddOns/CritterDeck/CritterDeck.toc` exists.
3. Fully exit and relaunch WoW the first time you install a new addon folder (subsequent edits to existing files load with `/reload`).

## Commands & Keybindings

* `/cdeck` or `/critterdeck` — Toggle the standalone CritterDeck window
* `/cdeck import` — Open the Xu-Fu / Rematch import dialog
* `/cdeck load <name>` — Load a saved team by name
* `/cdeck tracker` — Toggle the Zone Wild Pet Tracker
* `/cdeck dock` — Toggle Pet Journal integration
* `/cdeck minimap` — Toggle the minimap launcher button
* `/cdeck step` — Run the next battle script step (during an active pet battle)
* `/cdeck breeds` — Cycle breed display format (`letters`, `numbers`, `both`)

Keybindings (in **Options -> Keybindings -> AddOns -> CritterDeck**):
* **Toggle CritterDeck Window**
* **Run Next Battle Script Step**
* **Toggle Zone Pet Tracker**

---

## Maintenance Guide

Most WoW updates require **little or no code changes** because CritterDeck reads pets, abilities, zones, and battle state live from Blizzard's `C_PetJournal` and `C_PetBattles` APIs. Follow these runbooks whenever Blizzard releases a patch or expansion:

### 1. New WoW Patch (TOC Interface Bump)

1. In WoW chat, run `/run print(select(4, GetBuildInfo()))` to get the exact 6-digit interface number (for example, `120105` or `120200`).
2. Update `## Interface:` and `## Version:` at the top of `addons/CritterDeck/CritterDeck.toc`.
3. Run the automated Lua 5.1 test suite (see **Running Tests** below).
4. Test in game (see **Live-Client Smoke Test** below), then commit and push.

### 2. New Battle Pets / Expansion (Regenerating Data Tables)

New pets with standard `{0, 0, 0}` base stat deltas work automatically without any update. Whenever a major patch adds new species, tamers, or wild pet zones, refresh the generated data tables in one step — never edit the `Data/*.lua` files by hand:

```powershell
python tools/build_breed_data.py
python tools/build_poi_data.py
python tools/build_spawn_data.py
```

What these scripts do:
* `build_breed_data.py`: Downloads Blizzard's public DB2 CSVs (`BattlePetBreedState`, `BattlePetBreedQuality`, `BattlePetSpeciesState`, `BattlePetSpecies`) from `https://wago.tools/db2/` and rebuilds `addons/CritterDeck/Data/BreedData.lua`.
* `build_poi_data.py`: Downloads Blizzard's public `AreaPOI`, `UiMap`, and `UiMapAssignment` DB2s from `https://wago.tools/db2/` and rebuilds `addons/CritterDeck/Data/TamerPOIData.lua` (Pet Tamer and Stable Master pins & regional trainer directory).
* `build_spawn_data.py`: Combines Blizzard's `BattlePetSpecies`, `UiMap`, and `UiMapAssignment` DB2s with curated wild pet spawn coordinates, weather/location notes, and zone pet battle levels from MIT-licensed **AllTheThings** (`ATTWoWAddon/AllTheThings`), plus optional `--tdb <world.sql>` projection from GPL-2.0 **TrinityCore TDB** world spawns into compact base-36 `addons/CritterDeck/Data/WildSpawnData.lua`.
* Inspect `git diff addons/CritterDeck/Data/`, run `tools/test_critter_deck.py`, and commit the refreshed tables.

### 3. Running Automated Tests & Building ZIPs

Install Python 3.11+ and `lupa==2.8` (once):

```powershell
python -m pip install lupa==2.8
```

Run the CritterDeck Lua 5.1 suite and build manual-install ZIPs:

```powershell
python tools/test_critter_deck.py
python tools/package_addons.py
```

What `tools/test_critter_deck.py` verifies:
* Every `.lua` file in `CritterDeck.toc` compiles and loads cleanly in Lua 5.1, and `Bindings.xml` is valid XML.
* DB2 breed round-trip math across all 10 breeds (`3–12`), tooltip hooking, and Level 25 projections.
* Xu-Fu / Rematch v4 & v5 import/export strings, bulk paste, and `BEGIN PET BATTLE SCRIPT` extraction.
* Smart breed-preferring team loading, leveling queue preference filtering/graduation, and Midnight `issecretvalue` / `InCombatLockdown` safety.
* Battle script lexer/parser/evaluator (nested `if/endif`, operator precedence, 38 conditions, hardware-event execution).
* Day-1 `PetJournal` zero-resize docking (`y = -60` portrait clearance), native `PetJournalPrimaryAbilityTooltip` + 2-choice ability flyout, native pet drag-and-drop (`C_PetJournal.PickupPet` / `OnReceiveDrag` / Shift-click links / battle-stone targeting), pooled row reuse, `MENU_WORLD_MAP_TRACKING` hook, canvas map button/overlay, mouseover wild pet sighting recording, and strict Blizzard template contracts (rejecting removed global `MouseIsOver` and invalid `WowStyle1FilterDropdownTemplate` methods).

### 4. Troubleshooting Future Blizzard API / UI Changes

If a future patch breaks a specific panel or throws a Lua error, check these isolated integration points against Blizzard's live UI source at `https://github.com/Gethe/wow-ui-source` (`live` branch):

| Symptom | File(s) to Check | Native Blizzard Reference |
| :--- | :--- | :--- |
| Pet Journal docking misaligned or missing checkbox | `UI/JournalDock.lua`, `UI/Shell.lua` | `Blizzard_Collections/Shared/Blizzard_PetCollection.xml` |
| Ability tooltip or flyout error | `UI/Style.lua`, `UI/LoadoutPanel.lua`, `UI/PetCard.lua` | `Blizzard_Collections/Shared/Blizzard_PetCollection.lua` (`PetJournal_ShowAbilityTooltip`) |
| World Map filter menu or pin positioning broken | `UI/WorldMapPins.lua` | `Blizzard_WorldMap/Blizzard_WorldMapTemplates.lua` (`MENU_WORLD_MAP_TRACKING`, `GetCanvasContainer`) |
| Secret value error on targeting or mouseover | `Core/Init.lua`, `Core/Targets.lua`, `Core/ZoneTracker.lua` | Verify `ns.IsSecret()` / `pcall()` guards around `UnitGUID`, `UnitName`, `UnitIsWildBattlePet` |
| Filter dropdown error on open | `UI/PetListPanel.lua`, `UI/QueuePanel.lua` | `Blizzard_Menu/MenuTemplates.lua` (`WowStyle1FilterDropdownTemplate` uses `SetText`, never `SetDefaultText`/`OverrideText`) |
| Battle script condition or HUD error | `Engine/ScriptEngine.lua`, `UI/BattleHUD.lua` | `Blizzard_PetBattleUI/Shared/Blizzard_PetBattleUI.lua` |

### 5. Live-Client Smoke Test Checklist

Headless Lua tests validate logic and template contracts, not Blizzard's live renderer. After any code change, run `/reload` in game and verify:
1. **Pet Journal (`Shift+P`):** `CritterDeck` bottom checkbox toggles cleanly; portrait, pet counter, and header spell buttons are unobstructed; switching to Mounts/Appearances hides CritterDeck cleanly.
2. **Loadout & Ability Flyout:** Left-click an unlocked ability to open the 2-choice flyout, hover both choices for native tooltips, select an ability, and right-click to quick-swap with instant tooltip update.
3. **Standalone Mode:** Click **Undock** (or `/cdeck` / minimap left-click), drag, resize, `/reload`, and confirm the standalone window starts closed.
4. **Xu-Fu Import & Battle Runner:** Import a Xu-Fu team string with an embedded script, load it, enter a pet battle, and press the Battle HUD **Run Next Step** button (or bound key) with zero Lua or taint errors.
5. **World Map (`M`) & Zone Tracker:** Open the World Map, verify the **CritterDeck** section inside Blizzard's top-right gold filter menu and the circular Pet Paw button inside the map canvas; test hovering/clicking the paw button and opening `/cdeck tracker`.

---

## Moving to a Dedicated GitHub Repo & Publishing on CurseForge

When CritterDeck is ready to move out of this collection into its own standalone GitHub repository and publish publicly on CurseForge:

### 1. Standalone Repository Layout

Create a dedicated repository (for example, `wandering-wampa/CritterDeck`) containing:
* The contents of `addons/CritterDeck/` at the repository root (so `CritterDeck.toc` sits at the root, or configure `.pkgmeta` `move-folders` if kept in a subfolder).
* `tools/build_breed_data.py`, `tools/build_poi_data.py`, `tools/build_spawn_data.py`, and `tools/test_critter_deck.py`.
* An open-source `LICENSE` file (**GPL-3.0** when shipping `WildSpawnData.lua` built with TrinityCore TDB `--tdb` spawns, or **MIT** if regenerating `WildSpawnData.lua` from Blizzard DB2 + AllTheThings only).
* A `.pkgmeta` file telling the CurseForge packager which development files (`tools/`, `.github/`, `README.md`) to exclude from the release ZIP.

Example `.pkgmeta`:

```yaml
package-as: CritterDeck

ignore:
  - .github
  - tools
  - README.md
```

### 2. Automated CurseForge Releases (BigWigsMods/packager)

1. Create a new World of Warcraft project named **CritterDeck** on CurseForge Authors (`https://authors.curseforge.com`) and note its numeric **Project ID**.
2. Add `## X-Curse-Project-ID: <your-project-id>` to `CritterDeck.toc`.
3. Generate a CurseForge API Token in your CurseForge author settings and save it in your GitHub repository under **Settings -> Secrets and variables -> Actions -> `CF_API_KEY`**.
4. Add a GitHub Actions workflow triggered on version tags (`v*`, e.g., `git tag v1.0.0 && git push origin v1.0.0`) that runs `python tools/test_critter_deck.py` and then invokes `BigWigsMods/packager@v2` with `CF_API_KEY` — automatically publishing the clean release ZIP to **both CurseForge and GitHub Releases** on every tag.

### 3. Pre-Publication Checklist

* Confirm `CritterDeck` is 100% clean-room with an explicit `LICENSE` file and zero third-party All-Rights-Reserved files or personal paths.
* Capture 4–6 crisp Retail screenshots (Docked Pet Journal view, Standalone view, Ability Flyout + Native Tooltip, Xu-Fu Import Preview, Pet Battle HUD with Script Runner & Wild Alerts, World Map Integration) for the CurseForge project page.
* Tag `v1.0.0` once live testing passes with zero Lua errors.

## Native UI References

Visual hierarchy, proportions, and controls follow `docs/retail-ui-style.md` and Blizzard's Midnight 12.1.5 interface definitions:
* `Blizzard_Collections/Shared/Blizzard_Collections.xml` (`CollectionsJournal`, `703x606`)
* `Blizzard_Collections/Shared/Blizzard_PetCollection.xml` & `.lua` (`PetJournal`, `PetJournal-BattleSlot-Active`, `PetJournal-HealthBar-*`, `PetJournal-ExpBar-*`, `PetJournal-LevelBubble`, `FlyoutArrow`, `PetJournal_ShowAbilityTooltip`)
* `Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml` (25-unit gold category headers, untiled recipe-list inset background, exclusive hover/selection)
* `Blizzard_WorldMap/Blizzard_WorldMap.lua` & `Blizzard_WorldMapTemplates.lua` (`MENU_WORLD_MAP_TRACKING`, `GetCanvasContainer`)
* `Blizzard_PetBattleUI/Shared/Blizzard_PetBattleUI.xml` (`PetBattleFrame.BottomFrame`, `ActiveEnemy`)

## Authorship & Attribution

Original clean-room addon created by `wandering-wampa`.
Wild pet spawn coordinates, weather/location notes, and zone pet battle levels in `Data/WildSpawnData.lua` are compiled from [AllTheThings](https://github.com/ATTWoWAddon/AllTheThings) (MIT License, Copyright (c) 2026 AllTheThings WoW Addon), [TrinityCore TDB](https://github.com/TrinityCore/TrinityCore) (GNU GPL v2), and Blizzard DB2 metadata.
