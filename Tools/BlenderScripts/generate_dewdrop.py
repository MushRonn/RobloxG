"""
generate_dewdrop.py
Generates the production-quality Dewdrop 3D model, materials, .blend project,
Roblox-ready .fbx export, and multi-angle preview renders.

Dewdrop is an original buoyant tide-slime that stores pure spring water inside
its translucent crest. Water element: translucent glossy crest, finned silhouette,
teardrop proportions, teal/cerulean palette.

Run headless via Blender:
  blender --background --python Tools/BlenderScripts/generate_dewdrop.py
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
    """Dewdrop_Body: soft plump translucent tide-slime torso, pear-shaped, buoyant."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.70)

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        t = z / 0.70  # [-1, 1]
        # Teardrop/proud belly: wider lower body, softly tapered upper torso
        radial = 1.10 - 0.20 * t - 0.06 * (t * t)
        x *= radial * 1.04
        y *= radial * 0.98
        # Gentle forward buoyancy curve (-Y is front)
        if y < 0:
            y *= 1.08
        # Softly flatten bottom for grounded stance
        z_scaled = z * 1.20
        if z_scaled < -0.60:
            z_scaled = -0.60 + (z_scaled + 0.60) * 0.30
        v.co = Vector((x, y, z_scaled + 0.86))

    return create_mesh_object("Dewdrop_Body", bm, collection, parent, mat)


def build_crest(collection, parent, mat):
    """Dewdrop_Crest: translucent glossy dome/crest storing spring water, scalloped rim."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=16, radius=0.72)

    # Keep upper hemisphere + scalloped rim, organic water-drape sculpt
    to_delete = [v for v in bm.verts if v.co.z < -0.15]
    if to_delete:
        bmesh.ops.delete(bm, geom=to_delete, context="VERTS")

    for v in bm.verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        angle = math.atan2(y, x)
        # Scalloped organic lobes around rim; slightly higher in front (-Y)
        front_lift = 0.14 * max(0.0, -y / 0.72)
        lobe = 0.06 * math.sin(angle * 5.0 + 0.6) + 0.03 * math.cos(angle * 4.0)
        z_new = z * 0.88 + lobe + front_lift
        # Hug upper body cleanly
        radial = 1.04 if z > 0.1 else 1.08
        v.co = Vector((x * radial, y * radial + 0.03, z_new + 1.52))

    obj = create_mesh_object("Dewdrop_Crest", bm, collection, parent, mat)
    # Give crest real thickness for Roblox single-sided rendering
    solidify = obj.modifiers.new(name="CrestThickness", type="SOLIDIFY")
    solidify.thickness = 0.070
    solidify.offset = 0.5
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    cp.recalculate_normals(obj)
    cp.apply_smooth_shading(obj)
    return obj


def build_water_orb(collection, parent, mat):
    """Dewdrop_WaterOrb: glossy internal spring-water orb at body core."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=0.095)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.95, v.co.y * 0.90, v.co.z * 1.05))
    obj = create_mesh_object("Dewdrop_WaterOrb", bm, collection, parent, mat)
    obj.location = Vector((0.0, 0.02, 1.00))
    obj.rotation_euler = Euler((0.05, 0.0, 0.0), "XYZ")
    return obj


def build_fin(name: str, collection, parent, mat, side: float):
    """Dewdrop_Fin_L/R: translucent finned silhouette accents."""
    bm = bmesh.new()
    # Clean tapered fin blade in local space
    rings = 6
    ring_verts = []
    for i in range(rings + 1):
        t = i / rings
        w = 0.16 * math.sin(math.pow(t, 0.7) * math.pi) * (1.0 - 0.20 * t)
        if i == 0:
            w = 0.02
        elif i == rings:
            w = 0.003
        y_len = t * 0.42
        z_arch = 0.10 * math.sin(t * math.pi) - 0.04 * (t * t)
        v_left = bm.verts.new((-w, y_len, z_arch))
        v_mid = bm.verts.new((0.0, y_len, z_arch - 0.01 * math.sin(t * math.pi)))
        v_right = bm.verts.new((w, y_len, z_arch))
        ring_verts.append((v_left, v_mid, v_right))

    for i in range(rings):
        l0, m0, r0 = ring_verts[i]
        l1, m1, r1 = ring_verts[i + 1]
        bm.faces.new((l0, m0, m1, l1))
        bm.faces.new((m0, r0, r1, m1))

    obj = create_mesh_object(name, bm, collection, parent, mat)
    solidify = obj.modifiers.new(name="FinThickness", type="SOLIDIFY")
    solidify.thickness = 0.025
    solidify.offset = 0.0
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=solidify.name)
    cp.recalculate_normals(obj)
    cp.apply_smooth_shading(obj)

    obj.location = Vector((side * 0.34, side * -0.04, 0.95))
    obj.rotation_euler = Euler((0.30, side * 0.40, side * 0.95), "XYZ")
    return obj


def build_eye(name: str, collection, parent, mat, pos: Vector, rot_z: float):
    """Dewdrop_Eye_L/R: glossy dark-blue eye domes."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.10, v.co.y * 0.055, v.co.z * 0.130))
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    obj.rotation_euler = Euler((0.08, 0.0, rot_z), "XYZ")
    return obj


def build_highlight(name: str, collection, parent, mat, pos: Vector):
    """Dewdrop_EyeHighlight_L/R: crisp white specular catchlights."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.030)
    for v in bm.verts:
        v.co.y *= 0.55
    obj = create_mesh_object(name, bm, collection, parent, mat)
    obj.location = pos
    return obj


def build_mouth(collection, parent, mat):
    """Dewdrop_Mouth: gentle friendly U-smile."""
    bm = bmesh.new()
    segments = 10
    radius = 0.016
    ring_verts = []
    for i in range(segments + 1):
        t = (i / segments) * 2.0 - 1.0
        cx = t * 0.10
        cz = 0.81 + 0.030 * (t * t)
        cy = -0.770 + 0.020 * (t * t)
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

    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    return create_mesh_object("Dewdrop_Mouth", bm, collection, parent, mat)


def generate_dewdrop():
    cp.reset_scene()
    cp.configure_render_engine(samples=32)

    scene_col = cp.get_or_create_collection("00_Scene_Rig")
    geo_col = cp.get_or_create_collection("01_Dewdrop_Geo")
    root = cp.create_root_empty("Dewdrop_Root", geo_col)

    # Materials — Water element: teal/cerulean translucent glossy palette
    m_body = cp.create_stylized_material("M_Dewdrop_Body", "#8FD8E8", roughness=0.60, specular=0.45, metallic=0.05)
    m_crest = cp.create_stylized_material("M_Dewdrop_Crest", "#4FC3E0", roughness=0.35, specular=0.70, coat=0.6)
    m_orb = cp.create_stylized_material("M_Dewdrop_WaterOrb", "#2196F3", roughness=0.12, specular=0.90, coat=0.8)
    m_fin = cp.create_stylized_material("M_Dewdrop_Fin", "#81D4FA", roughness=0.65, specular=0.50)
    m_eye = cp.create_stylized_material("M_Dewdrop_Eye", "#0D47A1", roughness=0.08, specular=0.85, coat=0.5)
    m_hi = cp.create_stylized_material("M_Dewdrop_Highlight", "#FFFFFF", roughness=0.04, specular=0.92)
    m_mouth = cp.create_stylized_material("M_Dewdrop_Mouth", "#0A3D62", roughness=0.50, specular=0.40)

    meshes = []
    meshes.append(build_body(geo_col, root, m_body))
    meshes.append(build_crest(geo_col, root, m_crest))
    meshes.append(build_water_orb(geo_col, root, m_orb))
    meshes.append(build_fin("Dewdrop_Fin_L", geo_col, root, m_fin, -1.0))
    meshes.append(build_fin("Dewdrop_Fin_R", geo_col, root, m_fin, 1.0))
    meshes.append(build_eye("Dewdrop_Eye_L", geo_col, root, m_eye, Vector((-0.22, -0.72, 0.96)), 0.26))
    meshes.append(build_eye("Dewdrop_Eye_R", geo_col, root, m_eye, Vector((0.22, -0.72, 0.96)), -0.26))
    meshes.append(build_highlight("Dewdrop_EyeHighlight_L", geo_col, root, m_hi, Vector((-0.25, -0.78, 1.00))))
    meshes.append(build_highlight("Dewdrop_EyeHighlight_R", geo_col, root, m_hi, Vector((0.19, -0.78, 1.00))))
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

    asset_dir = os.path.join(PROJECT_ROOT, "Assets", "Creatures", "Dewdrop")
    renders_dir = os.path.join(asset_dir, "Renders")

    cp.render_view(camera, Vector((0.0, -4.2, height * 0.56)), target_center, os.path.join(renders_dir, "Dewdrop_Front.png"))
    cp.render_view(camera, Vector((2.9, -3.1, height * 0.68)), target_center, os.path.join(renders_dir, "Dewdrop_ThreeQuarter.png"))
    cp.render_view(camera, Vector((4.2, 0.0, height * 0.56)), target_center, os.path.join(renders_dir, "Dewdrop_Side.png"))
    cp.render_view(camera, Vector((0.0, 4.2, height * 0.60)), target_center, os.path.join(renders_dir, "Dewdrop_Back.png"))

    # Reset camera to hero 3/4 view before saving .blend
    camera.location = Vector((2.9, -3.1, height * 0.68))
    camera.rotation_euler = (target_center - camera.location).to_track_quat("-Z", "Y").to_euler()

    blend_path = os.path.join(asset_dir, "Dewdrop.blend")
    fbx_path = os.path.join(asset_dir, "Dewdrop.fbx")
    cp.save_blend(blend_path)
    cp.export_fbx(fbx_path, root, meshes)

    print(f"[DEWDROP_SUMMARY] Height={height:.3f} | MinZ={min_z:.4f} | Triangles={tri_count} | Parts={len(meshes)}")
    print(f"[DEWDROP_OUTPUT] Blend={blend_path} | FBX={fbx_path}")


if __name__ == "__main__":
    generate_dewdrop()
