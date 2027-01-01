# Translate an already resolved VS Code workbench colors object into sparse
# GitPal overrides. No file access or theme state belongs in this adapter.
extends RefCounted

const Tokens = preload("res://design_tokens.gd")

# First valid color wins. A related surface is a fallback, never a reason
# to overwrite a more specific color (including an explicitly transparent one).
const ROLES = {
	"FOREGROUND": ["foreground", "editor.foreground"],
	"DESCRIPTION_FOREGROUND": ["descriptionForeground"],
	"TEXT_LINK_FOREGROUND": ["textLink.foreground"],
	"FOCUS_BORDER": ["focusBorder", "textLink.foreground"],
	"PANEL_BACKGROUND": ["panel.background", "sideBar.background", "editor.background"],
	"PANEL_BORDER": ["panel.border"],
	"PANEL_SECTION_HEADER_BACKGROUND": ["panelSectionHeader.background", "sideBarSectionHeader.background"],
	"PANEL_SECTION_HEADER_BORDER": ["panelSectionHeader.border", "panel.border"],
	"SCROLLBAR_SLIDER_BACKGROUND": ["scrollbarSlider.background"],
	"LIST_ACTIVE_SELECTION_BACKGROUND": ["list.activeSelectionBackground"],
	"LIST_HOVER_BACKGROUND": ["list.hoverBackground"],
	"DROPDOWN_BACKGROUND": ["dropdown.background", "input.background"],
	"DROPDOWN_BORDER": ["dropdown.border", "input.border", "panel.border"],
	"MENU_BACKGROUND": ["menu.background", "dropdown.listBackground", "dropdown.background"],
	"MENU_BORDER": ["menu.border", "dropdown.border", "panel.border"],
	"MENU_FOREGROUND": ["menu.foreground", "dropdown.foreground", "foreground"],
	"INPUT_BACKGROUND": ["input.background", "editor.background"],
	"INPUT_BORDER": ["input.border"],
	"BUTTON_BACKGROUND": ["button.background"],
	"BUTTON_HOVER_BACKGROUND": ["button.hoverBackground"],
	"BUTTON_PRESSED_BACKGROUND": ["list.activeSelectionBackground", "button.background"],
	"GIT_DECORATION_ADDED_RESOURCE_FOREGROUND": ["gitDecoration.addedResourceForeground", "editorGutter.addedBackground"],
	"GIT_DECORATION_DELETED_RESOURCE_FOREGROUND": ["gitDecoration.deletedResourceForeground", "editorGutter.deletedBackground"],
	"GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND": ["gitDecoration.modifiedResourceForeground", "editorGutter.modifiedBackground"],

	"EDITOR_BACKGROUND": ["editor.background"],
	"EDITOR_FOREGROUND": ["editor.foreground", "foreground"],
	"EDITOR_LINE_NUMBER_FOREGROUND": ["editorLineNumber.foreground", "descriptionForeground"],
	"DIFF_EDITOR_INSERTED_LINE_BACKGROUND": ["diffEditor.insertedLineBackground", "diffEditor.insertedTextBackground"],
	"DIFF_EDITOR_REMOVED_LINE_BACKGROUND": ["diffEditor.removedLineBackground", "diffEditor.removedTextBackground"],
	"DIFF_HUNK_FOREGROUND": ["textLink.foreground"],
	"DIFF_HUNK_BACKGROUND": ["editorWidget.background"],

	"HUD_BACKGROUND": ["titleBar.activeBackground", "panel.background"],
	"HUD_BORDER": ["titleBar.border", "panel.border"],
	"HUD_FOREGROUND": ["titleBar.activeForeground", "foreground"],
	"HUD_EMPHASIS": ["titleBar.activeForeground"],
	"HUD_DETAIL": ["descriptionForeground"],
	"WARNING_FOREGROUND": ["editorWarning.foreground", "gitDecoration.modifiedResourceForeground", "editorGutter.modifiedBackground"],
	"REMINDER_ACCENT": ["textLink.foreground"],
	"FOLDER_FOREGROUND": ["gitDecoration.modifiedResourceForeground", "editorGutter.modifiedBackground"],
	"BRANCH_ACCENT": ["gitDecoration.addedResourceForeground", "charts.green", "editorGutter.addedBackground"],
	"WORKTREE_ACCENT": ["charts.blue", "editorGutter.modifiedBackground"],
	"PICKER_HOVER_BACKGROUND": ["list.hoverBackground"],
	"PICKER_COUNTS_FOREGROUND": ["descriptionForeground"],
	"DROPDOWN_SHADOW": ["widget.shadow"],
	"MENU_SHADOW": ["widget.shadow"],
	"GRAPH_HASH_FOREGROUND": ["textLink.foreground"],
	"GRAPH_NODE_BACKGROUND": ["panel.background", "editor.background"],
	"CURRENT_REF_FOREGROUND": ["badge.foreground"],
	"DISABLED_FOREGROUND": ["disabledForeground"],
}

const DIFF_ROLES = {
	"+": "DIFF_EDITOR_INSERTED_LINE_BACKGROUND",
	"-": "DIFF_EDITOR_REMOVED_LINE_BACKGROUND",
	"@": "DIFF_HUNK_BACKGROUND",
}

static func parse_color(value: Variant) -> Variant:
	if value is String and value.length() in [4,5,7,9] and value.begins_with("#") and Color.html_is_valid(value):
		return Color.html(value)
	return null

static func map_colors(colors: Dictionary) -> Dictionary:
	var overrides := {}
	for role in ROLES:
		for key in ROLES[role]:
			var color = parse_color(colors.get(key))
			if color != null:
				overrides[role] = color
				break

	# Composite tokens must be rebuilt because constant aliases don't update.
	for prefix in DIFF_ROLES:
		var role: String = DIFF_ROLES[prefix]
		if overrides.has(role):
			if not overrides.has("DIFF_LINE_BACKGROUNDS"):
				overrides.DIFF_LINE_BACKGROUNDS = Tokens.DIFF_LINE_BACKGROUNDS.duplicate()
			overrides.DIFF_LINE_BACKGROUNDS[prefix] = overrides[role]

	for index in 5:
		var color = parse_color(colors.get("scmGraph.foreground%d" % (index+1)))
		if color != null:
			if not overrides.has("GRAPH_LANES"):
				overrides.GRAPH_LANES = Tokens.GRAPH_LANES.duplicate()
			overrides.GRAPH_LANES[index] = color
	return overrides
