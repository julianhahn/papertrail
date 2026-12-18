extends Node
const PAPER = Vector2(0.938, 1.214)
const LINES = 20
const PREVIOUS = Rect2(760,1420,92,102)
const NEXT = Rect2(1050,1420,92,102)
const CLOSE_LABEL = Rect2(76,1436,330,72)
const MAP_LABEL = Rect2(620, 1436, 380, 72)
var desk
var feed = preload("res://folder_details.gd").new()
var card
var hinge
var row
var left
var right
var sheet
var motion
var overview
enum Cover { CLOSED, OPENING, OPEN, TURNING, CLOSING }
var cover = Cover.CLOSED
var hot = false
var pressed = ""
var down = Vector2.ZERO
var hint = Label.new()
var controls = HBoxContainer.new()
var page_buttons =[]


func install(d, layer):
 desk = d
 add_child(feed)
 feed.loaded.connect(display)
 layer.add_child(hint)
 hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
 hint.add_theme_stylebox_override("normal", desk.style("12232b", 6))
 hint.add_theme_font_size_override("font_size", 14)
 hint.hide()
 desk.bottom.add_child(controls)
 controls.hide()
 for index in 2:
  var group = HBoxContainer.new()
  controls.add_child(group)
  var prev = desk.button(group, "‹", step.bind(index, -1))
  var label = Label.new()
  label.add_theme_font_size_override("font_size", 13)
  group.add_child(label)
  var next = desk.button(group, "›", step.bind(index, 1))
  page_buttons.append([group, prev, label, next])
 desk.button(controls, "↻", reload_details).tooltip_text = "Refresh PR details"

func reload_details():
 if cover in [Cover.OPENING, Cover.OPEN]:
  right.badge.text = ""
  show_text(left, "Loading description…")
  show_text(right, "Checking GitHub…")
  feed.inspect(desk.github, row)

func label_at(surface, rect, text, size, color):
 var label = Label.new()
 surface.add_child(label)
 label.position = rect.position
 label.size = rect.size
 label.text = text
 label.add_theme_font_size_override("font_size", size)
 label.add_theme_color_override("font_color", Color(color))
 label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
 label.clip_text = true
 return label

func page(parent, is_left):
 var surface = SubViewport.new()
 parent.add_child(surface)
 surface.size = Vector2i(1200, 1554)
 surface.disable_3d = true
 surface.render_target_update_mode = SubViewport.UPDATE_ONCE
 var bg = ColorRect.new()
 surface.add_child(bg)
 bg.size = surface.size
 bg.color = Color("fff9e9")
 var ink = "225446" if is_left else "934222"
 for y in[156, 1395]:
  var line = ColorRect.new()
  surface.add_child(line)
  line.position = Vector2(76, y)
  line.size = Vector2(1048, 4)
  line.color = Color("d4c6a9")
 var head = label_at(surface, Rect2(204 if is_left else 76, 60, 900, 82), "Description" if is_left else "Checks & review", 57, ink)
 var badge = label_at(surface, Rect2(700, 68, 422, 76), "", 39, "225446")
 badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
 var body
 if is_left:
  var frame = Control.new()
  frame.clip_contents = true
  frame.position = Vector2(76,190)
  frame.size = Vector2(1048,1180)
  surface.add_child(frame)
  body = preload("res://description.gd").new()
  frame.add_child(body)
  label_at(surface, CLOSE_LABEL, "←  Close folder", 40, ink)
 else:
  body = label_at(surface, Rect2(76, 190, 1048, 1190), "", 39, "242c2d")
  body.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
  body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
  body.add_theme_constant_override("line_spacing", 5)
  body.max_lines_visible = LINES
 var footer = label_at(surface, Rect2(76, 1436, 885, 72), "", 36, ink)
 var prev
 var next
 if is_left:
  prev = label_at(surface, PREVIOUS, "←", 57, ink)
  next = label_at(surface, NEXT, "→", 57, ink)
  prev.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  footer.position.x = 852
  footer.size.x = 198
  footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
  badge.position.x = 540
  badge.size.x = 584
  badge.add_theme_font_size_override("font_size", 32)
 else:
  var action = label_at(surface, MAP_LABEL, "Open map   →" if desk.mapping.has(row.url) else "Generate map   →", 40, ink)
  action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
  footer.size.x = 480
 var m = desk.solid("ffffff")
 m.albedo_texture = surface.get_texture()
 m.cull_mode = BaseMaterial3D.CULL_DISABLED
 var mesh = PlaneMesh.new()
 mesh.size = PAPER
 var node = desk.instance(mesh, m, Vector3.ZERO)
 node.reparent(parent, false)
 if not is_left:
  sheet = node
  var shader = Shader.new()
  shader.code = """
shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D paper:source_color;
uniform bool working=false;
uniform float lift=0.;
uniform float flip=0.;
varying float curl;
void vertex(){
 float reach=.135+.068*lift;
 float d=max(0.,reach-dot(vec2(1.)-UV,vec2(.938,1.214)));
 curl=d/reach;
 float bend=2.55*curl;
 float radius=reach/3.606;
 VERTEX.xz-=vec2(.5*(d-sin(bend)*radius*1.414));
 VERTEX.y+=radius*(1.-cos(bend));
 float u=UV.x;
 float a=flip*3.14159;
 VERTEX.x=-.469+.938*u*cos(a)-.12*sin(a)*sin(3.14159*u)+(VERTEX.x-(u-.5)*.938)*cos(a);
 VERTEX.y+=.938*u*sin(a)+.11*sin(a)*sin(3.14159*u)+flip*u*.18;
}
void fragment(){
 vec3 face=texture(paper,UV).rgb;
 if(working){
  float mark=step(.12,UV.x)*step(UV.x,.78+.08*sin(floor(UV.y*20.)))*step(.18,UV.y)*step(UV.y,.88)*step(.86,fract(UV.y*20.));
  face=mix(vec3(.99,.93,.79),vec3(.54,.55,.49),mark);
 }
 ALBEDO=(FRONT_FACING?face:vec3(.87,.75,.49))*(1.-.25*sin(curl*3.14));
}
"""
  mesh.subdivide_width = 55
  mesh.subdivide_depth = 64
  var mat = ShaderMaterial.new()
  mat.shader = shader
  mat.set_shader_parameter("lift",0.)
  mat.set_shader_parameter("flip",0.)
  mat.set_shader_parameter("paper", surface.get_texture())
  node.material_override = mat
  node.extra_cull_margin = 2.0
 return {"prev":prev, "next":next, "paper": node, "surface": surface, "body": body, "head": head, "badge": badge, "footer": footer, "index": 0, "total": 1, "left": is_left }

func show_text(side, text):
 if side.left:
  side.index = 0
  side.total = side.body.render(text, row.repository.nameWithOwner)
  paginate(side)
  return
 side.body.lines_skipped = 0
 side.body.text = text
 side.index = 0
 side.total = maxi(1, ceili(float(side.body.get_line_count()) / LINES))
 paginate(side)

func paginate(side):
 if side.left: side.body.show_page(side.index)
 else: side.body.lines_skipped = side.index * LINES
 var buttons = page_buttons[0 if side.left else 1]
 buttons[0].visible = side.total > 1
 buttons[1].disabled = side.index == 0
 buttons[3].disabled = side.index + 1 >= side.total
 var count = "%d / %d" %[side.index + 1, side.total]
 buttons[2].text =("PR " if side.left else "Review ") + count
 side.footer.text = count if side.total > 1 else ""
 if side.left:
  var author = row.author.login if row.author else "deleted"
  side.badge.text = "@" + author + "    /    " + row.createdAt.left(10)
  side.prev.visible = side.index > 0
  side.next.visible = side.index + 1 < side.total
 side.surface.render_target_update_mode = SubViewport.UPDATE_ONCE

func step(index, delta):
 var side = left if index == 0 else right
 side.index = clampi(side.index + delta, 0, side.total - 1)
 paginate(side)

func display(threads, error):
 if not card: return
 if error != "":
  show_text(left, error)
  show_text(right, "Unable to verify checks or review threads. Use ↻ to retry.")
  return
 show_text(left, feed.description if feed.description != "" else "No description provided.")
 var ci = {"SUCCESS": "Passed", "FAILURE": "Failed", "ERROR": "Error", "PENDING": "Pending", "EXPECTED": "Expected", "": "No checks reported" }.get(feed.ci, feed.ci)
 right.badge.text = "CI   /   " + ci
 right.badge.add_theme_color_override("font_color", Color("206548" if feed.ci == "SUCCESS" else("b33825" if not feed.checks.is_empty() else "77552f")))
 var lines =[]
 if not feed.checks.is_empty(): lines.append("Failed checks   /   " + str(feed.checks.size()))
 for failure in feed.checks: lines.append("•  " + failure)
 if not lines.is_empty(): lines.append("")
 if not threads.is_empty(): lines.append("Unresolved threads   /   " + str(threads.size()))
 if threads.is_empty(): lines.append("No unresolved review comments.")
 for thread in threads:
  var comments = thread.comments.nodes
  var n = thread.line if thread.line != null else thread.originalLine
  lines.append("")
  lines.append(thread.path +("    L" + str(int(n)) if n != null else ""))
  if comments.is_empty(): continue
  var first = comments[0]
  lines.append("@" +(first.author.login if first.author else "deleted") + "   " + first.bodyText)
  if thread.comments.totalCount == 2: lines.append("+1 reply on GitHub")
  elif thread.comments.totalCount > 2: lines.append("+%d replies on GitHub" %[thread.comments.totalCount - 1])
 show_text(right, "\n".join(lines))

func open(pile):
 desk.flow.reset(desk.flow.State.READING)
 cover = Cover.OPENING
 if desk.arrangement and desk.arrangement.is_running(): desk.arrangement.custom_step(2.0)
 desk.settle_pile(pile)
 row = pile.rows[pile.index]
 card = pile.cards[0]
 overview = {"count":pile.count, "info":desk.info.text, "title":desk.heading.text, "archive":desk.archive.visible}
 desk.library = false
 desk.filters.hide()
 desk.heading.show()
 desk.back.show()
 desk.pin_tip.hide()
 desk.archive.hide()
 desk.agent_panel.hide()
 desk.agent_panel.context(row.url)
 desk.agent_panel.launch.hide()
 desk.overview_title = "#%d   /   %s" %[row.number, row.title]
 desk.heading.text = desk.overview_title
 desk.overview_info = "  " + row.repository.nameWithOwner
 desk.info.text = desk.overview_info
 controls.show()
 for a in desk.actions: a.node.hide()
 pile.count.hide()
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 hinge = card.get_node("Spine")
 var inside = Node3D.new()
 hinge.add_child(inside)
 inside.position = Vector3(0.5, - 0.008, 0)
 inside.rotation.z = PI
 left = page(inside, true)
 var top = Node3D.new()
 card.add_child(top)
 top.position = Vector3(0.013, 0.015, - 0.006)
 right = page(top, false)
 reload_details()
 motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 motion.tween_property(hinge, "rotation:z", 2.91, 0.62).set_delay(0.1)
 motion.tween_property(desk, "aim", center(), 0.75)
 motion.tween_property(desk, "dist", distance(), 0.75)
 motion.tween_property(desk, "angle", 0.16, 0.75)
 motion.tween_property(desk, "offset", card.global_rotation.y, 0.75)
 motion.chain().tween_callback(func():cover = Cover.OPEN)

func center():
 return card.to_global(Vector3(- 0.48, 0.08, - 0.028))

func distance():
 return card.global_basis.x.length() * maxf(2.28, 2.95 / desk.aspect())

func close(immediate = false):
 if not card or (cover == Cover.CLOSING and not immediate): return
 if motion: motion.kill()
 cover = Cover.CLOSING
 hint.hide()
 controls.hide()
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 if immediate:
  finish_close()
  return
 motion = desk.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 motion.tween_property(hinge, "rotation:z", 0.0, 0.48)
 motion.tween_callback(finish_close)

func finish_close():
 desk.flow.reset(desk.flow.State.OVERVIEW)
 motion = null
 hinge.rotation.z = 0.0
 left.paper.get_parent().queue_free()
 right.paper.get_parent().queue_free()
 overview.count.show()
 desk.hover = -1
 desk.library = true
 desk.agent_panel.context("")
 desk.filters.show()
 desk.heading.hide()
 desk.back.hide()
 desk.archive.visible = overview.archive
 desk.info.text = overview.info
 desk.heading.text = overview.title
 clear()

func clear():
 cover = Cover.CLOSED
 if motion: motion.kill()
 feed.dismiss()
 card = null
 hint.hide()
 controls.hide()
 hot = false
 pressed = ""
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func pointer(e):
 if cover == Cover.CLOSING: return e is InputEventMouse
 if not card or not e is InputEventMouse or cover != Cover.OPEN or desk.agent_panel.visible: return false
 var origin = desk.cam.project_ray_origin(e.position)
 var ray = desk.cam.project_ray_normal(e.position)
 var pos = Plane(Vector3.UP, sheet.global_position.y).intersects_ray(origin, ray)
 var local = sheet.to_local(pos) if pos != null else Vector3.ZERO
 var pixel = (Vector2(local.x, local.z) / PAPER + Vector2(0.5, 0.5)) * Vector2(right.surface.size)
 var over = MAP_LABEL.grow(26).has_point(pixel) or Rect2(990, 1320, 225, 250).has_point(pixel)
 if hot != over:
  hot = over
  desk.create_tween().tween_method(_animate.bind(sheet.material_override,"lift"),sheet.material_override.get_shader_parameter("lift"), 1.0 if hot else 0.0, 0.16)
 var target = "clip" if desk.over_clip(card, e.position) else ("page" if hot else "")
 var paper = left.paper
 var hit = Plane(paper.global_basis.y.normalized(), paper.global_position).intersects_ray(origin, ray)
 if target == "" and hit != null:
  var point = paper.to_local(hit)
  var coord = (Vector2(point.x, point.z) / PAPER + Vector2(0.5, 0.5)) * Vector2(left.surface.size)
  if CLOSE_LABEL.grow(20).has_point(coord): target = "close"
  elif left.prev.visible and PREVIOUS.grow(20).has_point(coord): target = "prev"
  elif left.next.visible and NEXT.grow(20).has_point(coord): target = "next"
  else: target = left.body.link_at(coord)
 Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if target else Input.CURSOR_ARROW)
 hint.visible = target not in ["","close","prev","next"]
 if hint.visible:
  if target == "clip": hint.text = "Open on GitHub"
  elif target != "page": hint.text = target.left(100)
  elif desk.mapping.has(row.url): hint.text = "Open saved map and chat"
  else: hint.text = "Send PR and diff to " + desk.agent_panel.provider + " to create map"
  hint.reset_size()
  hint.position =(e.position + Vector2(12, 13)).min(desk.get_viewport().get_visible_rect().size - hint.size - Vector2(6, 6))
 if e is InputEventMouseButton and e.button_index == 1:
  if e.pressed:
   down = e.position
   pressed = "" if e.double_click else target
  elif pressed:
   var action = pressed
   pressed = ""
   if action == target and down.distance_to(e.position) < 5:
    if action == "clip": desk.pick_action("@clip:" + row.url)
    elif action == "close": close()
    elif action in ["prev","next"]: step(0,1 if action == "next" else -1)
    elif action == "page": turn()
    else: OS.shell_open(action)
   return true
  return pressed != ""
 return false

func turn():
 cover = Cover.TURNING
 hint.hide()
 Input.set_default_cursor_shape(Input.CURSOR_ARROW)
 if motion: motion.kill()
 motion = desk.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
 motion.tween_method(_animate.bind(sheet.material_override,"flip"),sheet.material_override.get_shader_parameter("flip"), 1.0, 0.55)
 motion.tween_callback(begin_map)

func begin_map():
 desk.flow.begin()

func _animate(value, mat, key):
 mat.set_shader_parameter(key, value)
