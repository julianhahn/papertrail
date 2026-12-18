extends Node

enum State { OVERVIEW, READING, FILING, SEARCHING, DEALING, FINISHING, FAILED, MAP }
var state = State.OVERVIEW
var goal = State.OVERVIEW
var desk
var motion
var panel_weight = 1.0:
 set(value):
  panel_weight = value
  if desk and desk.agent_panel.is_inside_tree():
   desk.agent_panel.position.x = desk.get_viewport().get_visible_rect().size.x - (desk.agent_panel.size.x + 12.) * value
var folder
var leaves = []
var elapsed = 0.0
var preview = {}
var project = ""
var dealt = 0
var delay = 0.0
var stage

func active():
 return goal == State.MAP and state != State.MAP

func reset(next):
 if motion: motion.kill()
 if is_instance_valid(stage): stage.queue_free()
 stage = null
 state = next
 goal = next
 leaves.clear()
 folder = null
 elapsed = 0.0
 panel_weight = 1.0
 preview = {}
 project = ""
 dealt = 0
 delay = 0.0

func begin():
 if state != State.READING: return
 goal = State.MAP
 state = State.FILING
 var reader = desk.reader
 reader.controls.hide()
 reader.feed.dismiss()
 folder = reader.card
 var others = []
 for pile in desk.piles:
  desk.settle_pile(pile)
  pile.count.hide()
  for card in pile.cards:
   if card != folder:
    card.reparent(desk.archive)
    others.append(card)
  pile.node.hide()
 folder.reparent(desk.content)
 desk.piles.clear()
 desk.archive.show()
 desk.move_files({},others)
 # Uncover the working sheets under the turned review page.
 reader.sheet.hide()
 for i in 4:
  var leaf = reader.sheet.duplicate()
  leaf.material_override = reader.sheet.material_override.duplicate()
  leaf.material_override.set_shader_parameter("working",true)
  folder.add_child(leaf)
  leaf.position = Vector3(.013,.031+.005*(3-i),-.006+.009*i)
  leaf.material_override.set_shader_parameter("flip",0.)
  leaf.material_override.set_shader_parameter("lift",.22+.24*i)
  leaf.show()
  leaves.append(leaf)
 stage = Node3D.new()
 desk.content.add_child(stage)
 panel_weight = 0.
 motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 motion.tween_property(desk,"aim",Vector3(1.7,0,.39),.86)
 motion.tween_property(desk,"dist",maxf(12.,22./desk.aspect()+1.65),.86)
 motion.tween_property(desk,"offset",0.,.86)
 motion.tween_property(desk,"angle",.34,.86)
 # Keep the open folder above the stack as the other files travel to the drawer.
 var target = Transform3D(Basis(Vector3.UP,.055).scaled(Vector3.ONE*1.42),Vector3(-4.28,.23,-2.54))
 motion.tween_method(glide.bind(folder.global_transform,target),0.,1.,1.30).set_delay(.30)
 motion.chain().tween_callback(folder_landed)
 desk.info.text = "  Clearing the desk…"
 var url = reader.row.url
 desk.agent_panel.open_pr(url)
 if desk.mapping.has(url): complete(desk.mapping[url])
 else: desk.agent_panel.generate_when_ready()

func glide(t,start,target):
 var pose = start.interpolate_with(target,t)
 pose.origin.y += sin(t*PI)*.74
 folder.global_transform = pose

func folder_landed():
 if not desk.in_transit.is_empty():
  desk.arrangement.finished.connect(ready_to_deal, CONNECT_ONE_SHOT)
 else:
  ready_to_deal()

func ready_to_deal():
 if not active(): return
 motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 motion.tween_property(desk,"aim",Vector3(0,0,.39),.93)
 motion.tween_property(desk,"dist",maxf(11.45,16.75/desk.aspect()+1.57),.93)
 motion.tween_property(desk,"angle",.56,.93)
 motion.tween_property(self,"panel_weight",1.,.93)
 motion.chain().tween_callback(desk.archive.hide)
 if state == State.FAILED:
  desk.info.text = "  Map unavailable   /   Retry in chat or close folder"
  return
 state = State.SEARCHING
 elapsed = 0.
 delay = 1.15
 desk.info.text = "  Looking through the folder…"

func receive(data):
 if not active() or not data.has("version"): return
 if not preview.is_empty() and preview.version != data.version:
  stage.queue_free()
  stage = Node3D.new()
  desk.content.add_child(stage)
  dealt = 0
 preview = data

func complete(id):
 project = id
 var data = desk.read_json(desk.root.path_join("projects/"+id+"/scene.json"))
 if not data.has("version"):
  failed()
  return
 data.project = id
 receive(data)

func failed():
 if not active(): return
 state = State.FAILED
 preview = {}
 project = ""
 dealt = 0
 stage.queue_free()
 stage = Node3D.new()
 desk.content.add_child(stage)
 desk.info.text = "  Map unavailable   /   Retry in chat or close folder"

func shuffle():
 for i in leaves.size():
  var leaf = leaves[i]
  var t = fposmod(maxf(0.,elapsed - i*.18),2.4)
  var turn = smoothstep(0.,.70,t) - smoothstep(1.15,1.91,t)
  leaf.material_override.set_shader_parameter("flip",turn)

func _process(delta):
 if state not in [State.SEARCHING,State.DEALING,State.FAILED]: return
 if state == State.FAILED and motion and motion.is_running():return
 if state == State.FAILED:
  if desk.agent_panel.job == "" and project == "": return
  state = State.SEARCHING
 elapsed += delta
 shuffle()
 delay -= delta
 if preview.is_empty():
  desk.info.text = "  "+desk.agent_panel.status.text.get_slice("\n",0)
  return
 if delay > 0: return
 if dealt < preview.pages.size():
  state = State.DEALING
  var base = desk.root.path_join("projects/"+preview.project+"/"+preview.version)
  if dealt == 0: desk.draw_boards(preview.boards,base,stage)
  var page = preview.pages[dealt]
  var img = Image.load_from_file(base.path_join(page.id+".png"))
  if img == null:
   failed()
   return
  img.generate_mipmaps()
  var node = desk.draw_page(page,ImageTexture.create_from_image(img),stage)
  var dest = node.position
  var start = folder.to_global(Vector3(0,.25,0))
  node.position = start
  node.scale = Vector3.ONE*minf(.58,1./maxf(page.w,page.h))
  node.rotation.y = -.12
  var tw = node.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
  tw.tween_method(fly.bind(node,start,dest),0.,1.,.68)
  tw.tween_property(node,"scale",Vector3.ONE,.68)
  tw.tween_property(node,"rotation:y",0.,.68)
  dealt += 1
  desk.info.text = "  %d / %d    %s" % [dealt,preview.get("total",preview.pages.size()),page.title]
  delay = .74
 elif project != "":
  state = State.FINISHING
  motion = desk.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
  motion.tween_property(folder,"position",Vector3(-11,1,-5),.55)
  motion.tween_callback(finish)

func fly(t,node,start,dest):
 node.position = start.lerp(dest,t)+Vector3(0,sin(t*PI)*.88,0)

func finish():
 var id = project
 var chat = desk.agent_panel.visible
 motion = null
 var prepared = stage
 prepared.set_meta("version",preview.version)
 stage = null
 desk.enter_folder(id,prepared)
 if chat:
  desk.agent_panel.show()
  desk.agent_panel.refresh()
