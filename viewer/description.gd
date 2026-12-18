extends RichTextLabel

const HEIGHT = 1180
var repo_url = ""
var hovered = ""
var starts = [0]
var inline = RegEx.new()
var tags = RegEx.new()
var mono = SystemFont.new()

func _ready():
 get_viewport().notify_mouse_entered()
 scroll_active = false
 meta_hover_started.connect(func(url): hovered = url)
 meta_hover_ended.connect(func(_url): hovered = "")
 size = Vector2(1048, HEIGHT)
 mono.font_names = PackedStringArray(["Consolas", "Menlo", "DejaVu Sans Mono"])
 add_theme_color_override("default_color", Color("242c2d"))
 add_theme_font_size_override("normal_font_size", 37)
 add_theme_font_size_override("bold_font_size", 37)
 tags.compile(r'(?i)<img\b[^>]*?\balt="([^"]*)"[^>]*>|</?[a-z][a-z0-9-]*(?:\s[^>]*)?/?>')
 inline.compile(r"`([^`]+)`|\*\*(.+?)\*\*|!?\[([^]]*)\]\(([^)]+)\)|https?://[^\s<>]+|#\d+")

func prose(line):
 var start = 0
 for token in inline.search_all(line):
  add_text(line.substr(start, token.get_start() - start))
  start = token.get_end()
  if token.get_start(1) >= 0:
   push_font(mono, 35)
   push_bgcolor(Color("e7e2d4"))
   add_text(token.get_string(1))
   pop()
  elif token.get_start(2) >= 0:
   push_bold()
   add_text(token.get_string(2))
  else:
   var url = token.get_string(4) if token.get_start(4) >= 0 else token.get_string()
   var caption = token.get_string(3) if token.get_start(3) >= 0 else url
   if url.begins_with("#") and url.substr(1).is_valid_int():
    url = repo_url + "/issues/" + url.substr(1)
   if url.begins_with("https://") or url.begins_with("http://"):
    push_meta(url)
    push_color(Color("14618a"))
    add_text(caption)
    pop()
   else:
    add_text(caption)
    continue
  pop()
 add_text(line.substr(start))

func link_at(pixel):
 if not get_parent().get_rect().has_point(pixel): return ""
 var motion = InputEventMouseMotion.new()
 motion.position = pixel
 motion.global_position = pixel
 get_viewport().push_input(motion, true)
 return hovered

func render(markdown, repo):
 hovered = ""
 repo_url = "https://github.com/" + repo
 clear()
 starts = [0]
 var code = false
 var comment = false
 for raw in markdown.replace("\r","").split("\n"):
  var line = raw.strip_edges()
  if not code and (comment or line.begins_with("<!--")):
   comment = not line.contains("-->")
   continue
  if line.begins_with("~~~") or line.begins_with("```"):
   code = not code
   continue
  if not code and line.contains("<"):
   line = tags.sub(line, "$1 ", true).replace("&nbsp;", " ").strip_edges()
   if line.is_empty(): continue
  if code:
   var sign = raw.left(1)
   push_font(mono, 33)
   push_color(Color({"-":"962f29","+":"145638"}.get(sign,"263a42")))
   push_bgcolor(Color({"-":"ffdbce","+":"ceeeda"}.get(sign,"ebe7db")))
   add_text(raw if raw else " ")
   pop()
   pop()
   pop()
  elif line.is_empty():
   push_font_size(15)
   add_text(" \n")
   pop()
   continue
  elif line.begins_with("#") and line.lstrip("#").begins_with(" "):
   push_bold()
   push_font_size(47)
   push_color(Color("15574b"))
   add_text(line.lstrip("#").strip_edges())
   pop()
   pop()
   pop()
  else:
   if line.begins_with("- ") or line.begins_with("* "): line = "•  " + line.substr(2)
   prose(line)
  newline()
 size.y = get_content_height() + 40
 for i in range(1, get_line_count()):
  var y = get_line_offset(i)
  if y - starts.back() > HEIGHT:
   starts.append(get_line_offset(i - 1))
 return starts.size()

func show_page(index):
 hovered = ""
 position.y = -starts[index]
 get_parent().size.y = starts[index+1] - starts[index] if index+1 < starts.size() else HEIGHT
