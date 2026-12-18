extends RefCounted
## Pure grouping. Keep the order supplied by the feed except for explicit stack positions.


static func group_rows(rows, group_by_author):
	if group_by_author:
		var authors = {}
		for r in rows:
			var name = r.author.login if r.author != null else "deleted"
			if not authors.has(name):
				authors[name] = []
			authors[name].append(r)
		return authors.values()
	var heads = {}
	for r in rows:
		if r.get("headRepository") != null:
			var key = r.headRepository.nameWithOwner + ":" + r.headRefName
			heads[key] = r.url if not heads.has(key) else ""
	var parent = {}
	for r in rows:
		if r.has("baseRefName"):
			var id = heads.get(r.repository.nameWithOwner + ":" + r.baseRefName, "")
			if id != "":
				parent[r.url] = id
	var groups = {}
	for r in rows:
		var k = r.get("stack_id", r.get("group", r.url))
		var seen = []
		while parent.has(k) and not k in seen:
			seen.append(k)
			k = parent[k]
		if not groups.has(k):
			groups[k] = []
		groups[k].append(r)
	for group in groups.values():
		if group[0].has("stack_id"):
			group.sort_custom(func(a, b): return a.position < b.position)
	return groups.values()


## Filters choose the stacks to include. Context rows stay with their selected PR.
static func select_rows(inventory, selected_repo, mode, login_seen):
	var entries = []
	var selected_stacks = {}
	for r in inventory:
		if r.get("context_only", false):
			continue
		if selected_repo != "" and selected_repo != r.repository.nameWithOwner:
			continue
		if mode == "Reviews" and not r.requested:
			continue
		if mode == "My PRs" and (r.author == null or r.author.login != login_seen):
			continue
		entries.append(r)
		if r.has("stack_id"):
			selected_stacks[r.stack_id] = true
	if not selected_stacks.is_empty():
		for r in inventory:
			if selected_stacks.has(r.get("stack_id")) and not entries.has(r):
				entries.append(r)
	return entries
