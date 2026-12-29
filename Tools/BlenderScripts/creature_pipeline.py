"""
creature_pipeline.py
Reusable Blender 5.x production pipeline for RobloxG 3D creatures.
Handles scene setup, collection organization, PBR-lite materials,
normal/transform validation, triangle budget checks, studio preview renders,
.blend saving, and Roblox-compatible .fbx export.
"""

import math
import os
import bpy
import bmesh
from mathutils import Euler, Vector


def hex_to_rgba(hex_str: str, alpha: float = 1.0):
    hex_clean = hex_str.lstrip("#")
    r = int(hex_clean[0:2], 16) / 255.0
    g = int(hex_clean[2:4], 16) / 255.0
    b = int(hex_clean[4:6], 16) / 255.0
    # Convert sRGB hex to linear for Blender color sockets
    def srgb_to_linear(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b), alpha)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def get_or_create_collection(name: str, parent=None):
    existing = bpy.data.collections.get(name)
    if existing:
        return existing
    col = bpy.data.collections.new(name)
    if parent is None:
        bpy.context.scene.collection.children.link(col)
    else:
        parent.children.link(col)
    return col


def link_object_to_collection(obj, collection):
    for col in list(obj.users_collection):
        col.objects.unlink(obj)
    collection.objects.link(obj)


def create_root_empty(name: str, collection):
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.5
    empty.location = (0.0, 0.0, 0.0)
    link_object_to_collection(empty, collection)
    return empty


def create_stylized_material(
    name: str,
    hex_color: str,
    roughness: float = 0.65,
    specular: float = 0.35,
    metallic: float = 0.0,
    coat: float = 0.0,
):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = hex_to_rgba(hex_color)
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = specular
        elif "Specular" in bsdf.inputs:
            bsdf.inputs["Specular"].default_value = specular
        if "Coat Weight" in bsdf.inputs and coat > 0.0:
            bsdf.inputs["Coat Weight"].default_value = coat
    return mat


def assign_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def apply_smooth_shading(obj):
    if obj.type != "MESH":
        return
    for poly in obj.data.polygons:
        poly.use_smooth = True


def recalculate_normals(obj):
    if obj.type != "MESH":
        return
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def apply_scale_and_rotation(obj):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)


def count_triangles(mesh_objects) -> int:
    depsgraph = bpy.context.evaluated_depsgraph_get()
    total = 0
    for obj in mesh_objects:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(depsgraph)
        mesh = eval_obj.to_mesh()
        for poly in mesh.polygons:
            total += max(0, len(poly.vertices) - 2)
        eval_obj.to_mesh_clear()
    return total


def ground_meshes_to_z0(mesh_objects):
    min_z = float("inf")
    for obj in mesh_objects:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            wz = (mw @ v.co).z
            if wz < min_z:
                min_z = wz
    if min_z != float("inf") and abs(min_z) > 1e-6:
        for obj in mesh_objects:
            obj.location.z -= min_z


def configure_render_engine(samples: int = 32):
    scene = bpy.context.scene
    # Support Blender 4.x/5.x EEVEE naming
    available = [e.identifier for e in scene.render.bl_rna.properties["engine"].enum_items]
    if "BLENDER_EEVEE_NEXT" in available:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    elif "BLENDER_EEVEE" in available:
        scene.render.engine = "BLENDER_EEVEE"
    else:
        scene.render.engine = "CYCLES"

    if hasattr(scene, "eevee") and hasattr(scene.eevee, "taa_render_samples"):
        scene.eevee.taa_render_samples = samples
    scene.render.resolution_x = 1024
    scene.render.resolution_y = 1024
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"

    # Dark navy studio world matching RobloxG UI
    world = bpy.data.worlds.new("RobloxG_StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = hex_to_rgba("#141B2D")
        bg.inputs["Strength"].default_value = 0.85


def setup_preview_studio(scene_collection, target_center: Vector):
    # Key Light
    key_data = bpy.data.lights.new(name="Studio_KeyLight", type="AREA")
    key_data.energy = 160.0
    key_data.size = 4.0
    key_data.color = (1.0, 0.97, 0.92)
    key_obj = bpy.data.objects.new("Studio_KeyLight", key_data)
    key_obj.location = (3.2, -3.8, 4.2)
    direction = target_center - key_obj.location
    key_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    link_object_to_collection(key_obj, scene_collection)

    # Cool Fill Light
    fill_data = bpy.data.lights.new(name="Studio_FillLight", type="AREA")
    fill_data.energy = 75.0
    fill_data.size = 5.0
    fill_data.color = (0.78, 0.88, 1.0)
    fill_obj = bpy.data.objects.new("Studio_FillLight", fill_data)
    fill_obj.location = (-3.6, -2.5, 2.2)
    fill_obj.rotation_euler = (target_center - fill_obj.location).to_track_quat("-Z", "Y").to_euler()
    link_object_to_collection(fill_obj, scene_collection)

    # Warm Rim Light
    rim_data = bpy.data.lights.new(name="Studio_RimLight", type="AREA")
    rim_data.energy = 120.0
    rim_data.size = 3.0
    rim_data.color = (0.92, 1.0, 0.88)
    rim_obj = bpy.data.objects.new("Studio_RimLight", rim_data)
    rim_obj.location = (-1.5, 3.6, 3.4)
    rim_obj.rotation_euler = (target_center - rim_obj.location).to_track_quat("-Z", "Y").to_euler()
    link_object_to_collection(rim_obj, scene_collection)

    # Turntable Pedestal Disc (subtle, non-exported)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=48, radius1=1.45, radius2=1.40, depth=0.08)
    disc_mesh = bpy.data.meshes.new("Studio_Turntable_Mesh")
    bm.to_mesh(disc_mesh)
    bm.free()
    disc_obj = bpy.data.objects.new("Studio_Turntable", disc_mesh)
    disc_obj.location = (0.0, 0.0, -0.04)
    link_object_to_collection(disc_obj, scene_collection)
    disc_mat = create_stylized_material("M_Studio_Turntable", "#1E2842", roughness=0.75, specular=0.25)
    assign_material(disc_obj, disc_mat)
    apply_smooth_shading(disc_obj)

    # Camera
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)
    link_object_to_collection(cam_obj, scene_collection)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def render_view(camera, cam_pos: Vector, target: Vector, filepath: str):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    camera.location = cam_pos
    camera.rotation_euler = (target - cam_pos).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = filepath
    bpy.ops.render.render(write_still=True)


def save_blend(filepath: str):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=filepath)


def export_fbx(filepath: str, root_empty, mesh_objects):
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    root_empty.select_set(True)
    for obj in mesh_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = root_empty

    bpy.ops.export_scene.fbx(
        filepath=filepath,
        use_selection=True,
        object_types={"EMPTY", "MESH"},
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=True,
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
    )
    bpy.ops.object.select_all(action="DESELECT")
