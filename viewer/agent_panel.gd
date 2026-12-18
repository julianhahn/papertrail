extends PanelContainer

var desk
var launch
var url=""
var account=""
var job=""
var pid=-1
var timer=0.
var provider=OptionButton.new()
var heading=Label.new()
var transcript=RichTextLabel.new()
var status=Label.new()
var question=LineEdit.new()
var build
var send
var reset
var sign_in
var probe=Thread.new()
var claude_state="checking"
var next_probe=0
var login_pid=-1
var confirm=ConfirmationDialog.new()
var prefs=ConfigFile.new()
var config=preload("res://agent_settings.gd").new()

func install(d,layer,bar):
 desk=d
 launch=d.button(bar,"Ask about PR",func():open_pr(url))
 launch.hide()
 layer.add_child(self)
 visibility_changed.connect(desk.camera)
 hide()
 set_anchors_preset(Control.PRESET_RIGHT_WIDE)
 offset_left=-448
 offset_right=-12
 offset_top=61
 offset_bottom=-62
 add_theme_stylebox_override("panel",d.style("14272efc",12))
 var col=VBoxContainer.new()
 col.add_theme_constant_override("separation",10)
 add_child(col)
 var top=HBoxContainer.new()
 col.add_child(top)
 heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 heading.clip_text=true
 heading.modulate=Color("f4d9a1")
 top.add_child(heading)
 d.button(top,"Close",hide)
 var tools=HBoxContainer.new()
 col.add_child(tools)
 provider.add_item("Codex")
 provider.add_item("Claude")
 prefs.load("user://agents.cfg")
 provider.select(clampi(prefs.get_value("agent","index",0),0,1))
 provider.item_selected.connect(func(i):
  prefs.set_value("agent","index",i)
  prefs.save("user://agents.cfg")
  config.redraw()
  check_login()
  refresh())
 tools.add_child(provider)
 d.chrome_button(provider,true)
 reset=d.button(tools,"Reset conversation",confirm.popup_centered)
 sign_in=d.button(tools,"Sign in",start_login)
 config.shortcut=d.button(col,"Generation settings",config.show_options)
 config.install(self,d)
 add_child(confirm)
 confirm.dialog_text="Forget this local chat and session link? The next message starts a new provider conversation. The board stays."
 confirm.confirmed.connect(func():submit(false,true))
 transcript.size_flags_vertical=Control.SIZE_EXPAND_FILL
 transcript.selection_enabled=true
 transcript.scroll_following=true
 transcript.add_theme_font_size_override("normal_font_size",15)
 col.add_child(transcript)
 status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
 status.modulate=Color("efdbaf")
 status.add_theme_font_size_override("font_size",14)
 col.add_child(status)
 question.placeholder_text="Ask a follow-up or give the board a focus"
 question.max_length=3000
 question.text_submitted.connect(func(_text):submit(false))
 col.add_child(question)
 var controls=HBoxContainer.new()
 col.add_child(controls)
 build=d.button(controls,"Create overview",func():submit(true))
 d.chrome_button(build,true)
 send=d.button(controls,"Ask",func():submit(false))

func context(pr):
 if url!=pr:
  hide()
  question.clear()
 url=pr
 launch.visible=not desk.library and pr.begins_with("https://github.com/")

func open_pr(pr):
 if job!="" and pr!=url:
  show()
  status.text="Finish the current request before switching conversations."
  return
 context(pr)
 account=desk.login_seen
 heading.text=pr.trim_prefix("https://github.com/").replace("/pull/","   #")
 show()
 check_login()
 refresh()

func claude_path():
 var local=OS.get_environment("USERPROFILE").path_join(".local/bin/claude.exe")
 if FileAccess.file_exists(local):return local
 for path in OS.get_environment("PATH").split(";"):
  var exe=path.strip_edges().trim_prefix('"').trim_suffix('"').path_join("claude.exe")
  if exe.is_absolute_path() and FileAccess.file_exists(exe):return exe
 return ""

func probe_login(exe):
 var out=[]
 var code=OS.execute(exe,["auth","status"],out,false,false)
 var data=JSON.parse_string("".join(out))
 if not data is Dictionary:return "unknown"
 return "connected" if code==0 and data.get("loggedIn",false) else "offline"

func check_login():
 if provider.text!="Claude" or probe.is_started():return
 var exe=claude_path()
 claude_state="checking"
 if exe=="":claude_state="missing"
 elif probe.start(probe_login.bind(exe))!=OK:claude_state="unknown"
 next_probe=Time.get_ticks_msec()+4000

func start_login():
 if login_pid>0 and OS.is_process_running(login_pid):return
 login_pid=OS.create_process(claude_path(),["auth","login"],false)
 next_probe=Time.get_ticks_msec()+1500
 refresh()

func _exit_tree():
 if probe.is_started():probe.wait_to_finish()

func folder():
 return "user://agents/"+(account.to_lower()+"|"+url.to_lower()+"|"+provider.text+"|"+("public" if desk.github.session_token!="" else "full")).sha256_text()

func refresh():
 var data=desk.read_json(folder()+"/history.json")
 var saved=FileAccess.file_exists(folder()+"/session.json")
 reset.visible=saved
 transcript.clear()
 if data.get("messages",[]).is_empty():
  transcript.add_text("Understand this change\n\nCreate a side-by-side comparison, follow the code across environments and ask what happens next.\n\nYour first request opens one "+provider.text+" conversation for this PR. Returning to the folder keeps the same conversation.")
 for msg in data.get("messages",[]):
  transcript.push_color(Color("92d6bc"))
  transcript.add_text(msg.question+"   /   "+msg.head.left(8)+"\n")
  transcript.pop()
  transcript.add_text(msg.answer+"\n\n")
 build.text="Update overview" if desk.mapping.has(url) or not desk.library else "Create overview"
 status.text="Shares PR details, diff, current board outline and your question with "+provider.text+"."
 if saved:status.text="Reuses this PR conversation. "+status.text
 if account=="":status.text="Sign in to GitHub to use an agent."
 for b in [build,send,reset,provider]:b.disabled=job!="" or account==""
 config.shortcut.disabled=job!=""
 if not config.ready_to_send():
  build.disabled=true
  send.disabled=true
  status.text="Check generation settings for "+provider.text+" availability."
 sign_in.visible=false
 if provider.text=="Claude" and account!="" and job=="" and claude_state!="connected":
  build.disabled=true
  send.disabled=true
  match claude_state:
   "checking":status.text="Checking Claude Code on this computer…"
   "missing":status.text="Install Claude Code to sign in on this computer."
   "unknown":status.text="Could not verify Claude Code. Check claude auth status."
   "offline":
    sign_in.visible=true
    sign_in.disabled=login_pid>0 and OS.is_process_running(login_pid)
    status.text="Complete sign-in in your browser." if sign_in.disabled else "Claude Code is signed out. Sign in here or run claude auth login."

func submit(render,forget=false):
 if job!="" or account=="" or account!=desk.login_seen:return
 if not forget and not config.ready_to_send():return
 if not forget and provider.text=="Claude" and claude_state!="connected":return
 var text=question.text.strip_edges()
 if text=="" and not render and not forget:
  question.grab_focus()
  return
 if text=="":text="Explain this PR and build the visual overview."
 var script=desk.root.path_join("pr_agent.py")
 if not FileAccess.file_exists(script):
  status.text="Install the Papertrail Python bridge beside the executable."
  return
 job=folder()+"/job-"+str(Time.get_ticks_usec())
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(job))
 var file=FileAccess.open(job+"/request.json",FileAccess.WRITE)
 if file==null:
  job=""
  status.text="Cannot create the local request."
  return
 file.store_string(JSON.stringify({"settings":config.settings(),"board":desk.current,"account":account,"provider":provider.text,"url":url,"build":render,"reset":forget,"question":text,"public":desk.github.session_token!=""}))
 file.close()
 pid=OS.create_process("pythonw.exe",[script,ProjectSettings.globalize_path(job)],false)
 if pid<0:
  finish({"error":"Python 3.12 is required. Add pythonw.exe to PATH."})
  return
 refresh()
 status.text="Starting "+provider.text+"…"

func _process(delta):
 if probe.is_started() and not probe.is_alive():
  var prior=claude_state
  claude_state=probe.wait_to_finish()
  if claude_state=="connected" and not config.ready_to_send() and prior!="connected":config.discover()
  if visible and provider.text=="Claude" and job=="":refresh()
 if visible and provider.text=="Claude" and job=="" and claude_state!="connected" and Time.get_ticks_msec()>=next_probe:
  check_login()
 if account!="" and account!=desk.login_seen and visible:hide()
 if job=="":return
 timer+=delta
 if timer<.2:return
 timer=0
 var progress=desk.read_json(job+"/progress.json")
 if progress.has("text"):status.text=progress.text
 if FileAccess.file_exists(job+"/result.json"):
  finish(desk.read_json(job+"/result.json"))
 elif not OS.is_process_running(pid):
  finish({"error":"Agent stopped. Check Python dependencies and provider access."})

func finish(result):
 var previous=job.get_base_dir()
 for file in ["request.json","progress.json","result.json"]:
  DirAccess.remove_absolute(ProjectSettings.globalize_path(job.path_join(file)))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(job))
 job=""
 if account!=desk.login_seen or previous!=folder():return
 refresh()
 if result.has("error"):
  status.text=result.error
  if "Authentication required" in result.error:
   status.text+=" Sign in with Claude Code or Codex, then retry."
   check_login()
  return
 question.clear()
 if result.get("project","")!="" and visible:
  var id=result.project
  desk.poll()
  desk.mapping[url]=id
  desk.enter_folder(id)
  show()
  refresh()
