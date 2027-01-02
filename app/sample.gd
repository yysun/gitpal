# Workspace selection model. Only standalone navigation tests omit a launch snapshot.

extends RefCounted

const FILES = ["src/navigation.gd", "src/workspace.gd", "src/graph.gd", "src/search.gd",
	"src/theme.gd", "test/navigation.gd", "test/search.gd", "README.md", "project.godot", "LICENSE"]
const SUBJECTS = ["Keep the selected commit in view", "Polish the worktree switcher",
	"Show branch labels on the graph", "Follow HEAD on launch", "Restore file scroll positions",
	"Trim the search index", "Highlight changed lines", "Add keyboard shortcuts",
	"Refresh the alpine theme", "Group files by folder", "Handle empty branches", "Update documentation"]
const AUTHORS = ["A. Chen", "S. Park", "M. Rivera", "Y. Sun"]
const Lanes = preload("res://lanes.gd")
const SIDES := {"conflicts":"Conflict", "staged":"Staged", "unstaged":"Unstaged"}
const KINDS := {"branch":"", "remote":"", "tag":"tag: ", "worktree":"worktree: "}
var live := false
var chooser := false
var working := 0
var others := [] # the other worktrees and their uncommitted files
var graph := {"rows":[], "lanes":1}
var ours := {} # the listed commits that HEAD contains, by id
var commits := []
var trees := []
var branches := []
var paths := []
var codes := {}
var branch := ""
var base := "" # the main branch
var comparisons := {}
var remote_action := "Fetch"
var pinned_oid := ""
var local := [] # the paths that differ in the working tree, whichever commit is selected
# The same paths as Commit lists them, and the status letter of each.
var found := {"conflicts":[], "staged":[], "unstaged":[]}
var letters := {"conflicts":{}, "staged":{}, "unstaged":{}}
# The open file or diff. It stays open while the graph shows, and remembers its own
# commit and the list it came from, because the selection can move on.
var content := {}
var reading := false
var wanted := {} # what the last request asked for

func _init():
	relayout()

func relayout():
	if live:
		graph = Lanes.layout(commits,commits[head].oid if head >= 0 else "")
		ours.clear()
		var at := {}
		for i in commits.size():
			at[commits[i].oid] = i
		var next := [head] if head >= 0 else []
		while not next.is_empty():
			var i: int = next.pop_back()
			if not ours.has(i):
				ours[i] = true
				for parent in commits[i].parents:
					if at.has(parent):
						next.append(at[parent])
		return
	# Every twelfth sample row merges a one-commit branch.
	var listed := []
	for id in range(head,end_id()):
		var phase := posmod(id,12)
		var parents := [str(id+2),str(id+1)] if phase == 2 else [str(id+1)]
		listed.append({"oid":str(id), "parents":parents})
	graph = Lanes.layout(listed)

# The working tree is row -1 of an open repository. Never index commits with it.
func first() -> int:
	return -1 if live and not chooser else head if not live else 0

func lane_row(id: int) -> Dictionary:
	return graph.rows[id if live else id-head]

func oid(id: int) -> String:
	return "" if id < 0 else commits[id].oid

func labels(id: int) -> Array:
	return commits[id].refs if live and id >= 0 else []

# Without a HEAD there is nothing to tell apart.
func in_head(id: int) -> bool:
	return not live or head < 0 or ours.has(id)

func branch_counts(name: String) -> String:
	var counts = comparisons.get(name)
	return "   %d↓ %d↑" % [counts.behind,counts.ahead] if counts != null else ""

# A worktree goes by its branch, which is also what the graph calls it.
func tree_title(tree: Dictionary) -> String:
	var held: String = tree.get("branch","")
	return held if held != "" else tree.name

# What a commit is labeled with. One branch gets one label, which also tells whether it is
# open here and which remotes have it at this commit.
func badges(id: int) -> Array:
	var refs := labels(id)
	var locals := refs.filter(func(ref): return ref.kind == "branch").map(func(ref): return ref.name)
	var here := []
	# The main branch, the open one and their remotes come before the rest, which may not fit.
	var key := trees.filter(func(t): return t.current).map(func(t): return t.get("branch",""))+[base]
	var main := []
	var result := []
	# Branches come before tags, whatever order Git names them in.
	for ref in KINDS.keys().reduce(func(found,kind): return found+refs.filter(func(r): return r.kind == kind),[]):
		var badge := {"name":ref.name, "kind":ref.kind, "current":false, "remotes":[], "edited":edited(ref)}
		match ref.kind:
			"branch":
				# Git can be forced to open a branch in two worktrees.
				badge.current = trees.any(func(t): return t.current and t.get("branch","") == ref.name)
				badge.remotes = refs.filter(func(r): return r.kind == "remote" and after_remote(r.name) == ref.name).map(func(r): return r.name.get_slice("/",0))
			"remote":
				if after_remote(ref.name) in locals:
					continue
			"worktree":
				# The branch label already stands for a worktree that has one.
				if not trees.any(func(t): return t.name == ref.name and t.get("branch","") == ""):
					continue
		if badge.current:
			here.append(badge)
		elif (ref.kind == "branch" and ref.name in key) or (ref.kind == "remote" and after_remote(ref.name) in key):
			main.append(badge)
		else:
			result.append(badge)
	if id == head and here.is_empty():
		here.append({"name":"HEAD", "kind":"branch", "current":true, "remotes":[], "edited":not local.is_empty()})
	return here+main+result

# Whether the worktree that has this branch open, or a detached one, has uncommitted changes.
func edited(ref: Dictionary) -> bool:
	return ref.kind in ["branch","worktree"] and groups().any(func(tree): return tree.title == ref.name and not tree.paths.is_empty())

func after_remote(ref: String) -> String:
	return ref.substr(ref.find("/")+1)

func search_text(id: int) -> String:
	var names := labels(id).map(func(ref): return KINDS[ref.kind]+ref.name)
	if live and id >= 0 and id == head:
		names.push_front("HEAD")
	return hash_for(id)+"   "+subject(id)+("" if names.is_empty() else "   ·   "+"  ".join(names))

func attach(snapshot):
	live = true
	close()
	select(-1)
	update_repo(snapshot)

func update_repo(snapshot):
	commits = snapshot.commits
	trees = snapshot.get("trees",[])
	branches = snapshot.get("branches",[])
	paths = snapshot.files
	branch = snapshot.label
	base = snapshot.get("base","")
	comparisons = snapshot.get("comparisons",{})
	remote_action = "Fetch"
	var counts = snapshot.get("tracking")
	if counts != null and snapshot.get("destination") != null:
		if counts.behind > 0:
			remote_action = "Sync…" if counts.ahead > 0 else "Pull"
		elif counts.ahead > 0:
			remote_action = "Push"
	chooser = snapshot.get("chooser",false)
	# Status lists a file twice when it left the index but not the folder. Changes shows it once.
	var unique := {}
	for pair in snapshot.working:
		unique[pair[0]] = true
	local = unique.keys()
	working = local.size()
	others = snapshot.get("others",[]).map(func(tree):
		var seen := {}
		for pair in tree.working:
			seen[pair[0]] = pair[1]
		return {"root":tree.root, "title":tree.title, "failed":tree.failed, "codes":seen, "paths":seen.keys()})
	sort(snapshot.working)
	# The last list that held the open file tells what comes next once it is gone.
	if content.get("listed",false) and content.source == "" and file in listing():
		content.files = listing()
	head = commits.find_custom(func(c): return c.oid == snapshot.get("head",""))
	relayout()
	if pinned_oid.is_empty():
		set_changes(snapshot.working)
	else:
		# A branch switch can move the selected patch outside the recent log.
		revision = commits.find_custom(func(c): return c.oid == pinned_oid)
		if revision < 0:
			revision = commits.size()

# Sort status codes (index, then worktree) into groups. Partly staged files are in two.
func sort(entries):
	letters = {"conflicts":{}, "staged":{}, "unstaged":{}}
	for pair in entries:
		var code: String = pair[1]
		# Git lists a nested repository as a folder and would stage it as a bare link.
		if pair[0].ends_with("/"):
			continue
		if "U" in code or code in ["AA","DD"]:
			letters.conflicts[pair[0]] = "!"
			continue
		# A file staged as deleted and then created again has two entries, D. and ??.
		if code[0] not in ".?":
			letters.staged[pair[0]] = code[0]
		if code[1] != ".":
			letters.unstaged[pair[0]] = "U" if code == "??" else code[1]
	# Git lists untracked files last. VS Code sorts all of them by path.
	found = {}
	for group in letters:
		found[group] = letters[group].keys()
		found[group].sort()

func set_changes(entries):
	codes.clear()
	for pair in entries:
		codes[pair[0]] = pair[1]

func end_id():
	return commits.size() if live else 96

var tree := 0
var head := 0
var revision := 0
var file: String:
	get: return content.get("file","")
var mode: String:
	get: return content.kind if reading else "Graph"
var missing := ""
var generation := 0
var lines := ""
var markup = null

func subject(id: int) -> String:
	if live:
		if id < 0:
			return "%d uncommitted file%s" % [working,"" if working == 1 else "s"] if working else "No uncommitted changes"
		return commits[id].subject
	if id < 0:
		return "Refresh workspace #%d" % -id
	if id % 12 == 2:
		return "Merge branch 'feature/graph' into main"
	return SUBJECTS[id % SUBJECTS.size()]

func hash_for(id: int) -> String:
	if live:
		if id < 0:
			return "Working tree"
		return (pinned_oid if id == commits.size() else commits[id].oid).left(8)
	return "%07x" % ((0xf10c080 + id * 3974137 + tree * 53291) & 0xfffffff)

func files() -> Array:
	if live:
		return paths
	return FILES if tree == 0 else ["src/preview.gd", "README.md"]

func changes() -> Array:
	if live:
		return codes.keys()
	var sample_paths := files()
	var result := []
	for i in mini(4, sample_paths.size()):
		result.append(sample_paths[posmod(revision + i, sample_paths.size())])
	return result

# What Changes lists: the files of a commit, or the uncommitted ones of every worktree. Files of
# the open worktree and of a commit are paths. Those of another are [root, path]. A worktree's
# heading has no path, and the ones without changes share the last row.
func change_rows(folded := {}) -> Array:
	if not grouped():
		return changes()
	var result := []
	var clean := []
	for tree in groups():
		if tree.paths.is_empty() and not tree.failed:
			clean.append(tree.title)
			continue
		result.append([tree.root,""])
		if not folded.has(tree.root):
			result += tree.paths.map(func(path): return place(path,tree.root))
	if result and clean:
		result.append([CLEAN,", ".join(clean)])
	return result

const CLEAN := "clean"

func grouped() -> bool:
	return live and pinned_oid == "" and not others.is_empty()

# The open worktree comes first. Its root is empty.
func groups() -> Array:
	var title := ""
	for tree in trees:
		if tree.current:
			title = tree_title(tree)
	return [{"root":"", "title":title, "failed":false, "codes":codes, "paths":local}]+others

func group(root: String) -> Dictionary:
	for tree in groups():
		if tree.root == root:
			return tree
	return {"root":root, "title":"", "failed":true, "codes":{}, "paths":[]}

func place(path: String, root: String):
	return path if root == "" else [root,path]

func switch_tree():
	generation += 1
	tree = 1 - tree
	head = 0
	revision = 0
	missing = ""
	close()
	relayout()

func select(id: int):
	generation += 1
	if live and id < commits.size():
		pinned_oid = "" if id < 0 else commits[id].oid
	revision = id
	reading = false

# Show the graph. A file that is still being read no longer comes up.
func rest():
	generation += 1
	reading = false

func close():
	generation += 1
	content = {}
	reading = false
	lines = ""
	markup = null

# The selected commit, empty for the working tree. Rows shift, so never keep one.
func selected() -> String:
	return pinned_oid if live else str(revision)

func entry(path: String, kind: String, listed := false, side := "", root := "") -> Dictionary:
	# From Files it is the local file. From Changes it belongs to the commit listed there.
	# From Commit it is one half of the local changes, whichever commit is selected.
	# With a root it is a local file of another worktree.
	var pinned := side == "" and root == "" and (listed or kind == "Diff")
	return {"file":path, "kind":kind, "source":selected() if pinned else "", "side":side, "root":root,
		"label":SIDES[side] if side != "" else hash_for(revision) if pinned else group(root).title if root != "" else "Working tree",
		"listed":listed, "files":[] if not listed else group(root).paths if root != "" else changes() if side == "" else found[side], "failed":false}

func request(item: Dictionary) -> int:
	generation += 1
	wanted = item
	return generation

# Name and text change together, so an old diff never shows under a new name.
func receive(ticket: int, body: String, failed := false, formatted = null):
	if ticket == generation:
		content = wanted
		content.failed = failed and content.source != ""
		reading = true
		lines = clean(body)
		markup = formatted

# The editor drops carriage returns. Drop them first, or its text never equals this one.
func clean(body: String) -> String:
	return body.replace("\r","")

func holds(item: Dictionary) -> bool:
	return not content.is_empty() and not content.failed and ["file","kind","source","side","root"].all(func(k): return content[k] == item[k])

# What previous and next walk: a commit's files as opened, or the working tree's as they are now.
func listing(open := content) -> Array:
	return open.files if not live or open.source != "" else found[open.side] if open.side != "" else group(open.root).paths

# What a refresh has to read again: the open file, unless it belongs to a commit.
func followed() -> Dictionary:
	return {"path":file, "kind":content.kind.to_lower(), "side":content.side, "at":content.root} if content.get("source") == "" else {}

# The closest file before or after the open one that is still listed.
func beside(way: int, open := content) -> String:
	if not open.get("listed",false):
		return ""
	var now := listing(open)
	var i := now.find(open.file)
	if i >= 0:
		i += way
	else:
		# It has left the list. Its place is after the closest file before it that is still there.
		var earlier: Array = open.files.slice(0,open.files.find(open.file)).filter(func(path): return path in now)
		i = now.find(earlier.back()) if not earlier.is_empty() else -1
		if way > 0:
			i += 1
	return now[i] if i >= 0 and i < now.size() else ""

# The same file as full text or as a diff. An unchanged local file has no diff.
func has_other(open := content) -> bool:
	return open.kind == "Diff" or open.source != "" or open.file in (group(open.root).paths if live else local)

# Changes lists the same commit that the open file was picked from.
func follows() -> bool:
	return content.get("listed",false) and content.source == selected()

func remove_local():
	if mode == "File":
		generation += 1
		missing = file
		lines = "Missing file · " + file

func sample() -> String:
	if wanted.kind == "File" and wanted.file == missing:
		return "Missing file · " + missing
	var body := PackedStringArray()
	for i in 24:
		if wanted.kind == "Diff":
			body.append("@@ -%d,3 +%d,3 @@  %s   %s" % [i*3+1, i*3+1, wanted.file, wanted.label])
			body.append("  func show_row_%d():" % i)
			body.append("-     scroll_to(0)")
			body.append("+     scroll_to(selected_row + %d)" % i)
		else:
			body.append("# %s  /  section %d" % [wanted.file, i+1])
			body.append("func show_row_%d():" % i)
			body.append("    scroll_to(selected_row + %d)" % i)
		body.append("")
	return "\n".join(body)
