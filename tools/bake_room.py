# assets/room.glb'deki odanın ışığını ve gölgelerini Cycles ile tek bir
# dokuya "pişirir" ve oyunun kendi çizicisi için hafif bir mesh çıkarır.
# Böylece oyun gerçekçi ışığı hiç hesaplamadan gösterir; telefon yorulmaz.
#
# Kullanım:
#   Blender -b --factory-startup --python tools/bake_room.py -- \
#       assets/room.glb assets/room_bake.webp assets/room_mesh.bin
#
# room_mesh.bin: uint32 üçgen sayısı, ardından her köşe için float32
# x, y, z (oyun koordinatı, y yukarı), u, v (0..1, v aşağı).
import struct
import sys

import bpy

args = sys.argv[sys.argv.index('--') + 1:]
SRC, PNG, BIN = args
SIZE = 2048
TRI_BUDGET = 700  # her model en fazla bu kadar üçgene indirilir

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)

# glb'deki ışıkları atıp pişirme için kendi ışıklarımızı kuruyoruz.
for o in list(bpy.data.objects):
    if o.type == 'LIGHT':
        bpy.data.objects.remove(o)


def light(name, kind, loc, energy, color, size=0.3, rot=(0, 0, 0)):
    d = bpy.data.lights.new(name, kind)
    d.energy = energy
    d.color = color
    if kind == 'AREA':
        d.size = size
    else:
        d.shadow_soft_size = size
    o = bpy.data.objects.new(name, d)
    o.location = loc
    o.rotation_euler = rot
    bpy.context.scene.collection.objects.link(o)


# Blender koordinatı: (oyun x, -oyun z, oyun y)
light('ceiling', 'POINT', (3.0, -2.5, 2.6), 900, (1.0, 0.85, 0.68), 0.25)
light('desk', 'POINT', (3.75, -0.3, 1.25), 80, (1.0, 0.78, 0.5), 0.08)
light('screen', 'AREA', (3.0, -0.25, 1.26), 30, (0.45, 0.65, 1.0), 0.8,
      rot=(-1.5708, 0, 0))
light('window', 'AREA', (0.12, -2.5, 1.6), 150, (0.5, 0.6, 1.0), 2.0,
      rot=(0, 1.5708, 0))

world = bpy.data.worlds.new('w')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs['Color'].default_value = (0.15, 0.16, 0.2, 1)
bpy.context.scene.world = world

# Ağır modelleri sadeleştir.
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
for o in meshes:
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    if tris > TRI_BUDGET:
        m = o.modifiers.new('dec', 'DECIMATE')
        m.ratio = TRI_BUDGET / tris

# İnce, tek yüzlü parçaları çift yüzlü yap: oyun arka yüzleri çizmiyor.
THIN = ('screen', 'window_glass', 'wall_clock', 'picture_frame')
for o in meshes:
    names = o.name + ' ' + (o.parent.name if o.parent else '')
    if any(k in names for k in THIN):
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.duplicate()
        bpy.ops.mesh.flip_normals()
        bpy.ops.object.mode_set(mode='OBJECT')

bpy.ops.object.select_all(action='DESELECT')
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
# Ebeveyn (pivot) dönüşümlerini mesh'e aktar, yoksa oda kayar.
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.convert(target='MESH')  # modifier'ları uygula
bpy.ops.object.join()
room = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# Malzemeler eski UV'yi kullanmaya devam etsin; pişirme yeni UV'ye.
uvs = room.data.uv_layers
if len(uvs) == 0:
    uvs.new(name='orig')
uvs[0].active_render = True
bake_uv = uvs.new(name='bake')
uvs.active = bake_uv
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.uv.smart_project(island_margin=0.003)
bpy.ops.object.mode_set(mode='OBJECT')

img = bpy.data.images.new('bake', SIZE, SIZE)
for slot in room.material_slots:
    mat = slot.material
    if mat is None:
        continue
    mat.use_nodes = True
    n = mat.node_tree.nodes.new('ShaderNodeTexImage')
    n.image = img
    for other in mat.node_tree.nodes:
        other.select = False
    n.select = True
    mat.node_tree.nodes.active = n

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 128
try:
    prefs = bpy.context.preferences.addons['cycles'].preferences
    prefs.compute_device_type = 'METAL'
    prefs.get_devices()
    for d in prefs.devices:
        d.use = True
    scene.cycles.device = 'GPU'
except Exception as e:  # GPU yoksa CPU ile devam
    print('GPU yok:', e)

bpy.ops.object.bake(type='COMBINED', margin=4, use_clear=True)
img.filepath_raw = PNG
img.file_format = 'PNG'
img.save()

# Mesh'i oyun koordinatında yaz.
me = room.data
me.calc_loop_triangles()
uvd = me.uv_layers['bake'].data
out = bytearray(struct.pack('<I', len(me.loop_triangles)))
for t in me.loop_triangles:
    for li in t.loops:
        v = me.vertices[me.loops[li].vertex_index].co
        u = uvd[li].uv
        out += struct.pack('<5f', v.x, v.z, -v.y, u.x, 1.0 - u.y)
open(BIN, 'wb').write(out)
print('BAKED', len(me.loop_triangles), 'triangles')
