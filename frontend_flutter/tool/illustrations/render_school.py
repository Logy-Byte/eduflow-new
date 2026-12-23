"""Original EduFlow school architecture model, rendered offline in Blender 4.3.
Run: blender -b -t 4 -P tool/illustrations/render_school.py -- /tmp/eduflow-school.png
The geometry is stylized original architectural massing; no real school's likeness.
"""
import bpy, math, sys
from mathutils import Vector
bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)

def mat(name,c,rough=.55,metal=0):
    m=bpy.data.materials.new(name);m.diffuse_color=(*c,1);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
    return m
stone=mat('Warm limestone',(.74,.66,.52));brick=mat('Muted terracotta masonry',(.38,.16,.095));concrete=mat('Pale architectural concrete',(.73,.76,.73));trim=mat('Slate aluminum',(.045,.075,.085),.38,.45);glass=mat('Blue grey architectural glazing',(.065,.155,.19),.19,.35);roof=mat('Weathered dark zinc roofing',(.15,.19,.20),.57,.35);paving=mat('Charcoal grey paving',(.30,.32,.31));letters=mat('Brushed silver lettering',(.66,.72,.72),.38,.25)

def box(name,x,y,z,w,d,h,m,bevel=.025):
    bpy.ops.mesh.primitive_cube_add(size=1,location=(x,y,z));o=bpy.context.object;o.name=name;o.dimensions=(w,d,h);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(m)
    if bevel:mod=o.modifiers.new('Small construction edge','BEVEL');mod.width=bevel;mod.segments=2;o.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return o
# Dimensions in metres, believable two-storey school scale.
box('Foundation podium',0,0,.1,22.1,8.7,.2,paving,.04)
box('Main school masonry',0,.3,3.45,21.3,7.6,6.5,stone)
box('Terracotta entrance wing',0,-.25,3.6,5.5,8.0,6.8,brick)
box('Main roof cornice',0,.3,6.75,21.8,8.05,.22,concrete)
box('Flat roof coping',0,.3,6.94,21.3,7.7,.18,roof)
box('Raised entrance cornice',0,-.25,7.14,5.9,8.35,.24,concrete)
box('Entrance roof coping',0,-.25,7.31,5.7,8.15,.13,roof)
for z in [.48,3.44,6.35]:box('Facade horizontal string course',0,-3.56,z,21.35,.17,.15,concrete)
# Main front casement windows, aluminum frames and three panes with projecting stone sill.
def front_window(x,z,y=-3.57,w=1.65,h=1.75):
    box('Window recess frame',x,y,z,w,.15,h,trim,.013);box('Glazing',x,y-.085,z,w-.15,.03,h-.15,glass,.006)
    for dx in [-w/6,w/6]:box('Vertical mullion',x+dx,y-.11,z,.045,.045,h-.13,trim,.002)
    box('Transom',x,y-.11,z+.37,w-.12,.045,.045,trim,.002)
    box('Stone sill',x,y-.11,z-h/2-.055,w+.18,.32,.12,concrete,.009)
for x in [-9.1,-6.9,-4.7,4.7,6.9,9.1]:
    front_window(x,2.0);front_window(x,5.02)
# Visible side windows are real modeled profiles, not painted textures.
for y in [-2.1,.3,2.7]:
    for z in [2.0,5.02]:
        box('Side casing',10.67,y,z,.16,1.65,1.75,trim,.015);box('Side glazing',10.765,y,z,.032,1.50,1.58,glass,.005)
        for q in [-.27,.27]:box('Side mullion',10.79,y+q,z,.045,.04,1.58,trim,.002)
        box('Side transom',10.79,y,z+.37,.045,1.50,.04,trim,.002);box('Side sill',10.78,y,z-.92,.30,1.82,.12,concrete,.01)
# Glazed two-storey entry, recessed door, canopy, realistic piers/stairs.
front_window(0,5.24,-4.3,3.5,1.9)
box('Main entrance frame',0,-4.32,1.91,3.6,.20,3.0,trim,.015)
for x in [-1.27,-.43,.43,1.27]:box('Entrance pane',x,-4.45,1.92,.76,.035,2.75,glass,.007)
for x in [-.14,.14]:box('Door pull',x,-4.53,1.54,.035,.09,.64,letters,.008)
box('Canopy slab',0,-5.02,3.52,5.35,1.9,.22,concrete)
for x in [-2.35,2.35]:box('Entrance pier',x,-5.57,1.75,.24,.24,3.4,trim,.008)
for i in range(3):box('Entrance step '+str(i),0,-5.0+i*.22,.08+i*.08,4.8-i*.18,1.7-i*.34,.16+i*.16,concrete,.01)
box('Front approach walk',0,-5.85,.065,5,1.6,.13,paving,.01)
# Small sign integrated in masonry, not decorative icon.
bpy.ops.object.text_add(location=(0,-4.32,6.72),rotation=(math.pi/2,0,0));sign=bpy.context.object;sign.name='School entrance lettering';sign.data.body='S C H O O L';sign.data.align_x='CENTER';sign.data.align_y='CENTER';sign.data.size=.29;sign.data.extrude=.008;sign.data.materials.append(letters)
# Simple subdued rooftop details.
for x in [-8.5,8.5]:box('Ventilation housing',x,1.8,7.20,1.1,.8,.32,concrete,.02)
scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=48;scene.cycles.use_denoising=False;scene.render.resolution_x=540;scene.render.resolution_y=390;scene.render.resolution_percentage=100;scene.render.film_transparent=True
scene.world.color=(.20,.20,.20)
def light(name,loc,power,size):
    bpy.ops.object.light_add(type='AREA',location=loc);o=bpy.context.object;o.name=name;o.data.energy=power;o.data.shape='DISK';o.data.size=size;o.rotation_euler=(Vector((0,0,3))-o.location).to_track_quat('-Z','Y').to_euler()
light('Daylight key',(-12,-19,24),4300,12);light('Sky fill',(14,-10,15),1800,18);light('Rim daylight',(4,11,17),2600,13)
bpy.ops.object.camera_add(location=(14,-31,14));cam=bpy.context.object;cam.rotation_euler=(Vector((0,-.5,3.25))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=25.7;scene.camera=cam
scene.view_settings.view_transform='AgX';scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.render.filepath=sys.argv[sys.argv.index('--')+1] if '--' in sys.argv else '/tmp/eduflow-school.png';bpy.ops.render.render(write_still=True)
