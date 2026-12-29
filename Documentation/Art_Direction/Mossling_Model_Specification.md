# Mossling — 3D Model Specification

## 1. Canonical Identity
- **DefinitionId**: `Mossling`
- **PrimaryType**: `Grass` (`SecondaryType = nil`)
- **Rarity**: `Common`
- **Role**: `Balanced`
- **IsStarter**: `true`
- **Canonical Description**: *"A gentle forest sproutling that absorbs morning dew through its mossy cap."*
- **Existing ModelId**: `Placeholder_Mossling` (preserved until Studio upload)

## 2. Visual Concept & Silhouette
Mossling is an original, friendly forest spirit built around a **plump sproutling silhouette** (~2.4 studs tall in Roblox):
- **Primary Mass (`Mossling_Body`)**: Soft pear-shaped organic torso/head with a gentle forward posture, rounded belly, and grounded base.
- **Secondary Signature (`Mossling_MossCap`, `Mossling_Stem`, `Mossling_Leaf_L`, `Mossling_Leaf_R`)**: A thick, scalloped, asymmetric moss cap draped over the crown and upper back, topped with a short woody stem and two curved, asymmetrically posed sprout leaves.
- **Tertiary Accents (`Mossling_Arm_L/R`, `Mossling_Foot_L/R`, `Mossling_MossTufts`, `Mossling_Dewdrop`)**: Rounded bark-toned root-feet resting at `Z = 0`, stubby arms, clustered moss puffs, and a single glossy morning dewdrop resting on the cap.
- **Facial Expression (`Mossling_Eye_L/R`, `Mossling_EyeHighlight_L/R`, `Mossling_Cheek_L/R`, `Mossling_Mouth`)**: Wide-set glossy dark eyes with crisp catchlights, soft petal-toned cheek accents, and a gentle curved smile.

## 3. Color & Material Palette
| Material Name | Region | Base Color (Hex) | Roughness | Notes |
|---|---|---|---|---|
| `M_Mossling_Body` | Torso / Head | `#C9D6AE` | `0.68` | Soft sage-cream organic skin |
| `M_Mossling_Moss` | Moss Cap & Tufts | `#488B49` | `0.85` | Velvety forest moss |
| `M_Mossling_Leaf` | Twin Sprout Leaves | `#6EC05B` | `0.58` | Fresh vibrant leaf green |
| `M_Mossling_Bark` | Stem, Feet, Arms | `#6F533E` | `0.72` | Warm forest bark |
| `M_Mossling_Eye` | Eyes & Mouth | `#1B221D` | `0.10` | Glossy dark-emerald charcoal |
| `M_Mossling_Highlight` | Eye Catchlights | `#FFFFFF` | `0.05` | Crisp specular highlight |
| `M_Mossling_Cheek` | Cheek Spots | `#DF8D7E` | `0.65` | Soft warm blush |
| `M_Mossling_Dew` | Morning Dewdrop | `#9FE8F7` | `0.06` | Glossy morning dew |

## 4. Hierarchy & Object Naming
- **Collection**: `01_Mossling_Geo`
- **Root Empty**: `Mossling_Root` at `(0, 0, 0)`
- **Child Meshes**:
  - `Mossling_Body`
  - `Mossling_MossCap`
  - `Mossling_MossTufts`
  - `Mossling_Stem`
  - `Mossling_Leaf_L` (pivot at stem joint)
  - `Mossling_Leaf_R` (pivot at stem joint)
  - `Mossling_Arm_L` (pivot at shoulder)
  - `Mossling_Arm_R` (pivot at shoulder)
  - `Mossling_Foot_L` (pivot at ankle, sole at `Z = 0`)
  - `Mossling_Foot_R` (pivot at ankle, sole at `Z = 0`)
  - `Mossling_Eye_L`, `Mossling_Eye_R`
  - `Mossling_EyeHighlight_L`, `Mossling_EyeHighlight_R`
  - `Mossling_Cheek_L`, `Mossling_Cheek_R`
  - `Mossling_Mouth`
  - `Mossling_Dewdrop`

## 5. Scale, Orientation & Budget
- **Target Roblox Height**: `~2.4` studs (small companion tier: `2.2–2.8` studs).
- **Orientation**: Faces `-Y` in Blender (`-Z` Forward in Roblox FBX export).
- **Ground Contact**: Lowest vertices of `Mossling_Foot_L` and `Mossling_Foot_R` sit at `Z = 0`.
- **Triangle Budget**: Target `3,000 – 5,500` triangles (well within Small Common budget of `2,500 – 6,000`).

## 6. Asset Deliverables
- **Blender Project**: `Assets/Creatures/Mossling/Mossling.blend`
- **FBX Export**: `Assets/Creatures/Mossling/Mossling.fbx`
- **Preview Renders**:
  - `Assets/Creatures/Mossling/Renders/Mossling_Front.png`
  - `Assets/Creatures/Mossling/Renders/Mossling_ThreeQuarter.png`
  - `Assets/Creatures/Mossling/Renders/Mossling_Side.png`
  - `Assets/Creatures/Mossling/Renders/Mossling_Back.png`
- **Generator Script**: `Tools/BlenderScripts/generate_mossling.py` (using shared `Tools/BlenderScripts/creature_pipeline.py`)
