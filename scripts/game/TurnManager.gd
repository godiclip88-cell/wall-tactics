# TurnManager — turn bookkeeping (autoload).
# Single source of truth for whose turn it is = GameManager's rules-state;
# TurnManager mirrors it and broadcasts `turn_changed` so AI/UI can react.
extends Node

signal turn_changed(player_id: int)
signal game_locked

var current_player := 1
var locked := false


func reset(first_player: int) -> void:
	locked = false
	current_player = first_player
	turn_changed.emit(current_player)


## Sync with the rules-state after a successful action.
func sync(current: int) -> void:
	current_player = current
	turn_changed.emit(current_player)


func set_game_over() -> void:
	locked = true
	game_locked.emit()
