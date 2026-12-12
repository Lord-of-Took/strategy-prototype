class_name UnitType
extends Resource


@export var display_name: String = "Отряд"

@export_range(1, 100000, 1)
var initial_strength: int = 12

@export_range(0.0, 1.0, 0.01)
var melee_attack_chance: float = 0.5

@export_range(0.0, 1.0, 0.01)
var ranged_attack_chance: float = 0.5

@export_range(0.0, 1.0, 0.01)
var armor_rating: float = 0.1

@export var is_ranged: bool = false

@export var is_mounted: bool = false

# Вероятность попадания по этому отряду
# при дальнем ударе уменьшается вдвое.
@export var is_evasive: bool = false

# В ближнем бою число ударов противника
# ограничивается текущей численностью этого отряда.
@export var is_noble: bool = false

# При отступлении этот отряд
# не получает ответный дальний удар.
@export var is_retreat: bool = false

# Если этот отряд инициирует атаку,
# ближний бой не проводится для обеих сторон.
@export var is_skirmisher: bool = false
