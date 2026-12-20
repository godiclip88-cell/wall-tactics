# PlayerManager — player registry & configuration (autoload).
#
# Holds player types/names; authoritative positions & wall counts live in
# GameManager's rules-state (single source of truth).
# Stage 2 adds match-mode presets (vs AI / local two players) and
# locale-aware display names.
extends Node

enum PlayerType { HUMAN, AI }

const AIControllerScript := preload("res://scripts/ai/AIController.gd")

const MODE_AI := "ai"
const MODE_LOCAL := "local"
const MODE_CLASSIC := "classic"
const MODE_TRAINING := "training"
const MODE_CHALLENGE := "challenge"

var player_types := {1: PlayerType.HUMAN, 2: PlayerType.AI}
var player_names := {1: "", 2: ""}  # custom override; empty = localized default
var match_mode := MODE_AI


func reset() -> void:
        player_types = {1: PlayerType.HUMAN, 2: PlayerType.AI}
        player_names = {1: "", 2: ""}
        match_mode = MODE_AI


## Configure both players for a match mode:
##   classic / ai / challenge — human (red) vs AI (blue)
##   local                   — two humans on one device
##   training                — human + inert AI pawn (never acts)
func setup_for_mode(mode: String) -> void:
        match_mode = mode
        player_names = {1: "", 2: ""}
        if mode == MODE_LOCAL:
                player_types = {1: PlayerType.HUMAN, 2: PlayerType.HUMAN}
        else:
                player_types = {1: PlayerType.HUMAN, 2: PlayerType.AI}


func get_type(pid: int) -> int:
        return player_types.get(pid, PlayerType.HUMAN)


func is_ai(pid: int) -> bool:
        return get_type(pid) == PlayerType.AI


func is_human(pid: int) -> bool:
        return get_type(pid) == PlayerType.HUMAN


func toggle_player_type(pid: int) -> void:
        if player_types[pid] == PlayerType.HUMAN:
                player_types[pid] = PlayerType.AI
        else:
                player_types[pid] = PlayerType.HUMAN


func type_label(pid: int) -> String:
        return _loc("ai") if is_ai(pid) else _loc("human")


## Display name: custom name first, then localized identity (red/blue).
func name_of(pid: int) -> String:
        var custom := str(player_names.get(pid, ""))
        if not custom.is_empty():
                return custom
        if match_mode == MODE_TRAINING:
                return _loc("red_player") if pid == 1 else _loc("blue_player")
        if match_mode == MODE_AI or match_mode == MODE_CLASSIC or match_mode == MODE_CHALLENGE:
                return _loc("you") if is_human(pid) else _loc("computer")
        return _loc("player_1") if pid == 1 else _loc("player_2")


## Short color identity used on cards / end screen.
func color_label_of(pid: int) -> String:
        return _loc("player_red") if pid == 1 else _loc("player_blue")


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


## Serializable metadata for SaveManager.
## (Named get_players_meta to avoid clashing with Object.get_meta.)
func get_players_meta() -> Dictionary:
        return {
                "types": {"1": int(player_types[1]), "2": int(player_types[2])},
                "names": {"1": player_names[1], "2": player_names[2]},
                "mode": match_mode,
        }


func restore_players_meta(meta: Dictionary) -> void:
        if meta.is_empty():
                return
        var types: Dictionary = meta.get("types", {})
        if types.has("1"):
                player_types[1] = int(types["1"])
        if types.has("2"):
                player_types[2] = int(types["2"])
        var names: Dictionary = meta.get("names", {})
        if names.has("1"):
                player_names[1] = str(names["1"])
        if names.has("2"):
                player_names[2] = str(names["2"])
        match_mode = str(meta.get("mode", MODE_AI))
