extends PopupPanel

var panel
var desk
var summary
var badges={}
var shortcut
var providers={}
var fields={}
var catalogs={}
var pending={}
var note=Label.new()
var clock=0.

func install(owner_panel,d):
 panel=owner_panel
 desk=d
 d.add_child(self)
 add_theme_stylebox_override("panel",d.style("14272e",10))
 var col=VBoxContainer.new()
 col.add_theme_constant_override("separation",10)
 add_child(col)
 var top=HBoxContainer.new()
 col.add_child(top)
 var title=Label.new()
 title.text="Generation settings"
 title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 title.modulate=Color("f4d9a1")
 top.add_child(title)
 d.button(top,"Refresh",discover)
 d.button(top,"Done",hide)
 var row=HBoxContainer.new()
 col.add_child(row)
 for name_ in ["Codex","Claude"]:
  var b=d.button(row,name_,choose.bind(name_))
  b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  providers[name_]=b
 for key in ["model","effort","fast"]:
  var line=HBoxContainer.new()
  col.add_child(line)
  var label=Label.new()
  label.custom_minimum_size.x=124
  label.text={"model":"Model","effort":"Reasoning","fast":"Fast mode"}[key]
  line.add_child(label)
  var menu=OptionButton.new()
  menu.fit_to_longest_item=false
  menu.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  menu.custom_minimum_size.x=270
  d.chrome_button(menu)
  line.add_child(menu)
  fields[key]=menu
  menu.item_selected.connect(changed.bind(key))
 note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 note.custom_minimum_size=Vector2(406,50)
 note.add_theme_font_size_override("font_size",14)
 col.add_child(note)
 discover()

func discover():
 if not pending.is_empty() or panel.job!="":return
 var dir=ProjectSettings.globalize_path("user://agents/discovery")
 DirAccess.make_dir_recursive_absolute(dir)
 for name_ in providers:
  var path=dir.path_join(name_+"-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())+".json")
  var pid=OS.create_process("pythonw.exe",[desk.root.path_join("acp_client.py"),name_,path],false)
  pending[name_]={"pid":pid,"path":path}
  catalogs[name_]={"status":"Checking"}
 redraw()

func _process(delta):
 if pending.is_empty():return
 clock+=delta
 if clock<.2:return
 clock=0.
 for name_ in pending.keys():
  var task=pending[name_]
  if not FileAccess.file_exists(task.path) and task.pid>0 and OS.is_process_running(task.pid):continue
  var result=desk.read_json(task.path)
  catalogs[name_]=result if result.has("status") else {"status":"Unavailable"}
  DirAccess.remove_absolute(task.path)
  pending.erase(name_)
  redraw()
  if panel.visible and panel.job=="":panel.refresh()

func choose(name_):
 if panel.job!="":return
 var idx=0 if name_=="Codex" else 1
 panel.provider.select(idx)
 panel.provider.item_selected.emit(idx)

func changed(idx,key):
 panel.prefs.set_value(panel.provider.text,key,fields[key].get_item_metadata(idx))
 panel.prefs.save("user://agents.cfg")
 redraw()

func settings():
 var selected={}
 var name_=panel.provider.text
 for key in catalogs.get(name_,{}).get("menus",{}):
  var spec=catalogs[name_].menus[key]
  var value=panel.prefs.get_value(name_,key,spec.current)
  selected[key]=value if spec.values.has(value) else spec.current
 return selected

func ready_to_send():
 return settings().has("model")

func show_options():
 if panel.job!="":return
 redraw()
 popup_centered()

func redraw():
 var name_=panel.provider.text
 var selected=settings()
 var catalog=catalogs[name_]
 var hint=""
 for item in providers:
  var state=catalogs[item].status
  providers[item].text=item+"   ·   "+state
  desk.chrome_button(providers[item],item==name_)
  if badges.has(item):
   badges[item].text="●  "+item
   badges[item].modulate=Color({"Ready":"94d9b8","Checking":"c2cacc"}.get(state,"f1b58b"))
   badges[item].tooltip_text=item+" · "+state
  hint+=item+"  "+state+"\n"
 var labels=[]
 for key in fields:
  var menu=fields[key]
  menu.clear()
  menu.disabled=not selected.has(key)
  if menu.disabled:
   menu.add_item("Not offered" if catalog.status=="Ready" else catalog.status)
   if key=="fast" and catalog.status=="Ready":labels.append("Fast unavailable")
   continue
  var spec=catalog.menus[key]
  for value in spec.values:
   menu.add_item(spec.values[value])
   menu.set_item_metadata(menu.item_count-1,value)
   if value==selected[key]:menu.select(menu.item_count-1)
  labels.append(("Fast " if key=="fast" else "")+menu.text)
 var detail="   ·   ".join(labels) if not labels.is_empty() else catalog.status
 if summary:
  summary.text="ACP    "+name_+"   ·   "+detail+"   ▾"
  summary.tooltip_text=hint+"Choose provider and generation settings"
 if shortcut:
  shortcut.text=detail+"   ▾"
 if catalog.status=="Ready":
  note.text="Used for new overviews, updates and questions. Fast mode can increase usage." if selected.get("fast","")=="on" else "Applies to new overviews, updates and follow-up questions. Settings are saved for each provider."
 else:
  note.text={"Checking":"Reading available options without opening a conversation.","Sign in":"Sign in to "+name_+" and refresh the list."}.get(catalog.status,"Check your local adapter installation and login, then refresh.")

func footer(bottom):
 var row=HBoxContainer.new()
 bottom.add_child(row)
 for item in providers:
  badges[item]=desk.button(row,item,show_options)
 var resize=func():row.visible=desk.library and desk.get_viewport().get_visible_rect().size.x>=990
 desk.get_viewport().size_changed.connect(resize)
 summary=desk.button(bottom,"ACP",show_options)
 summary.visibility_changed.connect(resize)
 resize.call()
 summary.clip_text=true
 summary.custom_minimum_size.x=370
 summary.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 redraw()
