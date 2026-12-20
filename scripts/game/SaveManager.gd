# SaveManager — persistence service (autoload).
#
# Owns three stores in user://:
#   savegame.json  — full rules-state + match context (stage-3 format v2:
#                    mode / difficulty / level / challenge id / move counters,
#                    so an unfinished match can be resumed from the menu)
#   settings.json  — user preferences (locale, sound, difficulty, toggles,
#                    last selected mode)
#   stats.json     — player profile (points, level, wins/losses, records,
#                    walls used, per-difficulty games, challenges, lessons)
#
# The stage-1 save_game/load_game/clear_save API is preserved so existing
# tests keep passing; load_payload()/is_resumable() expose the v2 data.
extends Node

const SAVE_PATH := "user://savegame.json"
const SETTINGS_PATH := "user://settings.json"
const STATS_PATH := "user://stats.json"

# v0.5.0 — per-player cosmetic profile (pure appearance; never affects rules).
const CUSTOMIZATION_DEFAULTS := {
        "1": {"character": "knight", "outfit": "classic", "wall_skin": "wood"},
        "2": {"character": "knight", "outfit": "classic", "wall_skin": "wood"},
}

const DEFAULT_SETTINGS := {
        "locale": "fa",
        "sound": true,
        "difficulty": "medium",
        "undo_enabled": true,
        "guide_enabled": true,
        "last_mode": "classic",
        "customization": {
                "1": {"character": "knight", "outfit": "classic", "wall_skin": "wood"},
                "2": {"character": "knight", "outfit": "classic", "wall_skin": "wood"},
        },
}

const DEFAULT_STATS := {
        "points": 0,
        "games": 0,
        "wins": 0,
        "losses": 0,
        "win_streak": 0,
        "best_streak": 0,
        "best_win_moves": 0,   # fewest own-moves used to win vs AI (0 = none yet)
        "walls_used_total": 0, # walls spent by the profile owner across matches
        "vs_ai_games": 0,
        "vs_ai_wins": 0,
        "two_p_games": 0,
        "challenges_wins": 0,
        "challenges_done": [],       # cleared challenge ids
        "training_lessons": [],      # completed training lesson ids
        "by_difficulty": {
                "easy": {"games": 0, "wins": 0},
                "medium": {"games": 0, "wins": 0},
                "hard": {"games": 0, "wins": 0},
        },
}

# Points awarded for a finished match (key = mode family + difficulty).
const POINTS := {
        "ai_easy_win": 10, "ai_easy_loss": 3,
        "ai_medium_win": 20, "ai_medium_loss": 6,
        "ai_hard_win": 35, "ai_hard_loss": 10,
        "local_win": 12,
        "challenge_win_bonus": 15,
}

# Match modes that can be resumed from the "Continue" button.
const RESUMABLE_MODES := ["ai", "classic", "challenge", "local"]

var settings: Dictionary = {}
var stats: Dictionary = {}


func _ready() -> void:
        settings = _merge(DEFAULT_SETTINGS, _read_json(SETTINGS_PATH))
        stats = _merge(DEFAULT_STATS, _read_json(STATS_PATH))
        _migrate_settings()


# ------------------------------------------------------------- settings

## Legacy "normal" difficulty key -> "medium" (stage-3 naming).
func normalize_difficulty(value: String) -> String:
        return "medium" if value == "normal" else value


func _migrate_settings() -> void:
        var changed := false
        if str(settings.get("difficulty", "medium")) == "normal":
                settings["difficulty"] = "medium"
                changed = true
        if changed:
                _write_json(SETTINGS_PATH, settings)


func get_setting(key: String, fallback: Variant = null) -> Variant:
        return settings.get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
        settings[key] = value
        _write_json(SETTINGS_PATH, settings)


func set_settings_bulk(pairs: Dictionary) -> void:
        for k in pairs.keys():
                settings[k] = pairs[k]
        _write_json(SETTINGS_PATH, settings)


# ---------------------------------------------------- customization (v0.5.0)

## Cosmetic profile of a player: {character, outfit, wall_skin}. Appearance
## only — completely decoupled from the rules engine.
func get_customization(pid: int) -> Dictionary:
        var custom: Dictionary = settings.get("customization", {})
        var entry: Dictionary = custom.get(str(pid), {})
        var merged: Dictionary = CUSTOMIZATION_DEFAULTS[str(pid)].duplicate(true)
        for k in entry.keys():
                merged[k] = entry[k]
        return merged


func set_customization(pid: int, key: String, value: String) -> void:
        if not settings.has("customization"):
                settings["customization"] = CUSTOMIZATION_DEFAULTS.duplicate(true)
        if not settings["customization"].has(str(pid)):
                settings["customization"][str(pid)] = CUSTOMIZATION_DEFAULTS[str(pid)].duplicate(true)
        settings["customization"][str(pid)][key] = value
        _write_json(SETTINGS_PATH, settings)


# ---------------------------------------------------------------- stats

## Record a finished match. Returns the record summary (or {} when the mode
## must NOT count — training never pollutes the player profile).
func record_game_end(summary: Dictionary) -> Dictionary:
        # summary: {mode, difficulty, winner, human_player, own_moves,
        #           walls_used:{1,2}, challenge_id?}
        var mode := str(summary.get("mode", "ai"))
        if mode == "training":
                return {}
        var difficulty := normalize_difficulty(str(summary.get("difficulty", "medium")))
        var winner := int(summary.get("winner", 0))
        var human_player := int(summary.get("human_player", 1))
        var own_moves := int(summary.get("own_moves", 0))
        var walls_used: Dictionary = summary.get("walls_used", {1: 0, 2: 0})

        var out := {"points_delta": 0, "new_record": false, "level_up": false,
                "level": level_for_points(), "challenge_completed": false}
        var level_before := level_for_points()
        var delta := 0

        stats["games"] = int(stats["games"]) + 1
        if mode == "local":
                # Hot-seat match on one device.
                stats["two_p_games"] = int(stats["two_p_games"]) + 1
                stats["walls_used_total"] = int(stats["walls_used_total"]) \
                        + int(walls_used.get(1, 0)) + int(walls_used.get(2, 0))
                if winner != 0:
                        delta = int(POINTS.get("local_win", 12))
                        stats["win_streak"] = int(stats["win_streak"]) + 1
                        if best_streak_broken():
                                stats["best_streak"] = int(stats["win_streak"])
                                out["new_record"] = true
        else:
                # vs AI family: ai / classic / challenge.
                stats["vs_ai_games"] = int(stats["vs_ai_games"]) + 1
                stats["walls_used_total"] = int(stats["walls_used_total"]) \
                        + int(walls_used.get(human_player, 0))
                _bump_difficulty(difficulty, winner == human_player)
                if winner == human_player:
                        stats["wins"] = int(stats["wins"]) + 1
                        stats["vs_ai_wins"] = int(stats["vs_ai_wins"]) + 1
                        stats["win_streak"] = int(stats["win_streak"]) + 1
                        delta = int(POINTS.get("ai_%s_win" % difficulty, 15))
                        if best_streak_broken():
                                stats["best_streak"] = int(stats["win_streak"])
                                out["new_record"] = true
                        var fewest := int(stats["best_win_moves"])
                        if fewest <= 0 or own_moves < fewest:
                                stats["best_win_moves"] = own_moves
                                out["new_record"] = true
                        if mode == "challenge":
                                stats["challenges_wins"] = int(stats["challenges_wins"]) + 1
                                delta += int(POINTS.get("challenge_win_bonus", 15))
                                var cid := str(summary.get("challenge_id", ""))
                                if not cid.is_empty() and not (cid in stats["challenges_done"]):
                                        stats["challenges_done"].append(cid)
                                        out["challenge_completed"] = true
                else:
                        stats["losses"] = int(stats["losses"]) + 1
                        stats["win_streak"] = 0
                        delta = -int(POINTS.get("ai_%s_loss" % difficulty, 5))

        delta = maxi(delta, -int(stats["points"]))  # points never go negative
        stats["points"] = int(stats["points"]) + delta
        out["points_delta"] = delta
        out["level"] = level_for_points()
        out["level_up"] = level_for_points() > level_before
        _write_json(STATS_PATH, stats)
        return out


func _bump_difficulty(difficulty: String, won: bool) -> void:
        var bucket: Dictionary = stats["by_difficulty"].get(difficulty, null)
        if bucket == null:
                bucket = {"games": 0, "wins": 0}
                stats["by_difficulty"][difficulty] = bucket
        bucket["games"] = int(bucket["games"]) + 1
        if won:
                bucket["wins"] = int(bucket["wins"]) + 1


## Mark a training lesson as completed (idempotent, persisted immediately).
func mark_training_lesson(lesson_id: String) -> bool:
        if lesson_id in stats["training_lessons"]:
                return false
        stats["training_lessons"].append(lesson_id)
        _write_json(STATS_PATH, stats)
        return true


func best_streak_broken() -> bool:
        return int(stats["win_streak"]) > int(stats["best_streak"])


func reset_stats() -> void:
        stats = DEFAULT_STATS.duplicate(true)
        _write_json(STATS_PATH, stats)


## Level curve: each level needs a bit more effort than the previous one.
func level_for_points(points := -1) -> int:
        var p := int(stats["points"]) if points < 0 else points
        return 1 + int(floor(sqrt(maxi(p, 0) / 90.0)))


## Progress (0..1) towards the next level.
func level_progress() -> float:
        var p := int(stats["points"])
        var cur := level_for_points(p)
        var cur_base := 90 * (cur - 1) * (cur - 1)
        var next_base := 90 * cur * cur
        if next_base <= cur_base:
                return 1.0
        return clampf(float(p - cur_base) / float(next_base - cur_base), 0.0, 1.0)


# ------------------------------------------------------- stage-1 save API

func _state_to_jsonable(state: Dictionary) -> Dictionary:
        var walls: Array = []
        for w in state.walls:
                walls.append({"pos": [w.pos.x, w.pos.y], "o": w.o, "by": int(w.get("by", 0)),
                        "broken": int(w.get("broken", -1))})
        var out := {
                "pawns": {
                        "1": [state.pawns[1].x, state.pawns[1].y],
                        "2": [state.pawns[2].x, state.pawns[2].y],
                },
                "walls": walls,
                "walls_left": {"1": int(state.walls_left[1]), "2": int(state.walls_left[2])},
                "turn": int(state.turn),
                "winner": int(state.winner),
        }
        # v0.5.0 fields (save v3) — restored with safe defaults on old saves.
        out["hammer_left"] = {"1": int(state.get("hammer_left", {}).get(1, 0)),
                "2": int(state.get("hammer_left", {}).get(2, 0))}
        out["hammer_enabled"] = bool(state.get("hammer_enabled", false))
        out["board_mode"] = str(state.get("board_mode", "classic"))
        out["seed"] = int(state.get("seed", 0))
        var goal: Dictionary = state.get("goal", {"rows": {"1": 0, "2": 8}})
        if goal.has("rows"):
                out["goal"] = {"rows": {"1": int(goal["rows"][1]), "2": int(goal["rows"][2])}}
        else:
                var cells := {"1": [], "2": []}
                for pid in [1, 2]:
                        for c in goal.get("cells", {}).get(pid, []):
                                cells[str(pid)].append([Vector2i(c).x, Vector2i(c).y])
                out["goal"] = {"cells": cells}
        return out


func _jsonable_to_state(data: Dictionary) -> Dictionary:
        var walls: Array = []
        for w in data.get("walls", []):
                walls.append({"pos": Vector2i(int(w["pos"][0]), int(w["pos"][1])), "o": str(w["o"]),
                        "by": int(w.get("by", 0)), "broken": int(w.get("broken", -1))})
        var p1: Array = data["pawns"]["1"]
        var p2: Array = data["pawns"]["2"]
        var hl: Dictionary = data.get("hammer_left", {})
        var goal_data: Dictionary = data.get("goal", {})
        var goal: Dictionary
        if goal_data.has("cells"):
                var cells := {1: [], 2: []}
                for pid in [1, 2]:
                        for c in goal_data.get("cells", {}).get(str(pid), []):
                                cells[pid].append(Vector2i(int(c[0]), int(c[1])))
                goal = {"cells": cells}
        else:
                goal = {"rows": {1: int(goal_data.get("rows", {}).get("1", 0)),
                        2: int(goal_data.get("rows", {}).get("2", 8))}}
        return {
                "pawns": {1: Vector2i(int(p1[0]), int(p1[1])), 2: Vector2i(int(p2[0]), int(p2[1]))},
                "walls": walls,
                "walls_left": {1: int(data["walls_left"]["1"]), 2: int(data["walls_left"]["2"])},
                "hammer_left": {1: int(hl.get("1", 0)), 2: int(hl.get("2", 0))},
                "hammer_enabled": bool(data.get("hammer_enabled", false)),
                "goal": goal,
                "board_mode": str(data.get("board_mode", "classic")),
                "seed": int(data.get("seed", 0)),
                "turn": int(data.get("turn", 1)),
                "winner": int(data.get("winner", 0)),
        }


func has_save() -> bool:
        return FileAccess.file_exists(SAVE_PATH)


## Full autosave: rules-state + player metadata + match context.
## match_meta: {mode, difficulty, level_name, challenge_id, moves_count:{1,2}}
func save_game(state: Dictionary, players_meta: Dictionary = {},
                match_meta: Dictionary = {}) -> bool:
        var payload := {
                "version": 3,
                "saved_at": Time.get_datetime_string_from_system(),
                "state": _state_to_jsonable(state),
                "players": players_meta,
                "match": match_meta,
        }
        var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
        if f == null:
                push_warning("SaveManager: cannot open %s for writing" % SAVE_PATH)
                return false
        f.store_string(JSON.stringify(payload, "\t"))
        f.close()
        return true


## Load the full save payload (state + players + match context).
func load_payload() -> Dictionary:
        if not has_save():
                return {}
        var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
        if f == null:
                return {}
        var parsed: Variant = JSON.parse_string(f.get_as_text())
        f.close()
        if not (parsed is Dictionary) or not parsed.has("state"):
                return {}
        var payload: Dictionary = parsed
        payload["state"] = _jsonable_to_state(payload["state"])
        return payload


## Stage-1 API: load only the rules-state.
func load_game() -> Dictionary:
        var payload := load_payload()
        if payload.is_empty():
                return {}
        return payload["state"]


## Is there an unfinished resumable match stored? (at least one action played,
## no winner yet, and the mode supports resuming — training does not).
func is_resumable() -> bool:
        var payload := load_payload()
        if payload.is_empty():
                return false
        var state: Dictionary = payload.get("state", {})
        if state.is_empty() or int(state.get("winner", 0)) != 0:
                return false
        var match_meta: Dictionary = payload.get("match", {})
        var mode := str(match_meta.get("mode", ""))
        if not (mode in RESUMABLE_MODES):
                return false
        var moves: Dictionary = match_meta.get("moves_count", {"1": 0, "2": 0})
        var total := int(moves.get("1", moves.get(1, 0))) + int(moves.get("2", moves.get(2, 0)))
        return total > 0


func clear_save() -> void:
        if has_save():
                DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func clear_all() -> void:
        clear_save()
        settings = DEFAULT_SETTINGS.duplicate(true)
        stats = DEFAULT_STATS.duplicate(true)
        _write_json(SETTINGS_PATH, settings)
        _write_json(STATS_PATH, stats)


# ------------------------------------------------------------- internals

func _read_json(path: String) -> Dictionary:
        if not FileAccess.file_exists(path):
                return {}
        var f := FileAccess.open(path, FileAccess.READ)
        if f == null:
                return {}
        var parsed: Variant = JSON.parse_string(f.get_as_text())
        f.close()
        return parsed if parsed is Dictionary else {}


func _write_json(path: String, payload: Dictionary) -> bool:
        var f := FileAccess.open(path, FileAccess.WRITE)
        if f == null:
                push_warning("SaveManager: cannot open %s for writing" % path)
                return false
        f.store_string(JSON.stringify(payload, "\t"))
        f.close()
        return true


func _merge(base: Dictionary, override: Dictionary) -> Dictionary:
        var out := base.duplicate(true)
        for k in override.keys():
                if out.has(k) and out[k] is Dictionary and override[k] is Dictionary:
                        out[k] = _merge(out[k], override[k])
                else:
                        out[k] = override[k]
        return out
