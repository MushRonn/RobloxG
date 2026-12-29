# Mossling — Roblox Studio Import & Task 008A Validation Report

## 1. Roblox Studio Import & Integration Instructions
1. Open `RobloxG` in **Roblox Studio**.
2. In the **Asset Manager** (or **3D Importer** via *Avatar / Model -> Import 3D*), select:
   `Assets/Creatures/Mossling/Mossling.fbx`
3. Verify **3D Importer** settings:
   - **File Units**: Studs / Automatic (target height `~2.23` studs)
   - **Invert Negative Faces / Double-Sided**: Not required (all meshes are manifold/solidified with outward normals)
   - **Insert as Model**: Enabled (`Mossling_Root` becomes the Model root)
4. After import:
   - Rename the imported `Model` to `Mossling`.
   - Create an invisible, non-colliding `Part` named `RootPart` (`Size = (1.6, 2.2, 1.6)`, `Transparency = 1`, `CanCollide = false`, `Anchored = false`) centered at the model's base/center, weld all `Mossling_*` `MeshPart`s to `RootPart` using `WeldConstraint`s, and set `Model.PrimaryPart = RootPart`.
   - Ensure `Mossling` faces **`-Z` Forward** (standard Roblox `LookVector` direction).
   - Place the finalized `Model` under `ServerStorage/CreatureModels/Mossling` (or upload as a Roblox Asset when ready to replace `Placeholder_Mossling` in `CreatureDefinitions.luau`).
   - Do **not** invent or hardcode fake `rbxassetid://` values before uploading.

## 2. Companion-Following & UI Compatibility
- **Companion Following**: `RootPart` at the base center with `WeldConstraint`s allows future `AlignPosition` / `AlignOrientation` or `Humanoid` / `AnimationController` movement without parts drifting apart.
- **Collection UI / ViewportFrame Preview**: Centered pivot, `~2.23` stud height, and `-Y` front-facing orientation (`-Z` in Roblox) allow a `ViewportFrame` camera placed at `CFrame.lookAt(Vector3.new(1.8, 1.4, -3.2), Vector3.new(0, 1.0, 0))` to frame Mossling cleanly.
- **Animation Readiness**: `Mossling_Leaf_L`, `Mossling_Leaf_R`, `Mossling_Arm_L`, `Mossling_Arm_R`, `Mossling_Foot_L`, and `Mossling_Foot_R` have separate meshes with joint-aligned origins for future rigging or procedural sway/bobbing.

## 3. Task 008A Quality Control & Validation Report
- **Blender Version**: `Blender 5.3.1`
- **Triangle Count**: `4,696` triangles (within Small Common budget of `2,500 – 6,000`)
- **Height / Grounding**: `Height = 2.229` units, `MinZ = 0.0000` (cleanly grounded at `Z = 0`)
- **Part Count**: `18` cleanly named `Mossling_*` meshes parented to `Mossling_Root`
- **Materials**: `8` named PBR-lite materials (`M_Mossling_*`)
- **Renders Inspected**: `Mossling_Front.png`, `Mossling_ThreeQuarter.png`, `Mossling_Side.png`, `Mossling_Back.png`
- **Existing Systems**: Tasks 001–007, `CreatureDefinitions.luau`, `ProfileConfig.DataStoreName` (`RobloxG_TEST_PlayerProfiles_v1`), and `default.project.json` remain untouched and intact.
