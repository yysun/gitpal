# Headless theme resolution and replacement with a disposable preference.
extends SceneTree

const EngineTheme = preload("res://theme_engine.gd")
const Tokens = preload("res://design_tokens.gd")
var failures := 0

func check(ok: bool, reason: String):
	if not ok:
		failures += 1
		push_error(reason)

func _initialize():
	var file := FileAccess.create_temp(FileAccess.WRITE,"gitpal-theme","json",true)
	var path := file.get_path_absolute()
	file.close()
	var themes := EngineTheme.new()
	themes.restore(path)
	check(themes.current == "GitPal Original" and themes.palette.is_read_only(),"Immutable default")
	var original := themes.palette
	check(original.PANEL_BACKGROUND == Tokens.PANEL_BACKGROUND and original.GRAPH_LANES.is_read_only(),"Original values")
	var day := {"editor.background":"#fff"}
	check(themes.choose("Day",day) == OK,"Save sparse theme")
	var second := EngineTheme.new()
	second.restore(path)
	check(second.current == "Day" and second.palette.EDITOR_BACKGROUND == Color.WHITE,"Reload sparse theme")
	for surface in ["#fff","#111"]:
		var input := {"editor.background":surface, "foreground":surface, "menu.foreground":surface,
			"dropdown.background":"#000", "dropdown.border":"#0000", "panel.background":"#fff",
			"charts.blue":"#555", "charts.green":"#555", "scmGraph.foreground2":"#ffaabb",
			"diffEditor.insertedLineBackground":"#ffeeff55", "unrelated":"ignore"}
		check(themes.choose("Sample",input) == OK,"Replace preference")
		input.clear()
		second.restore(path)
		var p := second.palette
		check(second.current == "Sample" and p == themes.palette,"Reload independent of source")
		check(not FileAccess.get_file_as_string(path).contains("unrelated"),"Store only recognized colors")
		for key in ["PANEL_BACKGROUND","PANEL_SECTION_HEADER_BACKGROUND","DROPDOWN_BACKGROUND"]:
			check(EngineTheme.contrast(p.FOREGROUND,p[key]) >= 4.5,"Panel text "+key)
		check(EngineTheme.contrast(p.EDITOR_FOREGROUND,p.EDITOR_BACKGROUND) >= 4.5,"Editor")
		check(EngineTheme.contrast(p.MENU_FOREGROUND,p.MENU_BACKGROUND) >= 4.5,"Menu")
		check(EngineTheme.contrast(p.MENU_BORDER,p.MENU_BACKGROUND) >= 3.0,"Menu border")
		check(EngineTheme.contrast(p.DROPDOWN_BORDER,p.DROPDOWN_BACKGROUND) >= 3.0,"Field border")
		check(p.BRANCH_ACCENT != p.WORKTREE_ACCENT and p.GRAPH_LANES.size() == 8,"Accents and graph")
		check(p.DIFF_LINE_BACKGROUNDS["+"] == p.DIFF_EDITOR_INSERTED_LINE_BACKGROUND,"Resolved diff")
	check(themes.choose("Bad",{"foreground":"wrong"}) != OK and themes.current == "Sample","Reject invalid")
	var mixed := EngineTheme.resolve({"editor.background":"#fff","menu.background":"#999999",
		"menu.foreground":"#2a2a2a","charts.green":"#000","charts.blue":"#003399","dropdown.border":"#fff"})
	check(EngineTheme.contrast(mixed.DROPDOWN_BORDER,mixed.PANEL_SECTION_HEADER_BACKGROUND) >= 3.0,"Header edge")
	for accent in [mixed.BRANCH_ACCENT,mixed.WORKTREE_ACCENT]:
		var selected: Color = mixed.MENU_BACKGROUND.blend(Color(accent,mixed.PICKER_SELECTION_OPACITY))
		check(EngineTheme.contrast(mixed.MENU_FOREGROUND,selected) >= 4.5,"Selected picker text")
	check(themes.choose(EngineTheme.ORIGINAL,{"foreground":"#abc"}) != OK,"Reserved name")
	themes.path = path.path_join("missing.json")
	check(themes.choose("Day",day) != OK and themes.current == "Sample","Failed save is safe")
	themes.restore(path)
	check(themes.current == "Sample","Prior preference survived")
	check(themes.choose(EngineTheme.ORIGINAL) == OK,"Reset")
	for p in [EngineTheme.original(),EngineTheme.resolve({"editor.background":"#fff"})]:
		var popup := EngineTheme.popup_theme(p)
		for type in ["Button","PrimaryButton","RowButton","ActiveButton","QuietButton","LineEdit","TextEdit","ItemList","TooltipPanel"]:
			var state := "panel" if type in ["ItemList","TooltipPanel"] else "normal"
			check(popup.has_stylebox(state,type),"Popup "+type+" is styled")
			if popup.has_stylebox(state,type):
				var fill: Color = p.MENU_BACKGROUND.blend(popup.get_stylebox(state,type).bg_color)
				check(EngineTheme.contrast(p.MENU_FOREGROUND,fill) >= 4.5,"Popup "+type+" is readable")
	second.restore(path)
	check(second.palette == original,"Exact default restored")
	for invalid in ["not JSON","[]",'{"version":2,"name":"GitPal Light","colors":{}}',
			'{"version":"1","name":"GitPal Light","colors":{}}','{"version":[]}',
			'{"version":1,"name":"Sample","colors":{"foreground":[]}}']:
		file = FileAccess.open(path,FileAccess.WRITE)
		file.store_string(invalid)
		file.close()
		second.choose("Day",day,false)
		second.restore(path)
		check(second.current == EngineTheme.ORIGINAL,"Safe recovery")
	DirAccess.remove_absolute(path)
	second.restore(path)
	check(second.current == EngineTheme.ORIGINAL,"Missing preference")
	print("Engine failures: ",failures)
	quit(1 if failures else 0)
