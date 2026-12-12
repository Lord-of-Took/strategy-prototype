class_name BattleModel
extends RefCounted


const ATTACKER: int = 0
const DEFENDER: int = 1

const LEFT: int = 0
const CENTER: int = 1
const RIGHT: int = 2

const RESERVE: int = -1
const DESTROYED: int = -2

const PHASE_DEFENDER_SETUP: String = "defender_setup"
const PHASE_ATTACKER_SETUP: String = "attacker_setup"
const PHASE_BATTLE: String = "battle"
const PHASE_REPLACEMENT: String = "replacement"
const PHASE_FINISHED: String = "finished"

const STARTING_SQUADS: int = 6
const STARTING_OFFICERS: int = 3

const ZONE_NAMES: Array[String] = [
	"Левый фланг",
	"Центр",
	"Правый фланг"
]

enum StrikeType {
	RANGED,
	MELEE
}

# Конкретный отряд.
# kind — общие неизменяемые характеристики типа.
# strength и zone — состояние конкретного отряда.
class SquadState:
	extends RefCounted

	var id: int
	var owner: int
	var title: String
	var kind: UnitType
	var strength: int
	var zone: int = -1

	func _init(
		new_id: int,
		new_owner: int,
		new_title: String,
		new_kind: UnitType
	) -> void:
		id = new_id
		owner = new_owner
		title = new_title
		kind = new_kind
		strength = kind.initial_strength


class OfficerState:
	extends RefCounted

	var id: int
	var owner: int
	var title: String
	var initiative: int
	var zone: int = -1
	var is_commander: bool = false

	# Фиксированный случайный порядок при равной инициативе
	# внутри одной команды.
	var tie_rank: int = 0

	func _init(
		new_id: int,
		new_owner: int,
		new_title: String,
		new_initiative: int
	) -> void:
		id = new_id
		owner = new_owner
		title = new_title
		initiative = new_initiative


class PlayerState:
	extends RefCounted

	var id: int
	var title: String

	# Включает и действующие, и уничтоженные отряды.
	var squads: Array[SquadState] = []
	var officers: Array[OfficerState] = []

	func _init(new_id: int, new_title: String) -> void:
		id = new_id
		title = new_title


class SectorState:
	extends RefCounted

	# Первый индекс — игрок, второй — зона.
	# В ячейке находится SquadState или null.
	var zones: Array = [
		[null, null, null],
		[null, null, null]
	]


var players: Array[PlayerState] = []
var sector: SectorState = SectorState.new()

var phase: String = PHASE_DEFENDER_SETUP
var round_number: int = 0

var turn_order: Array[OfficerState] = []
var turn_index: int = 0

var journal: Array[String] = []

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var used_seed: int = 0

# -1 означает ничью или отсутствие победителя.
# Различается по phase.
var winner: int = -1
var victory_reason: String = ""

# Параметры текущего обязательного выставления резерва.
var replacement_team: int = -1
var replacement_zone: int = -1
var replacement_excluded_id: int = -1

# Освободившиеся зоны в рамках текущего действия.
var _vacancies: Array[Dictionary] = []


func _init(
	starting_lineup: Array[UnitType],
	seed_value: int = 12345
) -> void:
	assert(
		starting_lineup.size() == STARTING_SQUADS,
		"Стартовый состав должен содержать ровно %d отрядов."
		% STARTING_SQUADS
	)

	for template in starting_lineup:
		assert(template != null, "Не указан тип стартового отряда.")

		assert(
			template.initial_strength > 0,
			"Начальная численность отряда должна быть положительной."
		)

	if seed_value == 0:
		rng.randomize()
	else:
		rng.seed = seed_value

	used_seed = rng.seed

	players.append(PlayerState.new(ATTACKER, "Атакующий"))
	players.append(PlayerState.new(DEFENDER, "Защитник"))

	for team in range(2):
		var prefix: String = "А" if team == ATTACKER else "З"

		for index in range(starting_lineup.size()):
			var template: UnitType = starting_lineup[index]

			var squad: SquadState = SquadState.new(
				team * 100 + index + 1,
				team,
				"%s-%d" % [prefix, index + 1],
				template
			)

			players[team].squads.append(squad)

		for index in range(STARTING_OFFICERS):
			var officer: OfficerState = OfficerState.new(
				1000 + team * 100 + index + 1,
				team,
				"%s-О%d" % [prefix, index + 1],
				rng.randi_range(1, 20)
			)

			players[team].officers.append(officer)

		_assign_fixed_tie_ranks(team)

	_log("Новый бой. Seed: %d." % used_seed)
	_log("Защитник выполняет расстановку первым.")

func _assign_fixed_tie_ranks(team: int) -> void:
	var shuffled: Array[OfficerState] = []

	for officer in players[team].officers:
		shuffled.append(officer)

	# Fisher–Yates с тем же управляемым генератором случайных чисел.
	for index in range(shuffled.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var temporary: OfficerState = shuffled[index]
		shuffled[index] = shuffled[other]
		shuffled[other] = temporary

	for index in range(shuffled.size()):
		shuffled[index].tie_rank = index


func _log(message: String) -> void:
	journal.append(message)


func setup_team() -> int:
	if phase == PHASE_DEFENDER_SETUP:
		return DEFENDER

	if phase == PHASE_ATTACKER_SETUP:
		return ATTACKER

	return -1


func is_setup() -> bool:
	return setup_team() != -1


func squad_at(team: int, zone: int) -> SquadState:
	if team < 0 or team >= players.size():
		return null

	if zone < LEFT or zone > RIGHT:
		return null

	return sector.zones[team][zone] as SquadState


func get_squad(team: int, squad_id: int) -> SquadState:
	if team < 0 or team >= players.size():
		return null

	for squad in players[team].squads:
		if squad.id == squad_id:
			return squad

	return null


func get_officer(team: int, officer_id: int) -> OfficerState:
	if team < 0 or team >= players.size():
		return null

	for officer in players[team].officers:
		if officer.id == officer_id:
			return officer

	return null


func reserve_squads(
	team: int,
	excluded_id: int = -1
) -> Array[SquadState]:
	var result: Array[SquadState] = []

	for squad in players[team].squads:
		if (
			squad.strength > 0
			and squad.zone == RESERVE
			and squad.id != excluded_id
		):
			result.append(squad)

	return result


func officers_at(team: int, zone: int) -> Array[OfficerState]:
	var result: Array[OfficerState] = []

	for officer in players[team].officers:
		if officer.zone == zone:
			result.append(officer)

	return result


func destroyed_squads(team: int) -> Array[SquadState]:
	var result: Array[SquadState] = []

	for squad in players[team].squads:
		if squad.zone == DESTROYED:
			result.append(squad)

	return result


# ---------------------------
# Расстановка
# ---------------------------

func place_squad(squad_id: int, destination: int) -> String:
	var team: int = setup_team()

	if team == -1:
		return "Сейчас нельзя менять расстановку."

	if destination < RESERVE or destination > RIGHT:
		return "Недопустимая зона."

	var squad: SquadState = get_squad(team, squad_id)

	if squad == null:
		return "Отряд не найден."

	if squad.strength <= 0:
		return "Нельзя расставлять уничтоженный отряд."

	var previous_zone: int = squad.zone

	if previous_zone == destination:
		return ""

	var occupant: SquadState = null

	if destination != RESERVE:
		occupant = squad_at(team, destination)

	if previous_zone != RESERVE:
		sector.zones[team][previous_zone] = null

	# При помещении в занятую зону отряды меняются местами.
	# Если выбранный отряд был в резерве, прежний уходит в резерв.
	if occupant != null:
		occupant.zone = previous_zone

		if previous_zone != RESERVE:
			sector.zones[team][previous_zone] = occupant

	squad.zone = destination

	if destination != RESERVE:
		sector.zones[team][destination] = squad

	return ""


func place_officer(officer_id: int, destination: int) -> String:
	var team: int = setup_team()

	if team == -1:
		return "Сейчас нельзя менять расстановку."

	if destination < RESERVE or destination > RIGHT:
		return "Недопустимая зона."

	var officer: OfficerState = get_officer(team, officer_id)

	if officer == null:
		return "Офицер не найден."

	officer.zone = destination
	return ""


func confirm_setup() -> String:
	var team: int = setup_team()

	if team == -1:
		return "Сейчас нет этапа расстановки."

	var alive_count: int = 0
	var occupied_count: int = 0

	for squad in players[team].squads:
		if squad.strength > 0:
			alive_count += 1

	for zone in range(3):
		if squad_at(team, zone) != null:
			occupied_count += 1

	if alive_count == 0:
		return "У игрока нет отрядов."

	if occupied_count != mini(alive_count, 3):
		return "Выставьте на поле максимально возможное число отрядов."

	if alive_count >= 3:
		for zone in range(3):
			if squad_at(team, zone) == null:
				return "При наличии трех отрядов должны быть заполнены все зоны."
	else:
		if squad_at(team, CENTER) == null:
			return "При числе отрядов меньше трех центр обязателен."

	var reserve_officers: Array[OfficerState] = officers_at(team, RESERVE)

	if reserve_officers.size() != 1:
		return "В резерве должен остаться ровно один офицер."

	_log("%s завершил расстановку." % players[team].title)

	if team == DEFENDER:
		phase = PHASE_ATTACKER_SETUP
		_log("Теперь расставляется Атакующий. Офицеры Защитника скрыты.")
	else:
		_start_battle()

	return ""


func _start_battle() -> void:
	turn_order.clear()

	for player in players:
		for officer in player.officers:
			officer.is_commander = officer.zone == RESERVE
			turn_order.append(officer)

	turn_order.sort_custom(_officer_before)

	round_number = 1
	turn_index = 0
	phase = PHASE_BATTLE

	_log("Бой начался. Офицеры обеих сторон раскрыты.")
	_log("Раунд 1.")


func _officer_before(a: OfficerState, b: OfficerState) -> bool:
	if a.initiative != b.initiative:
		return a.initiative > b.initiative

	if a.owner != b.owner:
		return a.owner == ATTACKER

	return a.tie_rank < b.tie_rank


# ---------------------------
# Очередность
# ---------------------------

func current_officer() -> OfficerState:
	if turn_order.is_empty():
		return null

	if phase != PHASE_BATTLE and phase != PHASE_REPLACEMENT:
		return null

	return turn_order[turn_index]


func _advance_turn() -> void:
	turn_index += 1

	if turn_index >= turn_order.size():
		turn_index = 0
		round_number += 1
		_log("Раунд %d." % round_number)

	phase = PHASE_BATTLE


# ---------------------------
# Действия офицера
# ---------------------------

func move_officer(destination: int) -> String:
	if phase != PHASE_BATTLE:
		return "Сейчас нельзя выполнить действие."

	var officer: OfficerState = current_officer()

	if officer == null:
		return "Нет активного офицера."

	if officer.is_commander:
		return "Командующий не может перемещаться."

	if destination < LEFT or destination > RIGHT:
		return "Недопустимая зона."

	if absi(destination - officer.zone) != 1:
		return "Офицер может перейти только в соседнюю зону."

	var old_zone: int = officer.zone
	officer.zone = destination

	_log(
		"%s: перемещение «%s» → «%s». Отряд остается на месте."
		% [
			officer.title,
			ZONE_NAMES[old_zone],
			ZONE_NAMES[destination]
		]
	)

	_continue_resolution()
	return ""


func perform_action(
	action: String,
	chosen_zone: int = -1
) -> String:
	if phase != PHASE_BATTLE:
		return "Сейчас нельзя выполнить действие."

	if (
		action != "attack"
		and action != "retreat"
		and action != "wait"
	):
		return "Неизвестное действие."

	var officer: OfficerState = current_officer()

	if officer == null:
		return "Нет активного офицера."

	# Ожидание относится к самому офицеру.
	# Для него не требуется выбирать зону или отряд.
	if action == "wait":
		var role: String = "Офицер"

		if officer.is_commander:
			role = "Командующий"

		_log(
			"%s %s (%s) ждёт и пропускает ход."
			% [
				role,
				officer.title,
				players[officer.owner].title
			]
		)

		_continue_resolution()
		return ""

	var source_zone: int = officer.zone

	if officer.is_commander:
		source_zone = chosen_zone

	if source_zone < LEFT or source_zone > RIGHT:
		return "Выберите зону с собственным отрядом."

	var source: SquadState = squad_at(
		officer.owner,
		source_zone
	)

	if source == null:
		return "В выбранной зоне нет собственного отряда."

	if action == "attack":
		var target: SquadState = _attack_target(source)

		if target == null:
			return "Нет допустимой цели для атаки."

		_log(
			"%s приказывает %s атаковать."
			% [officer.title, source.title]
		)

		_resolve_attack(source, target)

	else:
		if reserve_squads(officer.owner).is_empty():
			return (
				"Отступление невозможно: "
				+ "в резерве нет другого отряда."
			)

		_log(
			"%s приказывает %s отступать."
			% [officer.title, source.title]
		)

		# При отступлении отвечает только отряд строго напротив.
		# Переход к вражескому центру здесь не используется.
		var opposing: SquadState = squad_at(
			1 - source.owner,
			source.zone
		)

		if source.kind.is_retreat:
			_log(
				"%s: is_retreat — отступление без контратаки."
				% source.title
			)

		elif opposing != null:
			# Нестрелковый противник пропустит удар
			# внутри _strike().
			_strike(
				opposing,
				source,
				StrikeType.RANGED,
				"Дальний бой — контратака перед отступлением"
			)

		if source.strength > 0:
			var freed_zone: int = source.zone

			sector.zones[source.owner][freed_zone] = null
			source.zone = RESERVE

			_queue_vacancy(
				source.owner,
				freed_zone,
				source.id
			)

			_log(
				"%s отступил в резерв. Численность: %d."
				% [source.title, source.strength]
			)

		else:
			_log(
				"%s уничтожен до завершения отступления."
				% source.title
			)

	# Единственная точка завершения действия.
	# Сначала замены, затем победа и переход хода.
	_continue_resolution()
	return ""

func _attack_target(source: SquadState) -> SquadState:
	var enemy: int = 1 - source.owner
	var target: SquadState = squad_at(enemy, source.zone)

	if target != null:
		return target

	if source.zone != CENTER:
		return squad_at(enemy, CENTER)

	return null

func _effective_strike_count(
	source: SquadState,
	target: SquadState,
	strike_type: StrikeType,
	modifiers: Array[String]
) -> int:
	# Уничтоженный отряд не атакует.
	# По уничтоженной цели удары не выполняются.
	if source.strength <= 0 or target.strength <= 0:
		return 0

	# Базовое число бросков равно текущей численности
	# атакующего отряда на начало конкретного удара.
	var strikes: int = source.strength

	# Все свойства, влияющие на число ударов,
	# применяются в этом методе.
	if (
		strike_type == StrikeType.MELEE
		and target.kind.is_noble
	):
		strikes = mini(strikes, target.strength)

		modifiers.append(
			"is_noble цели: не более %d ударов"
			% target.strength
		)

	# Число бросков не может быть отрицательным.
	# Это также защищает от будущих штрафов к числу ударов.
	return maxi(0, strikes)

func _effective_attack_chance(
	source: SquadState,
	target: SquadState,
	strike_type: StrikeType
) -> float:
	var chance: float = 0.0
	var armor: float = target.kind.armor_rating

	match strike_type:
		StrikeType.RANGED:
			chance = source.kind.ranged_attack_chance

		StrikeType.MELEE:
			chance = source.kind.melee_attack_chance

		_:
			return 0.0

	var flank_attack: bool = (
		source.zone != CENTER
		and target.zone == CENTER
	)

	if target.zone == CENTER and not flank_attack:
		if squad_at(target.owner, LEFT) != null:
			armor += 0.1

		if squad_at(target.owner, RIGHT) != null:
			armor += 0.1

	# Учитываем броню
	chance -= armor

	# Уклонение уменьшает уже рассчитанный шанс.
	if (
		strike_type == StrikeType.RANGED
		and target.kind.is_evasive
	):
		chance *= 0.5

	return clampf(chance, 0.1, 1.0)

func _resolve_exchange(
	source: SquadState,
	target: SquadState,
	strike_type: StrikeType
) -> void:
	if source.strength <= 0 or target.strength <= 0:
		return

	var phase_name: String = ""

	match strike_type:
		StrikeType.RANGED:
			phase_name = "Дальний бой"

		StrikeType.MELEE:
			phase_name = "Ближний бой"

		_:
			return

	_log("Фаза: %s." % phase_name)

	# Первый удар выполняет исходный инициатор действия.
	_strike(
		source,
		target,
		strike_type,
		"%s — атака" % phase_name
	)

	# Отвечает только исходная выжившая цель.
	# Если она уничтожена, резерв сюда не подставляется.
	if target.strength > 0 and source.strength > 0:
		_strike(
			target,
			source,
			strike_type,
			"%s — контратака" % phase_name
		)

func _resolve_attack(
	source: SquadState,
	target: SquadState
) -> void:
	# Флаг принадлежит исходному инициатору действия.
	var skip_melee: bool = source.kind.is_skirmisher

	_resolve_exchange(
		source,
		target,
		StrikeType.RANGED
	)

	if skip_melee:
		_log(
			"Ближний бой не проводится: "
			+ "у инициатора %s включён is_skirmisher."
			% source.title
		)
		return

	# Ближний бой возможен только между двумя
	# исходными выжившими участниками.
	if source.strength <= 0 or target.strength <= 0:
		_log(
			"Ближний бой не проводится: "
			+ "один из исходных отрядов уничтожен."
		)
		return

	_resolve_exchange(
		source,
		target,
		StrikeType.MELEE
	)

func _strike(
	source: SquadState,
	target: SquadState,
	strike_type: StrikeType,
	description: String
) -> void:
	if source.strength <= 0 or target.strength <= 0:
		return
		
	var is_ranged = source.kind.is_ranged
	var is_mounted = source.kind.is_mounted and not is_ranged
	
	var _strike_type = strike_type
	
	if (is_mounted):
		_strike_type = StrikeType.MELEE

	# Нестрелковый отряд не выполняет дальний удар.
	if (
		_strike_type == StrikeType.RANGED
		and not is_ranged
		and not is_mounted
	):
		_log(
			"%s: %s пропускает дальний удар — "
			% [description, source.title]
			+ "отряд не является стрелковым."
		)
		return

	# Кавалерийский отряд пропускает фазу ближнего боя.
	if (
		strike_type == StrikeType.MELEE
		and is_mounted
	):
		_log(
			"%s: %s пропускает ближний удар — "
			% [description, source.title]
			+ "отряд уже совершил рукопашную атаку ранее."
		)
		return

	var chance: float = _effective_attack_chance(
		source,
		target,
		_strike_type
	)

	var modifiers: Array[String] = []

	if (
		_strike_type == StrikeType.RANGED
		and target.kind.is_evasive
	):
		modifiers.append(
			"is_evasive цели: шанс попадания уменьшен вдвое"
		)

	# Число бросков рассчитывается один раз,
	# непосредственно перед выполнением этого удара.
	var strikes: int = _effective_strike_count(
		source,
		target,
		_strike_type,
		modifiers
	)

	var hits: int = 0

	for index in range(strikes):
		if rng.randf() < chance:
			hits += 1

	var actual_losses: int = mini(hits, target.strength)
	target.strength = maxi(0, target.strength - hits)

	var flank_text: String = ""

	if source.zone != CENTER and target.zone == CENTER:
		flank_text = ", с фланга"

	var modifiers_text: String = ""

	if not modifiers.is_empty():
		modifiers_text = " Модификаторы: %s." % "; ".join(modifiers)

	_log(
		(
			"%s%s: %s → %s. Ударов: %d, шанс: %.1f%%, "
			+ "попаданий: %d, потерь: %d, осталось: %d.%s"
		)
		% [
			description,
			flank_text,
			source.title,
			target.title,
			strikes,
			chance * 100.0,
			hits,
			actual_losses,
			target.strength,
			modifiers_text
		]
	)

	if target.strength == 0:
		_destroy_squad(target)

func _destroy_squad(squad: SquadState) -> void:
	var old_zone: int = squad.zone

	if old_zone >= LEFT and old_zone <= RIGHT:
		sector.zones[squad.owner][old_zone] = null
		_queue_vacancy(squad.owner, old_zone)

	squad.zone = DESTROYED

	_log(
		"%s уничтожен. Офицеры остаются в зоне."
		% squad.title
	)


# ---------------------------
# Обязательные замены
# ---------------------------

func _queue_vacancy(
	team: int,
	zone: int,
	excluded_id: int = -1
) -> void:
	for vacancy in _vacancies:
		if vacancy["team"] == team and vacancy["zone"] == zone:
			return

	_vacancies.append({
		"team": team,
		"zone": zone,
		"excluded_id": excluded_id
	})


func _continue_resolution() -> void:
	while not _vacancies.is_empty():
		var vacancy: Dictionary = _vacancies.pop_front()

		var team: int = vacancy["team"]
		var zone: int = vacancy["zone"]
		var excluded_id: int = vacancy["excluded_id"]

		if squad_at(team, zone) != null:
			continue

		var candidates: Array[SquadState] = reserve_squads(
			team,
			excluded_id
		)

		if candidates.is_empty():
			continue

		replacement_team = team
		replacement_zone = zone
		replacement_excluded_id = excluded_id
		phase = PHASE_REPLACEMENT

		_log(
			"%s должен выставить резерв в зону «%s»."
			% [players[team].title, ZONE_NAMES[zone]]
		)
		return

	replacement_team = -1
	replacement_zone = -1
	replacement_excluded_id = -1

	if _check_victory():
		return

	_advance_turn()


func choose_replacement(squad_id: int) -> String:
	if phase != PHASE_REPLACEMENT:
		return "Сейчас замена не требуется."

	var squad: SquadState = get_squad(replacement_team, squad_id)

	if squad == null:
		return "Отряд не найден."

	if squad.zone != RESERVE or squad.strength <= 0:
		return "Этот отряд недоступен в резерве."

	if squad.id == replacement_excluded_id:
		return "Нельзя сразу вернуть только что отступивший отряд."

	if squad_at(replacement_team, replacement_zone) != null:
		return "Зона уже занята."

	squad.zone = replacement_zone
	sector.zones[replacement_team][replacement_zone] = squad

	_log(
		"%s выставляет %s в зону «%s». Численность: %d."
		% [
			players[replacement_team].title,
			squad.title,
			ZONE_NAMES[replacement_zone],
			squad.strength
		]
	)

	_continue_resolution()
	return ""


# ---------------------------
# Завершение боя
# ---------------------------

func _defeat_reason(team: int) -> String:
	# Пока есть резерв, окончательная потеря позиции
	# по указанным условиям еще не наступила.
	if not reserve_squads(team).is_empty():
		return ""

	if squad_at(team, CENTER) == null:
		return "Прорыв"

	if (
		squad_at(team, LEFT) == null
		and squad_at(team, RIGHT) == null
	):
		return "Окружение"

	return ""


func _check_victory() -> bool:
	var attacker_defeat: String = _defeat_reason(ATTACKER)
	var defender_defeat: String = _defeat_reason(DEFENDER)

	if attacker_defeat.is_empty() and defender_defeat.is_empty():
		return false

	phase = PHASE_FINISHED

	if not attacker_defeat.is_empty() and not defender_defeat.is_empty():
		winner = -1
		victory_reason = "Одновременное выполнение условий победы"
		_log("Ничья: обе стороны одновременно выполнили условия победы.")
		return true

	if not defender_defeat.is_empty():
		winner = ATTACKER
		victory_reason = defender_defeat
	else:
		winner = DEFENDER
		victory_reason = attacker_defeat

	_log(
		"Победитель: %s. Условие: %s."
		% [players[winner].title, victory_reason]
	)

	return true
