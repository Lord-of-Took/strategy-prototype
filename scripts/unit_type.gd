class_name UnitType
extends Resource

@export var display_name: String = "Отряд"
@export_range(1, 100000, 1) var initial_strength: int = 12
@export_range(0.0, 1.0, 0.01) var attack_chance: float = 0.5
