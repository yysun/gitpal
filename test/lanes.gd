# Lane layout checks. Run headless with --path app --script ../test/lanes.gd.
extends SceneTree

const Lanes = preload("res://lanes.gd")
var failed := false

func check(value, reason):
	if not value:
		failed = true
		push_error(reason)

# "a:b,c" is commit a with parents b and c.
func graph(text: String, head := "") -> Dictionary:
	var commits := []
	for part in text.split(" "):
		var pair := part.split(":")
		commits.append({"oid":pair[0], "parents":Array(pair[1].split(",",false))})
	var result := Lanes.layout(commits,head)
	trace(commits,result.rows)
	return result

# Follow every line down the drawn rows and confirm it ends at its parent.
func trace(commits, rows):
	for i in commits.size():
		for n in commits[i].parents.size():
			var lane = rows[i].down[n]
			var end := -1
			for j in range(i+1,rows.size()):
				if lane in rows[j].up:
					end = j
					break
				check(lane in rows[j].through,"broken line from "+commits[i].oid)
			var parent = commits.find_custom(func(c): return c.oid == commits[i].parents[n])
			check(end == parent,"%s should reach %s" % [commits[i].oid,commits[i].parents[n]])

func _initialize():
	var g := graph("a:b b:c c:","a")
	check(g.lanes == 1 and g.rows[0].pending and not g.rows[1].pending,"linear")
	g = graph("m:a,s s:b a:b b:","m")
	check(g.lanes == 2 and g.rows.map(func(r): return r.lane) == [0,1,0,0],"fork and merge")
	check(graph("o:a,b,c a:r b:r c:r r:","o").lanes == 3,"octopus")
	graph("a:b x:y b: y:","a")
	g = graph("a:gone x:b b:lost,gone","a")
	check(g.rows[2].through == [0],"unlisted parent runs on")
	g = graph("t:u u:h h:p p:","h")
	check(g.rows[0].lane == 1 and g.rows[2].lane == 0 and g.rows[1].pending and g.rows[2].up == [0,1],"HEAD below a branch")
	g = graph("t:u,h u:h h:","h")
	check(g.rows[0].pending and not g.rows[1].pending,"merge of HEAD is real history")
	var tips := ""
	for i in 12:
		tips += "t%d:r " % i
	check(graph(tips+"r:","t0").lanes == 12,"many lanes")
	check(graph("a:b,b b:","a").rows.size() == 2,"repeated parent")
	badges()
	widths()
	if not failed:
		print("PASS lanes")
	quit(1 if failed else 0)

# Labels: one for each branch, whatever else has it.
func badges():
	var d = preload("res://sample.gd").new()
	var commit = func(oid,parents,refs): return {"oid":oid, "parents":parents, "subject":oid, "author":"", "refs":refs.map(func(r): return {"kind":r[0],"name":r[1]})}
	var tree = func(name,branch,current): return {"name":name, "branch":branch, "current":current, "path":name}
	var snapshot = {"label":"", "files":[], "working":[], "head":"b", "trees":[tree.call("main folder","main",true),tree.call("agent","fix/one",false),tree.call("loose","",false)],
		"commits":[commit.call("x",["a"],[["worktree","agent"],["branch","fix/one"],["remote","origin/one"]]),
			commit.call("b",["a"],[["remote","origin/main"],["tag","v1"],["branch","main"],["remote","up/main"]]),
			commit.call("a",["gone"],[["remote","origin/solo"],["worktree","loose"]])]}
	d.attach(snapshot)
	var seen = func(id): return d.badges(id).map(func(b): return [b.name,b.kind,b.current,b.remotes])
	check(seen.call(0) == [["fix/one","branch",false,[]],["origin/one","remote",false,[]]],"a worktree goes by its branch")
	check(seen.call(1) == [["main","branch",true,["origin","up"]],["v1","tag",false,[]]],"the open branch comes first, with its remotes")
	snapshot.base = "solo"
	snapshot.commits[2].refs.push_front({"kind":"branch","name":"agent/x"})
	d.update_repo(snapshot)
	check(seen.call(2).map(func(b): return b[0]) == ["origin/solo","agent/x","loose"],"the main branch's remote comes before other branches")
	snapshot.commits[2].refs.append({"kind":"branch","name":"solo"})
	check(seen.call(2)[0] == ["solo","branch",false,["origin"]],"the main branch comes before other branches")
	snapshot.commits[2].refs.pop_back()
	snapshot.commits[2].refs.pop_front()
	check(seen.call(2) == [["origin/solo","remote",false,[]],["loose","worktree",false,[]]],"a detached worktree keeps its folder name")
	check([0,1,2].map(d.in_head) == [false,true,true],"commits that HEAD contains")
	check(snapshot.trees.map(d.tree_title) == ["main","fix/one","loose"],"tab names")
	snapshot.trees.append(tree.call("loose","topic",false))
	snapshot.trees.push_front(tree.call("second","main",false))
	d.update_repo(snapshot)
	check(seen.call(1)[0] == ["main","branch",true,["origin","up"]] and seen.call(1).size() == 2,"the open branch is also open elsewhere")
	check(seen.call(2).size() == 2,"a folder name shared with a branch's worktree")
	snapshot.trees.pop_front()
	snapshot.trees[0].branch = ""
	d.update_repo(snapshot)
	check(seen.call(1)[0] == ["HEAD","branch",true,[]] and seen.call(1)[1] == ["main","branch",false,["origin","up"]],"detached HEAD")
	snapshot.head = ""
	d.update_repo(snapshot)
	check([0,1,2].map(d.in_head) == [true,true,true],"nothing steps back without a HEAD")
	check(d.subject(-1) == "No uncommitted changes","clean")
	check(d.badges(1).all(func(b): return not b.edited),"no dots when clean")
	snapshot.others = [{"root":"/x", "title":"fix/one", "failed":false, "working":[["a",".M"]]},{"root":"/y", "title":"v1", "failed":false, "working":[["a",".M"]]}]
	d.update_repo(snapshot)
	check(d.badges(0).map(func(b): return b.edited) == [true,false],"a dot on the branch with uncommitted changes")
	check(d.badges(1).all(func(b): return not b.edited),"a tag has no dot")
	snapshot.working = [["a","D."],["a","??"]]
	d.update_repo(snapshot)
	check(d.subject(-1) == "1 uncommitted file","one file listed twice")

# Every label of a commit shows, if only as an icon (0).
func widths():
	var p = preload("res://panel.gd").new()
	var ref = func(name): return {"name":name, "current":false, "remotes":[], "edited":false}
	var long := "claude/a-rather-long-branch-name-1234567"
	var short: float = p.badge_width(ref.call("main"))
	check(p.badge_widths([],300) == [],"no labels")
	check(p.badge_widths([ref.call("main"),ref.call(long)],2000) == [short,p.badge_width(ref.call(long))],"full names when they fit")
	var shared: Array = p.badge_widths([ref.call(long),ref.call("main"),ref.call(long)],300)
	check(shared[1] == short and shared[0] == shared[2] and is_equal_approx(shared[0]+shared[1]+shared[2]+18,300),"long names share the room")
	check(p.badge_widths([ref.call(long),ref.call(long),ref.call(long)],140).slice(1) == [0.0,0.0],"the last labels become icons")
	p.free()
