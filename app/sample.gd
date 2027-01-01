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
const KINDS := {"branch":"", "remote":"", "tag":"tag: ", "worktree":"worktree: "}
var live := false
var chooser := false
var working := 0
var graph := {"rows":[], "lanes":1}
var commits := []
var trees := []
var paths := []
var codes := {}
var branch := ""
var pinned_oid := ""

func _init():
	relayout()

func relayout():
	if live:
		graph = Lanes.layout(commits,commits[head].oid if head >= 0 else "")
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

func search_text(id: int) -> String:
	var names := labels(id).map(func(ref): return KINDS[ref.kind]+ref.name)
	if live and id >= 0 and id == head:
		names.push_front("HEAD")
	return hash_for(id)+"   "+subject(id)+("" if names.is_empty() else "   ·   "+"  ".join(names))

func attach(snapshot):
	live = true
	select(-1)
	update_repo(snapshot)

func update_repo(snapshot):
	commits = snapshot.commits
	trees = snapshot.get("trees",[])
	paths = snapshot.files
	branch = snapshot.label
	chooser = snapshot.get("chooser",false)
	working = snapshot.working.size()
	head = commits.find_custom(func(c): return c.oid == snapshot.get("head",""))
	relayout()
	if pinned_oid.is_empty():
		set_changes(snapshot.working)
	else:
		# A branch switch can move the selected patch outside the recent log.
		revision = commits.find_custom(func(c): return c.oid == pinned_oid)
		if revision < 0:
			revision = commits.size()

func set_changes(entries):
	codes.clear()
	for pair in entries:
		codes[pair[0]] = pair[1]

func end_id():
	return commits.size() if live else 96

var tree := 0
var head := 0
var revision := 0
var file := ""
var mode := "Graph"
var missing := ""
var generation := 0
var lines := ""

func subject(id: int) -> String:
	if live:
		if id < 0:
			return "%d changed" % working if working else "Clean"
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

func switch_tree():
	generation += 1
	tree = 1 - tree
	head = 0
	revision = 0
	missing = ""
	file = ""
	mode = "Graph"
	lines = ""
	relayout()

func select(id: int):
	generation += 1
	if live and id < commits.size():
		pinned_oid = "" if id < 0 else commits[id].oid
	revision = id
	mode = "Graph"
	file = ""

func request(path: String, tab: String) -> int:
	generation += 1
	file = path
	mode = tab
	lines = "Loading…"
	return generation

func receive(ticket: int, body: String):
	if ticket == generation:
		lines = body

func remove_local():
	if mode == "File":
		generation += 1
		missing = file
		lines = "Missing file · " + file

func sample() -> String:
	if mode == "File" and file == missing:
		return "Missing file · " + file
	var body := PackedStringArray()
	for i in 24:
		if mode == "Diff":
			body.append("@@ -%d,3 +%d,3 @@  %s   %s" % [i*3+1, i*3+1, file, hash_for(revision)])
			body.append("  func show_row_%d():" % i)
			body.append("-     scroll_to(0)")
			body.append("+     scroll_to(selected_row + %d)" % i)
		else:
			body.append("# %s  /  section %d" % [file, i+1])
			body.append("func show_row_%d():" % i)
			body.append("    scroll_to(selected_row + %d)" % i)
		body.append("")
	return "\n".join(body)
