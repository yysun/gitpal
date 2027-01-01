# Headless contract checks. Optional arguments point to resolved colors objects,
# not complete theme files or extension manifests.
extends SceneTree

const Mapping = preload("res://vscode_theme.gd")
const Tokens = preload("res://design_tokens.gd")
var failures := 0

func check(ok: bool, reason: String):
	if not ok:
		failures += 1
		push_error(reason)

func _initialize():
	var script: Script = Tokens
	var defaults := script.get_script_constant_map()
	var all := {}
	for role in Mapping.ROLES:
		check(defaults.get(role) is Color,"Unknown color token "+role)
		all[Mapping.ROLES[role][0]] = "#123456"
	var mapped := Mapping.map_colors(all)
	for role in defaults:
		if defaults[role] is Color:
			check(mapped.get(role) == Color("123456"),"Missing color mapping "+role)
		elif role not in ["GRAPH_LANES","DIFF_LINE_BACKGROUNDS"]:
			check(not mapped.has(role),"Unexpected non-color override "+role)

	for bad in [null, false, 42, [], {}, "red", "ffffff", "#12", "#12345", "#12zzzz", " #123", "#123456789"]:
		check(Mapping.map_colors({"foreground":bad}).is_empty(),"Invalid color accepted: "+str(bad))
	check(Mapping.map_colors({"Foreground":"#fff","fontSize":24,"scmGraph.foreground6":"#fff"}).is_empty(),"Unknown or incorrectly cased key")

	var dark := Mapping.map_colors({
		"foreground":"#abc", "editor.foreground":"#102030", "menu.border":"#0000",
		"dropdown.border":"#abcd", "panel.border":"#abcdef80",
		"scmGraph.foreground1":"#a12", "scmGraph.foreground5":"#512",
		"diffEditor.removedLineBackground":"#ff000040",
	})
	check(dark.FOREGROUND == Color("aabbcc") and dark.EDITOR_FOREGROUND == Color("102030"),"Independent text roles")
	check(dark.MENU_BORDER == Color("00000000"),"Transparent direct role beats fallback")
	check(dark.DROPDOWN_BORDER == Color("aabbccdd") and dark.PANEL_BORDER == Color("abcdef80"),"Short and long alpha")
	check(dark.GRAPH_LANES[0] == Color("aa1122") and dark.GRAPH_LANES[4] == Color("551122"),"Graph endpoints")
	check(dark.DIFF_LINE_BACKGROUNDS["-"] == Color("ff000040"),"Removed line with alpha")
	dark.GRAPH_LANES[0] = Color.BLACK
	dark.DIFF_LINE_BACKGROUNDS["-"] = Color.BLACK

	var partial := Mapping.map_colors({
		"editor.background":"#fff", "scmGraph.foreground3":"#123",
		"diffEditor.insertedLineBackground":"invalid", "diffEditor.insertedTextBackground":"#1234",
		"editorWidget.background":"#eee", "gitDecoration.addedResourceForeground":"#187",
	})
	check(partial.PANEL_BACKGROUND == Color.WHITE and not partial.has("FOREGROUND"),"Sparse panel fallback")
	check(partial.BRANCH_ACCENT == Color("118877"),"Branch accent")
	check(partial.GRAPH_LANES.size() == 8,"All GitPal lanes remain present")
	for i in 8:
		check(partial.GRAPH_LANES[i] == (Color("112233") if i == 2 else Tokens.GRAPH_LANES[i]),"Lane %d" % i)
	check(partial.DIFF_LINE_BACKGROUNDS == {"+":Color("11223344"),"-":Tokens.DIFF_EDITOR_REMOVED_LINE_BACKGROUND,"@":Color("eeeeee")},"Diff prefix fallback")
	check(Tokens.GRAPH_LANES[0] == Tokens.TEXT_LINK_FOREGROUND and Mapping.map_colors({}).is_empty(),"Mapping must leave defaults unchanged")

	var gutter := Mapping.map_colors({"editorGutter.addedBackground":"#071","editorGutter.modifiedBackground":"#05d"})
	check(gutter.BRANCH_ACCENT == Color("007711") and gutter.WORKTREE_ACCENT == Color("0055dd"),"Gutter-only picker accents")
	var accents := Mapping.map_colors({
		"gitDecoration.addedResourceForeground":"#abc", "charts.green":"#123",
		"charts.blue":"#456", "editorGutter.modifiedBackground":"#def",
	})
	check(accents.BRANCH_ACCENT == Color("aabbcc") and accents.WORKTREE_ACCENT == Color("445566"),"Picker precedence")

	for path in OS.get_cmdline_user_args():
		var colors = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not colors is Dictionary or not colors.has("editor.background") or not colors.has("editor.foreground"):
			check(false,"Expected a resolved workbench fixture with editor colors")
			continue
		var palette := Mapping.map_colors(colors)
		for key in ["background","foreground"]:
			check(palette.get("EDITOR_"+key.to_upper()) == Color(colors["editor."+key]),"Fixture editor "+key)
		print(path.get_file()," mapped ",palette.size()," overrides")
	print("Theme mapping failures: ",failures)
	quit(1 if failures else 0)
