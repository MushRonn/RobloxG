# Task 012 — Creature Companion Animation System

## Architecture
- **Client-Side Visual-Only Procedural Animation**:
  - `CompanionAnimationConfig.luau`: Data-driven per-creature animation profiles (`Mossling`, `Dewdrop`, `Cindervix`, plus `DefaultProfile` fallback) defining `Idle`, `Walk`, and `Run` motion parameters and speed/blend thresholds.
  - `CompanionRigUtil.luau`: Converts static `WeldConstraint`s on replicated companion models into `Motor6D` joints (`Part0 = RootPart`, `Part1 = visualPart`, `C0 = rootInv * part.CFrame`) locally on the client, classifies part roles (`Body`, `Head`, `LimbLeft`, `LimbRight`, `DecorLeft`, `DecorRight`, `Tail`, `Eye`, `Decor`), and evaluates smooth blended `Motor6D.Transform` poses.
  - `CompanionAnimationController.luau`: Started in `ClientBootstrap.client.luau`. Watches `Workspace.ActiveCompanions`, tracks per-companion velocity from `RootPart.Position`, culls models beyond `MaxAnimationDistance` (`140` studs), and cleans up connections and rig state on model removal or `Stop()`.

## Why This Works with CompanionService
- Server-side `CompanionService` keeps `WeldConstraint`s and moves `RootPart` via `Model:PivotTo()` at 20 Hz without any server animation overhead.
- Clients locally replace `WeldConstraint`s with `Motor6D`s and animate `Motor6D.Transform` at `RenderStepped` framerate without ever modifying `RootPart.CFrame` or fighting server `PivotTo` replication.
- Zero unpublished animation asset IDs are needed, and `Task009_CompanionServiceTests` remains 100% intact.
