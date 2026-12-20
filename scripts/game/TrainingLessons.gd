# TrainingLessons — data + logic for the interactive tutorial (stage 3).
#
# Five lessons covering the full rules curriculum requested for the
# Training mode:
#   1. move   — how to move the pawn (guided steps toward the goal row)
#   2. wall   — how to place a wall (make the opponent's path longer)
#   3. jump   — jumping over the opponent (straight jump)
#   4. block  — the path-blocking concept (and why a FULL block is illegal)
#   5. win    — the win condition (reach the opposite row)
#
# Every lesson is a real game position played through the real rules engine;
# the lesson layer only decides WHICH actions are pedagogically allowed and
# WHEN the lesson is complete. Static and UI-independent so it can be tested
# headless.
class_name TrainingLessons
extends RefCounted

const Rules := preload("res://scripts/game/QuoridorRules.gd")
const PF := preload("res://scripts/board/Pathfinding.gd")

# Ordered lesson ids (picker + "next lesson" chain).
const ORDER := ["move", "wall", "jump", "block", "win"]


## Full specification for one lesson. Layout maps 1:1 onto
## Rules.create_game's layout option; policy controls allowed actions.
static func lesson(id: String) -> Dictionary:
        match id:
                "move":
                        return {
                                "id": "move",
                                "title_key": "train_move_title",
                                "text_key": "train_move_text",
                                "hint_key": "train_move_hint",
                                "allow_move": true,
                                "allow_wall": false,
                                "success": "reach_row",
                                "param": 5,           # reach row y <= 5 (three steps up)
                                "setup": {
                                        "pawns": {"1": [4, 8], "2": [4, 0]},
                                        "walls": [],
                                        "walls_per_player": 4,
                                        "first_player": 1,
                                },
                        }
                "wall":
                        return {
                                "id": "wall",
                                "title_key": "train_wall_title",
                                "text_key": "train_wall_text",
                                "hint_key": "train_wall_hint",
                                "allow_move": false,
                                "allow_wall": true,
                                "success": "lengthen_opp",
                                "param": 2,           # blue path +2 cells
                                "setup": {
                                        "pawns": {"1": [4, 8], "2": [4, 4]},
                                        "walls": [],
                                        "walls_per_player": 4,
                                        "first_player": 1,
                                },
                        }
                "jump":
                        return {
                                "id": "jump",
                                "title_key": "train_jump_title",
                                "text_key": "train_jump_text",
                                "hint_key": "train_jump_hint",
                                "allow_move": true,
                                "allow_wall": false,
                                "success": "reach_cell",
                                "param": Vector2i(4, 6),  # straight-jump landing cell
                                "setup": {
                                        "pawns": {"1": [4, 4], "2": [4, 5]},
                                        "walls": [],
                                        "walls_per_player": 4,
                                        "first_player": 1,
                                },
                        }
                "block":
                        return {
                                "id": "block",
                                "title_key": "train_block_title",
                                "text_key": "train_block_text",
                                "hint_key": "train_block_hint",
                                "allow_move": false,
                                "allow_wall": true,
                                "success": "lengthen_opp",
                                "param": 4,           # blue path +4 cells (several walls)
                                "setup": {
                                        "pawns": {"1": [4, 8], "2": [4, 3]},
                                        "walls": [],
                                        "walls_per_player": 6,
                                        "first_player": 1,
                                },
                        }
                "win":
                        return {
                                "id": "win",
                                "title_key": "train_win_title",
                                "text_key": "train_win_text",
                                "hint_key": "train_win_hint",
                                "allow_move": true,
                                "allow_wall": false,
                                "success": "win",
                                "param": 0,
                                "setup": {
                                        "pawns": {"1": [4, 1], "2": [0, 4]},
                                        "walls": [],
                                        "walls_per_player": 4,
                                        "first_player": 1,
                                },
                        }
        return {}


## Baseline value the lesson's success check compares against
## (the opponent's shortest path length at lesson start).
static func baseline_for(id: String, initial_state: Dictionary) -> int:
        var spec := lesson(id)
        if str(spec.get("success", "")) != "lengthen_opp":
                return 0
        var opp := Rules.opponent_of(1)
        return PF.shortest_path_len(initial_state, opp)


## Evaluate the lesson after a successful action was applied.
## Returns {done: bool, progress: String} — progress is a localized key or "".
static func check(id: String, state: Dictionary, baseline: int) -> Dictionary:
        var spec := lesson(id)
        if spec.is_empty():
                return {"done": false, "progress": ""}
        match str(spec.get("success", "")):
                "reach_row":
                        var row := int(spec.get("param", 0))
                        var y: int = state.pawns[1].y
                        var left := maxi(y - row, 0)
                        var prog := "" if left == 0 else "train_steps_left"
                        return {"done": y <= row, "progress": prog, "steps": left}
                "reach_cell":
                        var target: Vector2i = spec.get("param", Vector2i(-9, -9))
                        return {"done": state.pawns[1] == target, "progress": ""}
                "lengthen_opp":
                        var need := int(spec.get("param", 0))
                        var opp := Rules.opponent_of(1)
                        var now := PF.shortest_path_len(state, opp)
                        var gained := maxi(now - baseline, 0)
                        var remaining := maxi(need - gained, 0)
                        var prog2 := "" if remaining == 0 else "train_steps_left"
                        return {"done": gained >= need, "progress": prog2, "steps": remaining}
                "win":
                        return {"done": int(state.winner) == 1, "progress": ""}
        return {"done": false, "progress": ""}


## True when the action type is allowed by the lesson's policy.
static func action_allowed(id: String, action_type: String) -> bool:
        var spec := lesson(id)
        if spec.is_empty():
                return true
        if action_type == "wall":
                return bool(spec.get("allow_wall", false))
        if action_type == "move":
                return bool(spec.get("allow_move", false))
        return false


## Progress label (n of m) for the banner.
static func lesson_number(id: String) -> int:
        return ORDER.find(id) + 1
