extends Node
## One file-based Python request. The worker publishes result.json atomically.
## A closed view can detach without delivering late results to another PR.

signal completed(result: Dictionary)
signal progress(message: String)

var directory = ""
var pid = -1
var timer = 0.0
var detached = false


func start(script, parent, request):
	directory = parent.path_join("job-" + Crypto.new().generate_random_bytes(12).hex_encode())
	var absolute = ProjectSettings.globalize_path(directory)
	if not FileAccess.file_exists(script):
		finish({"error": "Missing Papertrail Python files beside the executable."})
		return
	DirAccess.make_dir_recursive_absolute(absolute)
	var file = FileAccess.open(directory.path_join("request.json"), FileAccess.WRITE)
	if file == null:
		finish({"error": "Cannot create a request in the local app directory."})
		return
	file.store_string(JSON.stringify(request))
	file.close()
	pid = OS.create_process("pythonw.exe", [script, absolute], false)
	if pid < 0:
		finish({"error": "Python 3.12 is required. Add pythonw.exe to PATH."})


func _process(delta):
	if pid < 0:
		return
	timer += delta
	if timer < .2:
		return
	timer = 0.
	var result = directory.path_join("result.json")
	if FileAccess.file_exists(result) or not OS.is_process_running(pid):
		var data = (
			JSON.parse_string(FileAccess.get_file_as_string(result))
			if FileAccess.file_exists(result)
			else null
		)
		finish(
			(
				data
				if data is Dictionary
				else {"error": "Worker stopped. Check Python dependencies and GitHub access."}
			)
		)
		return
	var path = directory.path_join("progress.json")
	if not detached and FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and data.has("text"):
			progress.emit(data.text)


func finish(result):
	pid = -1
	for name in ["request.json", "progress.json", "result.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(directory.path_join(name)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(directory))
	if not detached:
		completed.emit(result)
	queue_free()
