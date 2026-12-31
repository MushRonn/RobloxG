#!/usr/bin/env python3
"""Generate Cindervix.rbxmx XML model file for Rojo integration."""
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

# Cindervix_Body - main ember fox body
body_ref = next_ref()
body_props = (
    prop('Name', 'Cindervix_Body') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0, 0.95), 'CoordinateFrame') +
    prop('Size', vec3_inner(1.2, 1.2, 1.2), 'Vector3') +
    prop('Color', color3_inner(0.761, 0.478, 0.239), 'Color3') +  # #C27A3D
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Head - fox head
head_ref = next_ref()
head_props = (
    prop('Name', 'Cindervix_Head') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, 0, 1.42), 'CoordinateFrame') +
    prop('Size', vec3_inner(1.0, 1.0, 1.0), 'Vector3') +
    prop('Color', color3_inner(0.659, 0.353, 0.180), 'Color3') +  # #A85A2E
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Ear_L - left pointed ear
earl_ref = next_ref()
earl_props = (
    prop('Name', 'Cindervix_Ear_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.30, -0.10, 1.72, -0.35, 0.0, 0.70), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.28, 0.64, 0.08), 'Vector3') +
    prop('Color', color3_inner(0.243, 0.169, 0.141), 'Color3') +  # #3E2B24
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Block')
)

# Cindervix_Ear_R - right pointed ear
earr_ref = next_ref()
earr_props = (
    prop('Name', 'Cindervix_Ear_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.30, -0.10, 1.72, -0.35, 0.0, -0.70), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.28, 0.64, 0.08), 'Vector3') +
    prop('Color', color3_inner(0.243, 0.169, 0.141), 'Color3') +
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Block')
)

# Cindervix_FlameTuft_L - left flame tuft
flamel_ref = next_ref()
flamel_props = (
    prop('Name', 'Cindervix_FlameTuft_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.18, 0.0, 1.78, 0.20, 0.10, 0.15), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.18, 0.84, 0.18), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.420, 0.208), 'Color3') +  # #FF6B35
    prop('Material', 'Neon') +
    prop('Transparency', 0.1, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_FlameTuft_R - right flame tuft
flamer_ref = next_ref()
flamer_props = (
    prop('Name', 'Cindervix_FlameTuft_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.18, 0.0, 1.78, 0.20, -0.10, -0.15), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.18, 0.84, 0.18), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.420, 0.208), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.1, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Leg_L - left leg
legl_ref = next_ref()
legl_props = (
    prop('Name', 'Cindervix_Leg_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.42, -0.02, 0.84, 0.18, 0.0, 0.28), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.28, 0.84, 0.28), 'Vector3') +
    prop('Color', color3_inner(0.243, 0.169, 0.141), 'Color3') +
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Leg_R - right leg
legr_ref = next_ref()
legr_props = (
    prop('Name', 'Cindervix_Leg_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.42, -0.02, 0.84, 0.18, 0.0, -0.28), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.28, 0.84, 0.28), 'Vector3') +
    prop('Color', color3_inner(0.243, 0.169, 0.141), 'Color3') +
    prop('Material', 'Plastic') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_TailBase - ember tail base
tailb_ref = next_ref()
tailb_props = (
    prop('Name', 'Cindervix_TailBase') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.0, 0.22, 0.96, 0.20, 0.0, 0.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.28, 0.96, 0.28), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.420, 0.208), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.15, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_TailTip - glowing ember spark at tail end
telltip_ref = next_ref()
telltip_props = (
    prop('Name', 'Cindervix_TailTip') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.0, 0.42, 0.59, 0.45, 0.0, 0.0), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.32, 1.10, 0.32), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.271, 0.000), 'Color3') +  # #FF4500
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', True, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Eye_L - left glowing amber eye
eyel_ref = next_ref()
eyel_props = (
    prop('Name', 'Cindervix_Eye_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.20, -0.66, 1.46, 0.08, 0.0, 0.28), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.22, 0.14, 0.28), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.549, 0.000), 'Color3') +  # #FF8C00
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_Eye_R - right glowing amber eye
eyer_ref = next_ref()
eyer_props = (
    prop('Name', 'Cindervix_Eye_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.20, -0.66, 1.46, 0.08, 0.0, -0.28), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.22, 0.14, 0.28), 'Vector3') +
    prop('Color', color3_inner(1.0, 0.549, 0.000), 'Color3') +
    prop('Material', 'Neon') +
    prop('Transparency', 0.0, 'float') +
    prop('Anchored', False, 'bool') +
    prop('CanCollide', False, 'bool') +
    prop('CanTouch', False, 'bool') +
    prop('Massless', True, 'bool') +
    prop('CastShadow', False, 'bool') +
    prop('Shape', 'Ball')
)

# Cindervix_EyeHighlight_L - left catchlight
hil_ref = next_ref()
hil_props = (
    prop('Name', 'Cindervix_EyeHighlight_L') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(-0.23, -0.72, 1.50), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.064, 0.064, 0.064), 'Vector3') +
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

# Cindervix_EyeHighlight_R - right catchlight
hir_ref = next_ref()
hir_props = (
    prop('Name', 'Cindervix_EyeHighlight_R') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0.17, -0.72, 1.50), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.064, 0.064, 0.064), 'Vector3') +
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

# Cindervix_Mouth - small closed muzzle line
mouth_ref = next_ref()
mouth_props = (
    prop('Name', 'Cindervix_Mouth') +
    prop('Archivable', True, 'bool') +
    prop('CFrame', cframe_inner(0, -0.68, 1.50), 'CoordinateFrame') +
    prop('Size', vec3_inner(0.18, 0.028, 0.10), 'Vector3') +
    prop('Color', color3_inner(0.180, 0.106, 0.063), 'Color3') +  # #2D1B10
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

weld_body = weld(next_ref(), 'Weld_Cindervix_Body', root_ref, body_ref)
weld_head = weld(next_ref(), 'Weld_Cindervix_Head', root_ref, head_ref)
weld_earl = weld(next_ref(), 'Weld_Cindervix_Ear_L', root_ref, earl_ref)
weld_earr = weld(next_ref(), 'Weld_Cindervix_Ear_R', root_ref, earr_ref)
weld_flamel = weld(next_ref(), 'Weld_Cindervix_FlameTuft_L', root_ref, flamel_ref)
weld_flamer = weld(next_ref(), 'Weld_Cindervix_FlameTuft_R', root_ref, flamer_ref)
weld_legl = weld(next_ref(), 'Weld_Cindervix_Leg_L', root_ref, legl_ref)
weld_legr = weld(next_ref(), 'Weld_Cindervix_Leg_R', root_ref, legr_ref)
weld_tailb = weld(next_ref(), 'Weld_Cindervix_TailBase', root_ref, tailb_ref)
weld_telltip = weld(next_ref(), 'Weld_Cindervix_TailTip', root_ref, telltip_ref)
weld_eye_l = weld(next_ref(), 'Weld_Cindervix_Eye_L', root_ref, eyel_ref)
weld_eye_r = weld(next_ref(), 'Weld_Cindervix_Eye_R', root_ref, eyer_ref)
weld_hi_l = weld(next_ref(), 'Weld_Cindervix_EyeHighlight_L', root_ref, hil_ref)
weld_hi_r = weld(next_ref(), 'Weld_Cindervix_EyeHighlight_R', root_ref, hir_ref)
weld_mouth = weld(next_ref(), 'Weld_Cindervix_Mouth', root_ref, mouth_ref)

# Cindervix_Root model - welds nested inside their parts
root_children = (
    item('Part', root_ref, root_props) +
    item('Part', body_ref, body_props, weld_body) +
    item('Part', head_ref, head_props, weld_head) +
    item('Part', earl_ref, earl_props, weld_earl) +
    item('Part', earr_ref, earr_props, weld_earr) +
    item('Part', flamel_ref, flamel_props, weld_flamel) +
    item('Part', flamer_ref, flamer_props, weld_flamer) +
    item('Part', legl_ref, legl_props, weld_legl) +
    item('Part', legr_ref, legr_props, weld_legr) +
    item('Part', tailb_ref, tailb_props, weld_tailb) +
    item('Part', telltip_ref, telltip_props, weld_telltip) +
    item('Part', eyel_ref, eyel_props, weld_eye_l) +
    item('Part', eyer_ref, eyer_props, weld_eye_r) +
    item('Part', hil_ref, hil_props, weld_hi_l) +
    item('Part', hir_ref, hir_props, weld_hi_r) +
    item('Part', mouth_ref, mouth_props, weld_mouth)
)

cindervix_root_ref = next_ref()
root_model_props = (
    prop('Name', 'Cindervix_Root') +
    prop('Archivable', True, 'bool') +
    prop('PrimaryPart', root_ref, 'Ref')
)
cindervix_root = item('Model', cindervix_root_ref, root_model_props, root_children)

# Top-level Cindervix model
cindervix_ref = next_ref()
top_props = (
    prop('Name', 'Cindervix') +
    prop('Archivable', True, 'bool') +
    prop('PrimaryPart', root_ref, 'Ref')
)
cindervix_top = item('Model', cindervix_ref, top_props, cindervix_root)

xml = f'''<?xml version="1.0" encoding="UTF-8"?>
<roblox xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema" version="4">
{cindervix_top}
</roblox>'''

output_path = r'C:\Users\MushRon\OneDrive\Desktop\RobloxG\Assets\Creatures\Cindervix\Cindervix.rbxmx'
os.makedirs(os.path.dirname(output_path), exist_ok=True)
with open(output_path, 'w', encoding='utf-8') as f:
    f.write(xml)

print(f'Written {output_path} ({len(xml)} bytes)')
print(f'Parts: RootPart, Cindervix_Body, Cindervix_Head, Cindervix_Ear_L, Cindervix_Ear_R, Cindervix_FlameTuft_L, Cindervix_FlameTuft_R, Cindervix_Leg_L, Cindervix_Leg_R, Cindervix_TailBase, Cindervix_TailTip, Cindervix_Eye_L, Cindervix_Eye_R, Cindervix_EyeHighlight_L, Cindervix_EyeHighlight_R, Cindervix_Mouth')
