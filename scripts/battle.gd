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
@export var battle_seed: int = 0

var model: BattleModel

# Выбор объекта во время расстановки.
var selected_kind: String = ""
var selected_id: int = -1

# Отдельный выбор отряда для приказа командующего.
# Его нельзя смешивать с выбором объекта расстановки.
var selected_command_squad_id: int = -1

var notice: String = ""

var status_label: Label
var notice_label: Label

var board: HBoxContainer

var controls_panel: PanelContainer
var actions: VBoxContainer

var order_label: Label
var losses_label: Label
var log_view: RichTextLabel

# Ключ — номер игрока.
# Значение — VBoxContainer со списком его резерва.
var reserve_lists: Dictionary = {}

# Ключ — номер игрока.
# Значение — контейнер действий под прокручиваемым резервом.
var reserve_action_rows: Dictionary = {}

# Ключ — Vector2i(team, zone).
# Значение — строка приказов внутри соответствующей зоны.
var zone_order_rows: Dictionary = {}

# Ключ — Vector2i(team, zone).
# Значение — строка перемещения внутри соответствующей зоны.
var zone_move_rows: Dictionary = {}


func _ready() -> void:
	_build_interface()
	_restart()


func _build_interface() -> void:
	var ui_theme: Theme = Theme.new()
	ui_theme.default_font_size = 16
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
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# Верхняя строка.
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)

	var title: Label = _add_label(
		header,
		"СТРАТЕГИЯ — БАЗОВЫЙ ПРОТОТИП",
		24
	)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var restart_button: Button = _add_button(
		header,
		"Новый бой",
		_restart
	)
	restart_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	restart_button.custom_minimum_size = Vector2(150, 34)

	status_label = _add_label(root, "", 18)

	notice_label = _add_label(root, "", 16)
	notice_label.add_theme_color_override(
		"font_color",
		Color("#ffd080")
	)
	notice_label.visible = false

	# Основная область:
	# резерв Атакующего — поле — резерв Защитника.
	var main: HBoxContainer = HBoxContainer.new()
	main.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 14)
	root.add_child(main)

	_build_reserve_column(main, BattleModel.ATTACKER)

	board = HBoxContainer.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board.add_theme_constant_override("separation", 14)
	main.add_child(board)

	_build_reserve_column(main, BattleModel.DEFENDER)

	# Здесь остаются только расстановка и текстовые подсказки.
	# Боевые кнопки будут находиться на поле.
	controls_panel = PanelContainer.new()
	controls_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color("#192331"),
			Color("#3a485a")
		)
	)
	root.add_child(controls_panel)

	actions = VBoxContainer.new()
	actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_theme_constant_override("separation", 6)
	controls_panel.add_child(actions)

	order_label = _add_label(root, "", 15)
	losses_label = _add_label(root, "", 14)

	# Журнал располагается внизу, по центру.
	var log_center: CenterContainer = CenterContainer.new()
	log_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(log_center)

	var log_panel: PanelContainer = PanelContainer.new()
	log_panel.custom_minimum_size = Vector2(1200, 154)
	log_panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color("#151e2b"),
			Color("#3a485a")
		)
	)
	log_center.add_child(log_panel)

	var log_column: VBoxContainer = VBoxContainer.new()
	log_column.add_theme_constant_override("separation", 4)
	log_panel.add_child(log_column)

	var log_title: Label = _add_label(
		log_column,
		"ЖУРНАЛ",
		18
	)
	log_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	log_view = RichTextLabel.new()
	log_view.bbcode_enabled = false
	log_view.scroll_following = true
	log_view.custom_minimum_size = Vector2(0, 108)
	log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_column.add_child(log_view)

func _make_panel_style(
	background_color: Color,
	border_color: Color,
	border_width: int = 1
) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()

	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(7)

	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8

	return style


func _build_reserve_column(
	parent: HBoxContainer,
	team: int
) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(250, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var border_color: Color = Color("#5e99c7")

	if team == BattleModel.DEFENDER:
		border_color = Color("#c49b67")

	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			Color("#18212e"),
			border_color
		)
	)
	parent.add_child(panel)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)

	var heading_text: String = "РЕЗЕРВ\nАТАКУЮЩЕГО"

	if team == BattleModel.DEFENDER:
		heading_text = "РЕЗЕРВ\nЗАЩИТНИКА"

	var heading: Label = _add_label(
		column,
		heading_text,
		19
	)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var list: VBoxContainer = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)

	reserve_lists[team] = list
	
	# Нижняя область находится вне ScrollContainer.
	# Кнопка командующего останется видимой при прокрутке.
	var reserve_actions: VBoxContainer = VBoxContainer.new()
	reserve_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reserve_actions.add_theme_constant_override("separation", 6)
	column.add_child(reserve_actions)

	reserve_action_rows[team] = reserve_actions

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
	selected_command_squad_id = -1
	notice = ""

	_refresh()


func _refresh() -> void:
	_sync_command_selection()

	status_label.text = _status_text()

	notice_label.text = notice
	notice_label.visible = not notice.is_empty()

	# Сначала создаются зоны и строки для кнопок.
	_refresh_board()

	# Затем в созданные строки добавляются доступные действия.
	_refresh_actions()

	_refresh_order()
	_refresh_losses()

	var journal_text: String = "\n".join(model.journal)

	# Простой выбор отряда не должен заново присваивать
	# текст журнала и сбивать его прокрутку.
	if log_view.text != journal_text:
		log_view.text = journal_text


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

	zone_order_rows.clear()
	zone_move_rows.clear()

	# Порядок задан явно:
	# Атакующий всегда слева, Защитник всегда справа.
	for team in [
		BattleModel.ATTACKER,
		BattleModel.DEFENDER
	]:
		var column: VBoxContainer = VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		board.add_child(column)

		var heading: Label = _add_label(
			column,
			model.players[team].title.to_upper(),
			21
		)
		heading.custom_minimum_size = Vector2(0, 28)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

		for zone in range(3):
			_build_zone_panel(column, team, zone)

	_refresh_reserve(BattleModel.ATTACKER)
	_refresh_reserve(BattleModel.DEFENDER)

func _build_zone_panel(
	parent: VBoxContainer,
	team: int,
	zone: int
) -> void:
	var squad: BattleModel.SquadState = model.squad_at(
		team,
		zone
	)

	var commander: BattleModel.OfficerState = _active_commander()
	var active_officer: BattleModel.OfficerState = model.current_officer()

	var highlighted: bool = false

	# Выделение зоны обычного активного офицера.
	if (
		model.phase == BattleModel.PHASE_BATTLE
		and active_officer != null
		and not active_officer.is_commander
		and active_officer.owner == team
		and active_officer.zone == zone
	):
		highlighted = true

	# Выделение выбранного командующим отряда.
	if (
		commander != null
		and commander.owner == team
		and squad != null
		and squad.id == selected_command_squad_id
	):
		highlighted = true

	# Выделение зоны обязательной замены.
	if (
		model.phase == BattleModel.PHASE_REPLACEMENT
		and model.replacement_team == team
		and model.replacement_zone == zone
	):
		highlighted = true

	var background_color: Color = Color("#182a3a")
	var border_color: Color = Color("#5e99c7")

	if team == BattleModel.DEFENDER:
		background_color = Color("#30271f")
		border_color = Color("#c49b67")

	var border_width: int = 1

	if highlighted:
		border_color = Color("#ffe39a")
		border_width = 3

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 180)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		"panel",
		_make_panel_style(
			background_color,
			border_color,
			border_width
		)
	)
	parent.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	panel.add_child(content)

	var clickable: bool = model.setup_team() == team

	if (
		commander != null
		and commander.owner == team
		and squad != null
	):
		clickable = true

	var card: Button = _add_button(
		content,
		_zone_text(team, zone),
		_on_field_card_clicked.bind(team, zone),
		not clickable
	)
	card.custom_minimum_size = Vector2(0, 96)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.clip_text = true
	_style_field_button(card, team)

	if squad != null:
		card.tooltip_text = _squad_tooltip_text(squad)

	# Приказы отряду и ожидание обычного офицера.
	# Командующий ждёт через кнопку под своим резервом.
	var order_row: HBoxContainer = HBoxContainer.new()
	order_row.custom_minimum_size = Vector2(0, 30)
	order_row.add_theme_constant_override("separation", 6)
	content.add_child(order_row)

	# Эта строка предназначена для перемещения
	# офицера В ЭТУ зону.
	var move_row: HBoxContainer = HBoxContainer.new()
	move_row.custom_minimum_size = Vector2(0, 30)
	move_row.add_theme_constant_override("separation", 6)
	content.add_child(move_row)

	var key: Vector2i = Vector2i(team, zone)

	zone_order_rows[key] = order_row
	zone_move_rows[key] = move_row

func _on_field_card_clicked(team: int, zone: int) -> void:
	if model.is_setup():
		_on_zone_clicked(team, zone)
		return

	var commander: BattleModel.OfficerState = _active_commander()

	if commander == null:
		return

	if commander.owner != team:
		return

	var squad: BattleModel.SquadState = model.squad_at(
		team,
		zone
	)

	if squad == null:
		return

	_select_command_squad(team, squad.id)

func _style_field_button(button: Button, team: int) -> void:
	var background_color: Color = Color("#20364b")
	var border_color: Color = Color("#5e99c7")

	if team == BattleModel.DEFENDER:
		background_color = Color("#3d3027")
		border_color = Color("#c49b67")

	var normal: StyleBoxFlat = _make_panel_style(
		background_color,
		border_color
	)

	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = background_color.lightened(0.12)

	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = background_color.lightened(0.08)
	pressed.border_color = Color("#ffe39a")
	pressed.set_border_width_all(2)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("disabled", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)

	button.add_theme_color_override(
		"font_color",
		Color("#f0f3f8")
	)
	button.add_theme_color_override(
		"font_disabled_color",
		Color("#f0f3f8")
	)
	button.add_theme_color_override(
		"font_hover_color",
		Color("#ffffff")
	)
	button.add_theme_color_override(
		"font_pressed_color",
		Color("#ffffff")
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


func _refresh_reserve(team: int) -> void:
	var list: VBoxContainer = reserve_lists[team] as VBoxContainer
	_clear_children(list)

	var own_setup: bool = model.setup_team() == team
	var commander: BattleModel.OfficerState = _active_commander()

	# Во время расстановки эта кнопка служит
	# местом назначения для выбранного объекта.
	if own_setup:
		var reserve_destination: Button = _add_button(
			list,
			"Поместить выбранное\nв резерв",
			_on_zone_clicked.bind(team, BattleModel.RESERVE),
			selected_id == -1
		)
		reserve_destination.custom_minimum_size = Vector2(0, 46)

	var reserve_squads: Array[BattleModel.SquadState] = model.reserve_squads(
		team
	)

	_add_label(
		list,
		"Отряды: %d" % reserve_squads.size(),
		17
	)

	if reserve_squads.is_empty():
		_add_label(list, "В резерве нет отрядов.", 15)

	for squad in reserve_squads:
		var replacement_candidate: bool = (
			model.phase == BattleModel.PHASE_REPLACEMENT
			and model.replacement_team == team
			and squad.id != model.replacement_excluded_id
		)

		var commander_can_select: bool = (
			commander != null
			and commander.owner == team
		)

		var clickable: bool = (
			own_setup
			or replacement_candidate
			or commander_can_select
		)

		var is_selected: bool = (
			own_setup
			and selected_kind == "squad"
			and selected_id == squad.id
		)

		if (
			commander_can_select
			and selected_command_squad_id == squad.id
		):
			is_selected = true

		var marker: String = ""

		if is_selected:
			marker = "✓ "

		var text: String = (
			"%s%s — %d\n%s"
			% [
				marker,
				squad.title,
				squad.strength,
				squad.kind.display_name
			]
		)

		if replacement_candidate:
			text += "\nВыставить на замену"

		elif (
			model.phase == BattleModel.PHASE_REPLACEMENT
			and model.replacement_team == team
			and squad.id == model.replacement_excluded_id
		):
			text += "\nНедоступен для этой замены"

		var button: Button = _add_button(
			list,
			text,
			_on_reserve_squad_clicked.bind(team, squad.id),
			not clickable
		)
		button.custom_minimum_size = Vector2(0, 62)
		button.clip_text = true
		button.toggle_mode = true
		button.set_pressed_no_signal(is_selected)
		button.tooltip_text = _squad_tooltip_text(squad)

		_style_field_button(button, team)

		if (
			commander_can_select
			and selected_command_squad_id == squad.id
		):
			_add_label(
				list,
				"Отряд выбран. Приказы атаки и отступления "
				+ "доступны только отрядам на поле.",
				14
			)

	_add_label(list, "Офицеры резерва", 17)

	if _hide_officers(team):
		_add_label(list, "Скрыты.", 15)
		return

	var reserve_officers: Array[BattleModel.OfficerState] = model.officers_at(
		team,
		BattleModel.RESERVE
	)

	if reserve_officers.is_empty():
		_add_label(list, "Нет.", 15)
		return

	var active_officer: BattleModel.OfficerState = model.current_officer()

	for officer in reserve_officers:
		var marker: String = ""

		if (
			active_officer != null
			and active_officer.id == officer.id
		):
			marker = "▶ "

		var suffix: String = ""

		if officer.is_commander:
			suffix = "\nКомандующий"

		_add_label(
			list,
			"%s%s [%d]%s"
			% [
				marker,
				officer.title,
				officer.initiative,
				suffix
			],
			15
		)


func _on_reserve_squad_clicked(
	team: int,
	squad_id: int
) -> void:
	# При расстановке нажатие выбирает отряд.
	if model.is_setup():
		if model.setup_team() == team:
			_select_piece("squad", squad_id)

		return

	# При обязательной замене нажатие сразу
	# выставляет выбранный резервный отряд.
	if model.phase == BattleModel.PHASE_REPLACEMENT:
		if team != model.replacement_team:
			return

		if squad_id == model.replacement_excluded_id:
			return

		_choose_replacement(squad_id)
		return

	# В ход командующего нажатие выбирает отряд.
	_select_command_squad(team, squad_id)

func _on_zone_clicked(team: int, zone: int) -> void:
	if model.setup_team() != team:
		return

	if selected_id == -1:
		notice = (
			"Сначала выберите отряд или офицера "
			+ "в панели расстановки под полем."
		)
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

func _active_commander() -> BattleModel.OfficerState:
	if model.phase != BattleModel.PHASE_BATTLE:
		return null

	var officer: BattleModel.OfficerState = model.current_officer()

	if officer == null:
		return null

	if not officer.is_commander:
		return null

	return officer


func _select_command_squad(
	team: int,
	squad_id: int
) -> void:
	var commander: BattleModel.OfficerState = _active_commander()

	if commander == null:
		return

	if commander.owner != team:
		return

	var squad: BattleModel.SquadState = model.get_squad(
		team,
		squad_id
	)

	if squad == null:
		return

	if squad.strength <= 0 or squad.zone == BattleModel.DESTROYED:
		return

	selected_command_squad_id = squad.id
	notice = ""

	_refresh()


func _sync_command_selection() -> void:
	var commander: BattleModel.OfficerState = _active_commander()

	# Вне хода командующего его выбор не сохраняется.
	if commander == null:
		selected_command_squad_id = -1
		return

	if selected_command_squad_id == -1:
		return

	var squad: BattleModel.SquadState = model.get_squad(
		commander.owner,
		selected_command_squad_id
	)

	if squad == null:
		selected_command_squad_id = -1
		return

	if squad.strength <= 0 or squad.zone == BattleModel.DESTROYED:
		selected_command_squad_id = -1

# ---------------------------
# Панель действий
# ---------------------------
func _refresh_actions() -> void:
	_clear_children(actions)

	# Убираем действия предыдущего командующего.
	# Нужная кнопка будет создана заново ниже.
	for team in [
		BattleModel.ATTACKER,
		BattleModel.DEFENDER
	]:
		if not reserve_action_rows.has(team):
			continue

		var reserve_actions: VBoxContainer = (
			reserve_action_rows[team] as VBoxContainer
		)

		_clear_children(reserve_actions)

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
				"Бой завершен. Для повторного запуска "
				+ "нажмите «Новый бой»."
			)

func _build_setup_controls() -> void:
	var team: int = model.setup_team()

	_add_label(
		actions,
		"Расстановка: выберите объект ниже, затем нажмите "
		+ "нужную зону. Для отправки в резерв используйте "
		+ "кнопку в своей колонке резерва.",
		15
	)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	actions.add_child(row)

	# Отряды.
	var squad_column: VBoxContainer = VBoxContainer.new()
	squad_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_column.size_flags_stretch_ratio = 2.0
	squad_column.add_theme_constant_override("separation", 4)
	row.add_child(squad_column)

	_add_label(squad_column, "Отряды", 17)

	var squad_grid: GridContainer = GridContainer.new()
	squad_grid.columns = 6
	squad_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	squad_grid.add_theme_constant_override("h_separation", 5)
	squad_column.add_child(squad_grid)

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
		squad_button.custom_minimum_size = Vector2(90, 46)
		squad_button.clip_text = true
		squad_button.tooltip_text = _squad_tooltip_text(squad)
		squad_button.add_theme_font_size_override("font_size", 14)

	# Офицеры.
	var officer_column: VBoxContainer = VBoxContainer.new()
	officer_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	officer_column.size_flags_stretch_ratio = 1.0
	officer_column.add_theme_constant_override("separation", 4)
	row.add_child(officer_column)

	_add_label(officer_column, "Офицеры", 17)

	var officer_grid: GridContainer = GridContainer.new()
	officer_grid.columns = 3
	officer_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	officer_grid.add_theme_constant_override("h_separation", 5)
	officer_column.add_child(officer_grid)

	for officer in model.players[team].officers:
		var marker: String = ""

		if selected_kind == "officer" and selected_id == officer.id:
			marker = "✓ "

		var officer_button: Button = _add_button(
			officer_grid,
			"%s%s\nИнициатива: %d"
			% [
				marker,
				officer.title,
				officer.initiative
			],
			_select_piece.bind("officer", officer.id)
		)
		officer_button.custom_minimum_size = Vector2(90, 46)
		officer_button.clip_text = true
		officer_button.add_theme_font_size_override("font_size", 14)

	# Подтверждение.
	var confirm_column: VBoxContainer = VBoxContainer.new()
	confirm_column.custom_minimum_size = Vector2(230, 0)
	confirm_column.add_theme_constant_override("separation", 4)
	row.add_child(confirm_column)

	_add_label(confirm_column, "Один офицер — в резерве", 16)

	var confirm_button: Button = _add_button(
		confirm_column,
		"Подтвердить расстановку",
		_confirm_setup
	)
	confirm_button.custom_minimum_size = Vector2(0, 46)
	confirm_button.add_theme_font_size_override("font_size", 14)

func _build_commander_controls(
	officer: BattleModel.OfficerState
) -> void:
	# Ожидание относится к командующему, а не к выбранному
	# отряду. Поэтому создаём кнопку до любых ранних return.
	if reserve_action_rows.has(officer.owner):
		var reserve_actions: VBoxContainer = (
			reserve_action_rows[officer.owner] as VBoxContainer
		)

		var wait_button: Button = _add_wait_button(
			reserve_actions
		)

		wait_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wait_button.custom_minimum_size = Vector2(0, 36)
		wait_button.tooltip_text = (
			"Пропустить текущий ход командующего. "
			+ "Выбирать отряд не требуется."
		)

	if selected_command_squad_id == -1:
		_add_label(
			actions,
			"%s — командующий. "
			% officer.title
			+ "Нажмите собственный отряд, "
			+ "чтобы выбрать его для приказа. "
			+ "Для пропуска хода нажмите «Ждать» "
			+ "под своим резервом.",
			16
		)
		return

	var squad: BattleModel.SquadState = model.get_squad(
		officer.owner,
		selected_command_squad_id
	)

	if squad == null:
		return

	if squad.zone == BattleModel.RESERVE:
		_add_label(
			actions,
			"Выбран %s в резерве. "
			% squad.title
			+ "Для атаки или отступления выберите "
			+ "собственный отряд на поле. "
			+ "Ожидание доступно под своим резервом.",
			16
		)
		return

	_add_label(
		actions,
		"Командующий выбрал %s. "
		% squad.title
		+ "Кнопки приказов находятся у этого отряда. "
		+ "Нажатие на другой собственный отряд меняет выбор. "
		+ "Кнопка «Ждать» находится под своим резервом.",
		16
	)

	# show_wait остаётся false:
	# командующий ждёт через кнопку под резервом.
	_show_zone_orders(
		officer.owner,
		squad.zone
	)

func _show_zone_orders(
	team: int,
	zone: int,
	show_wait: bool = false
) -> void:
	var key: Vector2i = Vector2i(team, zone)

	if not zone_order_rows.has(key):
		return

	var row: HBoxContainer = zone_order_rows[key] as HBoxContainer
	_clear_children(row)

	var squad: BattleModel.SquadState = model.squad_at(
		team,
		zone
	)

	# Обычный офицер может ждать даже без отряда.
	# Командующему локальные приказы без отряда не нужны.
	if squad == null and not show_wait:
		return

	var attack_disabled: bool = true
	var retreat_disabled: bool = true

	if squad != null:
		attack_disabled = not _has_attack_target(team, zone)
		retreat_disabled = model.reserve_squads(team).is_empty()

	if team == BattleModel.ATTACKER:
		_add_local_order_button(
			row,
			"← Отступить",
			"retreat",
			zone,
			retreat_disabled
		)

		_add_horizontal_spacer(row)

		if show_wait:
			_add_wait_button(row)
			_add_horizontal_spacer(row)

		_add_local_order_button(
			row,
			"Атаковать →",
			"attack",
			zone,
			attack_disabled
		)

	else:
		_add_local_order_button(
			row,
			"← Атаковать",
			"attack",
			zone,
			attack_disabled
		)

		_add_horizontal_spacer(row)

		if show_wait:
			_add_wait_button(row)
			_add_horizontal_spacer(row)

		_add_local_order_button(
			row,
			"Отступить →",
			"retreat",
			zone,
			retreat_disabled
		)

func _add_wait_button(parent: Node) -> Button:
	var button: Button = _add_button(
		parent,
		"Ждать",
		_on_wait_pressed
	)

	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(100, 30)
	button.add_theme_font_size_override("font_size", 14)

	button.tooltip_text = (
		"Пропустить текущий ход офицера. "
		+ "Отряды и офицеры остаются на своих местах."
	)

	return button


func _on_wait_pressed() -> void:
	# Зона для ожидания не используется.
	_do_action("wait", BattleModel.RESERVE)

func _add_local_order_button(
	parent: HBoxContainer,
	text: String,
	action: String,
	zone: int,
	disabled: bool
) -> void:
	var button: Button = _add_button(
		parent,
		text,
		_do_action.bind(action, zone),
		disabled
	)

	# Свободное место занимает разделитель, а не кнопки.
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(128, 30)
	button.add_theme_font_size_override("font_size", 14)

	var officer: BattleModel.OfficerState = model.current_officer()
	var has_source: bool = false

	if officer != null:
		has_source = model.squad_at(
			officer.owner,
			zone
		) != null

	if action == "attack":
		if not has_source:
			button.tooltip_text = "В зоне нет собственного отряда."
		elif disabled:
			button.tooltip_text = "Нет допустимой цели для атаки."
		else:
			button.tooltip_text = "Отдать приказ атаковать."

	elif action == "retreat":
		if not has_source:
			button.tooltip_text = "В зоне нет собственного отряда."
		elif disabled:
			button.tooltip_text = (
				"Отступление невозможно: "
				+ "в резерве нет другого отряда."
			)
		else:
			button.tooltip_text = (
				"Отступить и выбрать другой отряд "
				+ "из резерва на замену."
			)

func _add_horizontal_spacer(parent: HBoxContainer) -> void:
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(spacer)

func _show_move_button(
	officer: BattleModel.OfficerState,
	destination: int
) -> void:
	var key: Vector2i = Vector2i(
		officer.owner,
		destination
	)

	if not zone_move_rows.has(key):
		return

	var row: HBoxContainer = zone_move_rows[key] as HBoxContainer

	var button: Button = _add_button(
		row,
		"Перейти сюда: %s" % officer.title,
		_move_officer.bind(destination)
	)
	button.custom_minimum_size = Vector2(0, 30)
	button.add_theme_font_size_override("font_size", 14)

	button.tooltip_text = (
		"Переместить офицера из зоны «%s» в зону «%s». "
		% [
			BattleModel.ZONE_NAMES[officer.zone],
			BattleModel.ZONE_NAMES[destination]
		]
		+ "Отряд остаётся на прежнем месте."
	)

func _has_attack_target(team: int, zone: int) -> bool:
	if model.squad_at(team, zone) == null:
		return false

	var enemy: int = 1 - team

	# В первую очередь — противник напротив.
	if model.squad_at(enemy, zone) != null:
		return true

	# При пустой противоположной зоне фланг
	# может атаковать вражеский центр.
	if zone != BattleModel.CENTER:
		return model.squad_at(enemy, BattleModel.CENTER) != null

	return false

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
		"%s: нажмите доступный отряд в своём резерве. "
		% model.players[model.replacement_team].title
		+ "Он займёт подсвеченную зону «%s»."
		% BattleModel.ZONE_NAMES[model.replacement_zone],
		17
	)

	if model.replacement_excluded_id != -1:
		_add_label(
			actions,
			"Только что отступивший отряд "
			+ "нельзя вернуть этой заменой.",
			15
		)


func _choose_replacement(squad_id: int) -> void:
	_apply_result(model.choose_replacement(squad_id))


func _build_battle_controls() -> void:
	var officer: BattleModel.OfficerState = model.current_officer()

	if officer == null:
		return

	if officer.is_commander:
		_build_commander_controls(officer)
		return

	_add_label(
		actions,
		"%s: приказы находятся в его зоне. "
		% officer.title
		+ "«Ждать» пропускает текущий ход. "
		+ "Кнопки перехода расположены в соседних зонах "
		+ "и перемещают только офицера.",
		16
	)

	# Показываем строку действий даже в пустой зоне:
	# ожидание не требует наличия отряда.
	_show_zone_orders(
		officer.owner,
		officer.zone,
		true
	)

	var squad: BattleModel.SquadState = model.squad_at(
		officer.owner,
		officer.zone
	)

	if squad == null:
		_add_label(
			actions,
			"В зоне активного офицера нет отряда. "
			+ "Доступны ожидание и перемещение офицера.",
			15
		)

	for destination in range(3):
		if absi(destination - officer.zone) != 1:
			continue

		_show_move_button(officer, destination)

func _do_action(action: String, zone: int) -> void:
	_apply_result(model.perform_action(action, zone))


func _move_officer(destination: int) -> void:
	_apply_result(model.move_officer(destination))


func _apply_result(error: String) -> void:
	notice = error

	if error.is_empty():
		selected_command_squad_id = -1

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
