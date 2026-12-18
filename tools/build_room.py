# Blender ile odayı kurar ve tek bir GLB olarak dışa aktarır.
# Kullanım:
#   Blender -b --factory-startup --python tools/build_room.py -- <assets> <out.glb>
# <assets>: Poly Haven'dan indirilen models/, tex/ klasörlerini içerir (CC0).
#
# Koordinatlar oyunla aynıdır: oyun (x, y yukarı, z) = Blender (x, -z, y).
# Oda: x 0..6, z 0..5, yükseklik 3 m. Masa z=0 duvarında.
import math
import sys

import bpy

args = sys.argv[sys.argv.index('--') + 1:]
ROOT, OUT = args[0], args[1]
W, D, H = 6.0, 5.0, 3.0

bpy.ops.wm.read_factory_settings(use_empty=True)


def at(gx, gz, gy=0.0):
    """Oyun koordinatından Blender koordinatına."""
    return (gx, -gz, gy)


def place(slug, gx, gz, gy=0.0, rot=0.0, scale=1.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f'{ROOT}/models/{slug}/{slug}.gltf')
    new = [o for o in bpy.data.objects if o not in before]
    pivot = bpy.data.objects.new(slug, None)
    bpy.context.scene.collection.objects.link(pivot)
    for o in new:
        if o.parent is None:
            o.parent = pivot
    pivot.location = at(gx, gz, gy)
    pivot.rotation_euler = (0, 0, math.radians(rot))
    pivot.scale = (scale,) * 3
    return pivot


def pbr(name, tex, tile):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    uv = nt.nodes.new('ShaderNodeTexCoord')
    mp = nt.nodes.new('ShaderNodeMapping')
    mp.inputs['Scale'].default_value = (tile, tile, 1)
    nt.links.new(uv.outputs['UV'], mp.inputs['Vector'])

    def img(file, non_color=False):
        n = nt.nodes.new('ShaderNodeTexImage')
        n.image = bpy.data.images.load(f'{ROOT}/tex/{tex}/{file}')
        if non_color:
            n.image.colorspace_settings.name = 'Non-Color'
        nt.links.new(mp.outputs['Vector'], n.inputs['Vector'])
        return n

    nt.links.new(img('Diffuse.jpg').outputs['Color'], bsdf.inputs['Base Color'])
    nt.links.new(img('Rough.jpg', True).outputs['Color'], bsdf.inputs['Roughness'])
    nm = nt.nodes.new('ShaderNodeNormalMap')
    nt.links.new(img('nor_gl.jpg', True).outputs['Color'], nm.inputs['Color'])
    nt.links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    return m


def flat(name, rgb, rough=0.5, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*rgb, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    if emit:
        b.inputs['Emission Color'].default_value = (*rgb, 1)
        b.inputs['Emission Strength'].default_value = emit
    return m


def plane(name, verts, mat, uv_size):
    """verts: 4 köşe (oyun koordinatı), içe bakan sırayla."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([at(x, z, y) for x, y, z in verts], [], [(0, 1, 2, 3)])
    me.uv_layers.new()
    a, b, c = verts[0], verts[1], verts[3]
    lu = math.dist(a, b) / uv_size
    lv = math.dist(a, c) / uv_size
    for i, l in enumerate(me.loops):
        me.uv_layers[0].data[i].uv = [(0, 0), (lu, 0), (lu, lv), (0, lv)][l.vertex_index]
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def box(name, x0, y0, z0, x1, y1, z1, mat):
    bpy.ops.mesh.primitive_cube_add()
    o = bpy.context.object
    o.name = name
    o.location = at((x0 + x1) / 2, (z0 + z1) / 2, (y0 + y1) / 2)
    o.scale = ((x1 - x0) / 2, (z1 - z0) / 2, (y1 - y0) / 2)
    o.data.materials.append(mat)
    return o


# --- Kabuk: zemin, duvarlar, tavan -------------------------------------
floor = pbr('Floor', 'laminate_floor_02', 1)
wall = pbr('Wall', 'painted_plaster_wall', 1)
ceil = pbr('Ceiling', 'white_plaster_02', 1)
plane('floor', [(0, 0, 0), (W, 0, 0), (W, 0, D), (0, 0, D)], floor, 1.5)
plane('ceiling', [(0, H, D), (W, H, D), (W, H, 0), (0, H, 0)], ceil, 2)
plane('wall_n', [(W, 0, 0), (0, 0, 0), (0, H, 0), (W, H, 0)], wall, 2)
plane('wall_s', [(0, 0, D), (W, 0, D), (W, H, D), (0, H, D)], wall, 2)
plane('wall_w', [(0, 0, 0), (0, 0, D), (0, H, D), (0, H, 0)], wall, 2)
plane('wall_e', [(W, 0, D), (W, 0, 0), (W, H, 0), (W, H, D)], wall, 2)

# Süpürgelik, pencere (gece şehri ışığı), kapı.
trim = flat('Trim', (0.9, 0.9, 0.88), 0.4)
for n, (a, b) in {'n': ((0, 0.0), (W, 0.03)), 's': ((0, D - 0.03), (W, D))}.items():
    box(f'trim_{n}', a[0], 0, a[1], b[0], 0.1, b[1], trim)
for n, (a, b) in {'w': ((0, 0), (0.03, D)), 'e': ((W - 0.03, 0), (W, D))}.items():
    box(f'trim_{n}', a[0], 0, a[1], b[0], 0.1, b[1], trim)
box('window_frame', 0, 0.95, 1.45, 0.06, 2.25, 3.55, trim)
plane('window_glass', [(0.07, 1.0, 1.5), (0.07, 1.0, 3.5), (0.07, 2.2, 3.5), (0.07, 2.2, 1.5)],
      flat('NightSky', (0.12, 0.2, 0.42), 0.1, emit=1.5), 1)
box('door', 0.6, 0, D - 0.05, 1.6, 2.1, D, flat('Door', (0.36, 0.24, 0.16), 0.55))
box('door_handle', 1.45, 1.0, D - 0.1, 1.52, 1.05, D - 0.05, flat('Chrome', (0.9, 0.9, 0.9), 0.15, 1))

# --- Mobilyalar (Poly Haven, CC0) ---------------------------------------
place('metal_office_desk', 3.0, 0.5)
place('dining_chair_02', 3.0, 1.25, rot=180)
place('potted_plant_04', 2.2, 0.2, 0.79)
place('binder_notebook', 2.45, 0.65, 0.79, rot=15)
place('stationery_supplies', 3.6, 0.6, 0.79)
place('vintage_day_bed', 5.5, 4.0, rot=-90)
place('sofa_02', 0.45, 3.0, rot=90)
place('side_table_01', 0.4, 4.3, rot=90)
place('gamepad', 0.4, 4.3, 0.55, rot=30, scale=0.5)
place('steel_frame_shelves_01', 3.2, 4.75, rot=180, scale=0.09)
place('cardboard_box_01', 5.55, 0.45, rot=10)
place('cardboard_box_01', 5.6, 0.5, 0.34, rot=-20, scale=0.8)
place('modern_arm_chair_01', 1.0, 0.9, rot=-35)
place('wall_clock', 4.8, 0.0, 2.1)
place('hanging_picture_frame_01', 0.0, 4.2, 1.6, rot=-90, scale=0.8)
place('modern_ceiling_lamp_01', 3.0, 2.5, H - 1.17)

# --- Bilgisayar: monitör, klavye, fare, kasa (kendi modelimiz) ----------
black = flat('BlackPlastic', (0.02, 0.02, 0.025), 0.35)
alu = flat('Aluminium', (0.6, 0.6, 0.62), 0.3, 1)
box('monitor', 2.55, 1.0, 0.18, 3.45, 1.52, 0.21, black)
box('monitor_neck', 2.97, 0.8, 0.2, 3.03, 1.05, 0.23, alu)
box('monitor_foot', 2.85, 0.79, 0.15, 3.15, 0.8, 0.32, alu)
# Ekran: oyun bunu "Screen" malzemesinden tanır.
plane('screen', [(2.57, 1.02, 0.2105), (3.43, 1.02, 0.2105), (3.43, 1.5, 0.2105), (2.57, 1.5, 0.2105)],
      flat('Screen', (0.12, 0.45, 0.85), 0.2, emit=2.0), 1)
box('keyboard', 2.75, 0.79, 0.42, 3.2, 0.81, 0.57, black)
box('keycaps', 2.76, 0.81, 0.43, 3.19, 0.815, 0.56, flat('Keys', (0.15, 0.15, 0.17), 0.6))
box('mouse', 3.32, 0.79, 0.47, 3.38, 0.815, 0.56, black)
box('pc_case', 3.6, 0.0, 0.15, 3.82, 0.45, 0.6, black)
box('pc_led', 3.59, 0.05, 0.2, 3.6, 0.4, 0.55, flat('RGB', (0.6, 0.1, 0.9), 0.3, emit=3.0))

# --- Işıklar (KHR_lights_punctual) --------------------------------------
def light(name, kind, gx, gy, gz, watts, rgb, size=0.0):
    d = bpy.data.lights.new(name, kind)
    d.energy = watts
    d.color = rgb
    if kind == 'SPOT':
        d.spot_size = math.radians(120)
    o = bpy.data.objects.new(name, d)
    o.location = at(gx, gz, gy)
    bpy.context.scene.collection.objects.link(o)
    return o


light('ceiling', 'POINT', 3.0, 2.4, 2.5, 120, (1.0, 0.86, 0.7))
light('desk_lamp', 'POINT', 3.7, 1.2, 0.35, 25, (1.0, 0.8, 0.55))
light('monitor_glow', 'POINT', 3.0, 1.2, 0.55, 8, (0.4, 0.6, 1.0))

bpy.ops.export_scene.gltf(
    filepath=OUT, export_format='GLB', export_lights=True,
    export_image_format='JPEG', export_jpeg_quality=85, export_apply=True,
    export_yup=True)
print('EXPORTED', OUT)
