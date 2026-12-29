# Task 007 — Creature Collection UI & Companion Management

## Overview
Task 007 implements the player-facing Creature Collection interface, 3-slot Companion Management UI, shared sorting/filtering/search utilities, and server-authoritative collection networking, integrated seamlessly with the Task 006 Roll UI.

## Architecture & Data Flow
1. **Server Authority (`CollectionNetworkService`)**
   - Registered in `ServerBootstrap.server.luau`.
   - Creates `ReplicatedStorage.Remotes.{CollectionRequest, CollectionSync, CompanionActionRequest, CompanionActionResult}`.
   - Validates all client requests (`Action`, `Slot`, `UniqueId`, `ReplaceOccupied`, `RequestId`), enforces per-player rate limiting (`8` requests / `2s`), in-flight guards, and duplicate `RequestId` rejection.
   - Delegates all ownership and companion operations exclusively to `CreatureCollectionService` (`GetOwnedCreatures`, `GetActiveCompanionSlots`, `AssignCompanion`, `UnassignCompanion`).
   - Cleans up per-player request state on `Players.PlayerRemoving`.

2. **Shared Query Utilities (`CollectionQueryUtil`)**
   - Enriches `CreatureInstance` records with `CreatureRegistry` definitions and active companion slot status.
   - Provides deterministic filtering (`SearchText`, `Rarity`, `ElementType`, `Role`, `CompanionFilter`: `All | Companions | Unassigned`) and sorting (`Rarity`, `Level`, `Name`, `Type`, `Role`, ascending or descending).

3. **Client Presentation (`CollectionUI`)**
   - `CollectionNetworkClient.luau`: Validates incoming `CollectionSync` and `CompanionActionResult` payloads and manages `RBXScriptConnection` lifecycle.
   - `CollectionUIView.luau`: Dark-navy responsive UI with 3-slot companion party bar, search/sort/filter toolbar, scrollable creature grid, and detailed stats/description/assignment panel. Zero emoji icons.
   - `CollectionController.luau`: Coordinates UI state, smooth `TweenService` open transition (respecting `RollRevealAnimator.IsReducedEffects()`), card connection cleanup, companion slot actions, and roll-success refresh.

4. **Roll Integration**
   - `RollController` exposes `SetOnRollSuccess`, `SetOnOpenCallback`, and `SetVisible`.
   - `ClientBootstrap` wires `RollController` and `CollectionController` so successful rolls refresh the collection and auto-select the newly acquired creature, and opening one panel hides the other to prevent overlap.

## Testing
- **Unit & Network Integration Suite**: `ServerStorage/Tests/Task007_CreatureCollectionUITests.luau` (mirrored at `Roblox/Tests/Unit/Task007_CreatureCollectionUITests.luau`).
- Uses isolated in-memory mock profiles via `CreatureCollectionService.SetTestProfileResolver` and `RollService.SetTestProfileResolver`; never touches `RobloxG_TEST_PlayerProfiles_v1`.

## Manual Roblox Studio Testing Instructions
1. Sync the project into Roblox Studio via Rojo (`default.project.json`) or open the updated place.
2. Start a **Play Solo** session in Roblox Studio.
3. Verify the **Roll Creatures** panel is visible and the **Collection** button is visible at the bottom-right.
4. Perform a **Free Roll** (3s cooldown) and observe the revealed creature.
5. Click **Collection** (bottom-right) to open the Creature Collection panel:
   - Verify the newly rolled creature appears and is selected in the detail panel.
   - Inspect its name, rarity, elemental types, role, level, experience, description, and all 6 base stats (`HP`, `Attack`, `Defense`, `SpecialAttack`, `SpecialDefense`, `Speed`).
   - Test searching by name, sorting (`Rarity`, `Level`, `Name`, `Type`, `Role`, `Asc`/`Desc`), and filtering (`Rarity`, `Type`, `Role`, `Party`).
   - Assign up to 3 creatures to Slots 1, 2, and 3; verify duplicate assignment is prevented and unassigning works with clear status feedback.
6. In the **Server** Command Bar during Play Solo (or Edit mode), run:
   - Task 007 tests: `print(require(game:GetService("ServerStorage").Tests.Task007_CreatureCollectionUITests).RunAll())`
   - Regression tests for Tasks 002–006:
     - `print(require(game:GetService("ServerStorage").Tests.Task002_DataFoundationTests).RunAll())`
     - `print(require(game:GetService("ServerStorage").Tests.Task003_CreatureDatabaseTests).RunAll())`
     - `print(require(game:GetService("ServerStorage").Tests.Task004_CreatureCollectionTests).RunAll())`
     - `print(require(game:GetService("ServerStorage").Tests.Task005_RollSystemTests).RunAll())`
     - `print(require(game:GetService("ServerStorage").Tests.Task006_RollUITests).RunAll())`
