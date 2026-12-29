# Mossling — Roblox Studio Import & Integration Guide

## 1. How to Run the Integration Script
1. Open `RobloxG` in **Roblox Studio** with the imported `Mossling` model in `Workspace`.
2. Open **View -> Command Bar** (and switch to **Server** context if in a running Play Solo session, or run directly in **Edit** mode).
3. Copy the contents of `Tools/RobloxScripts/SetupMosslingModel.server.luau`, paste into the Command Bar, and press **Enter**.
4. Check the **Output** window for:
   `[SetupMosslingModel] SUCCESS: MeshParts=<N> | RootPart=Created ... | WeldsCreated=<N> | WeldsReused=0 | PrimaryPart=Workspace.Mossling.Mossling_Root.RootPart`
5. Re-running the script is safe and idempotent: it will reuse `RootPart` and existing `WeldConstraint`s without creating duplicates.

## 2. Expected Model Hierarchy After Setup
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

## 3. RootPart Configuration
- **Parent**: `Workspace.Mossling.Mossling_Root`
- **PrimaryPart**: `Mossling_Root.PrimaryPart = RootPart`
- **Position & Orientation**: Centered on the oriented bounding box computed from all `MeshPart`s in `Mossling_Root` (preserves imported position and orientation without moving Mossling).
- **Size**: Matches the bounding box extents of all `MeshPart`s (minimum `0.5` studs per axis).
- **Properties**:
  - `Transparency = 1`, `CastShadow = false`
  - `Anchored = false`, `CanCollide = true`, `CanTouch = false`, `CanQuery = true`, `Massless = false`
  - `CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.0, 1.0, 1.0)` (zero elasticity so it settles cleanly on ground).

## 4. MeshPart & Weld Configuration
- **Every `MeshPart`** inside `Mossling_Root` (discovered recursively):
  - `Anchored = false`
  - `CanCollide = false`
  - `CanTouch = false`
  - `Massless = true`
  - Geometry, `CFrame`, `Size`, `Material`, `Color`, `TextureID`, and `SurfaceAppearance` are preserved untouched.
- **Welds**:
  - One `WeldConstraint` per `MeshPart` named `Weld_<MeshPartName>`, with `Part0 = RootPart`, `Part1 = <MeshPart>`, parented to `<MeshPart>`.
  - Duplicate welds are prevented by checking all existing `WeldConstraint`s inside `Mossling_Root` before creating new ones.

## 5. How to Verify the Model in Studio
1. **Hierarchy Check**: Expand `Workspace.Mossling.Mossling_Root` in the Explorer and confirm `RootPart` exists, `Mossling_Root.PrimaryPart` points to `RootPart`, and every `MeshPart` has a single `Weld_<Name>` child.
2. **Physics Check**: Click **Run** (F8) in Studio and confirm Mossling settles onto the baseplate/ground intact without any parts falling apart or exploding.
3. **Orientation Check**: Select `RootPart` and verify its `LookVector` (`-Z` front face) points in the direction Mossling's eyes/face point.
4. **Idempotency Check**: Run `SetupMosslingModel.server.luau` a second time and verify Output reports `RootPart=Reused`, `WeldsCreated=0`, and `WeldsReused=<N>`.

## 6. Remaining Manual Steps
- Once verified in `Workspace`, manually move `Mossling` into `ServerStorage/CreatureModels` when ready for future companion-spawning/ViewportFrame tasks (not automated by this script).
- Do not replace `ModelId = "Placeholder_Mossling"` in `CreatureDefinitions.luau` until an official Roblox asset upload is performed.
