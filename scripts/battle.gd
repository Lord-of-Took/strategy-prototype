extends Control


const HAW_WARRIORS: UnitType = preload(
	"res://data/units/hawaii/haw_warriors.tres"
)

const HAW_SKIRMISHERS: UnitType = preload(
	"res://data/units/hawaii/haw_skirmishers.tres"
)

const HAW_MILITIAS: UnitType = preload(
	"res://data/units/hawaii/haw_militias.tres"
)

# 0 — случайный seed.
# Любое другое значение — воспроизводимая последовательность.
@export var battle_seed: int = 12345

var model: BattleModel

var selected_kind: String = ""
var selected_id: int = -1
var notice: String = ""

var status_label: Label
var notice_label: Label
var board: HBoxContainer
var actions: VBoxContainer
var order_label: Label
var losses_label: Label
var log_view: RichTextLabel


func _ready() -> void:
	_build_interface()
	_restart()


func _build_interface() -> void:
	var ui_theme: Theme = Theme.new()
	ui_theme.default_font_size = 16
	theme = ui_theme

	var background: ColorRect = ColorRect.new()
	background.color = Color("#111722")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var header: HBoxContainer = HBoxContainer.new()
	root.add_child(header)

	var title: Label = _add_label(
		header,
		"СТРАТЕГИЯ — БАЗОВЫЙ ПРОТОТИП",
		24
	)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_add_button(header, "Новый бой", _restart)

	status_label = _add_label(root, "", 18)
	notice_label = _add_label(root, "", 16)
	notice_label.add_theme_color_override(
		"font_color",
		Color("#ffd080")
	)

	var main: HBoxContainer = HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 18)
	root.add_child(main)

	var field_column: VBoxContainer = VBoxContainer.new()
	field_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_column.size_flags_stretch_ratio = 1.8
	field_column.add_theme_constant_override("separation", 10)
	main.add_child(field_column)

	board = HBoxContainer.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.add_theme_constant_override("separation", 14)
	field_column.add_child(board)

	order_label = _add_label(field_column, "", 15)
	losses_label = _add_label(field_column, "", 15)

	var sidebar: VBoxContainer = VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(390, 0)
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.size_flags_stretch_ratio = 1.0
	sidebar.add_theme_constant_override("separation", 8)
	main.add_child(sidebar)

	_add_label(sidebar, "УПРАВЛЕНИЕ", 20)

	var action_scroll: ScrollContainer = ScrollContainer.new()
	action_scroll.custom_minimum_size = Vector2(0, 300)
	action_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	action_scroll.size_flags_stretch_ratio = 1.0
	action_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sidebar.add_child(action_scroll)

	actions = VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 7)
	action_scroll.add_child(actions)

	_add_label(sidebar, "ЖУРНАЛ", 20)

	log_view = RichTextLabel.new()
	log_view.bbcode_enabled = false
	log_view.scroll_following = true
	log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_view.size_flags_stretch_ratio = 1.0
	log_view.custom_minimum_size = Vector2(0, 180)
	sidebar.add_child(log_view)


func _add_label(
	parent: Node,
	text: String,
	font_size: int = 16
) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _add_button(
	parent: Node,
	text: String,
	callback: Callable,
	disabled: bool = false
) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.disabled = disabled
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()


func _restart() -> void:
	var starting_lineup: Array[UnitType] = [
		HAW_WARRIORS,
		HAW_WARRIORS,
		HAW_SKIRMISHERS,
		HAW_SKIRMISHERS,
		HAW_MILITIAS,
		HAW_MILITIAS
	]

	model = BattleModel.new(starting_lineup, battle_seed)

	selected_kind = ""
	selected_id = -1
	notice = ""

	_refresh()


func _refresh() -> void:
	status_label.text = _status_text()
	notice_label.text = notice

	_refresh_board()
	_refresh_actions()
	_refresh_order()
	_refresh_losses()

	log_view.text = "\n".join(model.journal)


func _status_text() -> String:
	match model.phase:
		BattleModel.PHASE_DEFENDER_SETUP:
			return "Расстановка: Защитник."

		BattleModel.PHASE_ATTACKER_SETUP:
			return (
				"Расстановка: Атакующий. "
				+ "Офицеры Защитника скрыты."
			)

		BattleModel.PHASE_REPLACEMENT:
			return (
				"Обязательная замена: %s → %s."
				% [
					model.players[model.replacement_team].title,
					BattleModel.ZONE_NAMES[model.replacement_zone]
				]
			)

		BattleModel.PHASE_FINISHED:
			if model.winner == -1:
				return "Бой завершен: ничья."

			return (
				"Победитель: %s. %s."
				% [
					model.players[model.winner].title,
					model.victory_reason
				]
			)

		_:
			var officer: BattleModel.OfficerState = model.current_officer()

			if officer == null:
				return "Нет активного офицера."

			return (
				"Раунд %d. Ход: %s — %s, инициатива %d."
				% [
					model.round_number,
					model.players[officer.owner].title,
					officer.title,
					officer.initiative
				]
			)


# ---------------------------
# Поле
# ---------------------------

func _refresh_board() -> void:
	_clear_children(board)

	for team in range(2):
		var column: VBoxContainer = VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		board.add_child(column)

		var heading: Label = _add_label(
			column,
			model.players[team].title.to_upper(),
			21
		)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		for zone in range(3):
			var zone_button: Button = _add_button(
				column,
				_zone_text(team, zone),
				_on_zone_clicked.bind(team, zone),
				model.setup_team() != team
			)

			zone_button.custom_minimum_size = Vector2(250, 140)
			zone_button.clip_text = true
			_style_field_button(zone_button, team)
			
			var zone_squad: BattleModel.SquadState = model.squad_at(
				team,
				zone
			)
			
			if zone_squad != null:
				zone_button.tooltip_text = _squad_tooltip_text(zone_squad)

		var reserve_button: Button = _add_button(
			column,
			_reserve_text(team),
			_on_zone_clicked.bind(team, BattleModel.RESERVE),
			model.setup_team() != team
		)

		reserve_button.custom_minimum_size = Vector2(250, 165)
		reserve_button.clip_text = true
		_style_field_button(reserve_button, team)

		var reserve_details: Array[String] = []

		for reserve_squad in model.reserve_squads(team):
			reserve_details.append(
				_squad_tooltip_text(reserve_squad)
			)

		reserve_button.tooltip_text = "\n\n".join(reserve_details)

func _style_field_button(button: Button, team: int) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()

	if team == BattleModel.ATTACKER:
		style.bg_color = Color("#20364b")
		style.border_color = Color("#5e99c7")
	else:
		style.bg_color = Color("#3d3027")
		style.border_color = Color("#c49b67")

	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8

	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("disabled", style)
	button.add_theme_color_override("font_color", Color("#f0f3f8"))
	button.add_theme_color_override(
		"font_disabled_color",
		Color("#f0f3f8")
	)


func _hide_officers(team: int) -> bool:
	return model.is_setup() and team != model.setup_team()


func _zone_text(team: int, zone: int) -> String:
	var lines: Array[String] = []
	lines.append(BattleModel.ZONE_NAMES[zone].to_upper())

	var squad: BattleModel.SquadState = model.squad_at(team, zone)

	if squad == null:
		lines.append("Отряд: —")
	else:
		lines.append(
			"%s | %s | Численность: %d"
			% [
				squad.title,
				squad.kind.display_name,
				squad.strength
			]
		)

		lines.append(_squad_combat_text(squad))

	if _hide_officers(team):
		lines.append("Офицеры: скрыто")
	else:
		var officer_titles: Array[String] = []

		for officer in model.officers_at(team, zone):
			var marker: String = ""

			if (
				model.current_officer() != null
				and model.current_officer().id == officer.id
			):
				marker = "▶ "

			officer_titles.append(
				"%s%s [%d]"
				% [marker, officer.title, officer.initiative]
			)

		if officer_titles.is_empty():
			lines.append("Офицеры: —")
		else:
			lines.append("Офицеры: " + ", ".join(officer_titles))

	return "\n".join(lines)


func _reserve_text(team: int) -> String:
	var lines: Array[String] = ["РЕЗЕРВ"]
	var entries: Array[String] = []

	for squad in model.reserve_squads(team):
		entries.append("%s:%d" % [squad.title, squad.strength])

	if entries.is_empty():
		lines.append("Отряды: —")
	else:
		# По три отряда в строке, чтобы резерв помещался в поле.
		for start in range(0, entries.size(), 3):
			var row: Array[String] = []

			for index in range(start, mini(start + 3, entries.size())):
				row.append(entries[index])

			lines.append(", ".join(row))

	if _hide_officers(team):
		lines.append("Офицеры: скрыто")
	else:
		var officers: Array[String] = []

		for officer in model.officers_at(team, BattleModel.RESERVE):
			var suffix: String = ""

			if officer.is_commander:
				suffix = " — командующий"

			officers.append(
				"%s [%d]%s"
				% [officer.title, officer.initiative, suffix]
			)

		if officers.is_empty():
			lines.append("Офицеры: —")
		else:
			lines.append("Офицеры: " + ", ".join(officers))

	return "\n".join(lines)


func _on_zone_clicked(team: int, zone: int) -> void:
	if model.setup_team() != team:
		return

	if selected_id == -1:
		notice = "Сначала выберите отряд или офицера справа."
		_refresh()
		return

	var error: String = ""

	if selected_kind == "squad":
		error = model.place_squad(selected_id, zone)
	elif selected_kind == "officer":
		error = model.place_officer(selected_id, zone)
	else:
		error = "Не выбран объект расстановки."

	_apply_result(error)


# ---------------------------
# Панель действий
# ---------------------------

func _refresh_actions() -> void:
	_clear_children(actions)

	match model.phase:
		BattleModel.PHASE_DEFENDER_SETUP, BattleModel.PHASE_ATTACKER_SETUP:
			_build_setup_controls()

		BattleModel.PHASE_REPLACEMENT:
			_build_replacement_controls()

		BattleModel.PHASE_BATTLE:
			_build_battle_controls()

		BattleModel.PHASE_FINISHED:
			_add_label(
				actions,
				"Бой завершен. Для повторного запуска нажмите «Новый бой»."
			)


func _build_setup_controls() -> void:
	var team: int = model.setup_team()

	_add_label(
		actions,
		"Выберите объект, затем нажмите зону или резерв на своей половине."
	)

	_add_label(actions, "Отряды", 18)

	var squad_grid: GridContainer = GridContainer.new()
	squad_grid.columns = 3
	actions.add_child(squad_grid)

	for squad in model.players[team].squads:
		var marker: String = ""

		if selected_kind == "squad" and selected_id == squad.id:
			marker = "✓ "

		var squad_button: Button = _add_button(
			squad_grid,
			"%s%s (%d)\n%s"
			% [
				marker,
				squad.title,
				squad.strength,
				squad.kind.display_name
			],
			_select_piece.bind("squad", squad.id)
		)
		
		squad_button.tooltip_text = _squad_tooltip_text(squad)

	_add_label(actions, "Офицеры", 18)

	var officer_grid: GridContainer = GridContainer.new()
	officer_grid.columns = 3
	actions.add_child(officer_grid)

	for officer in model.players[team].officers:
		var marker: String = ""

		if selected_kind == "officer" and selected_id == officer.id:
			marker = "✓ "

		_add_button(
			officer_grid,
			"%s%s [%d]" % [
				marker,
				officer.title,
				officer.initiative
			],
			_select_piece.bind("officer", officer.id)
		)

	_add_label(
		actions,
		"Заполните три зоны отрядами. "
		+ "Оставьте ровно одного офицера в резерве."
	)

	_add_button(
		actions,
		"Подтвердить расстановку",
		_confirm_setup
	)


func _select_piece(kind: String, piece_id: int) -> void:
	selected_kind = kind
	selected_id = piece_id
	notice = ""
	_refresh()


func _confirm_setup() -> void:
	var error: String = model.confirm_setup()

	if error.is_empty():
		selected_kind = ""
		selected_id = -1

	_apply_result(error)


func _build_replacement_controls() -> void:
	_add_label(
		actions,
		"%s: выберите отряд для зоны «%s»."
		% [
			model.players[model.replacement_team].title,
			BattleModel.ZONE_NAMES[model.replacement_zone]
		],
		18
	)

	if model.replacement_excluded_id != -1:
		_add_label(
			actions,
			"Только что отступивший отряд нельзя вернуть этой заменой."
		)

	var candidates: Array[BattleModel.SquadState] = model.reserve_squads(
		model.replacement_team,
		model.replacement_excluded_id
	)

	for squad in candidates:
		var button: Button = _add_button(
			actions,
			"%s — %s, численность %d\n%s"
			% [
				squad.title,
				squad.kind.display_name,
				squad.strength,
				_squad_combat_text(squad)
			],
			_choose_replacement.bind(squad.id)
		)

		button.tooltip_text = _squad_tooltip_text(squad)


func _choose_replacement(squad_id: int) -> void:
	_apply_result(model.choose_replacement(squad_id))


func _build_battle_controls() -> void:
	var officer: BattleModel.OfficerState = model.current_officer()

	if officer == null:
		return

	_add_label(
		actions,
		"%s, инициатива %d"
		% [officer.title, officer.initiative],
		19
	)

	if officer.is_commander:
		_add_label(
			actions,
			"Командующий: выберите действие для любого собственного отряда."
		)

		for zone in range(3):
			var squad: BattleModel.SquadState = model.squad_at(
				officer.owner,
				zone
			)

			if squad == null:
				continue

			_add_label(
				actions,
				"%s — %s (%d)"
				% [
					BattleModel.ZONE_NAMES[zone],
					squad.title,
					squad.strength
				]
			)

			var row: HBoxContainer = HBoxContainer.new()
			actions.add_child(row)

			_add_button(
				row,
				"Атаковать",
				_do_action.bind("attack", zone)
			)

			_add_button(
				row,
				"Отступать",
				_do_action.bind("retreat", zone),
				model.reserve_squads(officer.owner).is_empty()
			)

	else:
		_add_label(
			actions,
			"Зона: %s." % BattleModel.ZONE_NAMES[officer.zone]
		)

		var squad: BattleModel.SquadState = model.squad_at(
			officer.owner,
			officer.zone
		)

		var has_squad: bool = squad != null

		_add_button(
			actions,
			"Атаковать",
			_do_action.bind("attack", officer.zone),
			not has_squad
		)

		_add_button(
			actions,
			"Отступать",
			_do_action.bind("retreat", officer.zone),
			not has_squad
			or model.reserve_squads(officer.owner).is_empty()
		)

		_add_label(actions, "Перемещение офицера", 18)

		for destination in range(3):
			if absi(destination - officer.zone) != 1:
				continue

			_add_button(
				actions,
				"Перейти: %s" % BattleModel.ZONE_NAMES[destination],
				_move_officer.bind(destination)
			)

		if not has_squad:
			_add_label(
				actions,
				"В зоне нет отряда. Доступно перемещение офицера."
			)


func _do_action(action: String, zone: int) -> void:
	_apply_result(model.perform_action(action, zone))


func _move_officer(destination: int) -> void:
	_apply_result(model.move_officer(destination))


func _apply_result(error: String) -> void:
	notice = error
	_refresh()


# ---------------------------
# Служебная информация
# ---------------------------

func _refresh_order() -> void:
	if model.turn_order.is_empty():
		order_label.text = (
			"Очередь инициативы появится после завершения расстановки."
		)
		return

	var entries: Array[String] = []

	for index in range(model.turn_order.size()):
		var officer: BattleModel.OfficerState = model.turn_order[index]
		var marker: String = ""

		if (
			index == model.turn_index
			and model.phase != BattleModel.PHASE_FINISHED
		):
			marker = "▶ "

		entries.append(
			"%s%s [%d]"
			% [marker, officer.title, officer.initiative]
		)

	order_label.text = "Очередь: " + " → ".join(entries)


func _refresh_losses() -> void:
	var lines: Array[String] = []

	for team in range(2):
		var names: Array[String] = []

		for squad in model.destroyed_squads(team):
			names.append(squad.title)

		var destroyed_text: String = "нет"

		if not names.is_empty():
			destroyed_text = ", ".join(names)

		lines.append(
			"%s — уничтоженные отряды: %s."
			% [model.players[team].title, destroyed_text]
		)

	losses_label.text = "\n".join(lines)
	
func _squad_combat_text(
	squad: BattleModel.SquadState
) -> String:
	var melee_percent: int = roundi(
		squad.kind.melee_attack_chance * 100.0
	)

	if not squad.kind.is_ranged:
		return (
			"Ближний бой: %d%% | Дальний бой: —"
			% melee_percent
		)

	var ranged_percent: int = roundi(
		squad.kind.ranged_attack_chance * 100.0
	)

	return (
		"Ближний бой: %d%% | Дальний бой: %d%%"
		% [melee_percent, ranged_percent]
	)

func _squad_traits_text(
	squad: BattleModel.SquadState
) -> String:
	var traits: Array[String] = []

	if squad.kind.is_ranged:
		traits.append("Стрелковый")

	if squad.kind.is_evasive:
		traits.append("Уклонение")

	if squad.kind.is_noble:
		traits.append("Благородный")

	if squad.kind.is_retreat:
		traits.append("Безопасное отступление")

	if squad.kind.is_skirmisher:
		traits.append("Застрельщик")

	if traits.is_empty():
		return "Свойства: нет"

	return "Свойства: " + ", ".join(traits)

func _squad_tooltip_text(
	squad: BattleModel.SquadState
) -> String:
	var lines: Array[String] = []

	lines.append(
		"%s — %s"
		% [squad.title, squad.kind.display_name]
	)

	lines.append("Численность: %d" % squad.strength)
	lines.append(_squad_combat_text(squad))
	lines.append(_squad_traits_text(squad))

	lines.append(
		"Показаны базовые вероятности попадания. "
		+ "Итоговый шанс зависит от позиции и свойств цели."
	)

	if squad.kind.is_evasive:
		lines.append(
			"is_evasive: шанс попадания по отряду "
			+ "при дальнем ударе уменьшается вдвое."
		)

	if squad.kind.is_noble:
		lines.append(
			"is_noble: в ближнем бою противник наносит "
			+ "не больше ударов, чем текущая численность отряда."
		)

	if squad.kind.is_retreat:
		lines.append(
			"is_retreat: при отступлении отряд "
			+ "не получает контратаку."
		)

	if squad.kind.is_skirmisher:
		lines.append(
			"is_skirmisher: при собственной атаке "
			+ "отменяет ближний бой для обеих сторон."
		)

	return "\n".join(lines)
