class_name WayAboutPage
extends PanelContainer
## The About page, opened from the title page and from the Escape menu: the licenses of the Way, of Godot, and of the parts
## inside Godot. Godot's own come from the engine, so they are always those of the version you run or export with.
##
## Something you add from elsewhere (a model, a sound, a font) goes in CREDITS.

signal closed

## Names and what to say about them, shown first.
const CREDITS: Dictionary[String, String] = {
	"Godot logo": "In the picture shown while loading, in white. Copyright (c) 2017 Andrea Calabró. Used under the Creative Commons Attribution 4.0 International license (CC BY 4.0): https://creativecommons.org/licenses/by/4.0/",
}

## The same as the file LICENSE, which is not part of an exported game. tools/about_test.gd compares the two.
const LICENSE: String = """MIT License

Copyright (c) 2026 JyveAFK

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
"""

const _HEADING: Color = Color(1.0, 0.85, 0.55)
const _LINES_A_SECOND: float = 25.0 # Scrolling with the arrow keys, the D-pad or the left stick.
const _WORK: int = 4000 # Microseconds a frame for laying out the writing: all at once would hold up a browser.

var _tabs: Array[Button] = []
var _back: Button
var _bar: HFlowContainer
var _scroll: ScrollContainer
var _text: VBoxContainer
var _waiting: Array[Callable] = [] # Writing still to be added, in order.
var _scrolled: float = 0.0 # Part of a pixel left over.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = WayOptionsPage.make_theme()
	add_theme_stylebox_override("panel", WayOptionsPage.make_card())
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	add_child(rows)
	_bar = HFlowContainer.new()
	_bar.alignment = FlowContainer.ALIGNMENT_CENTER
	rows.add_child(_bar)
	var called: String = ProjectSettings.get_setting("application/config/name")
	var group: ButtonGroup = ButtonGroup.new()
	for tab: Array in [[called, _write_own], ["Godot", _write_godot], ["Inside Godot", _write_parts], ["License texts", _write_licenses]]:
		var button: Button = Button.new()
		button.text = "  %s  " % tab[0]
		button.toggle_mode = true
		for look: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(look, _HEADING)
		button.button_group = group
		button.pressed.connect(_show_tab.bind(tab[1]))
		_bar.add_child(button)
		_tabs.append(button)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(_scroll)
	_text = VBoxContainer.new()
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_text)
	_back = Button.new()
	_back.text = "   Back   "
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(close)
	rows.add_child(_back)
	_link_buttons()
	get_viewport().size_changed.connect(_fit)
	_fit()
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	var until: int = Time.get_ticks_usec() + _WORK
	while not _waiting.is_empty() and Time.get_ticks_usec() < until:
		_waiting.pop_front().call()
	_scrolled += Input.get_axis(&"ui_up", &"ui_down") * _LINES_A_SECOND * theme.default_font_size * delta
	var pages: int = int(Input.is_action_just_pressed(&"ui_page_down")) - int(Input.is_action_just_pressed(&"ui_page_up"))
	_scrolled += pages * _scroll.size.y * 0.9
	var whole: int = int(_scrolled)
	_scrolled -= whole
	if whole != 0:
		_scroll.scroll_vertical += whole


func open() -> void:
	show()
	_tabs[0].button_pressed = true
	_show_tab(_write_own)
	_back.grab_focus()


func close() -> void:
	_clear()
	hide()
	closed.emit()


func _show_tab(write: Callable) -> void:
	_clear()
	write.call()


func _clear() -> void:
	_waiting.clear()
	for child: Node in _text.get_children():
		_text.remove_child(child)
		child.queue_free()
	_scroll.scroll_vertical = 0
	_scrolled = 0.0


## Left and right go from button to button, Back included. Up and down scroll, so they leave the focus where it is.
func _link_buttons() -> void:
	var all: Array[Button] = _tabs.duplicate()
	all.append(_back)
	for i: int in all.size():
		var button: Button = all[i]
		var before: NodePath = button.get_path_to(all[posmod(i - 1, all.size())])
		var after: NodePath = button.get_path_to(all[(i + 1) % all.size()])
		button.focus_neighbor_left = before
		button.focus_previous = before
		button.focus_neighbor_right = after
		button.focus_next = after
		button.focus_neighbor_top = ^"."
		button.focus_neighbor_bottom = ^"."


## Sizes the writing and the card to the window.
func _fit() -> void:
	var window: Vector2 = get_viewport_rect().size
	var size_now: int = maxi(roundi(minf(window.x * 0.03, window.y * 0.026)), 10)
	theme.default_font_size = size_now
	var across: float = minf(window.x * 0.94 - 48.0, size_now * 46.0) # 48 for the card's margins.
	_bar.custom_minimum_size.x = across
	_scroll.custom_minimum_size = Vector2(across, window.y * 0.94 - 48.0 - size_now * (10.0 if window.x < window.y else 7.0))


# ---------------------------------------------------------------- the writing

func _write_own() -> void:
	_add("%s is made by JyveAFK, with the Godot Engine." % ProjectSettings.get_setting("application/config/name"))
	for called: String in CREDITS:
		_add(called, true)
		_add(CREDITS[called])
	_add("License", true)
	_add(LICENSE)


func _write_godot() -> void:
	_add("Godot Engine %s" % Engine.get_version_info()["string"], true)
	_add("https://godotengine.org")
	_add(Engine.get_license_text())


## Who made the parts inside Godot, and under which license.
func _write_parts() -> void:
	_add("Godot contains work by others. Each license named here is written out under License texts.")
	for part: Dictionary in Engine.get_copyright_info():
		var owners: Dictionary[String, PackedStringArray] = {} # By license: one part can have files under several.
		for files: Dictionary in part["parts"]:
			var under: PackedStringArray = owners.get(files["license"], PackedStringArray())
			for who: String in files["copyright"]:
				if not under.has("Copyright (c) " + who):
					under.append("Copyright (c) " + who)
			owners[files["license"]] = under
		_add(part["name"], true)
		for license: String in owners:
			_add("%s\nLicense: %s" % ["\n".join(owners[license]), license])


func _write_licenses() -> void:
	var licenses: Dictionary = Engine.get_license_info()
	for called: String in licenses:
		_add("%s (also called MIT)" % called if called == "Expat" else called, true)
		_add(licenses[called])


func _add(says: String, heading: bool = false) -> void:
	_waiting.append(func() -> void:
		if heading:
			var gap: Control = Control.new()
			gap.custom_minimum_size.y = theme.default_font_size * 0.5
			_text.add_child(gap)
		var label: Label = Label.new()
		label.text = says.strip_edges()
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if heading:
			label.modulate = _HEADING
		_text.add_child(label))
