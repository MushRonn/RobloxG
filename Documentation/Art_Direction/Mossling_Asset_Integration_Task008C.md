# Task 008C — Mossling Asset Integration

## 1. Asset Location & Hierarchy
The production Mossling template model is integrated into server-only storage via Rojo at:

`ServerStorage/Assets/Creatures/Mossling`

This keeps the template inaccessible to direct client modification while remaining identifiable by its canonical `CreatureDefinitions` ID (`"Mossling"`).

```text
ServerStorage
└── Assets (Folder)
    └── Creatures (Folder)
        └── Mossling (Model, PrimaryPart = RootPart)
            └── Mossling_Root (Model, PrimaryPart = RootPart)
                ├── RootPart (Part)
                ├── Mossling_Arm_L (MeshPart) -> Weld_Mossling_Arm_L (WeldConstraint)
                ├── Mossling_Arm_R (MeshPart) -> Weld_Mossling_Arm_R (WeldConstraint)
                ├── Mossling_Body (MeshPart) -> Weld_Mossling_Body (WeldConstraint)
                ├── ... (18 MeshParts total, each with 1 WeldConstraint)
                └── Mossling_Stem (MeshPart) -> Weld_Mossling_Stem (WeldConstraint)
```

## 2. Rojo Integration Method
In `default.project.json`, `ServerStorage` maps `Roblox/Source/ServerStorage` and explicitly mounts the single source-of-truth `.rbxm` file:
```json
"ServerStorage": {
  "$path": "Roblox/Source/ServerStorage",
  "Assets": {
    "$className": "Folder",
    "Creatures": {
      "$className": "Folder",
      "Mossling": {
        "$path": "Assets/Creatures/Mossling/Mossling.rbxm"
      }
    }
  }
}
```
Why this approach:
- Preserves all 18 imported `MeshPart`s, materials, colors, `WeldConstraint`s, `RootPart`, and `PrimaryPart` references without converting or stripping binary model data.
- Avoids duplicating `Mossling.rbxm` inside `Roblox/Source/ServerStorage/`.
- Keeps `Mossling.blend`, `Mossling.fbx`, and `Renders/*.png` excluded from the built Roblox place.

## 3. Future Usage (Companion Spawning & UI Previews)
Future tasks (not implemented in Task 008C) can resolve a creature template by `DefinitionId`:
```lua
local creaturesFolder = ServerStorage:WaitForChild("Assets"):WaitForChild("Creatures")
local template = creaturesFolder:FindFirstChild(definitionId)
```
When cloning for world companion spawning, clone from `ServerStorage.Assets.Creatures[definitionId]` on the server, position via `clone:PivotTo(...)`, and apply the chosen companion movement/collision configuration.

## 4. Validation Summary
- `Assets/Creatures/Mossling/Mossling.rbxm` exists (`41,675` bytes, `<roblox!` binary header).
- `rojo build -o RojoTest.rbxlx` succeeded cleanly.
- XML inspection of `RojoTest.rbxlx` confirmed `ServerStorage/Assets/Creatures/Mossling` contains `18` `MeshPart`s, `18` `WeldConstraint`s, `1` `RootPart`, and both `Mossling.PrimaryPart` and `Mossling_Root.PrimaryPart` pointing to `RootPart`.
- Tasks 001–007, `ProfileConfig.DataStoreName` (`RobloxG_TEST_PlayerProfiles_v1`), `Mossling.blend`, and `Mossling.fbx` remain untouched.
