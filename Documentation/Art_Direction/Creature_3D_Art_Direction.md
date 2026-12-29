# RobloxG — Creature 3D Art Direction

## 1. Overall 3D Art Style
RobloxG uses a **stylized, tactile storybook-adventure** 3D aesthetic designed to feel cohesive inside Roblox while standing apart from existing commercial creature games.
- **Silhouette-first readability**: Every creature must read clearly from 25–40 studs away in third-person gameplay and inside small Collection UI cards.
- **Soft, sculpted forms**: Organic creatures use smooth, beveled, rounded volumes with intentional plane breaks rather than raw unsmoothed primitives or noisy high-frequency sculpting.
- **Grounded charm**: Creatures look like living inhabitants of Central Island—tactile, approachable, and expressive, with clear material contrast (matte organic skin vs. velvety moss vs. glossy eyes vs. firm bark/mineral accents).

## 2. Creature Proportions & Silhouette Principles
- **Head-to-Body Ratio**:
  - Companion / Starter / Small creatures: ~1:1.2 to 1:1.6 (large expressive head/torso mass, compact limbs) for immediate charm and readability.
  - Larger Defenders / Dragons / Late-tier creatures: ~1:2.2 to 1:3.0 for weight and presence.
- **Three-Read Rule**:
  1. **Primary Mass**: Torso/head core that defines weight and posture.
  2. **Secondary Signature**: Iconic elemental feature (e.g., Mossling's overhanging moss cap and twin sprout leaves).
  3. **Tertiary Accents**: Limbs, tail/roots, collar/frill, or surface clusters that add motion and asymmetry.
- **Line of Action**: Even in neutral idle pose, limbs and organic attachments should have gentle curvature and natural ground contact—avoid rigid T-poses or floating disconnected parts unless the creature canonically hovers.

## 3. Body Geometry & Surface Detail
- **Clean Quad-Dominant Topology**: Subdivided/sculpted organic forms with clean edge flow around limb sockets, neck, and facial planes.
- **No Unnecessary Micro-Detail**: Avoid 10k-triangle bark pores or individual grass blades. Use clustered, chunky stylized tufts, layered leaf silhouettes, and crisp bevels that catch Roblox directional sunlight.
- **Watertight & Manifold**: No open holes, inverted normals, or zero-thickness single-sided planes for solid parts (leaves and fins must have subtle thickness or clean double-sided solid geometry so Roblox backface culling never makes parts vanish).

## 4. Facial Design & Expressions
- **Expressive Eyes**:
  - Eyes are the focal point of personality. Use slightly recessed eye sockets or clean seated eye domes with a **dark pupil/iris**, **subtle colored rim/iris ring**, and a **crisp white specular catchlight** (or baked/modeled highlight) so creatures look alive even under flat UI lighting.
  - Keep eye geometry separate from the head mesh (`Eye_L`, `Eye_R`, `EyeHighlight_L`, `EyeHighlight_R`) so future blink/expression animations can scale or swap them easily.
- **Mouth & Cheek Accents**: Subtle, friendly mouth curve or beak/snout ridge; optional soft cheek blush/spot accents integrated cleanly into the face plane.
- **Originality**: Avoid oversized anime-style eye decals or direct imitations of commercial monster franchises; favor sculpted, slightly wide-setstorybook eyes with warm proportions.

## 5. Materials & Color Treatment
- **PBR-Lite / Stylized Principled**:
  - **Skin / Body**: Matte-to-satin (`Roughness 0.55–0.72`, `Specular 0.35`) in harmonious natural tones.
  - **Foliage / Moss**: Soft velvety matte (`Roughness 0.80–0.90`, subtle subsurface/warm bounce feel).
  - **Bark / Shell / Horns**: Slightly firmer satin (`Roughness 0.45–0.60`).
  - **Eyes**: Glossy (`Roughness 0.08–0.15`, `Coat` or high specular) for catchlights.
- **Value & Saturation Discipline**:
  - Keep base body colors within 25%–75% value and moderate saturation so Roblox lighting and `RarityVisualConfig` UI accents never wash out or clip.
  - Use 1 dominant color (60%), 1 secondary color (30%), and 1 accent color (10%).

## 6. Elemental Visual Identity
Each of the 18 `ElementTypes` has clear silhouette and material cues:
- **Grass**: Layered moss caps, broad rounded leaves, soft bark/root feet, dewdrop accents, sage/emerald/warm-wood palettes.
- **Water**: Translucent-feeling glossy crests, finned silhouettes, teardrop proportions, teal/cerulean palettes.
- **Fire**: Tapered flame tufts, warm ember cores, charcoal/ash contrast plates, amber/crimson palettes.
- **Rock / Ground / Steel**: Chamfered mineral plates, hex/faceted armor, matte stone vs. brushed metallic sheen.
- **Electric / Flying / Psychic / Fairy / Ghost / Dark / Dragon / Ice / Bug / Poison / Normal / Fighting**: Distinct silhouette motifs (chevron crests, aerodynamic plumes, floating rings, crystalline facets, chitin segments) matching `ElementTypes.luau` colors.

## 7. Rarity-Based Visual Treatment
Rarity (`RarityTiers.luau` & `RarityVisualConfig.luau`) enhances presentation **without** making Common creatures look unfinished:
- **Common & Uncommon**: Complete, polished, appealing silhouettes with clean 2–3 tone material palettes and crisp eyes.
- **Rare & Epic**: Richer secondary silhouette ornaments (e.g., dual-layered crests, subtle metallic/crystal trim) and more intricate color gradients.
- **Legendary, Mythical, Secret, Celestial**: Dramatic silhouette crowns/auras, emissive rune/core accents (within Roblox Neon/Bloom limits), and multi-part floating or articulated ornaments.

## 8. Scale & Proportions Relative to Roblox Player
- Standard Roblox R15 avatar height is **~5.0–5.5 studs** (~1.75–1.95 meters in Blender at 1 BU = 1 meter, imported at Roblox FBX scale).
- **Companion Scale Targets (in Roblox studs)**:
  - **Small Companion** (e.g., Mossling, Dewdrop): **2.2 – 2.8 studs** tall (~0.45x player height), sitting comfortably near the player's knee/hip height when following.
  - **Medium Creature**: **3.5 – 4.5 studs** tall.
  - **Large Creature**: **5.5 – 7.5 studs** tall.
- **Blender Working Units**: Model in **meters** where **1 Blender Unit (1 m) = 1 Roblox stud** or export with `apply_unit_scale` so that **Mossling's height in Roblox is ~2.4 studs** (specifically `2.4` units tall in Blender with `1 unit = 1 stud` export scale, or `0.672 m` exported at Roblox stud conversion—we standardize on **1 Blender meter = 1 Roblox stud** with `FBX` scale `0.01` / `APPLY_UNIT` verified at import, keeping meshes centered at `(0, 0, 0)` with feet resting cleanly at `Z = 0` in Blender / `Y = 0` in Roblox).

## 9. Polygon & Performance Budgets
- **Small / Common–Uncommon Creature**: **2,500 – 6,000 triangles** (target ~3,500–5,000 tris).
- **Medium / Rare–Epic Creature**: **5,000 – 9,500 triangles**.
- **Large / Legendary–Celestial Creature**: **8,000 – 15,000 triangles** (strictly under Roblox's 20,000-tri per-MeshPart limit).
- **Draw-Call Efficiency**: Group static material regions cleanly (3–6 materials max per creature) and merge non-animated sub-details into logical body parts.

## 10. Texture & Material Standards
- **Procedural-to-Material / Vertex-Clean Workflow**: Initial production assets use clean, named PBR materials (`M_<Creature>_<Region>`) that import cleanly into Roblox `MeshPart` / `SurfaceAppearance` or `MaterialVariant`.
- If baked textures are added later: `512x512` (Small) or `1024x1024` (Medium/Large) PNGs (`Albedo`, `Roughness`, `Normal`) stored under `Assets/Textures/Creatures/<CreatureId>/`.

## 11. Naming Conventions
- **Root / Model**: `<CreatureId>_Model` (e.g., `Mossling_Model`)
- **PrimaryPart / Root Anchor**: `RootPart` (invisible or core anchor at base center for companion following)
- **Mesh Parts**: `<CreatureId>_<PartName>` (e.g., `Mossling_Body`, `Mossling_MossCap`, `Mossling_Leaf_L`, `Mossling_Leaf_R`, `Mossling_Eye_L`, `Mossling_Eye_R`)
- **Materials**: `M_<CreatureId>_<Surface>` (e.g., `M_Mossling_Skin`, `M_Mossling_Moss`, `M_Mossling_Bark`)
- **Armature (when rigged)**: `Armature_<CreatureId>` with bones `Root`, `Pelvis`, `Spine`, `Head`, `Leg_L`, `Leg_R`, `Arm_L`, `Arm_R`, `Leaf_L`, `Leaf_R`.

## 12. Blender Organization
- Collection hierarchy inside `.blend`:
  - `00_Scene_Rig` (Lighting, Camera, Ground Turntable)
  - `01_<CreatureId>_Geo` (All creature mesh parts, parented to `<CreatureId>_Root` empty)
- All mesh transforms (`Location`, `Rotation`, `Scale`) **applied** (`Scale = 1, 1, 1`) before export, with origins placed cleanly (root at `(0, 0, 0)`, limbs/leaves at their pivot joints for future rigging).

## 13. Roblox Import/Export Requirements
- **Format**: Binary `.fbx`
- **Forward / Up Axis**: `-Z Forward`, `+Y Up` (Roblox standard)
- **Smoothing**: Face/Normals smoothing (`SMOOTH`), no loose vertices, no ngons where avoidable (triangulate or clean quads).
- **Orientation**: Creature faces **`-Z` in Roblox** (`-Y` in Blender before FBX axis conversion, so it looks toward the camera in front renders and faces forward when following the player).

## 14. Rigging & Animation Preparation
- Separate articulated parts (head/cap, body, stubby legs/arms, twin sprout leaves, eyes) or clean vertex groups so an armature can be bound without tearing.
- Pivot points of leaves, ears, and limbs sit at their attachment joints so simple procedural idle bobbing/swaying works in Roblox even before full keyframe animations are added.
