# Updating a Retail addon after a WoW patch

WoW reads each addon's `.toc` file to decide whether to show **Out of date**. The `## Interface` line lists the client interface numbers the addon declares support for. Updating that line clears a version mismatch. Testing the addon in game tells you whether its code still works.

## 1. Get the interface number from WoW

Log into a character on **Retail** and enter this command in chat.

```text
/dump select(4, GetBuildInfo())
```

Use the number the client prints. For example, Retail **12.1.7**, build **71263**, used interface **`120107`**.

## 2. Find the affected project addon

Open the in-game **AddOn List** and note which entries say **Out of date**. For each flagged entry, find its folder in both the project's `addons` directory and the game's `World of Warcraft/_retail_/Interface/AddOns` directory. Work only on entries that exist in both places. An addon such as Appearance Guide can stay in the project for development until you choose to install it.

| AddOn List entry | Folder in both locations | Quick in-game check |
| --- | --- | --- |
| Knowledge Point Tracker | `MyusKnowledgePointsTracker_Edit` | Type `/mkpt`, select a profession source, and check its details. |
| ProfessionAssistance_Edit | `ProfessionAssistance_Edit` | Hover over a supported milling or prospecting item and check its material tooltip. With Auctionator price data available, check the prices too. |
| Cage Haul | `CageHaul_Edit` | Type `/cagehaul` to open the panel, then `/cagehaul status` to check counts without caging pets. |
| ConcentrationTracker_Edit | `ConcentrationTracker_Edit` | On a character with a tracked profession, type `/conc` and check the concentration row. |

## 3. Edit and install the manifest

1. In the project, open `addons/<folder>/<folder>.toc` in a text editor. For example, Cage Haul uses [CageHaul_Edit.toc](../addons/CageHaul_Edit/CageHaul_Edit.toc). Use the TOC directly inside the addon folder. Some addons also contain library TOCs deeper in the tree.
2. Find `## Interface:`. Append the new number once, separated by a comma. Keep the existing numbers. For the 12.1.7 update, Cage Haul's line changed from `## Interface: 120105` to `## Interface: 120105, 120107`. The `## Version` field is the addon's own release number and can stay as it is.
3. Compare the project TOC with the one in the installed addon folder. If the interface line is the only difference, copy the edited TOC over the installed TOC. If the installed file has other edits you want to keep, reconcile those first. A manifest-only update requires copying just this one file.
4. If the addon's project README names its current target patch, update that line. Keep any dates or versions that describe earlier tests.

## 4. Check the result

Fully exit and restart WoW. At character select, open **AddOns** with **Load out of date AddOns** unchecked. Verify that the warning has cleared and the addon is enabled. Log in and run the quick check in the table.

- **The warning persists.** Recheck the interface number in game and open the *installed* TOC to confirm the edit landed in the active Retail folder. Its path should end in `Interface/AddOns/<folder>/<folder>.toc`. An extra nested addon folder can leave WoW reading the old copy.
- **The warning clears but a feature fails.** Record the first Lua error and the action that triggered it. A changed Blizzard API may require a Lua or XML fix. Repeat the same action after fixing it.

## 5. Review and publish when ready

From the project root, run `git diff -- addons` to review your edits. For a compatibility-only update, expect the edited interface lines and any README patch references you changed. For a local install ZIP, run `python tools/package_addons.py`. The archives go into `local-work/dist/`.

When you're ready to publish, commit the intended files and push to `main`. The repository's [release workflow](../.github/workflows/package-addons.yml) runs its automated tests, builds the ZIPs, and publishes them. Check that the workflow succeeded before sharing the release.
