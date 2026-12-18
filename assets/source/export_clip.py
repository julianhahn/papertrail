import bpy,sys
from pathlib import Path
src=Path(bpy.data.filepath)
bpy.ops.object.select_all(action="DESELECT")
objects=[o for o in bpy.context.scene.objects if o.type=='CURVE']
assert len(objects)==3
for o in objects:
 o.select_set(True)
 o.data.resolution_u=8
 o.data.bevel_resolution=3
 o.data.materials.clear()
 # Widen the spring gap for the thicker in-game cardboard, preserving wire gauge.
 if o.name.startswith('Rear'):
  for spline in o.data.splines:
   for p in spline.bezier_points:
    p.co.z=max(-1.68,p.co.z)*1.83
bpy.context.view_layer.objects.active=objects[0]
bpy.ops.object.convert(target='MESH')
for o in bpy.context.selected_objects:
 v=[v.co for v in o.data.vertices]
 print(o.name,len(v),min(p.z for p in v),max(p.z for p in v if p.y<=10),max(p.y for p in v))
bpy.ops.export_scene.gltf(filepath=str(src.parents[2]/'viewer/assets/github_clip.glb'),export_format='GLB',use_selection=True,export_yup=True,export_materials='NONE',export_animations=False,export_cameras=False,export_lights=False)
