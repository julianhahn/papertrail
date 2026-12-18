extends PopupPanel
## Shared search dialog for repositories and file paths.
var search = LineEdit.new()
var items = ItemList.new()
var populate: Callable


func install(desk, title_text, placeholder, description, fill, select, width = 455):
	desk.add_child(self)
	populate = fill
	add_theme_stylebox_override("panel", desk.style("12232b", 12))
	var box_ui = VBoxContainer.new()
	box_ui.add_theme_constant_override("separation", 10)
	var padding = MarginContainer.new()
	for side in ["top", "bottom", "left", "right"]:
		padding.add_theme_constant_override("margin_" + side, 20)
	add_child(padding)
	padding.add_child(box_ui)
	var title_label = Label.new()
	title_label.text = title_text
	title_label.add_theme_font_size_override("font_size", 22)
	box_ui.add_child(title_label)
	search.placeholder_text = placeholder
	search.clear_button_enabled = true
	search.text_changed.connect(fill)
	search.text_submitted.connect(
		func(_value):
			if items.item_count > 0:
				select.call(0)
	)
	box_ui.add_child(search)
	items.custom_minimum_size = Vector2(width, 285)
	items.add_theme_constant_override("v_separation", 13)
	items.add_theme_stylebox_override("panel", desk.style("1a3037", 8))
	items.add_theme_font_size_override("font_size", 15)
	search.add_theme_stylebox_override("normal", desk.style("284047", 6))
	search.add_theme_stylebox_override("focus", desk.style("284047", 6))
	search.add_theme_font_size_override("font_size", 15)
	items.item_selected.connect(select)
	items.item_activated.connect(select)
	box_ui.add_child(items)
	var hint = Label.new()
	hint.text = description
	hint.add_theme_font_size_override("font_size", 14)
	box_ui.add_child(hint)


func open():
	search.clear()
	populate.call("")
	popup_centered()
	search.grab_focus()
