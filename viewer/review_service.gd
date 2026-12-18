extends Node
## Repository setup and diff requests never create or resume an ACP session.

signal ready_for_desk(project_id: String)
signal problem(message: String)
signal index_changed(repo: String)

const Job = preload("res://python_job.gd")
var desk
var running
var warming = {}
var profiles = {}
var status = ""
var generation = 0


func key_for(repo):
	return desk.login_seen + "/" + repo.to_lower()


func start_job(job, data):
	data.account = desk.login_seen
	data.public = desk.github.session_token != ""
	add_child(job)
	job.start(desk.root.path_join("review_worker.py"), "user://reviews", data)


func describe(repo):
	var key = key_for(repo)
	if warming.has(key):
		return repo + "   ·   Indexing repository…"
	if not profiles.has(key):
		return repo
	var profile = profiles[key]
	if profile.has("error"):
		return repo + "   ·   " + profile.error
	return (
		"%s   ·   %d documents   ·   %d path rules   ·   %s"
		% [repo, profile.markdown, profile.roots, profile.revision.left(8)]
	)


func onboard(repo, refresh = false):
	if desk.login_seen == "" or not repo.contains("/"):
		return
	var key = key_for(repo)
	if warming.has(key) or (not refresh and profiles.has(key)):
		return
	var job = Job.new()
	warming[key] = job
	job.completed.connect(
		func(result):
			warming.erase(key)
			profiles[key] = result
			index_changed.emit(repo)
	)
	index_changed.emit(repo)
	start_job(job, {"repository": repo, "refresh": refresh})


func detach():
	generation += 1
	if running:
		running.detached = true
	running = null
	status = ""


func load_diff(url):
	detach()
	var ticket = generation
	var login = desk.login_seen
	var repo = url.trim_prefix("https://github.com/").get_slice("/pull/", 0)
	var key = key_for(repo)
	if warming.has(key):
		status = "Indexing repository…"
		await warming[key].completed
		if ticket != generation or login != desk.login_seen:
			return
	status = "Reading file changes…"
	running = Job.new()
	running.progress.connect(func(text): status = text)
	running.completed.connect(
		func(result):
			running = null
			if login != desk.login_seen:
				return
			if result.has("project"):
				ready_for_desk.emit(result.project)
			else:
				status = result.get("error", "Could not read the file changes.")
				problem.emit(status)
	)
	start_job(running, {"url": url})
