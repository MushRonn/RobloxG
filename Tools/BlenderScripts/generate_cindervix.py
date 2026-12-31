"""
generate_cindervix.py
Generates the production-quality Cindervix 3D model, materials, .blend project,
Roblox-ready .fbx export, and multi-angle preview renders.

Cindervix is an original agile ember fox whose tail sparks brighter whenever it
sprints. Fire element: tapered flame tufts, warm ember cores, charcoal/ash contrast
plates, amber/crimson palette. Rare rarity, Attacker role.

Run headless via Blender:
  blender --background --python Tools/BlenderScripts/generate_cindervix.py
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
    """Cindervix_Body: lean, agile ember fox torso — smaller than Mossling's plump body."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.60)

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        t = z / 0.60  # [-1, 1]
        # Lean fox profile: narrower chest, tapered waist
        radial = 1.00 - 0.14 * t - 0.06 * (t * t)
        x *= radial * 1.02
        y *= radial * 0.94
        # Forward fox posture
        if y < 0:
            y *= 1.06
        # Flatten bottom for stance
        z_scaled = z * 1.18
        if z_scaled < -0.58:
            z_scaled = -0.58 + (z_scaled + 0.58) * 0.30
        v.co = Vector((x, y, z_scaled + 0.80))

    return create_mesh_object("Cindervix_Body", bm, collection, parent, mat)


def build_head(collection, parent, mat):
    """Cindervix_Head: fox-like head with pointed snout and alert ears."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=0.50)

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        # Stretch into fox head shape, snout forward (-Y)
        t = z / 0.50
        radial = 1.02 - 0.10 * abs(t)
        x *= radial
        y *= radial
        if y < -0.3:
            y *= 1.25  # elongate snout forward
        z = z * 0.92
        v.co = Vector((x, y, z + 1.32))

    obj = create_mesh_object("Cindervix_Head", bm, collection, parent, mat)
    obj.rotation_euler = Euler((0.05, 0.0, 0.0), "XYZ")
    return obj


def build_ear(name: str, collection, parent, mat, side: float):
    """Cindervix_Ear_L/R: pointed fox ears."""
    bm = bmesh.new()
    # Triangular ear blade
    bm.verts.new((0.0, 0.0, 0.0))
    bm.verts.new((side * 0.14, 0.0, 0.32))
    bm.verts.new((side * 0.10, -0.08, 0.28))
    bm.verts.new((side * -0.02, -0.02, 0.30))
    bm.faces.new((0, 1, 2, 3))

    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = Vector((side * 0.30, -0.10, 1.62))
    obj.rotation_euler = Euler((side * -0.35, 0.0, side * 0.70), "XYZ")
    return obj


def build_flame_tuft(name: str, collection, parent, mat, pos: Vector, rot: tuple):
    """Cindervix_FlameTuft: flame-shaped ember accents on head and back."""
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=12,
        radius1=0.09,
        radius2=0.02,
        depth=0.42,
    )
    for v in bm.verts:
        t = (v.co.z + 0.21) / 0.42
        # Flame flicker curve
        radial = 1.0 + 0.15 * math.sin(t * math.pi * 2.0)
        v.co.x *= radial
        v.co.y *= radial

    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    obj.rotation_euler = Euler(rot, "XYZ")
    return obj


def build_leg(name: str, collection, parent, mat, side: float):
    """Cindervix_Leg_L/R: slender fox legs."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        x = v.co.x * 0.14
        y = v.co.y * 0.14 - 0.04
        z = (v.co.z - 0.55) * 0.42
        if z < -0.28:
            z = -0.28 + (z + 0.28) * 0.30
        v.co = Vector((x, y, z))

    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = Vector((side * 0.42, -0.02, 0.62))
    obj.rotation_euler = Euler((side * 0.18, 0.0, side * 0.28), "XYZ")
    return obj


def build_tail_base(collection, parent, mat):
    """Cindervix_TailBase: base of the sparking ember tail."""
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=14,
        radius1=0.14,
        radius2=0.07,
        depth=0.48,
    )
    obj = create_mesh_object("Cindervix_TailBase", bm, collection, parent, mat)
    obj.location = Vector((0.0, 0.22, 0.72))
    obj.rotation_euler = Euler((0.20, 0.0, 0.0), "XYZ")
    return obj


def build_tail_tip(collection, parent, mat):
    """Cindervix_TailTip: glowing ember spark at tail end."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.16, v.co.y * 0.12, v.co.z * 0.55))
    obj = create_mesh_object("Cindervix_TailTip", bm, collection, parent, mat)
    obj.location = Vector((0.0, 0.42, 0.35))
    obj.rotation_euler = Euler((0.45, 0.0, 0.0), "XYZ")
    return obj


def build_eye(name: str, collection, parent, mat, pos: Vector, rot_z: float):
    """Cindervix_Eye_L/R: intense glowing amber eyes."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.11, v.co.y * 0.07, v.co.z * 0.14))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    obj.rotation_euler = Euler((0.08, 0.0, rot_z), "XYZ")
    return obj


def build_highlight(name: str, collection, parent, mat, pos: Vector):
    """Cindervix_EyeHighlight_L/R: crisp white catchlights."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.032)
    for v in bm.verts:
        v.co.y *= 0.55
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    return obj


def build_mouth(collection, parent, mat):
    """Cindervix_Mouth: small closed fox muzzle line."""
    bm = bmesh.new()
    segments = 8
    radius = 0.014
    ring_verts = []
    for i in range(segments + 1):
        t = (i / segments) * 2.0 - 1.0
        cx = t * 0.09
        cz = 0.72 + 0.025 * (t * t)
        cy = -0.68 + 0.020 * (t * t)
        ring = []
        for j in range(6):
            ang = (j / 6) * 2.0 * math.pi
            ring.append(bm.verts.new((cx, cy + math.cos(ang) * radius, cz + math.sin(ang) * radius)))
        ring_verts.append(ring)

    for i in range(segments):
        r0 = ring_verts[i]
        r1 = ring_verts[i + 1]
        for j in range(6):
            jn = (j + 1) % 6
            bm.faces.new((r0[j], r0[jn], r1[jn], r1[j]))

    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    return create_mesh_object("Cindervix_Mouth", bm, collection, parent, mat)


def generate_cindervix():
    cp.reset_scene()
    cp.configure_render_engine(samples=32)

    scene_col = cp.get_or_create_collection("00_Scene_Rig")
    geo_col = cp.get_or_create_collection("01_Cindervix_Geo")
    root = cp.create_root_empty("Cindervix_Root", geo_col)

    # Materials — Fire element: ember/crimson/amber palette with charcoal/ash contrast
    m_body = cp.create_stylized_material("M_Cindervix_Body", "#C27A3D", roughness=0.62, specular=0.40, metallic=0.05)
    m_head = cp.create_stylized_material("M_Cindervix_Head", "#A85A2E", roughness=0.60, specular=0.42, metallic=0.05)
    m_flame = cp.create_stylized_material("M_Cindervix_Flame", "#FF6B35", roughness=0.40, specular=0.75, coat=0.4)
    m_tailtip = cp.create_stylized_material("M_Cindervix_TailTip", "#FF4500", roughness=0.12, specular=0.90, coat=0.8)
    m_eye = cp.create_stylized_material("M_Cindervix_Eye", "#FF8C00", roughness=0.06, specular=0.90, coat=0.6)
    m_hi = cp.create_stylized_material("M_Cindervix_Highlight", "#FFFFFF", roughness=0.04, specular=0.94)
    m_mouth = cp.create_stylized_material("M_Cindervix_Mouth", "#2D1B10", roughness=0.50, specular=0.30)
    m_ash = cp.create_stylized_material("M_Cindervix_Ash", "#3E2B24", roughness=0.78, specular=0.25)

    meshes = []
    meshes.append(build_body(geo_col, root, m_body))
    meshes.append(build_head(geo_col, root, m_head))
    meshes.append(build_ear("Cindervix_Ear_L", geo_col, root, m_ash, -1.0))
    meshes.append(build_ear("Cindervix_Ear_R", geo_col, root, m_ash, 1.0))
    meshes.append(build_flame_tuft("Cindervix_FlameTuft_L", geo_col, root, m_flame,
                                  Vector((-0.18, 0.0, 1.68)), (0.2, 0.1, 0.15)))
    meshes.append(build_flame_tuft("Cindervix_FlameTuft_R", geo_col, root, m_flame,
                                  Vector((0.18, 0.0, 1.68)), (0.2, -0.1, -0.15)))
    meshes.append(build_leg("Cindervix_Leg_L", geo_col, root, m_ash, -1.0))
    meshes.append(build_leg("Cindervix_Leg_R", geo_col, root, m_ash, 1.0))
    meshes.append(build_tail_base(geo_col, root, m_flame))
    meshes.append(build_tail_tip(geo_col, root, m_tailtip))
    meshes.append(build_eye("Cindervix_Eye_L", geo_col, root, m_eye, Vector((-0.20, -0.66, 1.42)), 0.28))
    meshes.append(build_eye("Cindervix_Eye_R", geo_col, root, m_eye, Vector((0.20, -0.66, 1.42)), -0.28))
    meshes.append(build_highlight("Cindervix_EyeHighlight_L", geo_col, root, m_hi, Vector((-0.23, -0.72, 1.46))))
    meshes.append(build_highlight("Cindervix_EyeHighlight_R", geo_col, root, m_hi, Vector((0.17, -0.72, 1.46))))
    meshes.append(build_mouth(geo_col, root, m_mouth))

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

    asset_dir = os.path.join(PROJECT_ROOT, "Assets", "Creatures", "Cindervix")
    renders_dir = os.path.join(asset_dir, "Renders")

    cp.render_view(camera, Vector((0.0, -4.2, height * 0.56)), target_center,
                   os.path.join(renders_dir, "Cindervix_Front.png"))
    cp.render_view(camera, Vector((2.9, -3.1, height * 0.68)), target_center,
                   os.path.join(renders_dir, "Cindervix_ThreeQuarter.png"))
    cp.render_view(camera, Vector((4.2, 0.0, height * 0.56)), target_center,
                   os.path.join(renders_dir, "Cindervix_Side.png"))
    cp.render_view(camera, Vector((0.0, 4.2, height * 0.60)), target_center,
                   os.path.join(renders_dir, "Cindervix_Back.png"))

    # Reset camera to hero 3/4 view before saving .blend
    camera.location = Vector((2.9, -3.1, height * 0.68))
    camera.rotation_euler = (target_center - camera.location).to_track_quat("-Z", "Y").to_euler()

    blend_path = os.path.join(asset_dir, "Cindervix.blend")
    fbx_path = os.path.join(asset_dir, "Cindervix.fbx")
    cp.save_blend(blend_path)
    cp.export_fbx(fbx_path, root, meshes)

    print(f"[CINDERVIX_SUMMARY] Height={height:.3f} | MinZ={min_z:.4f} | Triangles={tri_count} | Parts={len(meshes)}")
    print(f"[CINDERVIX_OUTPUT] Blend={blend_path} | FBX={fbx_path}")


if __name__ == "__main__":
    generate_cindervix()
