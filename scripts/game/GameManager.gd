# GameManager — orchestrator autoload.
#
# Owns the authoritative rules-state, exposes action requests, broadcasts
# state changes. All validation goes through QuoridorRules (pure logic).
#
# Stage 3 additions:
#   - five match modes: classic / ai / local / training / challenge
#   - resuming an unfinished match (autosave carries the full match context)
#   - undo policy per mode (classic & training play without undo)
#   - challenge tracking (scenario id flows into the match summary)
extends Node

signal state_changed(state: Dictionary)
signal action_failed(code: String, message: String)
signal game_ended(winner: int)
signal match_finished(summary: Dictionary)
signal notice(text: String)

const Rules := preload("res://scripts/game/QuoridorRules.gd")

const DEFAULT_CONFIG := {
        "board_size": 9,
        "walls_per_player": 10,
        "ai_think_time": 0.6,
        "ai_max_depth": 3,
        "ai_node_budget": 280,
        "ai_root_wall_cap": 6,
        "ai_moves_cap": 4,
        "ai_easy_wall_chance": 0.08,
        "ai_easy_mistake": 0.25,
        "ai_medium_wall_sample": 20,
}

var state: Dictionary = {}
var config: Dictionary = {}
var match_mode := "classic"
var difficulty := "medium"
var current_level := "classic"
var challenge_id := ""
# v0.5.0 — board layout mode + match options (wall breaker / preplaced / seed)
var board_mode := "classic"
var match_options := {}
var undo_enabled := true
var action_generation := 0   # bumped on new_game/undo so stale AI answers are dropped
var moves_count := {1: 0, 2: 0}
var walls_total := {1: 10, 2: 10}   # walls each player started the match with (counter display)
var _history: Array = []     # snapshots of the state BEFORE each action
var _match_start_ms := 0


func _ready() -> void:
        config = _load_config()
        new_game()


# ------------------------------------------------------------ game lifecycle

func new_game(level_name := "classic", layout_override: Dictionary = {}) -> void:
        action_generation += 1
        var layout := layout_override
        if layout.is_empty():
                layout = _load_layout(level_name)
        # Corner / center modes define their OWN start positions — a level
        # file (e.g. levels/classic.json) must not override them.
        if str(match_options.get("board_mode", "classic")) != "classic":
                layout = {}
        state = Rules.create_game({
                "walls_per_player": int(config.walls_per_player),
                "layout": layout,
                "board_mode": str(match_options.get("board_mode", "classic")),
                "hammer": bool(match_options.get("wall_breaker", false)),
                "preplaced": bool(match_options.get("preplaced", false)),
                "seed": int(match_options.get("seed", 0)),
        })
        board_mode = str(state.get("board_mode", "classic"))
        moves_count = {1: 0, 2: 0}
        walls_total = {1: int(state.walls_left[1]), 2: int(state.walls_left[2])}
        _history = []
        _match_start_ms = Time.get_ticks_msec()
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("get_setting"):
                undo_enabled = bool(sm.get_setting("undo_enabled", true))
        PlayerManager.reset()
        PlayerManager.setup_for_mode(match_mode)
        TurnManager.reset(state.turn)
        _autosave()
        state_changed.emit(state)
        notice.emit(_loc("toast_pawn_selected"))


## Configure and start a full match from the menus.
## game_options: {board_mode: "classic"|"corner"|"center",
##                wall_breaker: bool, preplaced: bool, seed: int (0 = random)}
func start_match(mode: String, p_difficulty: String, level_name := "classic",
                layout_override: Dictionary = {}, game_options: Dictionary = {}) -> void:
        match_mode = mode
        difficulty = _norm_diff(p_difficulty)
        current_level = level_name
        challenge_id = level_name if mode == PlayerManager.MODE_CHALLENGE else ""
        if mode == PlayerManager.MODE_TRAINING:
                difficulty = "medium"
        match_options = {
                "board_mode": str(game_options.get("board_mode", "classic")),
                "wall_breaker": bool(game_options.get("wall_breaker", false)),
                "preplaced": bool(game_options.get("preplaced", false)),
                "seed": int(game_options.get("seed", 0)),
        }
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("set_setting"):
                sm.set_setting("last_mode", mode)
        new_game(level_name, layout_override)


## Resume the autosaved unfinished match (menu "Continue" button).
func resume_saved() -> bool:
        var payload: Dictionary = SaveManager.load_payload()
        if payload.is_empty():
                return false
        var sm := get_node_or_null("/root/SaveManager")
        var match_meta: Dictionary = payload.get("match", {})
        state = payload["state"]
        PlayerManager.restore_players_meta(payload.get("players", {}))
        match_mode = str(match_meta.get("mode", PlayerManager.MODE_AI))
        difficulty = _norm_diff(str(match_meta.get("difficulty", "medium")))
        current_level = str(match_meta.get("level_name", "classic"))
        challenge_id = str(match_meta.get("challenge_id", ""))
        match_options = {
                "board_mode": str(match_meta.get("board_mode", "classic")),
                "wall_breaker": bool(match_meta.get("wall_breaker", false)),
                "preplaced": bool(match_meta.get("preplaced", false)),
                "seed": int(match_meta.get("seed", 0)),
        }
        board_mode = str(state.get("board_mode", match_options["board_mode"]))
        var mc: Dictionary = match_meta.get("moves_count", {"1": 0, "2": 0})
        moves_count = {1: int(mc.get("1", mc.get(1, 0))), 2: int(mc.get("2", mc.get(2, 0)))}
        walls_total = {1: int(state.walls_left[1]), 2: int(state.walls_left[2])}
        _history = []
        _match_start_ms = Time.get_ticks_msec()
        if sm != null and sm.has_method("get_setting"):
                undo_enabled = bool(sm.get_setting("undo_enabled", true))
        TurnManager.reset(int(state.turn))
        state_changed.emit(state)
        return true


func is_game_active() -> bool:
        return not state.is_empty() and int(state.winner) == 0


func get_state() -> Dictionary:
        return state


## AI parameters subset handed to AIController.
func ai_config() -> Dictionary:
        return {
                "ai_max_depth": int(config.get("ai_max_depth", 3)),
                "ai_node_budget": int(config.get("ai_node_budget", 280)),
                "ai_root_wall_cap": int(config.get("ai_root_wall_cap", 6)),
                "ai_moves_cap": int(config.get("ai_moves_cap", 4)),
                "ai_easy_wall_chance": float(config.get("ai_easy_wall_chance", 0.08)),
                "ai_easy_mistake": float(config.get("ai_easy_mistake", 0.25)),
                "ai_medium_wall_sample": int(config.get("ai_medium_wall_sample", 20)),
        }


# ------------------------------------------------------------------ actions

## Request a pawn move for `player` to cell `dest`.
func request_move(player: int, dest: Vector2i, silent := false) -> Dictionary:
        return _execute(Rules.move_pawn(state, player, dest), "move", silent)


## Request a wall placement for `player` at `anchor` with `orientation` ("H"/"V").
func request_wall(player: int, anchor: Vector2i, orientation: String, silent := false) -> Dictionary:
        return _execute(Rules.place_wall(state, player, anchor, orientation), "wall", silent)


## Request a hammer strike: destroys ONE segment of a player wall (never a
## system wall). Replaces the player's normal action and passes the turn.
func request_hammer(player: int, anchor: Vector2i, seg: int, silent := false) -> Dictionary:
        return _execute(Rules.hammer_wall(state, player, anchor, seg), "wall", silent)


## Generic action dispatch (used by AIController):
## {"type": "move", "dest": Vector2i}  /  {"type": "wall", "pos": Vector2i, "o": "H"|"V"}
## /  {"type": "hammer", "pos": Vector2i, "seg": 0|1}
func request_action(player: int, action: Dictionary, silent := false) -> Dictionary:
        var type: String = str(action.get("type", ""))
        if type == "move":
                return request_move(player, action.get("dest", Vector2i(-9, -9)), silent)
        elif type == "wall":
                return request_wall(player, action.get("pos", Vector2i(-9, -9)), str(action.get("o", "H")), silent)
        elif type == "hammer":
                return request_hammer(player, action.get("pos", Vector2i(-9, -9)),
                        int(action.get("seg", -1)), silent)
        var res := Rules.apply_action(state, player, action)
        return _execute(res, "invalid", silent)


func _execute(res: Dictionary, sfx_kind: String, silent: bool) -> Dictionary:
        if not is_game_active():
                if not silent:
                        _fail_out(Rules.E_GAME_OVER)
                return {"ok": false, "error": Rules.E_GAME_OVER}
        if res.ok:
                _history.append(_snapshot())
                state = res.state
                if sfx_kind == "wall":
                        AudioManager.play("wall")
                elif sfx_kind == "move":
                        moves_count[player_of_last_action()] += 1
                        AudioManager.play("move")
                if Rules.is_game_over(state):
                        TurnManager.set_game_over()
                        _autosave()
                        _finish_match()
                else:
                        if match_mode == PlayerManager.MODE_TRAINING:
                                # The learner keeps the initiative: no opponent acts
                                # in training, so the turn must stay with player 1.
                                state.turn = 1
                        TurnManager.sync(int(state.turn))
                        _autosave()
                        state_changed.emit(state)
        else:
                AudioManager.play("invalid")
                if not silent:
                        _fail_out(str(res.get("error", "")), str(res.get("message", "")))
        return res


## Which player is acting in the CURRENT turn context (called right after a
## successful action; the acting player is the owner of the previous turn).
func player_of_last_action() -> int:
        return Rules.opponent_of(int(state.turn))


# --------------------------------------------------------------------- undo

func can_undo() -> bool:
        if not undo_enabled or _history.is_empty() or not is_game_active():
                return false
        # Tournament-style classic and guided training play without undo.
        if match_mode == PlayerManager.MODE_CLASSIC or match_mode == PlayerManager.MODE_TRAINING:
                return false
        return true


## Roll back plies until it is a human player's turn again.
## In AI mode this removes both the AI's ply and the player's ply.
func undo() -> bool:
        if not can_undo():
                return false
        action_generation += 1  # invalidate any in-flight AI decision
        while not _history.is_empty():
                var snap: Dictionary = _history.pop_back()
                var snap_state: Dictionary = snap["state"]
                state = Rules.clone_state(snap_state)
                moves_count = {1: int(snap["moves"][1]), 2: int(snap["moves"][2])}
                if PlayerManager.is_human(int(state.turn)):
                        break
        TurnManager.sync(int(state.turn))
        AudioManager.play("click")
        state_changed.emit(state)
        notice.emit(_loc("toast_undo"))
        return true


# ------------------------------------------------------------------- summary

func _snapshot() -> Dictionary:
        return {
                "state": Rules.clone_state(state),
                "moves": {1: int(moves_count[1]), 2: int(moves_count[2])},
        }


func _finish_match() -> void:
        var winner := int(state.winner)
        state_changed.emit(state)
        AudioManager.play(_end_sfx(winner))
        var duration_sec := int((Time.get_ticks_msec() - _match_start_ms) / 1000)
        var summary := {
                "mode": match_mode,
                "difficulty": difficulty,
                "board_mode": board_mode,
                "seed": int(state.get("seed", 0)),
                "winner": winner,
                "human_player": 1,
                "own_moves": int(moves_count[winner]),
                "moves": {1: int(moves_count[1]), 2: int(moves_count[2])},
                "walls_used": {1: int(config.walls_per_player) - int(state.walls_left[1]),
                                2: int(config.walls_per_player) - int(state.walls_left[2])},
                "duration": duration_sec,
                "challenge_id": challenge_id,
        }
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("record_game_end"):
                summary["record"] = sm.record_game_end(summary)
        game_ended.emit(winner)
        match_finished.emit(summary)


func _end_sfx(winner: int) -> String:
        if match_mode != PlayerManager.MODE_LOCAL and PlayerManager.is_ai(winner):
                return "lose"
        return "win"


func _fail_out(code: String, message := "") -> void:
        var msg := message
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("err"):
                msg = l.err(code)
        elif msg.is_empty():
                msg = str(Rules.ERROR_MESSAGES.get(code, code))
        action_failed.emit(code, msg)
        notice.emit(msg)


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


func _norm_diff(value: String) -> String:
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("normalize_difficulty"):
                return str(sm.normalize_difficulty(value))
        return "medium" if value == "normal" else value


# ------------------------------------------------------------------- queries

func get_legal_moves(player: int) -> Array:
        return Rules.get_legal_pawn_moves(state, player)


func get_legal_walls(player: int) -> Array:
        return Rules.get_legal_wall_placements(state, player)


func get_pawn(player: int) -> Vector2i:
        return state.pawns[player]


func is_wall_preview_valid(player: int, anchor: Vector2i, orientation: String) -> bool:
        return Rules.is_valid_wall(state, player, anchor, orientation).ok


# -------------------------------------------------------------- data loading

func _load_config() -> Dictionary:
        var cfg := DEFAULT_CONFIG.duplicate()
        var data: Variant = _read_json("res://data/game_config.json")
        if data is Dictionary:
                for key in data.keys():
                        cfg[key] = data[key]
        return cfg


func _load_layout(level_name: String) -> Dictionary:
        var layout: Variant = _read_json("res://levels/%s.json" % level_name)
        return layout if layout is Dictionary else {}


## Challenge metadata (names/descriptions) for the picker; also validates
## that the scenario produces a legal starting position.
func load_challenge_meta(level_name: String) -> Dictionary:
        var data: Variant = _read_json("res://levels/%s.json" % level_name)
        return data if data is Dictionary else {}


func list_challenges() -> Array:
        var out: Array = []
        for i in range(1, 4):
                var meta := load_challenge_meta("challenge_%d" % i)
                if not meta.is_empty():
                        out.append(meta)
        return out


func _read_json(path: String) -> Variant:
        if not FileAccess.file_exists(path):
                return {}
        var f := FileAccess.open(path, FileAccess.READ)
        if f == null:
                return {}
        var parsed: Variant = JSON.parse_string(f.get_as_text())
        f.close()
        return parsed


func _autosave() -> void:
        SaveManager.save_game(state, PlayerManager.get_players_meta(), {
                "mode": match_mode,
                "difficulty": difficulty,
                "level_name": current_level,
                "challenge_id": challenge_id,
                "moves_count": {"1": int(moves_count[1]), "2": int(moves_count[2])},
                "board_mode": board_mode,
                "wall_breaker": bool(match_options.get("wall_breaker", false)),
                "preplaced": bool(match_options.get("preplaced", false)),
                "seed": int(state.get("seed", 0)),
        })
