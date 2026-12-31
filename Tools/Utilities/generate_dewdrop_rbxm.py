#!/usr/bin/env python3
"""Generate Dewdrop.rbxmx XML model file for Rojo integration."""
import os
import math


def vec3_inner(x, y, z):
    return f'<X>{x}</X><Y>{y}</Y><Z>{z}</Z>'


def cframe_inner(x, y, z, rx=0, ry=0, rz=0):
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    m00 = cy * cz
    m01 = -cy * sz
    m02 = sy
    m10 = cx * sz + sx * sy * cz
    m11 = cx * cz - sx * sy * sz
    m12 = -sx * cy
    m20 = sx * sz - cx * sy * cz
    m21 = sx * cz + cx * sy * sz
    m22 = cx * cy
    return (f'<X>{x:.6f}</X><Y>{y:.6f}</Y><Z>{z:.6f}</Z>'
            f'<R00>{m00:.6f}</R00><R01>{m01:.6f}</R01><R02>{m02:.6f}</R02>'
            f'<R10>{m10:.6f}</R10><R11>{m11:.6f}</R11><R12>{m12:.6f}</R12>'
            f'<R20>{m20:.6f}</R20><R21>{m21:.6f}</R21><R22>{m22:.6f}</R22>')


def color3_inner(r, g, b):
    return f'<R>{r:.6f}</R><G>{g:.6f}</G><B>{b:.6f}</B>'


def prop(name, value, ptype='string'):
    if ptype == 'bool':
        return f'<bool name="{name}">{str(value).lower()}</bool>'
    elif ptype == 'float':
        return f'<float name="{name}">{value:.6f}</float>'
    elif ptype == 'int':
        return f'<int name="{name}">{value}</int>'
    elif ptype == 'CoordinateFrame':
        return f'<CoordinateFrame name="{name}">{value}</CoordinateFrame>'
    elif ptype == 'Vector3':
        return f'<Vector3 name="{name}">{value}</Vector3>'
    elif ptype == 'Color3':
        return f'<Color3 name="{name}">{value}</Color3>'
    elif ptype == 'Ref':
        return f'<Ref name="{name}" referent="{value}"/>'
    else:
        return f'<{ptype} name="{name}">{value}</{ptype}>'


def item(class_name, referent, props, children=''):
    return (f'<Item class="{class_name}" referent="{referent}">'
            f'<Properties>{props}</Properties>{children}'
            f'</Item>')


ref_counter = [0]


def next_ref():
    ref_counter[0] += 1
    return f'RBX{ref_counter[0]}'


# RootPart
root_ref = next_ref()
root_props = (
    prop('Name', 'RootPart') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0, 0.3), 'CoordinateFrame') +
    prop('Size', vec3_inner(1.0, 0.6, 1.0), 'Vector3') +
    prop('Color', color3_inner(0.5, 0.5, 0.5), 'Color3') +
    prop('Material', 'Plastic') +
    prop('Transparency', 1.0, 'float') +
    prop('Anchored', True, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('CanQuery', True, 'bool') +
    prop('Massless', False, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('TopSurface', 'Smooth') +
    prop('BottomSurface', 'Smooth')
)

# Dewdrop_Body
body_ref = next_ref()
body_props = (
    prop('Name', 'Dewdrop_Body') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0, 1.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(1.4, 1.4, 1.4), 'Vector3') +
    prop('Color', color3_inner(0.561, 0.847, 0.910), 'Color3') +
    prop('Material', 'Glass') +
    prop('Transparency', 0.45, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_Crest
crest_ref = next_ref()
crest_props = (
    prop('Name', 'Dewdrop_Crest') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0, 1.65), 'CoordinateFrame') +
    prop('Size', vec3_inner(1.3, 1.3, 0.8), 'Vector3') +
    prop('Color', color3_inner(0.310, 0.765, 0.878), 'Color3') +
    prop('Material', 'Glass') +
    prop('Transparency', 0.35, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_WaterOrb
orb_ref = next_ref()
orb_props = (
    prop('Name', 'Dewdrop_WaterOrb') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0.02, 1.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.6, 0.6, 0.6), 'Vector3') +
    prop('Color', color3_inner(0.129, 0.588, 0.949), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.15, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_Fin_L
finl_ref = next_ref()
finl_props = (
    prop('Name', 'Dewdrop_Fin_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.34, -0.04, 1.15, 0.30, -0.40, -0.95), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.3, 0.8, 0.1), 'Vector3') +
    prop('Color', color3_inner(0.506, 0.831, 0.980), 'Color3') +
    prop('Material', 'Glass') +
    prop('Transparency', 0.50, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Block')
)

# Dewdrop_Fin_R
finr_ref = next_ref()
finr_props = (
    prop('Name', 'Dewdrop_Fin_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.34, -0.04, 1.15, 0.30, 0.40, 0.95), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.3, 0.8, 0.1), 'Vector3') +
    prop('Color', color3_inner(0.506, 0.831, 0.980), 'Color3') +
    prop('Material', 'Glass') +
    prop('Transparency', 0.50, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Block')
)

# Dewdrop_Eye_L
eyel_ref = next_ref()
eyel_props = (
    prop('Name', 'Dewdrop_Eye_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.22, -0.72, 0.96, 0.08, 0.0, 0.26), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.2, 0.2, 0.25), 'Vector3') +
    prop('Color', color3_inner(0.051, 0.278, 0.631), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_Eye_R
eyer_ref = next_ref()
eyer_props = (
    prop('Name', 'Dewdrop_Eye_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.22, -0.72, 0.96, 0.08, 0.0, -0.26), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.2, 0.2, 0.25), 'Vector3') +
    prop('Color', color3_inner(0.051, 0.278, 0.631), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_EyeHighlight_L
hil_ref = next_ref()
hil_props = (
    prop('Name', 'Dewdrop_EyeHighlight_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.25, -0.78, 1.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.08, 0.08, 0.08), 'Vector3') +
    prop('Color', color3_inner(1.0, 1.0, 1.0), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_EyeHighlight_R
hir_ref = next_ref()
hir_props = (
    prop('Name', 'Dewdrop_EyeHighlight_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.19, -0.78, 1.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.08, 0.08, 0.08), 'Vector3') +
    prop('Color', color3_inner(1.0, 1.0, 1.0), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Dewdrop_Mouth
mouth_ref = next_ref()
mouth_props = (
    prop('Name', 'Dewdrop_Mouth') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, -0.77, 0.82), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.2, 0.1, 0.05), 'Vector3') +
    prop('Color', color3_inner(0.039, 0.239, 0.384), 'Color3') +
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Block')
)

# Weld constraints
def weld(ref, name, part0_ref, part1_ref):
    c0 = cframe_inner(0, 0, 0)
    c1 = cframe_inner(0, 0, 0)
    props = (
        prop('Name', name) +
        prop('Archivable', True, 'bool') +
        prop('Part0', part0_ref, 'Ref') +
        prop('Part1', part1_ref, 'Ref') +
        prop('C0', c0, 'CoordinateFrame') +
        prop('C1', c1, 'CoordinateFrame')
    )
    return item('WeldConstraint', ref, props)

weld_body = weld(next_ref(), 'Weld_Dewdrop_Body', root_ref, body_ref)
weld_crest = weld(next_ref(), 'Weld_Dewdrop_Crest', root_ref, crest_ref)
weld_orb = weld(next_ref(), 'Weld_Dewdrop_WaterOrb', root_ref, orb_ref)
weld_fin_l = weld(next_ref(), 'Weld_Dewdrop_Fin_L', root_ref, finl_ref)
weld_fin_r = weld(next_ref(), 'Weld_Dewdrop_Fin_R', root_ref, finr_ref)
weld_eye_l = weld(next_ref(), 'Weld_Dewdrop_Eye_L', root_ref, eyel_ref)
weld_eye_r = weld(next_ref(), 'Weld_Dewdrop_Eye_R', root_ref, eyer_ref)
weld_hi_l = weld(next_ref(), 'Weld_Dewdrop_EyeHighlight_L', root_ref, hil_ref)
weld_hi_r = weld(next_ref(), 'Weld_Dewdrop_EyeHighlight_R', root_ref, hir_ref)
weld_mouth = weld(next_ref(), 'Weld_Dewdrop_Mouth', root_ref, mouth_ref)

# Dewdrop_Root model
root_children = (
    item('Part', root_ref, root_props) +
    item('Part', body_ref, body_props) +
    item('Part', crest_ref, crest_props) +
    item('Part', orb_ref, orb_props) +
    item('Part', finl_ref, finl_props) +
    item('Part', finr_ref, finr_props) +
    item('Part', eyel_ref, eyel_props) +
    item('Part', eyer_ref, eyer_props) +
    item('Part', hil_ref, hil_props) +
    item('Part', hir_ref, hir_props) +
    item('Part', mouth_ref, mouth_props) +
    weld_body + weld_crest + weld_orb + weld_fin_l + weld_fin_r +
    weld_eye_l + weld_eye_r + weld_hi_l + weld_hi_r + weld_mouth
)

dewdrop_root_ref = next_ref()
root_model_props = (
    prop('Name', 'Dewdrop_Root') +
    prop('Archivable', True, 'bool') +
    prop('PrimaryPart', root_ref, 'Ref')
)
dewdrop_root = item('Model', dewdrop_root_ref, root_model_props, root_children)

# Top-level Dewdrop model
dewdrop_ref = next_ref()
top_props = (
    prop('Name', 'Dewdrop') +
    prop('Archivable', True, 'bool') +
    prop('PrimaryPart', root_ref, 'Ref')
)
dewdrop_top = item('Model', dewdrop_ref, top_props, dewdrop_root)

xml = f'''<?xml version="1.0" encoding="UTF-8"?>
<roblox xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema" version="4">
{dewdrop_top}
</roblox>'''

output_path = r'C:\Users\MushRon\OneDrive\Desktop\RobloxG\Assets\Creatures\Dewdrop\Dewdrop.rbxmx'
os.makedirs(os.path.dirname(output_path), exist_ok=True)
with open(output_path, 'w', encoding='utf-8') as f:
    f.write(xml)

print(f'Written {output_path} ({len(xml)} bytes)')
print(f'Parts: RootPart, Dewdrop_Body, Dewdrop_Crest, Dewdrop_WaterOrb, Dewdrop_Fin_L, Dewdrop_Fin_R, Dewdrop_Eye_L, Dewdrop_Eye_R, Dewdrop_EyeHighlight_L, Dewdrop_EyeHighlight_R, Dewdrop_Mouth')
