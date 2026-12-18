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
var cover_cache={}
var fingerprint=""
var press_point=Vector2.ZERO
var pressed_id=""
var heading=Label.new()
var help=Label.new()
var back
var actions=[]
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
var github
var feed=preload("res://pulls.gd").new()
var mode="All"
var filters=HBoxContainer.new()
var entries=[]
var piles=[]
var hover=-1
var status=""
var login_seen=""
var rotations={}
var mapping={}

var tabs={}
func spacer(row):
 var space=Control.new()
 space.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 row.add_child(space)

func chrome_button(bt,active=false):
 bt.add_theme_font_size_override("font_size",14)
 bt.add_theme_color_override("font_color",Color("172d2c" if active else "e3e5dc"))
 bt.add_theme_color_override("font_hover_color",Color("172d2c" if active else "ffffff"))
 bt.add_theme_stylebox_override("normal",style("efdbaf" if active else "00000000",6))
 bt.add_theme_stylebox_override("hover",style("f8eaca" if active else "32484a",6))
 bt.add_theme_stylebox_override("pressed",style("436562",6))
 bt.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND

var repo_button:Button
var repo_panel=PopupPanel.new()
var repo_search=LineEdit.new()
var repo_list=ItemList.new()
var selected_repo=""
var preferences=ConfigFile.new()
var default_repo=""
var inventory=[]
var local_repos={}

func setup_picker():
 var path=root.path_join("default-repo.txt")
 if FileAccess.file_exists(path):default_repo=FileAccess.get_file_as_string(path).strip_edges()
 preferences.load("user://repositories.cfg")
 restore_repo()
 repo_button=button(filters,"Repository",open_picker)
 repo_button.custom_minimum_size.x=168
 repo_button.clip_text=true
 repo_button.add_theme_stylebox_override("normal",style("284340",6))
 add_child(repo_panel)
 repo_panel.add_theme_stylebox_override("panel",style("12232b",12))
 var box_ui=VBoxContainer.new()
 box_ui.add_theme_constant_override("separation",10)
 var padding=MarginContainer.new()
 for side in ["top","bottom","left","right"]:padding.add_theme_constant_override("margin_"+side,20)
 repo_panel.add_child(padding)
 padding.add_child(box_ui)
 var title=Label.new()
 title.text="Choose repository"
 title.add_theme_font_size_override("font_size",22)
 box_ui.add_child(title)
 repo_search.placeholder_text="Find an owner or repository"
 repo_search.clear_button_enabled=true
 repo_search.text_changed.connect(fill_picker)
 box_ui.add_child(repo_search)
 repo_list.custom_minimum_size=Vector2(455,285)
 repo_list.add_theme_constant_override("v_separation",13)
 repo_list.add_theme_stylebox_override("panel",style("1a3037",8))
 repo_list.add_theme_font_size_override("font_size",15)
 repo_search.add_theme_stylebox_override("normal",style("284047",6))
 repo_search.add_theme_stylebox_override("focus",style("284047",6))
 repo_search.add_theme_font_size_override("font_size",15)
 repo_list.item_selected.connect(choose_repo)
 repo_list.item_activated.connect(choose_repo)
 box_ui.add_child(repo_list)
 var hint=Label.new()
 hint.text="Counts include your open PRs and review requests."
 hint.add_theme_font_size_override("font_size",14)
 box_ui.add_child(hint)

func restore_repo():
 selected_repo=preferences.get_value("selection",login_seen if login_seen!="" else "local",default_repo)

func open_picker():
 repo_search.clear()
 fill_picker("")
 repo_panel.popup_centered()
 repo_search.grab_focus()

func fill_picker(term):
 var counts={}
 for r in inventory:
  var name=r.repository.nameWithOwner
  counts[name]=counts.get(name,0)+1
 for name in local_repos:
  if not counts.has(name):counts[name]=0
 for name in [default_repo,selected_repo]:
  if name!="" and not counts.has(name):counts[name]=0
 var names=counts.keys()
 names.sort()
 names.push_front("")
 repo_list.clear()
 for name in names:
  var title="All repositories" if name=="" else name
  if term!="" and not title.to_lower().contains(term.to_lower()):continue
  var amount=inventory.size() if name=="" else counts[name]
  var idx=repo_list.add_item(("✓  " if name==selected_repo else "     ")+title+"    ·    "+str(amount))
  repo_list.set_item_metadata(idx,name)
  if selected_repo==name:repo_list.set_item_custom_fg_color(idx,Color("81decb"))

func choose_repo(idx):
 if idx<0 or idx>=repo_list.item_count:return
 selected_repo=repo_list.get_item_metadata(idx)
 preferences.set_value("selection",login_seen if login_seen!="" else "local",selected_repo)
 preferences.save("user://repositories.cfg")
 repo_panel.hide()
 rotations.clear()
 save_view()
 apply_selection()

func apply_selection(background=false):
 var previous=entries
 entries=[]
 var selected_stacks={}
 for r in inventory:
  if r.get("context_only",false):continue
  if selected_repo!="" and selected_repo!=r.repository.nameWithOwner:continue
  if mode=="Reviews" and not r.requested:continue
  if mode=="My PRs" and (r.author==null or r.author.login!=login_seen):continue
  entries.append(r)
  if r.has("stack_id"):selected_stacks[r.stack_id]=true
 if not selected_stacks.is_empty():
  for r in inventory:
   if selected_stacks.has(r.get("stack_id")) and not entries.has(r):entries.append(r)
 if library and (not background or (mode!="Local" and previous!=entries)):
  var view=[dist,aim,angle,offset]
  var previous_cards={}
  var returning=[]
  var next={}
  if background:
   for row in entries:next[row.url]=true
   for pile in piles:
    for card in pile.cards:
     var url=card.get_meta("url")
     previous_cards[url]=card.global_transform
     if not next.has(url):
      card.reparent(archive,true)
      returning.append(card)
  show_folders()
  if background:
   dist=view[0]
   aim=view[1]
   angle=view[2]
   offset=view[3]
   camera()
   move_files(previous_cards,returning)
 if repo_panel.visible:fill_picker(repo_search.text)

const REFRESH_MS=30000
var next_refresh=0
var refresh_button:Button
var have_results=false

func refresh_feed():
 if github.account=="" or feed.active!=0 or feed.pending:return
 next_refresh=Time.get_ticks_msec()+REFRESH_MS
 refresh_button.disabled=true
 feed.fetch(github,"All")

# A public-only session must never restore a private CLI snapshot.
func cache_path():
 var scope="public" if github.session_token!="" else "full"
 return "user://desk-"+(login_seen+scope).sha256_text()+".json"

func save_view():
 if login_seen=="":return
 preferences.set_value(login_seen,"mode",mode)
 preferences.set_value(login_seen,"authors",by_author)
 preferences.set_value(login_seen,"tops",rotations.duplicate())
 preferences.save("user://repositories.cfg")

func save_inventory():
 if login_seen=="":return
 var path=cache_path()
 var f=FileAccess.open(path+".tmp",FileAccess.WRITE)
 if f==null:return
 f.store_string(JSON.stringify(inventory))
 f.flush()
 var ok=f.get_error()==OK
 f.close()
 if not ok or DirAccess.rename_absolute(path+".tmp",path)!=OK:
  push_warning("Could not save the pull request list")

func restore_inventory():
 if login_seen=="":return
 mode=preferences.get_value(login_seen,"mode","All")
 by_author=preferences.get_value(login_seen,"authors",false)
 rotations=preferences.get_value(login_seen,"tops",{}).duplicate()
 if not FileAccess.file_exists(cache_path()):return
 var rows=JSON.parse_string(FileAccess.get_file_as_string(cache_path()))
 if not rows is Array:return
 for row in rows:
  if not row is Dictionary or not row.get("url","").begins_with("https://github.com/") or not row.has_all(["repository","createdAt","updatedAt","title","number","requested","author","isDraft"]):return
 inventory=rows
 inventory.sort_custom(func(a,b):return a.createdAt>b.createdAt)
 have_results=true

func reset_feed():
 inventory=[]
 entries=[]
 rotations.clear()
 have_results=false
 by_author=false
 restore_inventory()
 status="Loading…" if mode!="Local" else ""
 next_refresh=Time.get_ticks_msec()+REFRESH_MS
 refresh_button.disabled=github.account!=""
 feed.fetch(github,"All")
 apply_selection()

func select_view(value):
 mode=value
 rotations.clear()
 save_view()
 apply_selection()

func fetched(items,error):
 archive.startup_audio=false
 refresh_button.disabled=false
 refresh_button.text="↻" if error=="" else "Retry"
 if error!="":
  status="GitHub unavailable. Retrying automatically."
  if library and mode!="Local":info.text=status
  return
 var background=have_results
 have_results=true
 status=""
 inventory=items
 inventory.sort_custom(func(a,b):return a.createdAt>b.createdAt)
 save_inventory()
 apply_selection(background)
 if not background and library and mode!="Local":move_files({},[])
 if library and mode!="Local" and background:
  info.text="  Newest first   /   "+str(entries.size())+" open PRs" if not entries.is_empty() else "  No open PRs visible."

func group_rows(rows):
 if by_author and mode!="Local" and github.account!="":
  var authors={}
  for r in rows:
   var name=r.author.login if r.author!=null else "deleted"
   if not authors.has(name):authors[name]=[]
   authors[name].append(r)
  return authors.values()
 var heads={}
 for r in rows:
  if r.get("headRepository")!=null:
   var key=r.headRepository.nameWithOwner+":"+r.headRefName
   heads[key]=r.url if not heads.has(key) else ""
 var parent={}
 for r in rows:
  if r.has("baseRefName"):
   var id=heads.get(r.repository.nameWithOwner+":"+r.baseRefName,"")
   if id!="":parent[r.url]=id
 var groups={}
 for r in rows:
  var k=r.get("stack_id",r.get("group",r.url))
  var seen=[]
  while parent.has(k) and not k in seen:
   seen.append(k)
   k=parent[k]
  if not groups.has(k):groups[k]=[]
  groups[k].append(r)
 for group in groups.values():
  if group[0].has("stack_id"):
   group.sort_custom(func(a,b):return a.position < b.position)
 return groups.values()

func caption(node,txt,x,z,size_px,ink,width_px,lines=1,hand=false):
 var label=Label3D.new()
 label.text=txt
 # Keep lettering just above the cover (.037) and below the next folder (.044).
 label.position=Vector3(x,.040,z)
 label.rotation.x=-PI/2
 label.font_size=size_px
 label.pixel_size=.00085
 label.modulate=Color(ink)
 label.outline_size=0
 label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 label.width=width_px
 label.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 label.line_spacing=0
 if hand:
  label.font=handwriting
  label.rotation.y=.025
 var font=handwriting if hand else ThemeDB.fallback_font
 var t=txt
 while t.length()>1 and font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_CENTER,width_px,size_px).y>font.get_height(size_px)*lines+2:
  t=t.left(-1)
  label.text=t+"…"
 node.add_child(label)

var stamp_cache={}
func stamp_texture(word):
 if stamp_cache.has(word):return stamp_cache[word]
 var surface=SubViewport.new()
 surface.size=Vector2i(640,190)
 surface.transparent_bg=true
 surface.disable_3d=true
 surface.render_target_update_mode=SubViewport.UPDATE_ONCE
 add_child(surface)
 var print_layer=Control.new()
 surface.add_child(print_layer)
 var typeface=SystemFont.new()
 typeface.font_names=["Bahnschrift","Arial"]
 typeface.font_weight=900
 print_layer.draw.connect(func():
  print_layer.draw_rect(Rect2(12,12,616,166),Color.WHITE,false,9,true)
  print_layer.draw_rect(Rect2(24,24,592,142),Color.WHITE,false,3,true)
  var size=106
  while typeface.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>551:size-=2
  var baseline=95+(typeface.get_ascent(size)-typeface.get_descent(size))*.5
  print_layer.draw_string(typeface,Vector2(30,baseline),word,HORIZONTAL_ALIGNMENT_CENTER,580,size)
 )
 var ink=ShaderMaterial.new()
 var shader=Shader.new()
 shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D imprint : filter_linear;
uniform vec3 pigment : source_color;
float grit(vec2 p) {
 return fract(sin(dot(p, vec2(41.37, 83.19))) * 13817.13);
}
void fragment(){
 vec2 xy=UV*vec2(640.,190.);
 float wear=grit(floor(xy/3.));
 float pressure=grit(floor(xy/13.));
 float alpha=texture(imprint, UV+vec2(wear-.5,pressure-.5)*.003).a;
 ALBEDO=pigment;
 ALPHA=alpha*(.78+.22*pressure)*(wear<.12 ? .22 : 1.);
}"""
 ink.shader=shader
 ink.set_shader_parameter("imprint",surface.get_texture())
 stamp_cache[word]=ink
 return ink

func stamp(obj,ci,seed_id):
 var word={"116447":"CI PASSED","ba352d":"CI FAILED","96520d":"PENDING","626971":"NO CI"}[ci[1]]
 var mat=stamp_texture(word)
 mat.set_shader_parameter("pigment",Color({"116447":"005637","ba352d":"991b14","96520d":"814009","626971":"414340"}[ci[1]]))
 var face=PlaneMesh.new()
 face.size=Vector2(.382,.128)
 var print_node=instance(face,mat,Vector3(.072,.042,-.518))
 print_node.reparent(obj,false)
 print_node.rotation.y=.065+.009*(seed_id%8)

func archive_tab(obj,r):
 var strip=Node3D.new()
 obj.add_child(strip)
 strip.position=Vector3(-.21,.021,-.731)
 strip.rotation.y=.017-.006*(int(r.number)%7)
 part(strip,Vector3(.004,0,.005),Vector3(.506,.003,.132),solid("9a8159"))
 part(strip,Vector3(0,.003,0),Vector3(.502,.003,.131),solid("f7ebc8"))
 part(strip,Vector3(.216,.006,-.003),Vector3(.027,.001,.12),solid("e7cc90")).rotation.y=-.09
 caption(strip,"#"+str(int(r.number)),.037,0,78,"23303a",364,1,true)
 strip.get_child(-1).position.y=.008
 if r.author!=null:portrait(strip,r.author.avatarUrl)

var portraits={}
func portrait(obj,url):
 if not url.begins_with("https://avatars.githubusercontent.com/"):return
 if not portraits.has(url):
  var blank=Image.create(1,1,false,Image.FORMAT_RGBA8)
  blank.fill(Color.TRANSPARENT)
  var tex=ImageTexture.create_from_image(blank)
  portraits[url]=tex
  var request=HTTPRequest.new()
  request.timeout=10
  request.max_redirects=0
  request.body_size_limit=2000000
  add_child(request)
  request.request_completed.connect(func(result,code,_headers,data):
   request.queue_free()
   if result!=HTTPRequest.RESULT_SUCCESS or code!=200:return
   var img=Image.new()
   if data.size()>2 and data[0]==255:img.load_jpg_from_buffer(data)
   else:img.load_png_from_buffer(data)
   if not img.is_empty():
    img.convert(Image.FORMAT_RGBA8)
    img.resize(96,96,Image.INTERPOLATE_LANCZOS)
    for y in 96:
     for x in 96:
      var dist_px=Vector2(x-47.5,y-47.5).length()
      if dist_px>47:img.set_pixel(x,y,Color.TRANSPARENT)
      elif dist_px>41:img.set_pixel(x,y,Color("fff8e4"))
      else:
       var dye=img.get_pixel(x,y)
       img.set_pixel(x,y,dye.lerp(Color("dec593"),.16))
    img.generate_mipmaps()
    tex.set_image(img)
  )
  if request.request(url)!=OK:request.queue_free()
 var m=solid("ffffff")
 m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 m.albedo_texture=portraits[url]
 m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 var face=PlaneMesh.new()
 face.size=Vector2(.112,.112)
 var pic=instance(face,m,Vector3(-.18,.011,0))
 pic.reparent(obj,false)
 pic.rotation.y=.11

func health(r):
 var ci=null
 if r.has("commits") and not r.commits.nodes.is_empty():ci=r.commits.nodes[0].commit.statusCheckRollup
 var errors=[]
 if ci==null:return ["NO CI","626971","No checks reported"]
 for check_run in ci.contexts.nodes:
  if check_run==null:continue
  if check_run.get("conclusion",check_run.get("state","")) in ["FAILURE","ERROR","TIMED_OUT","CANCELLED","ACTION_REQUIRED","STARTUP_FAILURE","STALE"]:
   errors.append(check_run.get("name",check_run.get("context","Check")))
 var more="  ·  More on GitHub" if ci.contexts.pageInfo.hasNextPage else ""
 if not errors.is_empty():return [errors[0]+(" +"+str(errors.size()-1) if errors.size()>1 else ""),"ba352d","Failed: "+", ".join(errors)+more]
 if ci.state in ["ERROR","FAILURE"]:return ["CI FAILED","ba352d","See GitHub checks"+more]
 if ci.state=="SUCCESS":return ["CI PASSED","116447","Checks passed"]
 return ["PENDING","96520d","Checks pending"+more]

var handwriting=SystemFont.new()
var kraft=[preload("res://kraft0.jpg"),preload("res://kraft1.jpg"),preload("res://kraft2.jpg"),preload("res://kraft3.jpg")]
const Clip=preload("res://github_clip.gd")
var pin_tip=Label.new()
var flow=preload("res://desk_flow.gd").new()
var reader=preload("res://folder_reader.gd").new()
var agent_panel=preload("res://agent_panel.gd").new()
func folder_card(pile,r):
 var obj=Node3D.new()
 obj.set_meta("url",r.url)
 pile.node.add_child(obj)
 var color_index=int(r.url.hash()%4)
 var stock=solid(["cda471","a8b699","dcbb86","bd9871"][color_index])
 part(obj,Vector3(0,0,0),Vector3(1,.009,1.31),stock)
 part(obj,Vector3(-.21,.01,-.71),Vector3(.55,.015,.21),stock)
 for j in 3:
  var leaf=part(obj,Vector3(.026,.00565+j*.00185,-.013),Vector3(.971,.00165,1.27),solid(["d6c6a9","f7f1dc","e5d8bd"][j]))
  leaf.rotation.y=.009*(j-1)
 var first_front=obj.get_child_count()
 part(obj,Vector3(0,.032,0),Vector3(1,.008,1.284),stock)
 var mesh=PlaneMesh.new()
 mesh.size=Vector2(1,1.284)
 var m=solid("ffffff")
 m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 if not r.has("number"):
  var dir=root.path_join("projects/"+mapping[r.url])
  var d=read_json(dir.path_join("scene.json"))
  var path=dir.path_join(d.version+"/cover.jpg")
  if not cover_cache.has(path):
   var img=Image.load_from_file(path)
   img.generate_mipmaps()
   cover_cache[path]=ImageTexture.create_from_image(img)
  m.albedo_texture=cover_cache[path]
 else:
  var texkey="kraft"+str(color_index)
  if not cover_cache.has(texkey):
   var image=kraft[color_index].get_image()
   if image.is_compressed():image.decompress()
   image.generate_mipmaps()
   cover_cache[texkey]=ImageTexture.create_from_image(image)
  m.albedo_texture=cover_cache[texkey]
  var ci=health(r)
  var who=r.author.login if r.author!=null else "deleted"
  var tag="REVIEW" if r.get("requested",false) else ("DRAFT" if r.isDraft else "OPEN")
  stamp(obj,ci,int(r.number))
  archive_tab(obj,r)
  obj.get_child(-1).name="FileTab"
  caption(obj,tag,-.302,-.518,59,"332719",367,1,true)
  if ci[1]=="ba352d":
   caption(obj,ci[0] if ci[0]!="CI FAILED" else "See GitHub checks",.02,-.37,53,"791e15",940,1,true)
  else:
   caption(obj,r.repository.nameWithOwner,.02,-.373,55,"382c1b",960)
  caption(obj,r.title,.017,-.052,75,"192329",878,4,true)
  caption(obj,"@"+who,0,.274,64,"192b30",919)
  caption(obj,"Created "+r.createdAt.left(10),-.118,.356,50,"332719",694)
  caption(obj,"Updated "+r.updatedAt.left(10),-.118,.428,50,"332719",694)
  if mapping.has(r.url):caption(obj,"ON DESK",-.24,.536,49,"164332",434)
 var github_url=r.get("pull_url",r.url)
 if github_url.begins_with("https://github.com/"):
  obj.set_meta("github_url",github_url)
  Clip.attach(obj)
 var cover=instance(mesh,m,Vector3(0,.037,0))
 cover.reparent(obj,false)
 if r.has("number"):
  var front=obj.get_children().slice(first_front)
  var spine=Node3D.new()
  spine.name="Spine"
  obj.add_child(spine)
  spine.position=Vector3(-.5,.032,0)
  for piece in front:
   if piece.name!="FileTab":piece.reparent(spine,true)
 return obj

var by_author=false
var sort_button
var archive
var arrangement:Tween
var in_transit=[]

func fly_pile(t:float,node:Node3D,src:Transform3D,dst:Transform3D):
 var lift=src.origin+Vector3(0,1.35,0)
 var glide=dst.origin.lerp(src.origin,.22)
 glide.y=2.05
 glide.z=maxf(glide.z,.38)
 var pose=src.interpolate_with(dst,1.-pow(1.-t,2.))
 pose.origin=src.origin.bezier_interpolate(lift,glide,dst.origin,t)
 node.global_transform=pose

func finish_returns():
 archive.filing=false
 for card in in_transit:
  card.hide()
  card.queue_free()
 in_transit.clear()

func move_files(previous,returning):
 in_transit=returning
 archive.filing=not returning.is_empty()
 var wait_for_drawer=archive.OPEN_TIME-archive.elapsed
 arrangement=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 var slot=Transform3D(Basis(Vector3.RIGHT,1.43).scaled(Vector3.ONE*.95),archive.open_slot())
 for i in returning.size():
  var card=returning[i]
  var delay=wait_for_drawer+.24*i/returning.size()
  arrangement.tween_method(fly_pile.bind(card,slot,card.global_transform),1.,0.,.92).set_delay(delay)
  arrangement.tween_callback(card.hide).set_delay(delay+.92)
 for i in piles.size():
  var pile=piles[i]
  var delay=wait_for_drawer+.36*i/piles.size()
  var moving=false
  for card in pile.cards:
   var url=card.get_meta("url")
   var dst=card.global_transform
   if previous.has(url):
    var src=previous[url]
    if not dst.is_equal_approx(src):
     moving=true
     card.global_transform=src
     arrangement.tween_property(card,"global_transform",dst,.56).set_delay(.23 if returning.size() else .0)
   else:
    moving=true
    card.hide()
    archive.filing=true
    card.global_transform=slot
    arrangement.tween_callback(card.show).set_delay(delay)
    arrangement.tween_method(fly_pile.bind(card,slot,dst),0.,1.,.98).set_delay(delay)
  if moving:
   pile.count.hide()
   arrangement.tween_callback(pile.count.show).set_delay(delay+.98)
 arrangement.chain().tween_callback(finish_returns)

func sort_piles():
 if arrangement:arrangement.kill()
 var old={}
 for p in piles:
  for obj in p.cards:old[obj.get_meta("url")]=obj.global_transform
 by_author=not by_author
 rotations.clear()
 save_view()
 var view=[dist,aim,angle,offset]
 show_folders()
 dist=view[0]
 aim=view[1]
 angle=view[2]
 offset=view[3]
 arrangement=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 for i in piles.size():
  var p=piles[i]
  for j in p.cards.size():
   var obj=p.cards[j]
   var dst=obj.global_transform
   var src=old.get(obj.get_meta("url"),Transform3D(dst.basis,Vector3(4.9,.45,0)))
   obj.global_transform=src
   var mid=src.interpolate_with(dst,.5)
   mid.origin.y+=.32+i*.036
   var delay=i*.025+j*.016
   arrangement.tween_property(obj,"global_transform",mid,.24).set_delay(delay)
   arrangement.tween_property(obj,"global_transform",dst,.29).from(mid).set_delay(delay+.24)

func place(p,i):
 var depth=mini(i,5)
 return Vector3(.047*depth,.03+(p.drawn-i)*p.step,-.037*depth)

func settle_pile(p):
 if p.motion:p.motion.kill()
 for i in p.cards.size():
  p.cards[i].position=place(p,i)
  p.cards[i].rotation.y=-.018+i*.009
 p.count.text=("%d / %d"%[p.index+1,p.rows.size()]) if p.rows.size()>1 else ""
 p.count.position=Vector3(.28,place(p,0).y+.068,.532)
 p.count.visible=true

func draw_pile(p):
 for card in p.cards:
  card.hide()
  card.queue_free()
 p.cards=[]
 for i in p.drawn:p.cards.append(folder_card(p,p.rows[(p.index+i)%p.rows.size()]))
 settle_pile(p)

func cycle(direction):
 pin_tip.hide()
 if arrangement and arrangement.is_running():
  arrangement.custom_step(2.0)
 if hover<0 or hover>=piles.size():return
 var p=piles[hover]
 if p.rows.size()<2:return
 settle_pile(p)
 var forward=direction>0
 p.index=posmod(p.index+direction,p.rows.size())
 for r in p.rows:rotations.erase(r.url)
 if p.index!=0:rotations[p.rows[p.index].url]=true
 save_view()
 if p.drawn<p.rows.size():
  var old=p.cards.pop_front() if forward else p.cards.pop_back()
  old.hide()
  old.queue_free()
  if forward:p.cards.append(folder_card(p,p.rows[(p.index+p.drawn-1)%p.rows.size()]))
  else:p.cards.push_front(folder_card(p,p.rows[p.index]))
 elif forward:p.cards.push_back(p.cards.pop_front())
 else:p.cards.push_front(p.cards.pop_back())
 var last=p.drawn-1 if forward else 0
 var node=p.cards[last]
 node.position=place(p,0 if forward else p.drawn-1)
 var out=Vector3(.09*direction,node.position.y+.04,-1.37)
 var dest=place(p,last)
 var outer=Vector3(out.x,dest.y+.01,out.z)
 var tw=create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 p.motion=tw
 p.count.hide()
 tw.tween_property(node,"position",out,.17)
 tw.tween_property(node,"rotation:y",direction*.08,.17)
 tw.tween_property(node,"position",outer,.09).set_delay(.17).from(out)
 tw.tween_property(node,"position",dest,.17).set_delay(.26).from(outer)
 tw.tween_property(node,"rotation:y",-.018+last*.009,.17).set_delay(.26)
 for i in p.cards.size():
  if i!=last:tw.tween_property(p.cards[i],"position",place(p,i),.10).set_delay(.16)
 tw.finished.connect(func():p.motion=null;settle_pile(p))
func pick_action(id):
 if agent_panel.job!="" and (id.begins_with("https://") or id.begins_with("local:")):
  agent_panel.show()
  return
 if id=="@previous":cycle(-1)
 elif id=="@next":cycle(1)
 elif id.begins_with("local:"):enter_folder(id.trim_prefix("local:"))

 elif id.begins_with("@clip:https://github.com/"):
  pin_tip.hide()
  OS.shell_open(id.trim_prefix("@clip:"))
 elif id.begins_with("https://github.com/"):
  for pile in piles:
   if pile.rows[pile.index].url==id:
    reader.open(pile)
    return

func clear_layout():
 if reader.card:reader.clear()
 finish_returns()
 pin_tip.hide()
 if arrangement:arrangement.kill()
 for p in piles:
  if p.motion:p.motion.kill()
 piles.clear()
 hover=-1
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
 trace_btn.text="Follow flow"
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
 flow.reset(flow.State.OVERVIEW)
 trace=[]
 trace_reset()
 clear_layout()
 library=true
 if not agent_panel.visible or not current.is_empty():agent_panel.context("")
 agent_panel.launch.hide()
 agent_panel.config.summary.show()
 help.hide()
 current=""
 version=""
 pages=[]
 filters.show()
 heading.hide()
 back.hide()
 mapping={}
 repo_button.text=("All repos" if selected_repo=="" else selected_repo.get_slice("/",1))+"  ▾"
 repo_button.tooltip_text=selected_repo
 local_repos={}
 var local_rows=[]
 for id in projects:
  var d=read_json(root.path_join("projects/"+id+"/scene.json"))
  var url=d.get("pull_url","local:"+id)
  if url.begins_with("https://github.com/"):
   var name=url.trim_prefix("https://github.com/").split("/pull/")[0]
   local_repos[name]=true
   if selected_repo!="" and selected_repo!=name:continue
  elif selected_repo!="":continue
  if not mapping.has(url) or id.begins_with("pr-"):mapping[url]=id
  mapping["local:"+id]=id
  local_rows.append({"url":"local:"+id,"pull_url":url,"title":d.title,"group":d.get("stack_id",url)})
 for obj in content.get_children():obj.queue_free()
 var local_view=mode=="Local" or github.account==""
 var searching=mode!="Local" and (github.state=="checking" or (not local_view and not have_results and status=="Loading…"))
 archive.visible=not local_view or searching
 var rows=[] if searching else (local_rows if local_view else entries)
 for name in tabs:
  var active_tab=name==("Local" if local_view else mode)
  chrome_button(tabs[name],active_tab)
  tabs[name].text=name+("  "+str(rows.size()) if active_tab else "")
 var view_status=status
 if not local_view and rows.is_empty() and status=="":
  view_status="No open PRs visible. Browser sign-in only covers public repositories." if github.session_token!="" else "No open pull requests here."
 sort_button.visible=not local_view
 sort_button.text="Newest" if by_author else "By author"
 var groups=group_rows(rows)
 var overflow=groups.size()>12
 if overflow:
  var extra=[]
  for group in groups.slice(12):extra.append_array(group)
  extra.sort_custom(func(a,b):return a.get("createdAt","")>b.get("createdAt",""))
  groups.resize(12)
  groups.append(extra)
 heading.text=("Local" if local_view else mode)+"  ·  "+str(rows.size())
 info.text="  "+("Local projects" if local_view else (view_status if view_status!="" else "Newest first   /   "+str(rows.size())+" open PRs"+("   /   Public access only" if github.session_token!="" else "")))
 if have_results and not local_view and status.begins_with("Loading"):info.text="  Showing saved pull requests while GitHub refreshes"
 if searching:info.text="  Looking for pull requests…"
 help.text="" if searching else "Click to open    /    Scroll to zoom"
 DisplayServer.window_set_title("Project folders   /   Papertrail")
 var cols=mini(groups.size(),4)
 var num_rows=ceili(mini(groups.size(),12)/4.0)
 for i in groups.size():
  var items=groups[i]
  var key=items[0].url
  var first=0
  for j in items.size():
   if rotations.has(items[j].url):
    first=j
    break
  var node=Node3D.new()
  content.add_child(node)
  var extra=i==12
  var x=4.88 if extra else (i%4-(cols-1)*.5)*(2.40 if overflow else 2.74)-(.99 if overflow else 0.0)
  var z=.42 if extra else (floori(i/4.0)-(num_rows-1)*.5)*2.29
  node.position=Vector3(x,.045,z)
  node.scale=Vector3.ONE*(1.31 if overflow else 1.42)
  node.rotation.y=sin(i*4.3)*.075
  var drawn=mini(16,items.size())
  var p={"node":node,"cards":[],"rows":items,"drawn":drawn,"key":key,"index":first,"motion":null,"step":(.055 if drawn<7 else .044) if not extra else minf(.09,.95/drawn),"extra":extra}
  piles.append(p)
  caption(node,"",.28,.535,62,"28231b",405)
  p.count=node.get_child(0)
  draw_pile(p)
  if extra:caption(node,"+"+str(items.size())+" MORE",0,.95,81,"ffe4ac",1500)
 make_notes()
 for a in actions:a.node.hide()
 fit()
 camera()

func over_clip(card,pt):
 var clip=card.get_node_or_null("Spine/GitHubClip")
 if not clip or not clip.is_visible_in_tree() or cam.is_position_behind(clip.global_position):return false
 var center=cam.unproject_position(clip.global_position)
 var edge=cam.unproject_position(clip.global_position+cam.global_basis.x*Clip.RADIUS*card.global_basis.x.length())
 return pt.distance_to(center)<=maxf(10,center.distance_to(edge))

func under_mouse(pt):
 if not in_transit.is_empty():return ""
 pin_tip.hide()
 for pile in piles:
  var card=pile.cards[0]
  if over_clip(card,pt):
   if hover!=piles.find(pile):
    hover=-1
    for arrow in actions:arrow.node.hide()
   pin_tip.show()
   pin_tip.position=(pt+Vector2(14,17)).min(get_viewport().get_visible_rect().size-pin_tip.size-Vector2(5,5))
   return "@clip:"+card.get_meta("github_url")
 var ray=cam.project_ray_normal(pt)
 var origin=cam.project_ray_origin(pt)
 for a in actions:
  if a.node.visible:
   var pt3=Plane(Vector3.UP,a.node.position.y+.02).intersects_ray(origin,ray)
   if pt3!=null:
    var local=a.node.to_local(pt3)
    if abs(local.x)<1.36 and abs(local.z)<.92:return a.id
 for i in piles.size():
  var p=piles[i]
  var v=Plane(Vector3.UP,p.node.position.y+(place(p,0).y+.06)*p.node.scale.y).intersects_ray(origin,ray)
  if v==null:continue
  var q=p.node.to_local(v)
  if abs(q.x)<.58 and q.z>-.825 and q.z<.68:
   hover=i
   for j in actions.size():
    var note=actions[j].node
    note.visible=p.rows.size()>1
    note.scale=Vector3.ONE*.215
    note.position=p.node.to_global(Vector3((-.704 if j==0 else .704),place(p,0).y+.12,-.04))
   return p.rows[p.index].url
 hover=-1
 for a in actions:a.node.hide()
 return ""
func close_folder():
 if flow.active():
  agent_panel.hide()
  show_folders()
 elif reader.card:reader.close()
 else:show_folders()

func enter_folder(id,prepared=null):
 if not id in projects:return
 flow.reset(flow.State.MAP)
 clear_layout()
 archive.hide()
 library=false
 var pr_url=read_json(root.path_join("projects/"+id+"/scene.json")).get("pull_url","")
 agent_panel.config.summary.visible=pr_url.begins_with("https://github.com/")
 help.visible=not agent_panel.config.summary.visible
 filters.hide()
 heading.show()
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 back.show()
 help.text="Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
 load_project(id,true,prepared)
 agent_panel.context(pr_url)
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
 var room_model=load("res://room.glb").instantiate()
 add_child(room_model)
 # Keep the window clear of the archive even in the overhead perspective.
 for part_mesh in room_model.find_children("*","MeshInstance3D",true,false):
  if part_mesh.name in ["Side_001","Window_001"] or (part_mesh.name.begins_with("Slats") and part_mesh.global_position.x>9.):
   part_mesh.global_position.x+=3.8
 add_child(content)
 archive=preload("res://archive.gd").new()
 add_child(archive)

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
 pin_tip.text="Open on GitHub"
 pin_tip.mouse_filter=Control.MOUSE_FILTER_IGNORE
 pin_tip.add_theme_stylebox_override("normal",style("12232b",6))
 pin_tip.add_theme_font_size_override("font_size",14)
 pin_tip.z_index=20
 layer.add_child(pin_tip)
 pin_tip.hide()
 for row in [bar,bottom]:
  var panel=PanelContainer.new()
  layer.add_child(panel)
  panel.add_theme_stylebox_override("panel",style("12232bf5",0))
  panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if row==bar else Control.PRESET_BOTTOM_WIDE)
  panel.grow_vertical=Control.GROW_DIRECTION_END if row==bar else Control.GROW_DIRECTION_BEGIN
  panel.add_child(row)
  row.add_theme_constant_override("separation",6)
 var logo=TextureRect.new()
 logo.texture=preload("res://icon.svg")
 logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
 logo.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 logo.custom_minimum_size=Vector2(38,32)
 bar.add_child(logo)
 var title=Label.new()
 title.text="Papertrail   "
 title.add_theme_font_size_override("font_size",14)
 title.modulate=Color("f6e4be")
 bar.add_child(title)
 back=button(bar,"Close folder",close_folder)
 trace_prev=button(bar,"<",func():trace_to(step_index-1))
 trace_btn=button(bar,"Follow write",func():trace_to(step_index+1))
 trace_reset()
 heading.clip_text=true
 heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 bar.add_child(heading)
 agent_panel.install(self,layer,bar)
 filters.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 bar.add_child(filters)
 setup_picker()
 spacer(filters)
 handwriting.font_names=["Segoe Print","Comic Sans MS"]
 handwriting.font_weight=700
 archive.build(self)
 for option in ["All","My PRs","Reviews","Local"]:
  tabs[option]=button(filters,option,select_view.bind(option))
 spacer(filters)
 sort_button=button(filters,"By author",sort_piles)
 refresh_button=button(filters,"↻",refresh_feed)
 refresh_button.tooltip_text="Refresh now · Automatic every 30 seconds"
 var view=MenuButton.new()
 view.text="View  ▾"
 bar.add_child(view)
 chrome_button(view)
 var menu=view.get_popup()
 for item in ["Fit to desk     F","Overhead","Room","Open project files"]:menu.add_item(item)
 menu.id_pressed.connect(func(id):
  match id:
   0:fit()
   1:
    angle=0.0
    fit(false)
   2:room()
   3:OS.shell_open(root.path_join("projects"))
 )
 var adapt=func():
  var wide=get_viewport().get_visible_rect().size.x>=1120
  title.visible=wide
  repo_button.custom_minimum_size.x=168 if wide else 116
 adapt.call()
 get_viewport().size_changed.connect(adapt)
 add_child(feed)
 feed.loaded.connect(fetched)
 github=preload("res://github_access.gd").new()
 github.name="GitHubAccess"
 add_child(github)
 github.mount(layer,bar)
 chrome_button(github.badge)
 var controls=preload("res://window_controls.gd").new()
 controls.name="WindowControls"
 add_child(controls)
 controls.install(layer,bar)
 var compact=func():
  var narrow=get_window().size.x<1020
  github.badge.clip_text=narrow
  github.badge.custom_minimum_size.x=65 if narrow else 0
  bar.add_theme_constant_override("separation",2 if narrow else 6)
  filters.add_theme_constant_override("separation",1 if narrow else 4)
 compact.call()
 get_viewport().size_changed.connect(compact)
 info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 info.clip_text=true
 info.add_theme_font_size_override("font_size",14)
 bottom.add_child(info)
 add_child(reader)
 flow.desk=self
 add_child(flow)
 reader.install(self,layer)
 help.text="Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
 help.clip_text=true
 help.custom_minimum_size.x=315
 help.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 help.add_theme_font_size_override("font_size",14)
 bottom.add_child(help)
 agent_panel.config.footer(bottom)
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
 chrome_button(bt)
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
 if reader.card:return
 if not library and current in ids:
  load_project(current,false)
  return
 var key="folders"
 for id in ids:key+=id+read_json(root.path_join("projects/"+id+"/scene.json")).get("version","")
 if key!=fingerprint or not library:
  fingerprint=key
  show_folders()
func load_project(id,reset,prepared=null):
 var path=root.path_join("projects/"+id)
 var d=read_json(path.path_join("scene.json"))
 if not d.has("version") or (current==id and version==d.version):return
 var reuse=prepared!=null and prepared.get_meta("version")==d.version
 var textures=[]
 if not reuse:
  for p in d.pages:
   var img=Image.load_from_file(path.path_join(d.version+"/"+p.id+".png"))
   if img==null:return
   img.generate_mipmaps()
   textures.append(ImageTexture.create_from_image(img))
 for o in content.get_children():
  if not reuse or o!=prepared:o.queue_free()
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
 if not reuse:draw_boards(plates,path.path_join(d.version),content)
 var anchors={}
 for i in pages.size():
  var p=pages[i]
  if not reuse:draw_page(p,textures[i],content)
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
func draw_boards(boards,path,parent):
 var first=content.get_child_count()
 for plate in boards:
  var img=Image.load_from_file(path.path_join(plate.texture))
  img.generate_mipmaps()
  var boardmat=solid("ffffff")
  boardmat.albedo_texture=ImageTexture.create_from_image(img)
  boardmat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
  box(Vector3(plate.x,.023,plate.z),Vector3(plate.w,.034,plate.h),solid("91643d"))
  var surface=PlaneMesh.new()
  surface.size=Vector2(plate.w,plate.h)
  instance(surface,boardmat,Vector3(plate.x,.042,plate.z))
 if parent!=content:
  for child in content.get_children().slice(first):child.reparent(parent,false)

func draw_page(p,texture,parent):
 var node=Node3D.new()
 parent.add_child(node)
 node.position=Vector3(p.x,0,p.z)
 box(Vector3(0,0.056,0),Vector3(p.w,0.026,p.h),paper).reparent(node,false)
 var mesh=PlaneMesh.new()
 mesh.size=Vector2(p.w,p.h)
 var m=StandardMaterial3D.new()
 m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 m.albedo_texture=texture
 m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 instance(mesh,m,Vector3(0,.07,0)).reparent(node,false)
 return node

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
 if reader.card:
  aim=reader.center()
  dist=reader.distance()
  offset=reader.card.global_rotation.y
  angle=.16 if lean else 0.
  return
 trace_reset()
 if not library:
  heading.text=overview_title
  info.text=overview_info
 if lean:angle=.34 if library else .56
 offset=0
 aim=Vector3(0,0,.39 if angle>0 else 0)
 dist=max(11.45,16.75/aspect()+1.57)
 if library and archive.visible:
  aim.x=1.95
  dist=maxf(11.9,22.1/aspect()+1.65)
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
 var aside=agent_panel.size.x+24. if agent_panel.visible and not library else 0.
 aside*=flow.panel_weight
 var distance=dist*maxf(1.,res.x/(res.x-aside)*.87) if aside else dist
 cam.position=aim+Vector3(sin(offset)*sin(angle),cos(angle),cos(offset)*sin(angle))*distance
 cam.h_offset=distance*tan(deg_to_rad(cam.fov*.5))*aside/res.y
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
func note_url(pos):
 var point=hit(pos)
 if point==null:return ""
 for p in pages:
  var x=(point.x-p.x)/p.w+.5
  if x<.11 or x>.96:continue
  var y=(point.z-p.z)/p.h+.5
  for i in p.get("links",[]).size():
   if abs(y-p.anchors["@note"+str(i)])<=p.anchors["@size"+str(i)]*.5:
    return p.links[i]
 return ""
var pressed_note=""
func _unhandled_input(e):
 if agent_panel.visible and e is InputEventKey:
  if e.pressed and e.keycode==KEY_ESCAPE:agent_panel.hide()
  return
 if flow.active():
  if e is InputEventKey and e.pressed and e.keycode==KEY_ESCAPE:close_folder()
  return
 if reader.pointer(e):return
 if not library and e is InputEventMouseButton and e.button_index==1:
  var url=note_url(e.position)
  if e.pressed:
   pressed_note=url
   press_point=e.position
  elif url!="" and url==pressed_note and press_point.distance_to(e.position)<5:
   drag=false
   pressed_note=""
   if url.begins_with("https://github.com/"):OS.shell_open(url)
   return
 if library:
  if e is InputEventMouseMotion:
   var id=under_mouse(e.position)
   Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if id.begins_with("@") else Input.CURSOR_ARROW)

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
  if e.keycode==KEY_ESCAPE and not library:close_folder()
  if library and not e.echo:
   if e.keycode==KEY_LEFT:cycle(-1)
   if e.keycode==KEY_RIGHT:cycle(1)
  if e.keycode==KEY_TAB and pages.size()>0:
   focus(tab_index%pages.size())
   tab_index+=1
 camera()
func _process(delta):
 if pin_tip.visible and (get_viewport().gui_get_hovered_control()!=null or not get_window().has_focus()):
  pin_tip.hide()
  Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 archive.searching=github.state=="checking" or feed.active!=0 or feed.pending
 if library and archive.visible and github.state!="checking" and github.account=="" and login_seen=="":show_folders()
 if github.account!=login_seen:
  if flow.active():show_folders()
  elif reader.card:reader.close(true)
  login_seen=github.account
  restore_repo()
  reset_feed()
 elif library and mode!="Local" and login_seen!="" and Time.get_ticks_msec()>=next_refresh:
  refresh_feed()
 timer+=delta
 if timer>.6:
  timer=0
  poll()
 aim.x=clamp(aim.x,-6,6)
 aim.z=clamp(aim.z,-4,4)
 camera()
func _exit_tree():
 if FileAccess.file_exists(root.path_join("alive")):DirAccess.remove_absolute(root.path_join("alive"))
