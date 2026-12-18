extends Node

var badge: Button
var panel := PanelContainer.new()
var headline := Label.new()
var detail := Label.new()
var action := Button.new()
var retry := Button.new()
var worker := Thread.new()
var http := HTTPRequest.new()
var interval := 0.0
var state := "checking"
var account := ""
var dismissed := false
var cli := ""
const CLIENT_ID = "Ov23lieAzJPBHXB6HfyI"
var session_token := ""
var device := HTTPRequest.new()
var device_code := ""
var user_code := ""
var delay := 5.0
var expires := 0
var busy := false

func mount(layer, bar):
 badge = Button.new()
 badge.text = "GitHub …"
 badge.pressed.connect(toggle)
 bar.add_child(badge)
 var center := CenterContainer.new()
 center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 center.mouse_filter = Control.MOUSE_FILTER_IGNORE
 layer.add_child(center)
 center.add_child(panel)
 var paper := StyleBoxFlat.new()
 paper.bg_color = Color("fff3d4")
 paper.set_corner_radius_all(10)
 paper.set_content_margin_all(26)
 paper.shadow_size = 16
 paper.shadow_color = Color("00000055")
 panel.add_theme_stylebox_override("panel",paper)
 var body := VBoxContainer.new()
 body.add_theme_constant_override("separation",14)
 panel.add_child(body)
 var strip := HBoxContainer.new()
 body.add_child(strip)
 var icon := TextureRect.new()
 icon.texture = preload("res://icon.svg")
 icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
 icon.custom_minimum_size = Vector2(64,64)
 strip.add_child(icon)
 var tag := Label.new()
 tag.text = "   PAPERTRAIL     /     GITHUB"
 tag.add_theme_color_override("font_color",Color("11705f"))
 strip.add_child(tag)
 headline.add_theme_font_size_override("font_size",25)
 for label in [headline,detail]:
  label.add_theme_color_override("font_color",Color("192e36"))
  body.add_child(label)
 detail.custom_minimum_size.x = 440
 detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 var row := HBoxContainer.new()
 body.add_child(row)
 action.pressed.connect(start_login)
 action.add_theme_stylebox_override("normal",desk_style())
 row.add_child(action)
 retry.text = "Check again"
 retry.pressed.connect(check)
 row.add_child(retry)
 var close := Button.new()
 close.text = "Back to desk"
 close.pressed.connect(toggle)
 row.add_child(close)
 panel.hide()
 add_child(device)
 device.max_redirects = 0
 device.timeout = 15
 device.request_completed.connect(device_result)
 add_child(http)
 http.timeout = 10
 http.max_redirects = 0
 http.request_completed.connect(token_result)
 check()

func desk_style():
 var style := StyleBoxFlat.new()
 style.bg_color=Color("116b5a")
 style.set_content_margin_all(10)
 style.set_corner_radius_all(5)
 return style

func toggle():
 dismissed = panel.visible
 panel.visible = not dismissed
 if panel.visible: check()

func find_cli():
 if "--browser-login" in OS.get_cmdline_user_args():return ""
 var paths := [OS.get_environment("ProgramFiles").path_join("GitHub CLI"),OS.get_environment("LOCALAPPDATA").path_join("Programs/GitHub CLI")]
 paths.append_array(OS.get_environment("PATH").split(";",false))
 for folder in paths:
  var path = folder.strip_edges().trim_prefix('"').trim_suffix('"').path_join("gh.exe").simplify_path()
  if path.is_absolute_path() and path.get_base_dir()!=OS.get_executable_path().get_base_dir() and FileAccess.file_exists(path):
   return path
 return ""

func token():
 if session_token!="":return session_token
 if "--browser-login" in OS.get_cmdline_user_args():return ""
 var value = OS.get_environment("GH_TOKEN")
 return value if value!="" else OS.get_environment("GITHUB_TOKEN")

func check():
 if busy:return
 if worker.is_started() or http.get_http_client_status()!=HTTPClient.STATUS_DISCONNECTED:return
 interval = 15
 retry.disabled = true
 cli = find_cli()
 if token()!="":
  var err = http.request("https://api.github.com/user",["Authorization: Bearer "+token(),"User-Agent: Papertrail"])
  if err!=OK: display("offline")
 elif cli=="":
  display("login")
 elif worker.start(probe.bind(cli))!=OK:
  display("offline")

func probe(path):
 var output := []
 var status = OS.execute(path,["api","--hostname","github.com","user","--jq",".login"],output,true,false)
 var result = "".join(output).strip_edges()
 if status==0 and result!="" and not result.contains("\n"):return ["connected",result]
 if result.contains("401") or result.contains("gh auth login") or result.contains("GH_TOKEN"):return ["login",""]
 return ["offline",""]

func token_result(result,code,_headers,data):
 if result==HTTPRequest.RESULT_SUCCESS and code==200:
  var user = JSON.parse_string(data.get_string_from_utf8())
  if user is Dictionary and user.get("login","")!="":
   display("connected",user.login)
   return
 if code==401:session_token=""
 display("login" if code==401 else "offline")

func display(next,login=""):
 var was_connected = state=="connected"
 state = next
 account = login
 retry.disabled = false
 action.visible = state=="login"
 badge.text = "@"+login if state=="connected" else "GitHub · Connect"
 match state:
  "connected":
   headline.text = "Connected as @"+login
   detail.text = "GitHub verified this account using "+("Papertrail for this session." if session_token!="" else ("your environment token." if token()!="" else "GitHub CLI."))+" Repository access depends on your permissions."
   if not was_connected: panel.hide()
   dismissed = false
  "login":
   headline.text = "Connect GitHub"
   detail.text = "Continue in your browser with a one-time code. Papertrail checks your public GitHub identity for this session. No CLI required."
   action.text = "Sign in with GitHub"
  "offline":
   headline.text = "GitHub could not be reached"
   detail.text = "Check your network or GitHub access. Papertrail will retry automatically. Local folders are available."
 if state!="connected" and not dismissed:panel.show()
 panel.reset_size()
 interval = 300 if state=="connected" else (5 if panel.visible else 60)

func start_login():
 if busy:
  if user_code!="":
   DisplayServer.clipboard_set(user_code)
   OS.shell_open("https://github.com/login/device")
  return
 if worker.is_started() or retry.disabled:return
 busy=true
 retry.visible=false
 action.disabled=true
 headline.text="Connecting to GitHub…"
 detail.text="Requesting a one-time code."
 send_device()

func send_device():
 var form={"client_id":CLIENT_ID}
 var url="https://github.com/login/device/code"
 if device_code!="":
  url="https://github.com/login/oauth/access_token"
  form["device_code"]=device_code
  form["grant_type"]="urn:ietf:params:oauth:grant-type:device_code"
 var err=device.request(url,["Accept: application/json","Content-Type: application/x-www-form-urlencoded","User-Agent: Papertrail"],HTTPClient.METHOD_POST,HTTPClient.new().query_string_from_dict(form))
 interval=30
 if err!=OK:finish_device("Unable to reach GitHub. Try again.")

func finish_device(message):
 busy=false
 device_code=""
 user_code=""
 retry.visible=true
 action.disabled=false
 if message=="":
  headline.text="Checking account…"
  detail.text=""
  action.hide()
  check()
 else:
  display("login")
  detail.text=message
  interval=60

func device_result(result,code,_headers,data):
 if not busy:return
 var response=JSON.parse_string(data.get_string_from_utf8()) if result==HTTPRequest.RESULT_SUCCESS and code==200 else null
 if not response is Dictionary:
  finish_device("Unable to reach GitHub. Try again.")
  return
 if device_code=="" and response.has("device_code") and response.has("user_code"):
  device_code=response.device_code
  user_code=response.user_code
  delay=maxf(5,float(response.get("interval",5)))
  expires=Time.get_ticks_msec()+int(response.get("expires_in",900))*1000
  interval=delay
  headline.text=user_code
  detail.text="Code copied. Paste it at github.com/login/device and authorize Papertrail. This window updates automatically."
  action.text="Copy & reopen GitHub"
  action.disabled=false
  if DisplayServer.get_name()!="headless":start_login()
 elif response.has("access_token"):
  session_token=response.access_token
  finish_device("")
 elif response.get("error") in ["authorization_pending","slow_down"]:
  if response.error=="slow_down":delay+=5
  interval=delay
 else:
  finish_device("GitHub did not authorize this session. Start again to get a new code.")

func _process(delta):
 if worker.is_started() and not worker.is_alive():
  var answer = worker.wait_to_finish()
  display(answer[0],answer[1])
 if busy:
  interval-=delta
  if device_code!="" and Time.get_ticks_msec()>=expires:
   device.cancel_request()
   finish_device("Code expired. Sign in again.")
  elif interval<=0 and device.get_http_client_status()==HTTPClient.STATUS_DISCONNECTED:send_device()
  return
 interval -= delta
 if interval<=0:check()

func _exit_tree():
 if worker.is_started():worker.wait_to_finish()
