# RobloxG — Player Data, Persistence & Economy Foundation (Task 002)

This document describes the server-authoritative player profile schema, DataStore persistence, session locking, recovery behavior, economy/inventory APIs, and testing instructions.

---

## 1. Profile Schema (`SchemaVersion = 1`)

Defined in `ReplicatedStorage/Shared/Types.luau` (`PlayerProfile`) and validated by `ServerScriptService/Data/ProfileSchema.luau`:

| Field | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `SchemaVersion` | `number` | `1` | Monotonic schema version for migrations. |
| `PlayerId` | `number` | `player.UserId` | Roblox UserId. |
| `Username` | `string` | `player.Name` | Last known username (refreshed on load). |
| `Coins` | `number` | `0` | Primary currency balance (non-negative integer). |
| `EventTokens` | `number` | `0` | Event currency balance (non-negative integer). |
| `OwnedCreatures` | `{ [string]: CreatureInstance }` | `{}` | Map of `UniqueId -> CreatureInstance` (`UniqueId`, `DefinitionId`, `Level`, `Experience`, `CreatedAt`). |
| `ActiveCompanionSlots` | `{ string? }` | `{}` | Up to `3` equipped creature `UniqueId`s. |
| `Inventory` | `{ [string]: InventoryEntry }` | `{}` | Map of `ItemId -> { ItemId, Quantity }`. |
| `Progression` | `PlayerProgression` | `{ PlayerLevel = 1, TotalExperience = 0 }` | Player progression summary. |
| `Settings` | `PlayerSettings` | `{ MusicEnabled = true, SfxEnabled = true }` | Player preferences. |
| `CreatedAt` | `number` | `os.time()` | Unix timestamp of profile creation. |
| `UpdatedAt` | `number` | `os.time()` | Unix timestamp of last save. |

DataStore entries wrap `PlayerProfile` inside a `StoredProfileEnvelope` containing `{ SchemaVersion, Lock, Profile }`.

---

## 2. Session Locking & Recovery Behavior

Implemented in `ServerScriptService/Data/ProfileStore.luau` using atomic `DataStore:UpdateAsync`:

1. **Lock Acquisition (`LoadAndLock`)**:
   - Each server session generates a unique `SessionId` (`HttpService:GenerateGUID(false)`).
   - If `existing == nil`, a new profile and `SessionLockInfo` (`LockLeaseSeconds = 300`) are written atomically.
   - If `existing.Lock` belongs to a different `SessionId` and `ExpiresAt > now`, `LoadAndLock` aborts (`return nil`) and returns `SESSION_LOCKED`.
   - If `existing.Lock` is `nil` or expired (`ExpiresAt <= now`), the new server recovers/acquires the lock atomically.
2. **Corrupt / Incompatible Data Protection**:
   - If `existing` is malformed or fails `ProfileSchema.MigrateIfNeeded`, `LoadAndLock` aborts (`CORRUPT_DATA` or `INCOMPATIBLE_SCHEMA`) and **never overwrites** the stored data with defaults.
   - `PlayerSessionService` kicks the player with a safe message rather than allowing gameplay on an unsaved default profile.
3. **Lock Ownership Verification on Save (`SaveProfile`)**:
   - If `existing.Lock.SessionId ~= sessionId`, `SaveProfile` aborts with `LOCK_LOST` so a stale server can never overwrite a newer server's data.
4. **Bounded Retries**:
   - Transient DataStore errors retry up to `ProfileConfig.MaxRetries` (`4`) with exponential backoff (`0.5s`, `1.0s`, `2.0s`, `4.0s`).
   - Studio API-access errors (`502` / `API Services`) fail fast as `DATASTORE_UNAVAILABLE`.

---

## 3. Saving Lifecycle

Managed by `ServerScriptService/Services/PlayerSessionService.luau`:

- **Join (`PlayerAdded`)**: State transitions `LOADING -> ACTIVE` only after `LoadAndLock` succeeds.
- **Autosave**: Every `120s` (`ProfileConfig.AutosaveIntervalSeconds`), active sessions save with `releaseLock = false`, refreshing `ExpiresAt` well before the `300s` lease expires.
- **Departure (`PlayerRemoving`)**: Saves with `releaseLock = true` (guarded by `IsSaving` to prevent duplicate concurrent saves) and clears the session.
- **Server Shutdown (`game:BindToClose`)**: Marks `isShuttingDown = true`, spawns parallel saves with `releaseLock = true` for all remaining active sessions, and waits up to `25s` (`ShutdownSaveTimeoutSeconds`).

---

## 4. Economy APIs (`ServerScriptService/Services/EconomyService.luau`)

Server-only API (never exposed directly to untrusted client input):

- `EconomyService.GetBalance(player, currencyId): number?`
- `EconomyService.CanAfford(player, currencyId, amount): boolean`
- `EconomyService.AddCurrency(player, currencyId, amount, reason): (boolean, number?, string?)`
- `EconomyService.SpendCurrency(player, currencyId, amount, reason): (boolean, number?, string?)`

Validates active session, `currencyId` (`"Coins"` or `"EventTokens"`), positive integer `amount`, no negative balances, and `MaxCurrencyBalance`.

---

## 5. Inventory & Creature Storage APIs (`ServerScriptService/Services/InventoryService.luau`)

Server-only scaffolding API:

- **Items**: `GetItemQuantity`, `HasItem`, `AddItem`, `RemoveItem`
- **Creatures**: `GetOwnedCreatures`, `GetCreature`, `AddCreatureInstance`, `RemoveCreatureInstance`, `SetActiveCompanionSlot`

`SetActiveCompanionSlot` enforces slot bounds (`1..3`), ownership verification, and prevents equipping the same `UniqueId` in multiple slots.

---

## 6. Testing Instructions

1. **Automated CLI Validation (No Studio Required)**:
   - Run `rojo build default.project.json -o <out>.rbxlx` and `validate_task002.py`.
2. **Mock DataStore Unit Tests (Roblox Studio)**:
   - Require `Roblox/Tests/Unit/Task002_DataFoundationTests.luau` in Studio (e.g., Command Bar) and call `Tests.RunAll()`. Uses `ProfileStore.SetTestAdapter()` with an in-memory mock `UpdateAsync` store.
3. **Live DataStore Integration Tests (Published Experience + Studio API Access)**:
   - Enable *Enable Studio Access to API Services* in Game Settings on a published Roblox place, then run Play Solo to verify real `DataStoreService` persistence across rejoin and `BindToClose`.
