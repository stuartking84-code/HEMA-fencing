# Run with Blender's Python (pip install bpy) or: blender --background --python tools/build_posing_blend.py -- <rig.glb> <sword.glb> <style.json> <out.blend> <out.glb>
"""Builds fencer_posing.blend: real-length arms, a sword control, IK arms and legs,
and starter actions for the five point-forward guards.
Usage: python build_posing_blend.py <rig.glb> <sword.glb> <style.json> <out.blend> <out.glb>
"""
import bpy, sys, json, math
from mathutils import Vector, Matrix, Quaternion

rig_path, sword_path, style_path, out_blend, out_glb = sys.argv[-5:]
HEIGHT = 1.78
CROUCH = 0.18
UPPER_ARM = 0.31   # target lengths in metres
FOREARM = 0.27
PALM = 0.067

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=rig_path)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
body = [o for o in bpy.data.objects if o.type == 'MESH'][0]
arm.name = "Fencer"
body.name = "FencerBody"

# --- Scale to 1.78 m and apply ------------------------------------------------------
bpy.context.view_layer.objects.active = arm
for o in bpy.data.objects:
    o.select_set(o in (arm, body))
arm.scale = (HEIGHT,) * 3
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
bpy.context.view_layer.update()

def bname(side, part):
    return "mixamorig:%s%s" % (side, part)

# --- Lengthen the arms: stretch the mesh by its skin weights, then move the bones -----
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
xforms = {}   # bone name -> 4x4 matrix applied to rest-space points
new_heads = {}
for side in ("Left", "Right"):
    up = eb[bname(side, "Arm")]
    fa = eb[bname(side, "ForeArm")]
    hand = eb[bname(side, "Hand")]
    s_head = up.head.copy()
    e_head = fa.head.copy()
    w_head = hand.head.copy()
    a1 = (e_head - s_head).normalized()
    a2 = (w_head - e_head).normalized()
    k1 = UPPER_ARM / (e_head - s_head).length
    k2 = FOREARM / (w_head - e_head).length
    def stretch(origin, axis, k):
        # scale by k along axis about origin
        m = Matrix.Identity(3) + (k - 1.0) * Matrix(((axis.x * axis.x, axis.x * axis.y, axis.x * axis.z),
                                                    (axis.y * axis.x, axis.y * axis.y, axis.y * axis.z),
                                                    (axis.z * axis.x, axis.z * axis.y, axis.z * axis.z)))
        return Matrix.Translation(origin) @ m.to_4x4() @ Matrix.Translation(-origin)
    m_up = stretch(s_head, a1, k1)
    d_elbow = (m_up @ e_head) - e_head
    m_fa = Matrix.Translation(d_elbow) @ stretch(e_head, a2, k2)
    d_wrist = (m_fa @ w_head) - w_head
    m_hand = Matrix.Translation(d_wrist)
    xforms[up.name] = m_up
    xforms[fa.name] = m_fa
    def collect(b):
        yield b
        for c in b.children:
            yield from collect(c)
    for b in collect(hand):
        xforms[b.name] = m_hand
    # move bones
    up.tail = m_up @ up.tail
    fa.head = m_up @ e_head
    fa.tail = m_fa @ fa.tail
    for b in collect(hand):
        b.head = m_hand @ b.head
        b.tail = m_hand @ b.tail
bpy.ops.object.mode_set(mode='OBJECT')

vg_names = {g.index: g.name for g in body.vertex_groups}
mw = body.matrix_world
mwi = mw.inverted()
for v in body.data.vertices:
    p = mw @ v.co
    total = Vector((0, 0, 0))
    wsum = 0.0
    for g in v.groups:
        name = vg_names.get(g.group)
        m = xforms.get(name, Matrix.Identity(4))
        total += (m @ p) * g.weight
        wsum += g.weight
    if wsum > 0.0:
        v.co = mwi @ (total / wsum)

# --- Sword -------------------------------------------------------------------------
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=sword_path)
sword = [o for o in bpy.data.objects if o not in before and o.type == 'MESH'][0]
sword.name = "Sword"
for o in list(bpy.data.objects):
    if o not in before and o != sword:
        bpy.data.objects.remove(o)
# Source sword: 1 unit along glTF X (Blender X), pommel at -0.5, grip centre at -0.4,
# cross along glTF Z (Blender -Y), thickness along glTF Y (Blender Z).
# Re-base it so the grip centre is the origin, the blade runs along +Y and the cross along +X.
sword.scale = (1.2,) * 3
bpy.context.view_layer.objects.active = sword
for o in bpy.data.objects:
    o.select_set(o == sword)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = sword.data
for v in me.vertices:
    x, y, z = v.co
    # old: blade along +X, cross along Y (Blender), flat normal along Z
    v.co = Vector((y, x + 0.4 * 1.2, z - 0.0256 * 1.2))
me.update()

# --- Control bones -------------------------------------------------------------------
def g2b(v):
    """Game fencer space (x fwd, y up, z right) -> Blender (faces -Y, Z up, right = -X)."""
    return Vector((-v[2], -v[0], v[1]))

style = json.load(open(style_path))
SHOULDER = Vector((0, 0, 1.27))  # between the shoulders, after the crouch

def guard_frame(g):
    h = g["hands"]
    grip = SHOULDER + g2b(h)
    blade = g2b(g["point"]).normalized()
    cross = blade.cross(Vector((0, 0, 1)))
    if cross.length < 0.01:
        cross = Vector((1, 0, 0))
    cross.normalize()
    q = Quaternion(blade, math.radians(-float(g.get("roll", 0.0))))
    cross = q @ cross
    z = cross.cross(blade).normalized()
    m = Matrix((cross, blade, z)).transposed().to_4x4()
    m.translation = grip
    return m

bpy.context.view_layer.objects.active = arm
for o in bpy.data.objects:
    o.select_set(o == arm)
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
hips = eb["mixamorig:Hips"]

def make_bone(name, head, tail, parent=None, roll=0.0):
    b = eb.new(name)
    b.head = head
    b.tail = tail
    b.roll = roll
    b.use_deform = False
    if parent:
        b.parent = parent
    return b

rest_guard = guard_frame(style["guards"]["point_forward"]["center"])
rest_guard.translation += Vector((0, 0, CROUCH))  # rest pose is uncrouched
grip_head = rest_guard.translation.copy()
blade_dir = Vector(rest_guard.col[1][:3])
grip = make_bone("SwordGrip", grip_head, grip_head + blade_dir * 0.25)
grip.align_roll(Vector(rest_guard.col[2][:3]))

hand_ik = {}
for side, off in (("Right", 0.05), ("Left", -0.05)):
    hb = eb[bname(side, "Hand")]
    grip_pt = grip_head + blade_dir * off
    fingers = Vector((0, 0, -1))
    fingers = (fingers - blade_dir * fingers.dot(blade_dir)).normalized()
    wrist = grip_pt - fingers * PALM * 0.6
    length = (hb.tail - hb.head).length
    t = make_bone("IK_Hand_" + side[0], wrist, wrist + fingers * length, grip)
    t.align_roll(blade_dir if side == "Right" else -blade_dir)
    hand_ik[side] = t
for side, sx in (("Right", -1), ("Left", 1)):
    sh = eb[bname(side, "Arm")].head
    p = sh + Vector((sx * 0.45, 0.15, -0.5))
    make_bone("Pole_Elbow_" + side[0], p, p + Vector((0, 0, 0.08)))
    foot = eb[bname(side, "Foot")]
    t = make_bone("IK_Foot_" + side[0], foot.head.copy(), foot.tail.copy())
    t.roll = foot.roll
    knee = eb[bname(side, "Leg")].head
    kp = knee + Vector((0, -0.5, 0))
    make_bone("Pole_Knee_" + side[0], kp, kp + Vector((0, 0, 0.08)))
bpy.ops.object.mode_set(mode='OBJECT')

# Sword follows the SwordGrip bone.
sword.parent = arm
sword.parent_type = 'BONE'
sword.parent_bone = "SwordGrip"
gb = arm.data.bones["SwordGrip"]
sword.matrix_world = arm.matrix_world @ gb.matrix_local @ Matrix.Identity(4)

# --- Constraints ---------------------------------------------------------------------
bpy.ops.object.mode_set(mode='POSE')
pb = arm.pose.bones
def ik(bone, target, pole, chain=2):
    c = pb[bone].constraints.new('IK')
    c.target = arm
    c.subtarget = target
    c.pole_target = arm
    c.pole_subtarget = pole
    c.chain_count = chain
    return c
def copy_rot(bone, target):
    c = pb[bone].constraints.new('COPY_ROTATION')
    c.target = arm
    c.subtarget = target
for side in ("Right", "Left"):
    s = side[0]
    ik(bname(side, "ForeArm"), "IK_Hand_" + s, "Pole_Elbow_" + s)
    copy_rot(bname(side, "Hand"), "IK_Hand_" + s)
    ik(bname(side, "Leg"), "IK_Foot_" + s, "Pole_Knee_" + s)
    copy_rot(bname(side, "Foot"), "IK_Foot_" + s)

# The IK target sits at the hand bone's head, but the constraint puts the forearm tail there.
# Choose pole angles so the joint points at the pole.
def best_pole_angle(c, joint_bone, pole_bone):
    best, best_d = 0.0, 1e9
    for deg in range(-180, 180, 5):
        c.pole_angle = math.radians(deg)
        bpy.context.view_layer.update()
        j = arm.matrix_world @ pb[joint_bone].head
        p = arm.matrix_world @ pb[pole_bone].head
        root = arm.matrix_world @ pb[joint_bone].parent.head
        tip = arm.matrix_world @ pb[joint_bone].tail
        axis = (tip - root).normalized()
        dj = (j - root) - axis * (j - root).dot(axis)
        dp = (p - root) - axis * (p - root).dot(axis)
        if dj.length < 1e-5 or dp.length < 1e-5:
            continue
        d = dj.normalized().angle(dp.normalized())
        if d < best_d:
            best, best_d = deg, d
    c.pole_angle = math.radians(best)
    return best

# Rest guard pose: crouch, feet in stance, fingers curled.
def set_stance():
    pb["mixamorig:Hips"].location = (0, 0, 0)
    hips_rest = arm.data.bones["mixamorig:Hips"]
    # Hips local axes are not world aligned; move in world space.
    mw = (arm.matrix_world @ hips_rest.matrix_local)
    world_down = Vector((0, 0, -CROUCH))
    pb["mixamorig:Hips"].location = mw.to_3x3().inverted() @ world_down
    for side, x, fwd in (("L", 0.17, 0.4), ("R", -0.17, -0.4)):
        b = arm.data.bones["IK_Foot_" + side]
        target = Vector((x, -fwd, 0.135))
        pb["IK_Foot_" + side].location = (b.matrix_local.to_3x3().inverted() @ (target - b.head_local))

def curl_fingers(angle=1.1):
    for side in ("Left", "Right"):
        for f in ("Index", "Middle", "Ring", "Pinky"):
            for n in (1, 2, 3):
                b = pb.get(bname(side, "Hand%s%d" % (f, n)))
                if b:
                    b.rotation_mode = 'XYZ'
                    b.rotation_euler = (angle if n > 1 else angle * 0.7, 0, 0)

set_stance()
curl_fingers()
bpy.context.view_layer.update()
for side in ("Right", "Left"):
    s = side[0]
    a = best_pole_angle(pb[bname(side, "ForeArm")].constraints[0], bname(side, "ForeArm"), "Pole_Elbow_" + s)
    k = best_pole_angle(pb[bname(side, "Leg")].constraints[0], bname(side, "Leg"), "Pole_Knee_" + s)
    print("pole angles", side, a, k)

# Colour the controls and keep them easy to find.
ctrl = arm.data.collections.new("Controls")
for n in ["SwordGrip", "IK_Hand_R", "IK_Hand_L", "Pole_Elbow_R", "Pole_Elbow_L", "IK_Foot_R", "IK_Foot_L", "Pole_Knee_R", "Pole_Knee_L"]:
    ctrl.assign(arm.data.bones[n])
    arm.data.bones[n].color.palette = 'THEME02' if n == "SwordGrip" else 'THEME04'
for n in ["IK_Hand_R", "IK_Hand_L"]:
    arm.data.bones[n].hide = True  # they ride on the sword; no need to touch them
arm.data.display_type = 'OCTAHEDRAL'
arm.show_in_front = True

# --- Starter actions for the five point-forward guards --------------------------------
def key_all():
    for b in pb:
        if b.rotation_mode == 'QUATERNION':
            b.keyframe_insert("rotation_quaternion", frame=1)
        else:
            b.keyframe_insert("rotation_euler", frame=1)
        b.keyframe_insert("location", frame=1)

def pose_guard(mode, key):
    g = style["guards"][mode][key]
    target = guard_frame(g)
    gb = arm.data.bones["SwordGrip"]
    pb["SwordGrip"].rotation_mode = 'QUATERNION'
    pb["SwordGrip"].matrix = target  # armature space == world (armature at origin)
    bpy.context.view_layer.update()

if arm.animation_data is None:
    arm.animation_data_create()
made = []
for key in ["center", "high_right", "high_left", "low_right", "low_left"]:
    act = bpy.data.actions.new("guard_point_forward_" + key)
    act.use_fake_user = True
    arm.animation_data.action = act
    set_stance()
    curl_fingers()
    pose_guard("point_forward", key)
    key_all()
    made.append(act)
    # stash in the NLA so every action exports
    track = arm.animation_data.nla_tracks.new()
    track.name = act.name
    track.strips.new(act.name, 1, act)
    track.mute = True
arm.animation_data.action = made[0]
bpy.context.scene.frame_start = 1
bpy.context.scene.frame_end = 1
bpy.ops.object.mode_set(mode='OBJECT')
bpy.ops.wm.save_as_mainfile(filepath=out_blend)

# Test export with every action.
bpy.ops.export_scene.gltf(filepath=out_glb, export_format='GLB', export_animation_mode='ACTIONS',
                          export_force_sampling=True, export_bake_animation=False, export_def_bones=False,
                          export_optimize_animation_size=False)
print("done", [a.name for a in made])
