extends Node

var maximize_button:Button
var grips=[]
var window:Window
var header:Control
var restore_rect=Rect2i()

func is_maximized():
 return restore_rect.has_area() or window.mode==Window.MODE_MAXIMIZED

func install(layer,bar):
 window=get_window()
 header=bar.get_parent()
 var trim=header.get_theme_stylebox("panel").duplicate()
 trim.border_width_bottom=1
 trim.border_color=Color("957e59")
 header.add_theme_stylebox_override("panel",trim)
 var frame=Panel.new()
 frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
 var outline=StyleBoxFlat.new()
 outline.draw_center=false
 outline.set_border_width_all(1)
 outline.border_color=Color("60797b")
 frame.add_theme_stylebox_override("panel",outline)
 layer.add_child(frame)
 frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var controls=HBoxContainer.new()
 controls.add_theme_constant_override("separation",0)
 bar.add_child(controls)
 for i in 3:
  var btn=Button.new()
  btn.custom_minimum_size=Vector2(41,34)
  btn.tooltip_text=["Minimize","Maximize","Close"][i]
  btn.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
  for state in ["hover","pressed"]:
   var fill=StyleBoxFlat.new()
   fill.bg_color=Color("c53a39" if i==2 else "344b50")
   fill.set_corner_radius_all(4)
   btn.add_theme_stylebox_override(state,fill)
  btn.draw.connect(draw_symbol.bind(btn,i))
  controls.add_child(btn)
  match i:
   0:btn.pressed.connect(func():window.mode=Window.MODE_MINIMIZED)
   1:
    maximize_button=btn
    btn.pressed.connect(toggle_size)
   2:btn.pressed.connect(func():get_tree().quit())
 var edges=[DisplayServer.WINDOW_EDGE_TOP_LEFT,DisplayServer.WINDOW_EDGE_TOP,DisplayServer.WINDOW_EDGE_TOP_RIGHT,DisplayServer.WINDOW_EDGE_LEFT,DisplayServer.WINDOW_EDGE_RIGHT,DisplayServer.WINDOW_EDGE_BOTTOM_LEFT,DisplayServer.WINDOW_EDGE_BOTTOM,DisplayServer.WINDOW_EDGE_BOTTOM_RIGHT]
 for i in edges.size():
  var grip=Control.new()
  layer.add_child(grip)
  grips.append(grip)
  grip.mouse_default_cursor_shape=[Control.CURSOR_FDIAGSIZE,Control.CURSOR_VSIZE,Control.CURSOR_BDIAGSIZE,Control.CURSOR_HSIZE,Control.CURSOR_HSIZE,Control.CURSOR_BDIAGSIZE,Control.CURSOR_VSIZE,Control.CURSOR_FDIAGSIZE][i]
  grip.gui_input.connect(resize_input.bind(edges[i]))
 window.size_changed.connect(layout)
 layout()

func layout():
 var maximized=is_maximized()
 maximize_button.tooltip_text="Restore" if maximized else "Maximize"
 maximize_button.queue_redraw()
 var s=window.size
 var rects=[Rect2(0,0,9,9),Rect2(9,0,s.x-18,5),Rect2(s.x-9,0,9,9),Rect2(0,9,5,s.y-18),Rect2(s.x-5,9,5,s.y-18),Rect2(0,s.y-9,9,9),Rect2(9,s.y-5,s.x-18,5),Rect2(s.x-9,s.y-9,9,9)]
 for i in grips.size():
  grips[i].visible=not maximized and window.mode==Window.MODE_WINDOWED
  grips[i].position=rects[i].position
  grips[i].size=rects[i].size

func resize_input(event,edge):
 if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
  window.start_resize(edge)

func draw_symbol(btn,i):
 var p=(btn.size*.5).floor()
 var ink=Color("e9eeeb")
 var a=Vector2(5,5)
 var b=Vector2(5,-5)
 match i:
  0:btn.draw_line(p-Vector2(5,0),p+Vector2(5,0),ink,1.2,true)
  1:
   if is_maximized():
    btn.draw_polyline(PackedVector2Array([p+Vector2(-3,-3),p+Vector2(-3,-6),p+Vector2(6,-6),p+Vector2(6,3),p+Vector2(3,3)]),ink,1.1,true)
    btn.draw_rect(Rect2(p+Vector2(-6,-3),Vector2(9,9)),ink,false,1)
   else:btn.draw_rect(Rect2(p-a,a*2),ink,false,1)
  2:
   btn.draw_line(p-a,p+a,ink,1.3,true)
   btn.draw_line(p-b,p+b,ink,1.3,true)

func toggle_size():
 if restore_rect.has_area():
  var saved=restore_rect
  restore_rect=Rect2i()
  window.mode=Window.MODE_WINDOWED
  window.size=saved.size
  window.position=saved.position
 elif window.mode==Window.MODE_MAXIMIZED:
  window.mode=Window.MODE_WINDOWED
 else:
  restore_rect=Rect2i(window.position,window.size)
  var area=DisplayServer.screen_get_usable_rect(window.current_screen)
  window.position=area.position
  window.size=area.size
 layout.call_deferred()

var press_at=Vector2.ZERO
var waiting=false
func _input(event):
 if waiting and event is InputEventMouseMotion:
  if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
   waiting=false
  elif event.position.distance_to(press_at)>4:
   waiting=false
   if is_maximized():
    var ratio=press_at.x/window.size.x
    toggle_size()
    window.position=DisplayServer.mouse_get_position()-Vector2i(roundi(window.size.x*ratio),int(press_at.y))
   window.start_drag()
  return
 if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT:return
 waiting=false
 if not event.pressed:return
 if not header.get_global_rect().has_point(event.position):return
 var hit=window.gui_get_hovered_control()
 while hit!=null and hit!=header:
  if hit is BaseButton:return
  hit=hit.get_parent()
 if hit!=header:return
 window.set_input_as_handled()
 if event.double_click:toggle_size()
 else:
  press_at=event.position
  waiting=true
