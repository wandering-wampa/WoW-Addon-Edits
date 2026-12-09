# CritterDeck

**CritterDeck** is an original, clean-room, standalone World of Warcraft Retail (**Midnight 12.1.5+**) battle-pet suite designed to look and behave like a native part of the default Retail UI. It combines Rematch-class team and queue management, Xu-Fu strategy importing and standalone battle script execution, built-in Battle Pet Breed IDs, and PetTracker-style zone progress and wild battle alerts in one addon.

## Features

* **Blizzard Pet Journal Integration (Day 1) & Standalone Mode:**
  * Docks directly inside `Collections -> Pet Journal` (`Shift+P`) via a native `CritterDeck` checkbox in the Pet Journal bottom bar, matching Blizzard's `LeftInset` / `PetCardInset` proportions (`y = -60` to `y = 26`) so the circular portrait, pet counter, and native header spell buttons stay unobstructed and `CollectionsJournal` is never resized.
  * One-click **Undock** opens a movable, resizable, portrait-free Retail standalone window (starts closed on login and UI reload).
* **Team Management & Active 3-Pet Loadout:**
  * Active 3-slot loadout cards with clickable ability tier swaps, live health and XP bars, rarity colors, and breed badges.
  * Grouped team browser with native 25-unit gold category headers, favorites, win/loss tracking, and one-click smart team loading (prefers exact pet GUID, then best owned copy matching preferred breed/level/rarity/health).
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
  * Displays breeds and Level 25 Rare stat projections across the Pet List, Loadout, Pet Card, battle pet/cage tooltips, and live pet battles.
* **Zone Wild Pet Tracker, Battle Alerts & World Map Pins:**
  * Collapsible **Zone Wild Pets** tracker showing current-zone rarity progress and missing/upgradeable wild pets (with weather/season notes parsed live from Blizzard's `C_PetJournal` data).
  * In-battle **NEW**, **UPGRADE**, and **NEW BREED** wild pet alerts plus an **Enemy Ability & Cooldown Strip** displaying all 6 species abilities, type-effectiveness pips, live cooldowns, and enemy breed.
  * `WorldMapFrame` pin provider showing auto-recorded wild pet sightings with filter cycling (`Upgrades` / `Missing` / `All` / `Off`) and click-to-waypoint support (native Blizzard waypoints and optional TomTom).

## Installation

1. Download `CritterDeck.zip` from the latest release.
2. Extract the archive and place the `CritterDeck` folder directly into your WoW Retail `Interface/AddOns/` directory so that `Interface/AddOns/CritterDeck/CritterDeck.toc` exists.
3. Restart WoW or `/reload`.

## Commands & Keybindings

* `/cdeck` or `/critterdeck` — Toggle the standalone CritterDeck window
* `/cdeck import` — Open the Xu-Fu / Rematch import dialog
* `/cdeck load <name>` — Load a saved team by name
* `/cdeck tracker` — Toggle the Zone Wild Pet Tracker
* `/cdeck dock` — Toggle Pet Journal integration
* `/cdeck minimap` — Toggle the minimap launcher button
* `/cdeck step` — Run the next battle script step (during an active pet battle)

Keybindings (in **Options -> Keybindings -> AddOns -> CritterDeck**):
* **Toggle CritterDeck Window**
* **Run Next Battle Script Step**
* **Toggle Zone Pet Tracker**

## Native UI References

Visual hierarchy, proportions, and controls follow `docs/retail-ui-style.md` and Blizzard's Midnight 12.1.5 interface definitions:
* `Blizzard_Collections/Shared/Blizzard_Collections.xml` (`CollectionsJournal`, `703x606`)
* `Blizzard_Collections/Shared/Blizzard_PetCollection.xml` (`PetJournal`, `LeftInset`, `PetCardInset`, `RightInset`, `MinimalScrollBar`, `WowStyle1FilterDropdownTemplate`)
* `Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.xml` (25-unit gold category headers, untiled recipe-list inset background, exclusive hover/selection)
* `Blizzard_PetBattleUI/Shared/Blizzard_PetBattleUI.xml` (`PetBattleFrame.BottomFrame` and `ActiveEnemy`)

## Validation & Limitations

* **Automated validation:** Run `tools/test_critter_deck.py` with Python and `lupa` installed (`PYTHONPATH=local-work/test-deps python tools/test_critter_deck.py`). The suite verifies DB2 breed math, Xu-Fu/Rematch v4 & v5 import/export, leveling queue & smart team loading, Midnight `issecretvalue` safety, all battle script actions/conditions, PetTracker alerts/zone progress/map pins, Day-1 Pet Journal docking without resizing `CollectionsJournal`, pooled row reuse, and strict Blizzard template contracts.
* **Live-client note:** Headless Lua 5.1 tests validate behavior and template contracts, not Blizzard's live renderer; visual alignment and live pet-battle interaction should be confirmed in game after updates.
* **World Map wild spawns:** Because Blizzard's API does not expose static wild pet spawn coordinates, map pins populate automatically as you encounter wild pet battles in each zone (while the Zone Wild Pets tracker works immediately in every zone using live `C_PetJournal` data).

## Data Regeneration

To refresh `Data/BreedData.lua` after a future WoW expansion or patch adds new battle pet species:

```powershell
python tools/build_breed_data.py
```

## Authorship

Original clean-room addon created for this collection (`wandering-wampa`).
