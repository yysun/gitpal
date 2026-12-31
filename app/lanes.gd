# Assign graph lanes in one pass. Each row carries every line that crosses it,
# so any row draws on its own. Commits must arrive with children before parents.
extends RefCounted

# Lane 0 waits for HEAD from the top. Until a listed commit joins it, that wait
# is the link from the working tree ("pending"), not history.
static func layout(commits: Array, head := "") -> Dictionary:
	var waiting := [head] if head else []
	var pending := head != ""
	var rows := []
	var lanes := 1
	for commit in commits:
		var lane := waiting.find(commit.oid)
		if lane < 0:
			lane = vacant(waiting)
		var row := {"lane":lane, "up":[], "through":[], "down":[], "pending":pending}
		for k in waiting.size():
			if waiting[k] == commit.oid:
				row.up.append(k)
				waiting[k] = ""
			elif waiting[k]:
				row.through.append(k)
		if commit.oid == head:
			pending = false
		for n in commit.parents.size():
			var parent = commit.parents[n]
			var via := lane if n == 0 else waiting.find(parent)
			if via < 0:
				via = vacant(waiting, lane)
			waiting[via] = parent
			row.down.append(via)
			if via == 0:
				pending = false
		lanes = maxi(lanes,waiting.size())
		rows.append(row)
	return {"rows":rows, "lanes":lanes}

static func vacant(waiting: Array, taken := -1) -> int:
	for k in waiting.size():
		if waiting[k] == "" and k != taken:
			return k
	waiting.append("")
	return waiting.size()-1
