extends Node
## Added as a child by the BfhAddonCheck autoload only when addons are missing. A plain git clone has
## no addons/ (each is its own repository), so the scripts do not compile; this names what is
## missing and where to get it. Editor builds only; depends on no addon.

const RELEASES := "https://github.com/zees-games/mg-buses-from-hell/releases"
const BOOTSTRAP := "https://github.com/gamespice-platform/bootstrap"


func _ready() -> void:
	if not OS.has_feature("editor") or DisplayServer.get_name() == "headless":
		queue_free()
		return
	var missing: PackedStringArray = missing_addons()
	# Quiet unless most of the declared addons are missing (CI lacks the odd optional native one).
	if missing.is_empty() or missing.size() * 2 < declared_addons():
		queue_free()
		return
	# The main scene is added after the autoloads; wait one frame to see whether it compiled.
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	var script: Script = null
	if scene != null:
		script = scene.get_script() as Script
	var broken: bool = script == null or not script.can_instantiate()
	var text: String = message(missing)
	if not broken:
		queue_free()
		return
	push_error(text)
	_show(text)


## Every addon .gitignore declares that is not in addons/: the rule game.sh's check_addons uses,
## so a line right after "# bootstrap-optional" is skipped.
static func missing_addons() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var f: FileAccess = FileAccess.open("res://.gitignore", FileAccess.READ)  # pack-path: ok (the checkout's own .gitignore, read in editor builds only)
	if f == null:
		return out
	var rule: RegEx = RegEx.create_from_string("^/addons/([^/]+)/?$")
	var optional: bool = false
	while not f.eof_reached():
		var line: String = f.get_line().strip_edges()
		if line.begins_with("# bootstrap-optional"):
			optional = true
			continue
		var m: RegExMatch = rule.search(line)
		if m != null and not optional and not DirAccess.dir_exists_absolute("res://addons/" + m.get_string(1)):  # perf-lint: allow string_build startup check, runs once
			out.append(m.get_string(1))
		optional = false
	return out


## How many /addons/<name> lines .gitignore declares, bootstrap-optional ones left out.
static func declared_addons() -> int:
	var count: int = 0
	var f: FileAccess = FileAccess.open("res://.gitignore", FileAccess.READ)  # pack-path: ok (the checkout's own .gitignore, read in editor builds only)
	if f == null:
		return count
	var rule: RegEx = RegEx.create_from_string("^/addons/([^/]+)/?$")
	var optional: bool = false
	while not f.eof_reached():
		var line: String = f.get_line().strip_edges()
		if line.begins_with("# bootstrap-optional"):
			optional = true
			continue
		if rule.search(line) != null and not optional:
			count += 1
		optional = false
	return count


static func message(missing: PackedStringArray) -> String:
	return ("Buses From Hell cannot start: %d addon(s) are missing from addons/: %s.\n\n"
		+ "Download the bundled build, which has every addon in it: %s\n"  # perf-lint: allow string_build startup message, runs once
		+ "or, to develop, set up the project with gs-bootstrap: %s") % [  # perf-lint: allow string_build startup message, runs once
			missing.size(), ", ".join(missing), RELEASES, BOOTSTRAP]


func _show(text: String) -> void:
	var tree: SceneTree = get_tree()  # perf-lint: allow singleton_lookup runs once
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var label: RichTextLabel = RichTextLabel.new()
	label.bbcode_enabled = false
	label.selection_enabled = true
	label.add_theme_font_size_override("normal_font_size", 22)
	label.text = text
	panel.add_child(label)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.add_child(panel)
	add_child(layer)
