extends RefCounted
## Local project discovery and the request/acknowledgement protocol used by desk.py.

var ids = []
var nonce = ""
var versions = {}
var displayed_versions = null


func read_json(path):
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


func scene(root, id):
	return read_json(root.path_join("projects/" + id + "/scene.json"))


func scan(root):
	var file = FileAccess.open(root.path_join("alive"), FileAccess.WRITE)
	if file:
		file.store_string(str(OS.get_process_id()))
		file.close()
	ids = []
	versions = {}
	var directory = root.path_join("projects")
	if not DirAccess.dir_exists_absolute(directory):
		return
	for id in DirAccess.get_directories_at(directory):
		var metadata = scene(root, id)
		if not metadata.has("version") or not metadata.has("title"):
			continue
		ids.append(id)
		versions[id] = metadata.version
	ids.sort()


func consume_changes():
	if versions == displayed_versions:
		return false
	displayed_versions = versions
	return true


func skip_request(root):
	nonce = read_json(root.path_join("open.json")).get("nonce", "")


func take_request(root):
	var request = read_json(root.path_join("open.json"))
	var incoming = request.get("nonce", "")
	var id = request.get("id", "")
	if incoming == "" or incoming == nonce or id not in ids:
		return ""
	nonce = incoming
	return id


func acknowledge(root, current, version, page_count):
	var state = FileAccess.open(root.path_join("active.json"), FileAccess.WRITE)
	if state:
		state.store_string(
			JSON.stringify({"project": current, "version": version, "pages": page_count, "nonce": nonce})
		)


func local_folders(root, projects, selected_repo):
	var local_repos = {}
	var mapping = {}
	var local_rows = []
	for id in projects:
		var d = scene(root, id)
		if not d.has("title"):
			continue
		var url = d.get("pull_url", "local:" + id)
		if url.begins_with("https://github.com/"):
			var name = url.trim_prefix("https://github.com/").split("/pull/")[0]
			local_repos[name] = true
			if selected_repo != "" and selected_repo != name:
				continue
		elif selected_repo != "":
			continue
		if not mapping.has(url) or id.begins_with("pr-"):
			mapping[url] = id
		mapping["local:" + id] = id
		local_rows.append(
			{"url": "local:" + id, "pull_url": url, "title": d.title, "group": d.get("stack_id", url)}
		)
	return {"repos": local_repos, "rows": local_rows, "mapping": mapping}
