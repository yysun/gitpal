# Stable sample IDs let updates prepend commits without disturbing a reader.
extends RefCounted

const FILES = ["src/navigation.gd", "src/workspace.gd", "src/graph.gd", "src/search.gd",
	"src/theme.gd", "test/navigation.gd", "test/search.gd", "README.md", "project.godot", "LICENSE"]
const SUBJECTS = ["Keep the selected commit in view", "Polish the worktree switcher",
	"Show branch labels on the graph", "Follow HEAD on launch", "Restore file scroll positions",
	"Trim the search index", "Highlight changed lines", "Add keyboard shortcuts",
	"Refresh the alpine theme", "Group files by folder", "Handle empty branches", "Update documentation"]
const AUTHORS = ["A. Chen", "S. Park", "M. Rivera", "Y. Sun"]
var tree := 0
var head := 0
var revision := 0
var file := ""
var mode := "Graph"
var missing := ""
var generation := 0
var lines := ""

func subject(id: int) -> String:
	if id < 0:
		return "Refresh workspace #%d" % -id
	if id % 12 == 2:
		return "Merge branch 'feature/graph' into main"
	return SUBJECTS[id % SUBJECTS.size()]

func hash_for(id: int) -> String:
	return "%07x" % ((0xf10c080 + id * 3974137 + tree * 53291) & 0xfffffff)

func files() -> Array:
	return FILES if tree == 0 else ["src/preview.gd", "README.md"]

func changes() -> Array:
	var paths := files()
	var result := []
	for i in mini(4, paths.size()):
		result.append(paths[posmod(revision + i, paths.size())])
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

func select(id: int):
	generation += 1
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
