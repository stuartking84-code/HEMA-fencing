# Builds assets/characters/fencer_simple.glb from the Tripo/Mixamo fencer:
# arms lengthened to real proportions, finger and toe bones merged into the hand and foot,
# so each hand and foot is one bone.
# Run with Blender's Python (pip install bpy):  python build_simple_fencer.py <rig.glb> <out.glb>
import bpy, sys
from mathutils import Vector, Matrix

rig_path, out_glb = sys.argv[-2:]
HEIGHT = 1.78
UPPER_ARM = 0.31
FOREARM = 0.27

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=rig_path)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH'][0]
arm.name = "Fencer"
body.name = "FencerBody"
bpy.context.view_layer.objects.active = arm
for o in bpy.data.objects:
    o.select_set(o in (arm, body))
arm.scale = (HEIGHT,) * 3
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

def bname(side, part):
    return "mixamorig:%s%s" % (side, part)

def stretch(origin, axis, k):
    m = Matrix.Identity(3) + (k - 1.0) * Matrix(((axis.x * axis.x, axis.x * axis.y, axis.x * axis.z),
                                                (axis.y * axis.x, axis.y * axis.y, axis.y * axis.z),
                                                (axis.z * axis.x, axis.z * axis.y, axis.z * axis.z)))
    return Matrix.Translation(origin) @ m.to_4x4() @ Matrix.Translation(-origin)

def descendants(b):
    yield b
    for c in b.children:
        yield from descendants(c)

bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
xforms = {}
for side in ("Left", "Right"):
    up, fa, hand = eb[bname(side, "Arm")], eb[bname(side, "ForeArm")], eb[bname(side, "Hand")]
    s_head, e_head, w_head = up.head.copy(), fa.head.copy(), hand.head.copy()
    a1 = (e_head - s_head).normalized()
    a2 = (w_head - e_head).normalized()
    m_up = stretch(s_head, a1, UPPER_ARM / (e_head - s_head).length)
    d_elbow = (m_up @ e_head) - e_head
    m_fa = Matrix.Translation(d_elbow) @ stretch(e_head, a2, FOREARM / (w_head - e_head).length)
    m_hand = Matrix.Translation((m_fa @ w_head) - w_head)
    xforms[up.name] = m_up
    xforms[fa.name] = m_fa
    hand_bones = list(descendants(hand))
    for b in hand_bones:
        xforms[b.name] = m_hand
    up.tail = m_up @ up.tail
    fa.head = m_up @ e_head
    fa.tail = m_fa @ fa.tail
    for b in hand_bones:
        b.head = m_hand @ b.head
        b.tail = m_hand @ b.tail
bpy.ops.object.mode_set(mode='OBJECT')

groups = {g.index: g.name for g in body.vertex_groups}
mw, mwi = body.matrix_world, body.matrix_world.inverted()
for v in body.data.vertices:
    p = mw @ v.co
    total, wsum = Vector((0, 0, 0)), 0.0
    for g in v.groups:
        m = xforms.get(groups.get(g.group), Matrix.Identity(4))
        total += (m @ p) * g.weight
        wsum += g.weight
    if wsum > 0.0:
        v.co = mwi @ (total / wsum)

# Merge finger weights into the hand and toe weights into the foot, then delete those bones.
merge = {}
for side in ("Left", "Right"):
    for b in arm.data.bones:
        if b.name.startswith(bname(side, "Hand")) and b.name != bname(side, "Hand"):
            merge[b.name] = bname(side, "Hand")
        if b.name.startswith(bname(side, "Toe")):
            merge[b.name] = bname(side, "Foot")
merge["mixamorig:HeadTop_End"] = "mixamorig:Head"
for src, dst in merge.items():
    gs = body.vertex_groups.get(src)
    if gs is None:
        continue
    gd = body.vertex_groups.get(dst) or body.vertex_groups.new(name=dst)
    for v in body.data.vertices:
        for g in v.groups:
            if g.group == gs.index and g.weight > 0.0:
                gd.add([v.index], g.weight, 'ADD')
    body.vertex_groups.remove(gs)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
for name in merge:
    b = arm.data.edit_bones.get(name)
    if b:
        arm.data.edit_bones.remove(b)
bpy.ops.object.mode_set(mode='OBJECT')
print("bones:", len(arm.data.bones), [b.name for b in arm.data.bones])

for o in bpy.data.objects:
    o.select_set(o in (arm, body))
bpy.ops.export_scene.gltf(filepath=out_glb, export_format='GLB', use_selection=True, export_animations=False)
print("exported", out_glb)
