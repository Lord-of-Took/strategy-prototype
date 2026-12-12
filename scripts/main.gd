extends Control


const BATTLE_SCENE_PATH: String = "res://scenes//Battle.tscn"

var battle_button: Button
var campaign_button: Button
var error_label: Label

var _is_starting: bool = false


func _ready() -> void:
	_build_interface()

	# Передаём фокус первой кнопке после создания интерфейса.
	battle_button.call_deferred("grab_focus")


func _build_interface() -> void:
	var ui_theme: Theme = Theme.new()
	ui_theme.default_font_size = 18
	theme = ui_theme

	var background: ColorRect = ColorRect.new()
	background.color = Color("#111722")
	background.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var center: CenterContainer = CenterContainer.new()
	margin.add_child(center)

	var menu: VBoxContainer = VBoxContainer.new()
	menu.custom_minimum_size = Vector2(360, 0)
	menu.add_theme_constant_override("separation", 18)
	center.add_child(menu)

	var title: Label = Label.new()
	title.text = "ГЛАВНОЕ МЕНЮ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	menu.add_child(title)

	var subtitle: Label = Label.new()
	subtitle.text = "Стратегия — базовый прототип"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override(
		"font_color",
		Color("#aebacd")
	)
	menu.add_child(subtitle)

	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(spacer)

	battle_button = Button.new()
	battle_button.text = "Тестовое сражение"
	battle_button.custom_minimum_size = Vector2(0, 56)
	battle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_button.pressed.connect(_on_start_pressed)
	menu.add_child(battle_button)

	campaign_button = Button.new()
	campaign_button.text = "Тестовая кампания"
	campaign_button.custom_minimum_size = Vector2(0, 56)
	campaign_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	campaign_button.disabled = true
	campaign_button.focus_mode = Control.FOCUS_NONE
	menu.add_child(campaign_button)

	error_label = Label.new()
	error_label.custom_minimum_size = Vector2(360, 0)
	error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.add_theme_font_size_override("font_size", 16)
	error_label.add_theme_color_override(
		"font_color",
		Color("#ffd080")
	)
	error_label.hide()
	menu.add_child(error_label)


func _on_start_pressed() -> void:
	if _is_starting:
		return

	_is_starting = true
	battle_button.disabled = true

	error_label.text = ""
	error_label.hide()

	var error: Error = get_tree().change_scene_to_file(
		BATTLE_SCENE_PATH
	)

	if error != OK:
		_is_starting = false
		battle_button.disabled = false

		error_label.text = (
			"Не удалось открыть тестовое сражение.\n"
			+ "Код ошибки: %d."
			% error
		)
		error_label.show()

		push_error(
			"Не удалось открыть сцену %s. Код ошибки: %d."
			% [BATTLE_SCENE_PATH, error]
		)

		battle_button.grab_focus()
