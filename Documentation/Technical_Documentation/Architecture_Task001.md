# RobloxG — Core Architecture & Foundation (Task 001)

This document describes the core Luau architecture, folder responsibilities, configuration modules, server service lifecycle, Rojo workflow, and Task 001 verification results.

---

## 1. Project Architecture

RobloxG uses a **server-authoritative** architecture synchronized via **Rojo 7.8.1** (`default.project.json`):

- **Server Authority:** All gameplay-critical state (future RNG rolls, currency, creature ownership, progression, battles, plots, and DataStore persistence) belongs exclusively to `ServerScriptService`. Clients never dictate currency, rarity, ownership, rewards, or battle outcomes.
- **Shared Definitions:** Immutable configuration modules, shared Luau types, and read-only utilities live in `ReplicatedStorage/Shared` so both server and client reference a single source of truth.
- **Client Presentation:** `StarterPlayer/StarterPlayerScripts` handles client initialization, UI presentation, and input only.

---

## 2. Folder Responsibilities

| Rojo / DataModel Path | Disk Path | Responsibility |
| :--- | :--- | :--- |
| `ReplicatedStorage/Remotes` | `Roblox/Source/ReplicatedStorage/Remotes` | Reserved for future `RemoteEvent` and `RemoteFunction` instances. |
| `ReplicatedStorage/Shared/Types` | `Roblox/Source/ReplicatedStorage/Shared/Types.luau` | Shared `--!strict` Luau type definitions. |
| `ReplicatedStorage/Shared/Config` | `Roblox/Source/ReplicatedStorage/Shared/Config` | Game-wide, elemental, rarity, stat, role, and progression configurations + validator. |
| `ReplicatedStorage/Shared/Utilities` | `Roblox/Source/ReplicatedStorage/Shared/Utilities` | Shared `Logger` and `TableUtil` helpers. |
| `ReplicatedStorage/Shared/CreatureData` | `Roblox/Source/ReplicatedStorage/Shared/CreatureData` | Reserved for future creature species definitions. |
| `ReplicatedStorage/Shared/ItemData` | `Roblox/Source/ReplicatedStorage/Shared/ItemData` | Reserved for future item definitions. |
| `ReplicatedStorage/Shared/MoveData` | `Roblox/Source/ReplicatedStorage/Shared/MoveData` | Reserved for future skill/move definitions. |
| `ServerScriptService` | `Roblox/Source/ServerScriptService` | `ServerBootstrap.server.luau`, `Core/ServiceManager.luau`, and `Services/`. |
| `ServerStorage` | `Roblox/Source/ServerStorage` | Reserved for server-only `CreatureModels`, `PrivateAssets`, and `WorldAssets`. |
| `StarterPlayer/StarterPlayerScripts` | `Roblox/Source/StarterPlayer/StarterPlayerScripts` | `ClientBootstrap.client.luau` and future client controllers. |
| `StarterGui/GameUI` | `Roblox/Source/StarterGui/GameUI` | Reserved for future UI hierarchies. |
| `Workspace` | `Roblox/Source/Workspace` | `World`, `PlayerPlots`, and `EventLocations` world containers. |

---

## 3. Module Responsibilities

### Shared (`ReplicatedStorage/Shared`)

- **`Types.luau`**: Exports `ElementTypeId`, `RarityTierId`, `CreatureStatId`, `CreatureRoleId`, `ValidationResult`, `ServiceDefinition`, and related definition types.
- **`Utilities/Logger.luau`**: Structured `[LEVEL][Scope]` logging (`Debug`, `Info`, `Warn`, `Error`).
- **`Utilities/TableUtil.luau`**: `DeepFreeze` (enforces runtime immutability on configs) and `ShallowCopy`.
- **`Config/GameConfig.luau`**: Core invariants (`MaxCreatureLevel = 100`, `DefaultActiveCompanionSlots = 3`, `PaidLuckUpgradesAllowed = false`, `ServerAuthoritativeGameplay = true`, provisional roll cooldown, currency IDs) and `Validate()`.
- **`Config/ElementTypes.luau`**: Canonical 18 elemental types (`Normal` through `Fairy`), lookup helpers (`IsValid`, `Get`, `GetOrdered`, `Count`), configurable `ProvisionalMultipliers`, and `Validate()`.
- **`Config/RarityTiers.luau`**: Canonical 8 rarity tiers (`Common` through `Celestial`), rank comparison (`Compare`), provisional weights (`ProvisionalWeight`), and `Validate()`.
- **`Config/CreatureStats.luau`**: Canonical 6 creature stats (`HP`, `Attack`, `Defense`, `SpecialAttack`, `SpecialDefense`, `Speed`), configurable base bounds, and `Validate()`.
- **`Config/CreatureRoles.luau`**: Canonical 5 roles (`Attacker`, `Defender`, `Speedster`, `Support`, `Balanced`), referencing `CreatureStats` IDs for `PrimaryStats` and validating against `CreatureStats.IsValid`.
- **`Config/ProgressionConfig.luau`**: Level bounds (`1`–`100`), companion limits (`3`), provisional farming slot bounds, level bands, `IsValidLevel`, `ClampLevel`, `GetLevelBand`, and `Validate()`.
- **`Config/ConfigValidator.luau`**: Aggregates `Validate()` across all 6 config modules via `ValidateAll()`.

### Server (`ServerScriptService`)

- **`Core/ServiceManager.luau`**: Deterministic service registry enforcing `IDLE -> INITIALIZING -> INITIALIZED -> STARTING -> STARTED`, duplicate protection, `xpcall` error reporting with stack traces, and per-phase timing logs.
- **`Services/ConfigValidationService.luau`**: Runs `ConfigValidator.ValidateAll()` during `Init()` and fails fast if any configuration invariant is violated.
- **`Services/WorldService.luau`**: Verifies `Workspace` containers (`World`, `PlayerPlots`, `EventLocations`) during `Init()`.
- **`Services/PlayerSessionService.luau`**: Minimal server-authoritative in-memory player session registry (`PlayerAdded` / `PlayerRemoving`) prepared for future DataStore persistence.
- **`ServerBootstrap.server.luau`**: Registers services in explicit order and runs `ServiceManager.InitAll()` followed by `ServiceManager.StartAll()`.

### Client (`StarterPlayer/StarterPlayerScripts`)

- **`ClientBootstrap.client.luau`**: Minimal client entry point verifying read-only access to `GameConfig` and logging startup.

---

## 4. How Server Services Initialize

1. `ServerBootstrap.server.luau` requires `ServiceManager` and registers each service module in explicit dependency order:
   1. `ConfigValidationService`
   2. `WorldService`
   3. `PlayerSessionService`
2. `ServiceManager.InitAll()` runs `service:Init()` on every registered service in registration order.
3. `ServiceManager.StartAll()` runs `service:Start()` on every registered service in registration order.
4. Any error inside `Init()` or `Start()` is caught by `xpcall`, logged with `debug.traceback`, and re-thrown to halt startup cleanly.

---

## 5. How to Add Another Service

1. Create a new `ModuleScript` in `Roblox/Source/ServerScriptService/Services/<YourService>.luau` with `--!strict`.
2. Return a table matching `Types.ServiceDefinition`:
   ```luau
   local YourService = {
       Name = "YourService",
   }

   function YourService:Init()
       -- Setup internal state and references (do not depend on Start() having run)
   end

   function YourService:Start()
       -- Connect events or interact with initialized services
   end

   return YourService
   ```
3. Register it in `Roblox/Source/ServerScriptService/ServerBootstrap.server.luau` in the appropriate dependency position **before** `ServiceManager.InitAll()`.
4. Avoid circular `require` calls between services.

---

## 6. How to Add Another Elemental Type

1. Add the new type literal to `ElementTypeId` in `Roblox/Source/ReplicatedStorage/Shared/Types.luau`.
2. Append a new entry to `ELEMENT_LIST` in `Roblox/Source/ReplicatedStorage/Shared/Config/ElementTypes.luau` with a unique `Id`, `DisplayName`, sequential `Order`, `Color`, and `Description`.
3. `ElementTypes.Validate()` will automatically verify uniqueness of `Id` and `Order` on server startup.

---

## 7. How to Add Another Rarity Tier

1. Add the new tier literal to `RarityTierId` in `Roblox/Source/ReplicatedStorage/Shared/Types.luau`.
2. Append a new entry to `RARITY_LIST` in `Roblox/Source/ReplicatedStorage/Shared/Config/RarityTiers.luau` with a unique `Id`, `DisplayName`, sequential `Rank`, `Color`, and `ProvisionalWeight > 0`.
3. `RarityTiers.Validate()` will automatically verify uniqueness of `Id` and `Rank` and positive weights on server startup.

---

## 8. How to Run Rojo

Using Rojo 7.8.1 from the repository root (`RobloxG`):

- **Serve live to Roblox Studio:**
  ```powershell
  & "C:\Users\MushRon\Downloads\rojo-7.8.1-windows-x86_64\rojo.exe" serve default.project.json
  ```
  Then connect from the Rojo plugin inside Roblox Studio.
- **Build a `.rbxlx` place file:**
  ```powershell
  & "C:\Users\MushRon\Downloads\rojo-7.8.1-windows-x86_64\rojo.exe" build default.project.json -o RobloxG.rbxlx
  ```

---

## 9. Task 001 Verification Summary

- **Rojo 7.8.1 Build:** `rojo build default.project.json -o ...` succeeded (exit code 0), generating all 19 expected DataModel instances (`ModuleScript`, `Script`, `LocalScript`, `Folder`) with correct classes.
- **Automated Structure & Config Validation (`validate_foundation.py`):** Verified `default.project.json` paths, `.rbxlx` instance tree, `--!strict` headers across all 16 `.luau` files, valid `WaitForChild` targets, deterministic service registration order, and exact design invariants (18 elements, 8 rarities, 6 stats, 5 roles, max level 100, 3 companions, `PaidLuckUpgradesAllowed = false`).
- **Remaining Manual Studio Checks:** Run Play Solo in Roblox Studio after connecting via `rojo serve` to observe `ServerBootstrap` and `ClientBootstrap` output logs and confirm zero runtime errors in Studio.
