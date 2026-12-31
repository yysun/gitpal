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
	if not failed:
		print("PASS lanes")
	quit(1 if failed else 0)
