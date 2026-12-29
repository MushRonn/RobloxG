"""
generate_mossling.py
Generates the production-quality Mossling 3D model, materials, .blend project,
Roblox-ready .fbx export, and multi-angle preview renders.

Run headless via Blender:
  blender --background --python Tools/BlenderScripts/generate_mossling.py
"""

import math
import os
import sys
import bpy
import bmesh
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import creature_pipeline as cp


def create_mesh_object(name: str, bm: bmesh.types.BMesh, collection, parent, mat) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name + "_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    cp.link_object_to_collection(obj, collection)
    obj.parent = parent
    cp.assign_material(obj, mat)
    cp.apply_smooth_shading(obj)
    return obj


def build_body(collection, parent, mat):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.72)

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        # Normalized height in [-0.72, 0.72] -> t in [-1, 1]
        t = z / 0.72
        # Pear/sproutling profile: plump lower belly, softly tapered upper head
        radial = 1.08 - 0.24 * t - 0.08 * (t * t)
        x *= radial * 1.02
        y *= radial * 0.96
        # Gentle forward belly curve (-Y is front)
        if y < 0:
            y *= 1.05
        # Softly flatten bottom for grounded stance
        z_scaled = z * 1.15
        if z_scaled < -0.62:
            z_scaled = -0.62 + (z_scaled + 0.62) * 0.28
        v.co = Vector((x, y, z_scaled + 0.88))

    return create_mesh_object("Mossling_Body", bm, collection, parent, mat)


def build_moss_cap(collection, parent, mat):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=0.74)

    # Keep upper hemisphere + scalloped rim, sculpt organic moss drape
    to_delete = [v for v in bm.verts if v.co.z < -0.18]
    if to_delete:
        bmesh.ops.delete(bm, geom=to_delete, context="VERTS")

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        angle = math.atan2(y, x)
        # Scalloped organic lobes around rim; slightly higher in front (-Y) so eyes are clear
        front_lift = 0.16 * max(0.0, -y / 0.74)
        lobe = 0.07 * math.sin(angle * 5.0 + 0.4) + 0.04 * math.cos(angle * 3.0)
        z_new = z * 0.86 + lobe + front_lift
        # Hug upper head/back cleanly
        radial = 1.03 if z > 0.1 else 1.07
        v.co = Vector((x * radial, y * radial + 0.04, z_new + 1.18))

    obj = create_mesh_object("Mossling_MossCap", bm, collection, parent, mat)

    # Give the moss cap real thickness for Roblox single-sided rendering
    solidify = obj.modifiers.new(name="MossThickness", type="SOLIDIFY")
    solidify.thickness = 0.065
    solidify.offset = 0.5
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    cp.recalculate_normals(obj)
    cp.apply_smooth_shading(obj)
    return obj


def build_moss_tufts(collection, parent, mat):
    bm = bmesh.new()
    tuft_specs = [
        (Vector((-0.38, 0.06, 1.76)), Vector((0.22, 0.20, 0.16))),
        (Vector((0.34, 0.16, 1.72)), Vector((0.18, 0.17, 0.14))),
        (Vector((-0.14, 0.44, 1.66)), Vector((0.17, 0.17, 0.13))),
        (Vector((0.48, -0.18, 1.54)), Vector((0.15, 0.15, 0.12))),
    ]
    for pos, scale in tuft_specs:
        ret = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
        for v in ret["verts"]:
            v.co = Vector((v.co.x * scale.x, v.co.y * scale.y, v.co.z * scale.z)) + pos

    return create_mesh_object("Mossling_MossTufts", bm, collection, parent, mat)


def build_stem(collection, parent, mat):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=12,
        radius1=0.075,
        radius2=0.048,
        depth=0.28,
    )
    for v in bm.verts:
        # Subtle organic bend
        t = (v.co.z + 0.14) / 0.28
        v.co.x += 0.03 * math.sin(t * math.pi)
        v.co.z += 1.88
    return create_mesh_object("Mossling_Stem", bm, collection, parent, mat)


def build_leaf(name: str, collection, parent, mat, length: float, width: float, tilt_euler: tuple, base_pos: Vector):
    bm = bmesh.new()
    # Build a clean, curved, tapered organic leaf blade in local space (origin at stem joint)
    rings = 8
    ring_verts = []
    for i in range(rings + 1):
        t = i / rings
        # Leaf width profile: narrow base -> wide belly -> pointed tip
        w = width * math.sin(math.pow(t, 0.65) * math.pi) * (1.0 - 0.15 * t)
        if i == 0:
            w = 0.025
        elif i == rings:
            w = 0.004
        y_len = t * length
        # Gentle arch upward then droop at tip
        z_arch = 0.14 * math.sin(t * math.pi) - 0.05 * (t * t)
        v_left = bm.verts.new((-w, y_len, z_arch))
        v_mid = bm.verts.new((0.0, y_len, z_arch - 0.015 * math.sin(t * math.pi)))
        v_right = bm.verts.new((w, y_len, z_arch))
        ring_verts.append((v_left, v_mid, v_right))

    for i in range(rings):
        l0, m0, r0 = ring_verts[i]
        l1, m1, r1 = ring_verts[i + 1]
        bm.faces.new((l0, m0, m1, l1))
        bm.faces.new((m0, r0, r1, m1))

    obj = create_mesh_object(name, bm, collection, parent, mat)
    solidify = obj.modifiers.new(name="LeafThickness", type="SOLIDIFY")
    solidify.thickness = 0.028
    solidify.offset = 0.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    cp.recalculate_normals(obj)
    cp.apply_smooth_shading(obj)

    obj.location = base_pos
    obj.rotation_euler = Euler(tilt_euler, "XYZ")
    return obj


def build_foot(name: str, collection, parent, mat, side: float):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        x = v.co.x * 0.19
        y = v.co.y * 0.25 - 0.05
        z = v.co.z * 0.12
        if z < -0.07:
            z = -0.07 + (z + 0.07) * 0.25
        v.co = Vector((x, y, z))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = Vector((side * 0.30, -0.06, 0.11))
    obj.rotation_euler = Euler((0.0, 0.0, -side * 0.22), "XYZ")
    return obj


def build_arm(name: str, collection, parent, mat, side: float):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        # Origin near shoulder joint
        x = v.co.x * 0.12
        y = v.co.y * 0.12
        z = (v.co.z - 0.65) * 0.25
        v.co = Vector((x, y, z))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = Vector((side * 0.72, -0.14, 0.88))
    obj.rotation_euler = Euler((0.45, -side * 0.50, 0.0), "XYZ")
    return obj


def build_eye(name: str, collection, parent, mat, pos: Vector, rot_z: float):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.105, v.co.y * 0.06, v.co.z * 0.135))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    obj.rotation_euler = Euler((0.08, 0.0, rot_z), "XYZ")
    return obj


def build_highlight(name: str, collection, parent, mat, pos: Vector):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.032)
    for v in bm.verts:
        v.co.y *= 0.55
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    return obj


def build_cheek(name: str, collection, parent, mat, pos: Vector, rot_z: float):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.095, v.co.y * 0.035, v.co.z * 0.055))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    obj.rotation_euler = Euler((0.08, 0.0, rot_z), "XYZ")
    return obj


def build_mouth(collection, parent, mat):
    bm = bmesh.new()
    # Gentle friendly U-smile made of connected capsule-like segments
    segments = 10
    radius = 0.018
    ring_verts = []
    for i in range(segments + 1):
        t = (i / segments) * 2.0 - 1.0  # [-1, 1]
        cx = t * 0.11
        cz = 0.83 + 0.035 * (t * t)
        cy = -0.775 + 0.025 * (t * t)
        ring = []
        for j in range(8):
            ang = (j / 8) * 2.0 * math.pi
            ring.append(bm.verts.new((cx, cy + math.cos(ang) * radius, cz + math.sin(ang) * radius)))
        ring_verts.append(ring)

    for i in range(segments):
        r0 = ring_verts[i]
        r1 = ring_verts[i + 1]
        for j in range(8):
            jn = (j + 1) % 8
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))

    # Cap ends
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    return create_mesh_object("Mossling_Mouth", bm, collection, parent, mat)


def build_dewdrop(collection, parent, mat):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.075)
    for v in bm.verts:
        if v.co.z > 0:
            t = v.co.z / 0.075
            pinch = max(0.15, 1.0 - 0.65 * t)
            v.co.x *= pinch
            v.co.y *= pinch
            v.co.z *= 1.35
    obj = create_mesh_object("Mossling_Dewdrop", bm, collection, parent, mat)
    obj.location = Vector((0.40, -0.52, 1.68))
    obj.rotation_euler = Euler((0.25, 0.35, 0.0), "XYZ")
    return obj


def generate_mossling():
    cp.reset_scene()
    cp.configure_render_engine(samples=32)

    scene_col = cp.get_or_create_collection("00_Scene_Rig")
    geo_col = cp.get_or_create_collection("01_Mossling_Geo")
    root = cp.create_root_empty("Mossling_Root", geo_col)

    # Materials
    m_body = cp.create_stylized_material("M_Mossling_Body", "#C9D6AE", roughness=0.68, specular=0.35)
    m_moss = cp.create_stylized_material("M_Mossling_Moss", "#488B49", roughness=0.85, specular=0.20)
    m_leaf = cp.create_stylized_material("M_Mossling_Leaf", "#6EC05B", roughness=0.58, specular=0.40)
    m_bark = cp.create_stylized_material("M_Mossling_Bark", "#6F533E", roughness=0.72, specular=0.30)
    m_eye = cp.create_stylized_material("M_Mossling_Eye", "#1B221D", roughness=0.10, specular=0.85, coat=0.5)
    m_hi = cp.create_stylized_material("M_Mossling_Highlight", "#FFFFFF", roughness=0.05, specular=0.90)
    m_cheek = cp.create_stylized_material("M_Mossling_Cheek", "#DF8D7E", roughness=0.65, specular=0.30)
    m_dew = cp.create_stylized_material("M_Mossling_Dew", "#9FE8F7", roughness=0.06, specular=0.95, coat=0.8)

    meshes = []
    meshes.append(build_body(geo_col, root, m_body))
    meshes.append(build_moss_cap(geo_col, root, m_moss))
    meshes.append(build_moss_tufts(geo_col, root, m_moss))
    meshes.append(build_stem(geo_col, root, m_bark))
    meshes.append(
        build_leaf(
            "Mossling_Leaf_L",
            geo_col,
            root,
            m_leaf,
            length=0.58,
            width=0.22,
            tilt_euler=(0.38, 0.22, 1.35),
            base_pos=Vector((0.0, 0.0, 1.98)),
        )
    )
    meshes.append(
        build_leaf(
            "Mossling_Leaf_R",
            geo_col,
            root,
            m_leaf,
            length=0.46,
            width=0.18,
            tilt_euler=(0.52, -0.25, -1.15),
            base_pos=Vector((0.02, 0.0, 1.96)),
        )
    )
    meshes.append(build_foot("Mossling_Foot_L", geo_col, root, m_bark, -1.0))
    meshes.append(build_foot("Mossling_Foot_R", geo_col, root, m_bark, 1.0))
    meshes.append(build_arm("Mossling_Arm_L", geo_col, root, m_bark, -1.0))
    meshes.append(build_arm("Mossling_Arm_R", geo_col, root, m_bark, 1.0))

    meshes.append(build_eye("Mossling_Eye_L", geo_col, root, m_eye, Vector((-0.24, -0.735, 0.98)), 0.24))
    meshes.append(build_eye("Mossling_Eye_R", geo_col, root, m_eye, Vector((0.24, -0.735, 0.98)), -0.24))
    meshes.append(build_highlight("Mossling_EyeHighlight_L", geo_col, root, m_hi, Vector((-0.27, -0.79, 1.02))))
    meshes.append(build_highlight("Mossling_EyeHighlight_R", geo_col, root, m_hi, Vector((0.21, -0.79, 1.02))))
    meshes.append(build_cheek("Mossling_Cheek_L", geo_col, root, m_cheek, Vector((-0.38, -0.68, 0.84)), 0.42))
    meshes.append(build_cheek("Mossling_Cheek_R", geo_col, root, m_cheek, Vector((0.38, -0.68, 0.84)), -0.42))
    meshes.append(build_mouth(geo_col, root, m_eye))
    meshes.append(build_dewdrop(geo_col, root, m_dew))

    # Ground cleanly to Z = 0 and apply scale/rotation transforms
    bpy.context.view_layer.update()
    cp.ground_meshes_to_z0(meshes)
    bpy.context.view_layer.update()
    for obj in meshes:
        cp.apply_scale_and_rotation(obj)

    tri_count = cp.count_triangles(meshes)

    # Measure height
    min_z, max_z = float("inf"), float("-inf")
    for obj in meshes:
        for v in obj.data.vertices:
            wz = (obj.matrix_world @ v.co).z
            min_z = min(min_z, wz)
            max_z = max(max_z, wz)
    height = max_z - min_z

    # Setup studio lighting, turntable, and render 4 views
    target_center = Vector((0.0, 0.0, height * 0.48))
    camera = cp.setup_preview_studio(scene_col, target_center)

    asset_dir = os.path.join(PROJECT_ROOT, "Assets", "Creatures", "Mossling")
    renders_dir = os.path.join(asset_dir, "Renders")

    cp.render_view(camera, Vector((0.0, -4.2, height * 0.56)), target_center, os.path.join(renders_dir, "Mossling_Front.png"))
    cp.render_view(camera, Vector((2.9, -3.1, height * 0.68)), target_center, os.path.join(renders_dir, "Mossling_ThreeQuarter.png"))
    cp.render_view(camera, Vector((4.2, 0.0, height * 0.56)), target_center, os.path.join(renders_dir, "Mossling_Side.png"))
    cp.render_view(camera, Vector((0.0, 4.2, height * 0.60)), target_center, os.path.join(renders_dir, "Mossling_Back.png"))

    # Reset camera to hero 3/4 view before saving .blend
    camera.location = Vector((2.9, -3.1, height * 0.68))
    camera.rotation_euler = (target_center - camera.location).to_track_quat("-Z", "Y").to_euler()

    blend_path = os.path.join(asset_dir, "Mossling.blend")
    fbx_path = os.path.join(asset_dir, "Mossling.fbx")
    cp.save_blend(blend_path)
    cp.export_fbx(fbx_path, root, meshes)

    print(f"[MOSSLING_SUMMARY] Height={height:.3f} | MinZ={min_z:.4f} | Triangles={tri_count} | Parts={len(meshes)}")
    print(f"[MOSSLING_OUTPUT] Blend={blend_path} | FBX={fbx_path}")


if __name__ == "__main__":
    generate_mossling()
