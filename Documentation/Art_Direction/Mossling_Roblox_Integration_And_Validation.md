# Mossling — Roblox Studio Import & Integration Guide

## 1. Companion Movement Architecture Status
- As of Tasks 001–007, **no runtime companion-spawning or movement controller exists yet** (`CreatureCollectionService` manages ownership and the 3 `ActiveCompanionSlots` in player data).
- Therefore, `SetupMosslingModel.server.luau` configures Mossling in a **safe preparation state** (`Anchored = true`, `CanCollide = false` on a compact core `RootPart`) so it stays stationary in Studio/Workspace and never collides with players or falls through terrain until the future companion movement system explicitly takes ownership.

## 2. How to Run the Integration Script
1. Open `RobloxG` in **Roblox Studio** with the imported `Mossling` model in `Workspace`.
2. Open **View -> Command Bar** (and switch to **Server** context if in a running Play Solo session, or run directly in **Edit** mode).
3. Copy the contents of `Tools/RobloxScripts/SetupMosslingModel.server.luau`, paste into the Command Bar, and press **Enter**.
4. Check the **Output** window for:
   `[SetupMosslingModel] SUCCESS: MeshParts=<N> | RootPart=Created (Size=..., Anchored=true, CanCollide=false) | WeldsCreated=<N> | WeldsReused=0 | PrimaryPart=Workspace.Mossling.Mossling_Root.RootPart`
5. Re-running the script is idempotent: it reuses `RootPart` and existing `WeldConstraint`s without creating duplicates.

## 3. Expected Model Hierarchy After Setup
```text
Workspace
└── Mossling (Model, PrimaryPart = RootPart if previously unset)
    └── Mossling_Root (Model, PrimaryPart = RootPart)
        ├── RootPart (Part)
        ├── Mossling_Arm_L (MeshPart)
        │   └── Weld_Mossling_Arm_L (WeldConstraint)
        ├── Mossling_Arm_R (MeshPart)
        │   └── Weld_Mossling_Arm_R (WeldConstraint)
        ├── Mossling_Body (MeshPart)
        │   └── Weld_Mossling_Body (WeldConstraint)
        └── ... (all remaining MeshParts, each with Weld_<Name>)
```

## 4. RootPart Configuration (Safe Preparation State)
- **Parent**: `Workspace.Mossling.Mossling_Root`
- **PrimaryPart**: `Mossling_Root.PrimaryPart = RootPart`
- **Position & Orientation**: Seated at the horizontal center and ground-level base (`minY + RootPart.Size.Y * 0.5`) of the imported `MeshPart`s, preserving Mossling's exact imported position and orientation.
- **Size**: Compact core footprint (up to `1.0 x 0.6 x 1.0` studs, clamped proportionally to the lower body core) — **not** the full creature bounding box.
- **Properties**:
  - `Transparency = 1`, `CastShadow = false`
  - `Anchored = true` (keeps assembly stationary until a companion controller drives it)
  - `CanCollide = false` (prevents unexpected player/terrain collisions)
  - `CanTouch = false`, `CanQuery = true`, `Massless = false`
  - `CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.0, 1.0, 1.0)`

### Physics Settings to Finalize When Implementing Companion Movement
When the future companion movement system is built, the spawner/controller should finalize:
1. **Anchoring**: Set `RootPart.Anchored = false` only if using physics constraints (`AlignPosition` / `AlignOrientation` / `LinearVelocity`), or keep `Anchored = true` if using CFrame/raycast-driven `PivotTo`.
2. **Collision & CollisionGroups**: Assign `RootPart` to a dedicated `Companions` `CollisionGroup` (non-colliding with `Players`, optionally colliding with `Default` terrain/world if physics-grounded).
3. **Ground Offset**: Use `RootPart`'s base-centered position (`minY + RootPart.Size.Y * 0.5`) for consistent raycast ground-snapping across all creatures.

## 5. MeshPart & Weld Configuration
- **Every `MeshPart`** inside `Mossling_Root` (discovered recursively):
  - `Anchored = false`, `CanCollide = false`, `CanTouch = false`, `Massless = true`
  - Geometry, `CFrame`, `Size`, `Material`, `Color`, `TextureID`, and `SurfaceAppearance` are preserved untouched.
- **Welds**:
  - One `WeldConstraint` per `MeshPart` named `Weld_<MeshPartName>`, with `Part0 = RootPart`, `Part1 = <MeshPart>`, parented to `<MeshPart>`.
  - Duplicate welds are prevented by checking all existing `WeldConstraint`s inside `Mossling_Root`.

## 6. How to Verify the Model in Studio
1. **Hierarchy Check**: Confirm `Workspace.Mossling.Mossling_Root.RootPart` exists, `Mossling_Root.PrimaryPart == RootPart`, and every `MeshPart` has a single `Weld_<Name>` child.
2. **Visual & Transform Check**: Confirm Mossling has not moved or rotated from its imported position and its `RootPart` is a small `~1.0 x 0.6 x 1.0` core at the base.
3. **Run Mode Check**: Click **Run** (F8) in Studio and confirm Mossling remains stationary, intact, and non-blocking to players.
4. **Idempotency Check**: Run `SetupMosslingModel.server.luau` again and verify Output reports `RootPart=Reused`, `WeldsCreated=0`, and `WeldsReused=<N>`.
