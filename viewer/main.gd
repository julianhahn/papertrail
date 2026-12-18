extends Node3D
var root = OS.get_executable_path().get_base_dir()
var cam=Camera3D.new()
var content=Node3D.new()
var plates=[]
var overview_title=""
var overview_info=""
var legend_colors={"call":"e6372c","rpc":"1679ed","subscription":"07955d","event":"f58918","storage":"9847d0","shared":"78818c"}
var thread_mat
var dashed=false
var library=true
var top_id=""
var cover_cache={}
var folders=[]
var fingerprint=""
var press_point=Vector2.ZERO
var pressed_id=""
var heading=Label.new()
var help=Label.new()
var back
var actions=[]
var motion
func make_notes():
 for i in 2:
  var note=Node3D.new()
  content.add_child(note)
  note.scale=Vector3.ONE*.56
  note.position=Vector3(-2.25 if i==0 else 2.25,.04,.16)
  note.rotation.y=.097 if i==0 else -.072
  part(note,Vector3.ZERO,Vector3(2.58,.075,1.71),solid("ab8641" if i==0 else "508c75"))
  var mesh=PlaneMesh.new()
  mesh.size=Vector2(2.58,1.71)
  var m=solid("ffffff")
  m.albedo_texture=preload("res://previous.png") if i==0 else preload("res://next.png")
  var face=instance(mesh,m,Vector3(0,.04,0))
  face.reparent(note,false)
  actions.append({"id":"@previous" if i==0 else "@next","node":note})
func stack_pos(i):
 var mid=(folders.size()-1)*.5
 return Vector3((i-mid)*.064,(folders.size()-1-i)*.083+.015,(i-mid)*-.078+.12)
func set_stack():
 for i in folders.size():
  var node=folders[i].node
  node.position=stack_pos(i)
  node.rotation.y=-.065+i*.041
  node.scale=Vector3.ONE*1.93
 if folders.size()>0:
  top_id=folders[0].id
  info.text="  Folder %d of %d"%[projects.find(top_id)+1,projects.size()]
func change_cover(folder,id):
 if folder.id==id:return
 var dir=root.path_join("projects/"+id)
 var d=read_json(dir.path_join("scene.json"))
 var path=dir.path_join(d.version+"/cover.jpg")
 if not cover_cache.has(path):
  if not FileAccess.file_exists(path):return
  var img=Image.load_from_file(path)
  if img==null:return
  img.generate_mipmaps()
  if cover_cache.size()>=12:cover_cache.erase(cover_cache.keys()[0])
  cover_cache[path]=ImageTexture.create_from_image(img)
 folder.cover.material_override.albedo_texture=cover_cache[path]
 folder.id=id
func settle():
 if motion and motion.is_running():motion.kill()
 set_stack()
 if projects.size()>folders.size():
  change_cover(folders.back(),projects[(projects.find(top_id)+folders.size()-1)%projects.size()])
func cycle(direction):
 if not library or folders.size()<2:return
 settle()
 var forward=direction>0
 var moving=folders.front() if forward else folders.back()
 var node=moving.node
 var new_id=projects[posmod(projects.find(top_id)+direction,projects.size())]
 if not forward:change_cover(moving,new_id)
 if forward:folders.push_back(folders.pop_front())
 else:folders.push_front(folders.pop_back())
 top_id=new_id
 info.text="  Folder %d of %d"%[projects.find(top_id)+1,projects.size()]
 var last=folders.size()-1 if forward else 0
 motion=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 var out=Vector3(.17*direction,node.position.y+.04,-2.83)
 var dest=stack_pos(last)
 var outer=Vector3(.17*direction,dest.y+.04,-2.83)
 motion.tween_property(node,"position",out,.17)
 motion.tween_property(node,"rotation:y",direction*.048,.17)
 motion.tween_property(node,"position",outer,.09).set_delay(.17).from(out)
 motion.tween_property(node,"position",dest,.17).set_delay(.26).from(outer)
 motion.tween_property(node,"rotation:y",-.065+last*.041,.17).set_delay(.26).from(direction*.048)
 for i in folders.size():
  if i==last:continue
  var other=folders[i].node
  motion.tween_property(other,"position",stack_pos(i),.10).set_delay(.16)
  motion.tween_property(other,"rotation:y",-.065+i*.041,.10).set_delay(.16)
 motion.finished.connect(settle)
func pick_action(id):
 if id=="@previous":cycle(-1)
 elif id=="@next":cycle(1)
 else:enter_folder(top_id)
func clear_layout():
 if motion:motion.kill()
 actions.clear()

 Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func solid(c):
 var m=StandardMaterial3D.new()
 m.albedo_color=Color(c)
 m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 return m
func part(parent,at,size,m):
 var o=box(at,size,m)
 o.reparent(parent,false)
 return o
var trace=[]
var step_index=-1
var trace_btn
var trace_prev
func trace_reset():
 step_index=-1
 trace_prev.hide()
 trace_btn.visible=not trace.is_empty()
 trace_btn.text="Follow write"
func trace_to(n):
 if n<0 or n>=trace.size():
  fit()
  camera()
  return
 for i in pages.size():
  if pages[i].id==trace[n]:
   step_index=n
   trace_prev.show()
   trace_btn.text=("%d/%d  " % [n+1,trace.size()])+("Next >" if n+1<trace.size() else "Overview")
   focus(i)
   camera()
   return
func show_folders():
 trace=[]
 trace_reset()
 clear_layout()
 library=true
 current=""
 version=""
 folders.clear()
 pages=[]
 var start=maxi(0,projects.find(top_id))
 for obj in content.get_children():obj.queue_free()
 back.hide()
 help.text="Previous / Next    /    Click the top folder to open"
 heading.text="Project folders"
 info.text="  No projects"
 DisplayServer.window_set_title("Project folders   /   Papertrail")
 var count=mini(6,projects.size())
 for i in count:
  var id=projects[(start+i)%projects.size()]
  var dir=root.path_join("projects/"+id)
  var d=read_json(dir.path_join("scene.json"))
  if not d.has("version"):continue
  var node=Node3D.new()
  content.add_child(node)
  var stock=solid("af8c5a" if i%2==0 else "baa177")
  part(node,Vector3(0,.009,0),Vector3(1.02,.009,1.31),stock)
  part(node,Vector3(-.263,.008,-.683),Vector3(.4,.009,.115),stock)
  for j in 3:
   var leaf=part(node,Vector3(.026,.015+j*.006,-.013),Vector3(.971,.005,1.27),solid(["d6c6a9","f7f1dc","e5d8bd"][j]))
   leaf.rotation.y=.009*(j-1)
  part(node,Vector3(0,.032,0),Vector3(1,.008,1.284),stock)
  var mesh=PlaneMesh.new()
  mesh.size=Vector2(1,1.284)
  var m=solid("ffffff")
  var path=dir.path_join(d.version+"/cover.jpg")
  if FileAccess.file_exists(path):
   var img=Image.load_from_file(path)
   img.generate_mipmaps()
   m.albedo_texture=ImageTexture.create_from_image(img)
   m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  else:
   m=solid("caa67a")
   var label=Label3D.new()
   label.text=d.title
   label.font_size=42
   label.pixel_size=.0013
   label.modulate=Color("222222")
   label.outline_size=0
   label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
   label.width=660
   label.rotation.x=-PI/2
   label.position.y=.044
   node.add_child(label)
  var cover=instance(mesh,m,Vector3(0,.037,0))
  cover.reparent(node,false)
  folders.append({"node":node,"id":id,"cover":cover})
 if folders.size()>1:make_notes()
 set_stack()
 fit()
 camera()
func under_mouse(pt):
 var ray=cam.project_ray_normal(pt)
 var origin=cam.project_ray_origin(pt)
 for a in actions:
  if a.node.visible:
   var pt3=Plane(Vector3.UP,a.node.position.y+.022).intersects_ray(origin,ray)
   if pt3!=null:
    var local=a.node.to_local(pt3)
    if abs(local.x)<1.29 and abs(local.z)<.856:return a.id
 for f in folders:
  var obj=f.node
  var v=Plane(Vector3.UP,obj.position.y+.037*obj.scale.y).intersects_ray(origin,ray)
  if v==null:continue
  var q=obj.to_local(v)
  if abs(q.x)<.515 and q.z>-.74 and q.z<.66:return f.id
 return ""
func enter_folder(id):
 if not id in projects:return
 clear_layout()
 library=false
 folders.clear()
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 top_id=id
 back.show()
 help.text="Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
 load_project(id,true)
 camera()

var info=Label.new()
var zoom_label=Label.new()
var projects=[]
var current=""
var version=""
var nonce=""
var pages=[]
var aim=Vector3.ZERO
var dist=13.0
var angle=0.56
var offset=0.0
var drag=false
var tab_index=0
var timer=0.0
var plane=Plane(Vector3.UP,0.07)
var red=StandardMaterial3D.new()
var paper=StandardMaterial3D.new()
var bar=HBoxContainer.new()
var bottom=HBoxContainer.new()
func _ready():
 if OS.has_feature("editor"):root=ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
 DisplayServer.window_set_min_size(Vector2i(850,560))
 add_child(load("res://room.glb").instantiate())
 add_child(content)
 add_child(cam)
 cam.current=true
 cam.fov=43
 cam.near=0.02
 var env=Environment.new()
 env.background_mode=Environment.BG_COLOR
 env.background_color=Color("14232a")
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("eee6dc")
 env.ambient_light_energy=0.53
 cam.environment=env
 var sun=DirectionalLight3D.new()
 add_child(sun)
 sun.rotation_degrees=Vector3(-58,-30,0)
 sun.light_energy=.78
 sun.shadow_enabled=true
 sun.directional_shadow_max_distance=30
 for x in [-6,6]:
  var light=OmniLight3D.new()
  add_child(light)
  light.position=Vector3(x,1.42,-3.47)
  light.light_color=Color("ffcc83")
  light.light_energy=1.3
  light.omni_range=4
 red.albedo_color=Color("e32b20")
 red.emission_enabled=true
 red.emission=Color("8a1008")
 paper.albedo_color=Color("c8af85")
 var layer=CanvasLayer.new()
 add_child(layer)
 for row in [bar,bottom]:
  var panel=PanelContainer.new()
  layer.add_child(panel)
  panel.add_theme_stylebox_override("panel",style("12232bf5",0))
  panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if row==bar else Control.PRESET_BOTTOM_WIDE)
  panel.grow_vertical=Control.GROW_DIRECTION_END if row==bar else Control.GROW_DIRECTION_BEGIN
  panel.add_child(row)
  row.add_theme_constant_override("separation",10)
 var title=Label.new()
 title.text="  PAPERTRAIL  "
 title.add_theme_font_size_override("font_size",14)
 title.modulate=Color("81decb")
 bar.add_child(title)
 back=button(bar,"Close folder",show_folders)
 trace_prev=button(bar,"<",func():trace_to(step_index-1))
 trace_btn=button(bar,"Follow write",func():trace_to(step_index+1))
 trace_reset()
 heading.clip_text=true
 heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 bar.add_child(heading)
 button(bar,"Fit   F",fit)
 button(bar,"Overhead",func():angle=0.0;fit(false))
 button(bar,"Room",room)
 button(bar,"Files",func():OS.shell_open(root.path_join("projects")))
 info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 info.clip_text=true
 info.add_theme_font_size_override("font_size",14)
 bottom.add_child(info)
 help.text="Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
 help.add_theme_font_size_override("font_size",14)
 bottom.add_child(help)
 button(bottom," - ",func():zoom(1.2,get_viewport().size*0.5))
 bottom.add_child(zoom_label)
 button(bottom," + ",func():zoom(0.82,get_viewport().size*0.5))
 get_viewport().size_changed.connect(func():if library:fit())
 if not "--requested" in OS.get_cmdline_user_args():nonce=read_json(root.path_join("open.json")).get("nonce","")
 poll()
 camera()

func style(c,r):
 var st=StyleBoxFlat.new()
 st.bg_color=Color(c)
 st.set_corner_radius_all(r)
 st.set_content_margin_all(7)
 return st
func button(row,t,fn):
 var bt=Button.new()
 bt.text=t
 bt.add_theme_stylebox_override("normal",style("29434b",5))
 bt.pressed.connect(fn)
 row.add_child(bt)
 return bt
func read_json(path):
 if not FileAccess.file_exists(path):return {}
 var d=JSON.parse_string(FileAccess.get_file_as_string(path))
 return d if d is Dictionary else {}
func poll():
 var file=FileAccess.open(root.path_join("alive"),FileAccess.WRITE)
 if file:
  file.store_string(str(OS.get_process_id()))
  file.close()
 var ids=[]
 for id in DirAccess.get_directories_at(root.path_join("projects")):
  if FileAccess.file_exists(root.path_join("projects/"+id+"/scene.json")):ids.append(id)
 ids.sort()
 projects=ids
 var request=read_json(root.path_join("open.json"))
 if request.get("nonce","")!=nonce:
  nonce=request.get("nonce","")
  var id=request.get("id","")
  if id in ids:
   if id!=current:enter_folder(id)
   else:load_project(id,false)
   ack()
   return
 if not library and current in ids:
  load_project(current,false)
  return
 var key="folders"
 for id in ids:key+=id+read_json(root.path_join("projects/"+id+"/scene.json")).get("version","")
 if key!=fingerprint or not library:
  fingerprint=key
  show_folders()
func load_project(id,reset):
 var path=root.path_join("projects/"+id)
 var d=read_json(path.path_join("scene.json"))
 if not d.has("version") or (current==id and version==d.version):return
 var textures=[]
 for p in d.pages:
  var img=Image.load_from_file(path.path_join(d.version+"/"+p.id+".png"))
  if img==null:return
  img.generate_mipmaps()
  textures.append(ImageTexture.create_from_image(img))
 for o in content.get_children():o.queue_free()
 current=id
 version=d.version
 pages=d.pages
 trace=d.get("trace",[])
 trace_reset()
 heading.text=d.title
 DisplayServer.window_set_title(d.title+"   /   Papertrail")
 overview_title=d.title
 overview_info="  "+d.revision+"    /    Double-click a board to inspect"
 plates=d.get("boards",[])
 if plates.is_empty():overview_info="  "+d.revision+"   /   Red = direct call"
 info.text=overview_info
 for plate in plates:
  var img=Image.load_from_file(path.path_join(d.version+"/"+plate.texture))
  img.generate_mipmaps()
  var boardmat=solid("ffffff")
  boardmat.albedo_texture=ImageTexture.create_from_image(img)
  boardmat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  box(Vector3(plate.x,.023,plate.z),Vector3(plate.w,.034,plate.h),solid("91643d"))
  var surface=PlaneMesh.new()
  surface.size=Vector2(plate.w,plate.h)
  instance(surface,boardmat,Vector3(plate.x,.042,plate.z))
 var anchors={}
 for i in pages.size():
  var p=pages[i]
  box(Vector3(p.x,0.056,p.z),Vector3(p.w,0.026,p.h),paper)
  var mesh=PlaneMesh.new()
  mesh.size=Vector2(p.w,p.h)
  var m=StandardMaterial3D.new()
  m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
  m.albedo_texture=textures[i]
  m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  instance(mesh,m,Vector3(p.x,.07,p.z))
  for key in p.anchors:anchors[key]=Vector3(p.x,p.w*.5,p.z+(p.anchors[key]-.5)*p.h)
 pin_sites.clear()
 for edge in d.calls:
  var a=anchors[edge.source.excerpt+":"+str(int(edge.source.line))]
  var b=anchors[edge.target.excerpt+":"+str(int(edge.target.line))]
  var kind=edge.get("kind","call")
  thread_mat=solid(legend_colors[kind])
  dashed=kind=="shared"
  link(a,b,edge.get("label",""))
 if reset:fit()
 ack()
func ack():
 var state=FileAccess.open(root.path_join("active.json"),FileAccess.WRITE)
 if state:state.store_string(JSON.stringify({"project":current,"version":version,"pages":pages.size(),"nonce":nonce}))
func instance(mesh,m,at):
 var o=MeshInstance3D.new()
 o.mesh=mesh
 o.material_override=m
 content.add_child(o)
 o.position=at
 return o
func box(at,size,m):
 var mesh=BoxMesh.new()
 mesh.size=size
 return instance(mesh,m,at)
func line(a,b,split=false):
 var l=a.distance_to(b)
 if l<.001:return
 if split and dashed:
  var n=maxi(1,ceili(l/.11))
  for j in n:line(a.lerp(b,float(j)/n),a.lerp(b,(j+.62)/n))
  return
 var o=box((a+b)*.5,Vector3(.015,.014,l),thread_mat)
 o.look_at(b)
var pin_sites={}
func pushpin(pt):
 if pin_sites.has(pt):return
 pin_sites[pt]=true
 var plastic=StandardMaterial3D.new()
 plastic.albedo_color=thread_mat.albedo_color.darkened(.22)
 plastic.roughness=.32
 plastic.metallic=.08
 var steel=StandardMaterial3D.new()
 steel.albedo_color=Color("a4b4bf")
 steel.metallic=.58
 steel.roughness=.21
 var shaft=CylinderMesh.new()
 shaft.top_radius=.0046
 shaft.bottom_radius=.003
 shaft.height=.054
 instance(shaft,steel,pt+Vector3.DOWN*.013)
 var profile=[Vector2(.001,-.012),Vector2(.026,-.012),Vector2(.032,-.01),Vector2(.034,-.007),Vector2(.034,-.004),Vector2(.032,-.002),Vector2(.017,.002),Vector2(.014,.006),Vector2(.014,.026),Vector2(.016,.03),Vector2(.024,.033),Vector2(.027,.036),Vector2(.027,.043),Vector2(.025,.046),Vector2(.02,.048),Vector2(.001,.049)]
 var st=SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for j in profile.size()-1:
  for i in 48:
   for idx in [0,1,2,2,1,3]:
    var k=j+(idx>>1)
    var a=TAU*(i+(idx%2))/48.0
    var delta=profile[mini(k+1,profile.size()-1)]-profile[maxi(k-1,0)]
    var radial=Vector3(cos(a),0,sin(a))
    st.set_normal((radial*delta.y-Vector3.UP*delta.x).normalized())
    st.add_vertex(radial*profile[k].x+Vector3.UP*profile[k].y)
 instance(st.commit(),plastic,pt)
 var shade=ShaderMaterial.new()
 var shader=Shader.new()
 shader.code="shader_type spatial; render_mode unshaded, shadows_disabled; void fragment(){vec2 p=UV*2.0-1.0; ALBEDO=vec3(0.06,0.027,0.01); ALPHA=.36*(1.0-smoothstep(.15,1.,length(p)));}"
 shade.shader=shader
 var shadow=PlaneMesh.new()
 shadow.size=Vector2(.114,.09)
 instance(shadow,shade,Vector3(pt.x+.011,.071,pt.z+.002))

func link(a,b,caption):
 var same=abs(a.x-b.x)<.01
 var side=(1 if a.x>=0 else -1) if same else sign(b.x-a.x)
 var start=Vector3(a.x+side*(a.y-.056),.108,a.z)
 var end=Vector3(b.x+(side if same else -side)*(b.y-.056),.108,b.z)
 for pt in [start,end]:
  pushpin(pt)
 var first=start+Vector3.RIGHT*side*.118
 var last=end+Vector3.RIGHT*(side if same else -side)*.118
 line(start,first,true)
 var segment=last-first
 var mid=(first+last)*.5
 if not same and abs(a.x-b.x)>4.4:
  var left=Vector3(first.x,.108,-3.73)
  var right=Vector3(last.x,.108,-3.73)
  line(first,left,true)
  line(left,right,true)
  line(right,last,true)
  segment=right-left
  mid=(left+right)*.5
 else:line(first,last,true)
 line(last,end,true)
 if not dashed:
  var dir=(end-last).normalized()
  for k in [-1,1]:line(end-dir*.038,end-dir*.099+Vector3.BACK*k*.036)
 if caption!="":
  if segment.x<0 or (is_zero_approx(segment.x) and segment.z>0):segment=-segment
  var yaw=atan2(-segment.z,segment.x)
  var tag=Label3D.new()
  tag.name="ThreadLabel"
  tag.text=caption
  tag.font_size=80
  tag.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  tag.outline_size=0
  tag.modulate=Color("192936")
  tag.shaded=false
  var font=ThemeDB.fallback_font
  tag.font=font
  var units=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,80).x
  tag.pixel_size=min(.00089,max(.12,min(.61,segment.length()-.09))/units)
  var width=units*tag.pixel_size+.076
  var height=tag.pixel_size*123+.018
  var slip=box(mid+Vector3.UP*.016,Vector3(width,.009,height),solid("ffefc3"))
  slip.rotation.y=yaw
  var stripe=box(slip.position+slip.basis.z*(height*.5-.005)+Vector3.UP*.005,Vector3(width,.002,.009),thread_mat)
  stripe.rotation.y=yaw
  tag.rotation=Vector3(-PI/2,yaw,0)
  tag.position=mid+Vector3.UP*.023
  content.add_child(tag)
func fit(lean=true):
 trace_reset()
 if not library:
  heading.text=overview_title
  info.text=overview_info
 if lean:angle=.56
 offset=0
 aim=Vector3(0,0,.39 if angle>0 else 0)
 dist=max(11.45,16.75/aspect()+1.57)
func aspect():
 var size=get_viewport().get_visible_rect().size
 return size.x/size.y
func room():
 dist=17.8
 angle=1.15
 offset=-.29
 aim=Vector3(0,1,-1.25)
func focus(i):
 if i<0:fit();return
 var p=pages[i]
 for q in plates:
  if q.id==p.get("environment",""):
   heading.text=q.title+"    /    "+p.title
   info.text="  "+q.host+"    /    "+q.entry
 offset=0
 angle=.24
 aim=Vector3(p.x,0,p.z+.05)
 dist=max(p.h*1.65,p.w*1.52/aspect())
func inspect_board(q):
 offset=0
 angle=.14
 aim=Vector3(q.x,0,q.z)
 dist=max(q.h*1.65,q.w*1.55/aspect())
 if q.id!="@key":
  heading.text=q.title
  info.text="  "+q.host+"    /    "+q.entry
func camera():
 var vp=get_viewport()
 var res=vp.get_visible_rect().size
 var scale_factor=clampf(sqrt(8500000.0/(res.x*res.y)),1.0,2.0) if angle==0.0 else 1.0
 if not is_equal_approx(vp.scaling_3d_scale,scale_factor):vp.scaling_3d_scale=scale_factor
 cam.position=aim+Vector3(sin(offset)*sin(angle),cos(angle),cos(offset)*sin(angle))*dist
 cam.rotation=Vector3(angle-PI/2,offset,0)
 zoom_label.text=str(roundi(1145/dist))+"%"
func hit(pt):
 return plane.intersects_ray(cam.project_ray_origin(pt),cam.project_ray_normal(pt))
func zoom(f,pt):
 var before=hit(pt)
 dist=clamp(dist*f,.45,20)
 camera()
 var after=hit(pt)
 if before!=null and after!=null:aim+=before-after
 camera()
func _unhandled_input(e):
 if library:
  if e is InputEventMouseMotion:
   var id=under_mouse(e.position)
   Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if id!="" else Input.CURSOR_ARROW)
   for a in actions:a.node.position.y=.108 if a.id==id else .04
  if e is InputEventMouseButton and e.button_index==1:
   if e.pressed:
    press_point=e.position
    pressed_id=under_mouse(e.position)
   elif pressed_id!="" and pressed_id==under_mouse(e.position) and press_point.distance_to(e.position)<6:
    drag=false
    pick_action(pressed_id)
    return
 if e is InputEventMouseButton:
  if e.button_index in [1,2,3]:
   drag=e.pressed
   if e.double_click and e.pressed:
    var p=hit(e.position)
    if p!=null:
     for i in pages.size():
      var q=pages[i]
      if abs(p.x-q.x)<q.w*.5 and abs(p.z-q.z)<q.h*.5:focus(i);camera();return
     if not library:
      for q in plates:
       if abs(p.x-q.x)<q.w*.5 and abs(p.z-q.z)<q.h*.5:inspect_board(q);break
  elif e.pressed and e.button_index in [4,5]:zoom(pow(.84,e.factor if e.button_index==4 else -e.factor),e.position)
 if e is InputEventMouseMotion and drag and e.button_mask!=0:
  var a=hit(e.position-e.relative)
  var b=hit(e.position)
  if a!=null and b!=null:aim+=a-b
 if e is InputEventKey and e.pressed:
  if e.keycode==KEY_F:fit()
  if e.keycode==KEY_ESCAPE and not library:show_folders()
  if library and not e.echo:
   if e.keycode==KEY_LEFT:cycle(-1)
   if e.keycode==KEY_RIGHT:cycle(1)
  if e.keycode==KEY_TAB and pages.size()>0:
   focus(tab_index%pages.size())
   tab_index+=1
 camera()
func _process(delta):
 timer+=delta
 if timer>.6:
  timer=0
  poll()
 aim.x=clamp(aim.x,-6,6)
 aim.z=clamp(aim.z,-4,4)
 camera()
func _exit_tree():
 if FileAccess.file_exists(root.path_join("alive")):DirAccess.remove_absolute(root.path_join("alive"))
