# Task 009 — Creature Companion Spawning & Following System

## Overview
Task 009 implements server-authoritative companion spawning, lifecycle management, and smooth triangle-formation following using the `ServerStorage/Assets/Creatures/<DefinitionId>` asset architecture and `CreatureCollectionService`.

## Architecture
- **Configuration**: `ReplicatedStorage/Shared/Config/CompanionConfig.luau` (validated at boot by `ConfigValidator` / `ConfigValidationService`).
- **Server Service**: `ServerScriptService/Services/CompanionService.luau` (registered in `ServerBootstrap.server.luau`).
- **Collection Integration**: `CreatureCollectionService` invokes a lightweight `SetCompanionSlotChangedListener` callback whenever `AssignCompanion` or `UnassignCompanion` modifies a slot, triggering `CompanionService.RefreshSlot(player, slot)`.
- **Runtime Workspace Hierarchy**:
  ```text
  Workspace
  └── ActiveCompanions (Folder)
      └── Player_<UserId> (Folder)
          ├── Slot_1_Mossling (Model)
          ├── Slot_2_<DefinitionId> (Model)
          └── Slot_3_<DefinitionId> (Model)
  ```

## Movement & Model Handling
- **Single Centralized Loop**: One throttled `RunService.Heartbeat` accumulator (`UpdateIntervalSeconds = 0.05`, ~20 Hz) updates all active companions across all players.
- **Assembly**: `RootPart` is `Anchored = true, CanCollide = false`; all `MeshPart`s are `Anchored = false, CanCollide = false, Massless = true` and welded to `RootPart`. Movement uses `Model:PivotTo()` with `Workspace:Raycast` ground-snapping and exponential smoothing clamped by `MovementSpeed`.
- **Missing Templates**: Creatures without a model template under `ServerStorage/Assets/Creatures/` log a one-time warning and skip visual spawning without creating placeholder geometry or altering `ActiveCompanionSlots`.

## Testing
- **Unit & Integration Suite**: `ServerStorage/Tests/Task009_CompanionServiceTests.luau` (mirrored at `Roblox/Tests/Unit/Task009_CompanionServiceTests.luau`).
- In Roblox Studio (Server Command Bar):
  `print(require(game:GetService("ServerStorage").Tests.Task009_CompanionServiceTests).RunAll())`
