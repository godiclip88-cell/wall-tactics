# QuoridorRules — pure, UI-independent Quoridor rules engine (GDScript port).
#
# State shape (Dictionary):
#   pawns:       {1: Vector2i(col, row), 2: Vector2i(col, row)}   row 0 = TOP
#   walls:       [ {"pos": Vector2i(col, row), "o": "H"|"V",
#                   "by": 0|1|2,                 owner: 0 = SYSTEM (black),
#                   "broken": -1|0|1|2 }, ... ]  destroyed segment(s)
#   walls_left:  {1: int, 2: int}
#   hammer_left: {1: int, 2: int}   one hammer per player when enabled
#   hammer_enabled: bool            Wall Breaker option
#   goal:        {"rows": {1: y, 2: y}} or {"cells": {1: [..], 2: [..]}}
#   board_mode:  "classic" | "corner" | "center"
#   seed:        int                preplaced-wall seed (0 = none/random)
#   turn:        1 | 2
#   winner:      0 | 1 | 2
#
# Wall semantics (matches classic Quoridor):
#   H(x, y) sits on the grid line between rows y and y+1 and blocks the vertical
#           passages at columns x and x+1. seg 0 = column x, seg 1 = column x+1.
#   V(x, y) sits on the grid line between columns x and x+1 and blocks the
#           horizontal passages at rows y and y+1. seg 0 = row y, seg 1 = row y+1.
#   A wall destroyed by a hammer keeps its remaining segment(s) blocking; the
#   destroyed segment becomes a passable gap that either player may rebuild.
#
# Every action API returns {"ok": true, "state": new_state} or
# {"ok": false, "error": CODE, "message": Persian message}.
# States are cloned before mutation: the input state is never modified.
class_name QuoridorRules
extends RefCounted

const PF := preload("res://scripts/board/Pathfinding.gd")

const WALL_H := "H"
const WALL_V := "V"

const MODE_CLASSIC := "classic"
const MODE_CORNER := "corner"
const MODE_CENTER := "center"

# Board layout presets per mode. Cells: Vector2i(col, row), row 0 = TOP.
#   classic — standard opposite rows.
#   corner  — diagonal race: bottom-left start, top-right corner goal.
#   center  — race from the left / right edges to the center cell.
const MODES := {
        MODE_CLASSIC: {
                "pawns": {1: Vector2i(4, 8), 2: Vector2i(4, 0)},
                "goal": {"rows": {1: 0, 2: 8}},
                "name_key": "mode_classic",
                "desc_key": "gmode_classic_desc",
        },
        MODE_CORNER: {
                "pawns": {1: Vector2i(0, 8), 2: Vector2i(8, 0)},
                "goal": {"cells": {1: [Vector2i(8, 0)], 2: [Vector2i(0, 8)]}},
                "name_key": "gmode_corner",
                "desc_key": "gmode_corner_desc",
        },
        MODE_CENTER: {
                "pawns": {1: Vector2i(0, 4), 2: Vector2i(8, 4)},
                "goal": {"cells": {1: [Vector2i(4, 4)], 2: [Vector2i(4, 4)]}},
                "name_key": "gmode_center",
                "desc_key": "gmode_center_desc",
        },
}

# Error codes (stable identifiers — safe to branch on in UI code)
const E_WALL_BLOCKED := "WALL_BLOCKED"
const E_CELL_OCCUPIED := "CELL_OCCUPIED"
const E_DIAGONAL_NOT_ALLOWED := "DIAGONAL_NOT_ALLOWED"
const E_INVALID_DEST := "INVALID_DEST"
const E_WALL_OVERLAP := "WALL_OVERLAP"
const E_WALL_BLOCKS_ALL_PATHS := "WALL_BLOCKS_ALL_PATHS"
const E_NO_WALLS_LEFT := "NO_WALLS_LEFT"
const E_OUT_OF_BOARD := "OUT_OF_BOARD"
const E_INVALID_ORIENTATION := "INVALID_ORIENTATION"
const E_NOT_YOUR_TURN := "NOT_YOUR_TURN"
const E_GAME_OVER := "GAME_OVER"
const E_INVALID_ACTION := "INVALID_ACTION"
# v0.5.0 — hammer / system walls / seed
const E_HAMMER_DISABLED := "HAMMER_DISABLED"
const E_NO_HAMMER := "NO_HAMMER"
const E_NO_WALL_TARGET := "NO_WALL_TARGET"
const E_WALL_SYSTEM := "WALL_SYSTEM"
const E_INVALID_SEED := "INVALID_SEED"

const ERROR_MESSAGES := {
        E_WALL_BLOCKED: "حرکت با دیوار مسدود شده است.",
        E_CELL_OCCUPIED: "آن خانه اشغال شده است.",
        E_DIAGONAL_NOT_ALLOWED: "حرکت مورب مجاز نیست.",
        E_INVALID_DEST: "مقصد نامعتبر است.",
        E_WALL_OVERLAP: "دیوار با دیوار موجود تداخل دارد.",
        E_WALL_BLOCKS_ALL_PATHS: "این دیوار مسیر یک بازیکن را به‌طور کامل می‌بندد.",
        E_NO_WALLS_LEFT: "دیوارهای این بازیکن تمام شده است.",
        E_OUT_OF_BOARD: "خارج از محدوده صفحه است.",
        E_INVALID_ORIENTATION: "جهت دیوار نامعتبر است.",
        E_NOT_YOUR_TURN: "نوبت این بازیکن نیست.",
        E_GAME_OVER: "بازی تمام شده است.",
        E_INVALID_ACTION: "اکشن نامعتبر است.",
        E_HAMMER_DISABLED: "چکش در این مسابقه فعال نیست.",
        E_NO_HAMMER: "چکش این بازیکن قبلاً مصرف شده است.",
        E_NO_WALL_TARGET: "اینجا قطعه‌ای برای تخریب وجود ندارد.",
        E_WALL_SYSTEM: "دیوار سیاه سیستم قابل تخریب نیست.",
        E_INVALID_SEED: "عدد Seed باید بین ۱ تا ۵۰۰۰ باشد یا خالی.",
}

const DIRS := [
        Vector2i(0, -1),
        Vector2i(0, 1),
        Vector2i(-1, 0),
        Vector2i(1, 0),
]

const START_PAWNS := {1: Vector2i(4, 8), 2: Vector2i(4, 0)}
const SEED_MIN := 1
const SEED_MAX := 5000
const PREPLACED_WALL_COUNT := 6


static func _fail(code: String) -> Dictionary:
        return {"ok": false, "error": code, "message": ERROR_MESSAGES.get(code, code)}


static func opponent_of(player: int) -> int:
        return 3 - player


## Seed input policy: empty/0 -> random valid seed; 1..5000 -> reproducible;
## anything else -> invalid.
static func normalize_seed(value: Variant) -> Dictionary:
        if value == null:
                return {"ok": true, "seed": 0}
        if value is String:
                var s := str(value).strip_edges()
                if s.is_empty():
                        return {"ok": true, "seed": 0}
                if not s.is_valid_int():
                        return _fail(E_INVALID_SEED)
                value = int(s)
        var n := int(value)
        if n == 0:
                return {"ok": true, "seed": 0}
        if n < SEED_MIN or n > SEED_MAX:
                return _fail(E_INVALID_SEED)
        return {"ok": true, "seed": n}


## Create a fresh game. Optional:
##   options.walls_per_player  (default 10)
##   options.first_player      (default 1)
##   options.board_mode        "classic" | "corner" | "center" (default classic)
##   options.hammer            true -> Wall Breaker: one hammer per player
##   options.preplaced         true -> generate system (black) walls
##   options.seed              1..5000 reproducible layout; 0 = random
##   options.layout            {pawns, walls, walls_left, first_player} (challenges)
static func create_game(options: Dictionary = {}) -> Dictionary:
        var walls_per_player: int = int(options.get("walls_per_player", 10))
        var board_mode := str(options.get("board_mode", MODE_CLASSIC))
        if not MODES.has(board_mode):
                board_mode = MODE_CLASSIC
        var preset: Dictionary = MODES[board_mode]
        var pawns := {1: Vector2i(preset["pawns"][1]), 2: Vector2i(preset["pawns"][2])}
        var goal: Dictionary = preset["goal"].duplicate(true)
        var walls: Array = []
        var walls_left := {1: walls_per_player, 2: walls_per_player}
        var first_player := int(options.get("first_player", 1))
        var hammer_enabled := bool(options.get("hammer", false))
        var hammer_left := {1: 1 if hammer_enabled else 0, 2: 1 if hammer_enabled else 0}
        var seed_value := int(options.get("seed", 0))

        # Pre-placed SYSTEM walls (black, owner 0) — never part of any
        # player's 10-wall inventory, never hammerable.
        if bool(options.get("preplaced", false)):
                var gen := generate_preplaced(board_mode, seed_value)
                for w in gen["walls"]:
                        walls.append(w)
                seed_value = int(gen["seed"])

        var layout: Dictionary = options.get("layout", {})
        if not layout.is_empty():
                var lp: Dictionary = layout.get("pawns", {})
                if lp.has("1"):
                        pawns[1] = Vector2i(int(lp["1"][0]), int(lp["1"][1]))
                if lp.has("2"):
                        pawns[2] = Vector2i(int(lp["2"][0]), int(lp["2"][1]))
                for w in layout.get("walls", []):
                        walls.append({"pos": Vector2i(int(w["pos"][0]), int(w["pos"][1])),
                                "o": str(w["o"]), "by": int(w.get("by", 0)),
                                "broken": int(w.get("broken", -1))})
                var wl: Dictionary = layout.get("walls_left", {})
                if wl.has("1"):
                        walls_left[1] = int(wl["1"])
                if wl.has("2"):
                        walls_left[2] = int(wl["2"])
                if layout.has("first_player"):
                        first_player = int(layout["first_player"])
        return {
                "pawns": pawns,
                "walls": walls,
                "walls_left": walls_left,
                "hammer_left": hammer_left,
                "hammer_enabled": hammer_enabled,
                "goal": goal,
                "board_mode": board_mode,
                "seed": seed_value,
                "turn": first_player,
                "winner": 0,
        }


static func clone_state(state: Dictionary) -> Dictionary:
        var walls: Array = []
        for w in state.walls:
                walls.append({"pos": w.pos, "o": w.o, "by": int(w.get("by", 0)),
                        "broken": int(w.get("broken", -1))})
        var out := {
                "pawns": {1: state.pawns[1], 2: state.pawns[2]},
                "walls": walls,
                "walls_left": {1: state.walls_left[1], 2: state.walls_left[2]},
                "turn": state.turn,
                "winner": state.winner,
        }
        # Preserve v0.5.0 optional fields (legacy test states may lack them).
        out["hammer_left"] = (state["hammer_left"] if state.has("hammer_left")
                else {1: 0, 2: 0}).duplicate(true)
        out["hammer_enabled"] = bool(state.get("hammer_enabled", false))
        out["goal"] = (state["goal"] if state.has("goal") else PF.CLASSIC_GOAL).duplicate(true)
        out["board_mode"] = str(state.get("board_mode", MODE_CLASSIC))
        out["seed"] = int(state.get("seed", 0))
        return out


# ---------------------------------------------------------------- pawn moves

## All destination cells the player's pawn may reach this turn
## (normal steps + legal straight/diagonal jumps).
static func get_legal_pawn_moves(state: Dictionary, player: int) -> Array:
        var moves: Array = []
        var pawn: Vector2i = state.pawns[player]
        var opp_pawn: Vector2i = state.pawns[opponent_of(player)]
        for d: Vector2i in DIRS:
                var dest: Vector2i = pawn + d
                if not PF.in_board(dest):
                        continue
                if PF.edge_blocked(state, pawn, d):
                        continue
                if dest == opp_pawn:
                        # Jump logic (opponent directly adjacent).
                        var behind: Vector2i = pawn + d * 2
                        var straight_open: bool = PF.in_board(behind) and not PF.edge_blocked(state, opp_pawn, d)
                        if straight_open:
                                moves.append(behind)
                        else:
                                # Behind blocked (wall or board edge): sidestep diagonally.
                                for s: Vector2i in [Vector2i(d.y, d.x), Vector2i(-d.y, -d.x)]:
                                        var diag: Vector2i = opp_pawn + s
                                        if PF.in_board(diag) and not PF.edge_blocked(state, opp_pawn, s):
                                                moves.append(diag)
                else:
                        moves.append(dest)
        return moves


## Validate a pawn move to `dest` for `player` (does not mutate anything).
static func is_valid_move(state: Dictionary, player: int, dest: Vector2i) -> Dictionary:
        if state.winner != 0:
                return _fail(E_GAME_OVER)
        if state.turn != player:
                return _fail(E_NOT_YOUR_TURN)
        var pawn: Vector2i = state.pawns[player]
        if dest == pawn:
                return _fail(E_INVALID_DEST)
        if not PF.in_board(dest):
                return _fail(E_OUT_OF_BOARD)
        if dest in get_legal_pawn_moves(state, player):
                return {"ok": true, "dest": dest}
        # Map the failure to the most specific error code.
        if dest == state.pawns[opponent_of(player)]:
                return _fail(E_CELL_OCCUPIED)
        var d := dest - pawn
        if absi(d.x) == 1 and absi(d.y) == 1:
                return _fail(E_DIAGONAL_NOT_ALLOWED)
        if (absi(d.x) <= 1 and absi(d.y) <= 1) and PF.edge_blocked(state, pawn, d):
                return _fail(E_WALL_BLOCKED)
        return _fail(E_INVALID_DEST)


## Apply a pawn move. Returns a NEW state (input untouched).
static func move_pawn(state: Dictionary, player: int, dest: Vector2i) -> Dictionary:
        var check := is_valid_move(state, player, dest)
        if not check.ok:
                return check
        var new_state := clone_state(state)
        new_state.pawns[player] = dest
        if PF.goal_reached(new_state, player, dest):
                new_state.winner = player
        new_state.turn = opponent_of(player)
        return {"ok": true, "state": new_state}


# -------------------------------------------------------------------- walls

## Wall overlap rules (gap-aware since v0.5.0):
##  - same orientation, same line, anchors 1 apart or equal -> shared segment
##    -> invalid UNLESS every shared passage is currently a destroyed gap on
##    the other wall (that is exactly how a gap gets rebuilt / covered).
##  - same orientation, same line, anchors exactly 2 apart -> touch at a point
##    -> valid
##  - perpendicular walls sharing the same anchor -> full cross -> invalid
static func _wall_conflicts(state: Dictionary, anchor: Vector2i, orientation: String) -> bool:
        for w in state.walls:
                if w.o == orientation:
                        if orientation == WALL_H:
                                if w.pos.y != anchor.y:
                                        continue
                                # Direct overlay on a gapped wall = repair (allowed;
                                # place_wall then replaces the entry with the new owner).
                                if w.pos == anchor and int(w.get("broken", -1)) != -1:
                                        continue
                                var shared := _shared_cols(anchor.x, w.pos.x)
                                if not shared.is_empty() and not _all_gaps(w, shared, true):
                                        return true
                        else:
                                if w.pos.x != anchor.x:
                                        continue
                                if w.pos == anchor and int(w.get("broken", -1)) != -1:
                                        continue
                                var shared_v := _shared_rows(anchor.y, w.pos.y)
                                if not shared_v.is_empty() and not _all_gaps(w, shared_v, false):
                                        return true
                else:
                        if w.pos == anchor:
                                return true
        return false


## Shared passage columns of two H walls on the same line (empty = no overlap).
static func _shared_cols(a_x: int, b_x: int) -> Array:
        var a := {a_x: true, a_x + 1: true}
        var b := {b_x: true, b_x + 1: true}
        var out: Array = []
        for c in a.keys():
                if b.has(c):
                        out.append(c)
        return out


## Shared passage rows of two V walls on the same line (empty = no overlap).
static func _shared_rows(a_y: int, b_y: int) -> Array:
        var a := {a_y: true, a_y + 1: true}
        var b := {b_y: true, b_y + 1: true}
        var out: Array = []
        for r in a.keys():
                if b.has(r):
                        out.append(r)
        return out


## Is every shared passage currently destroyed (a gap) on the other wall?
## vertical_wall = false when the stored wall is H (passage indexed by column).
static func _all_gaps(w: Dictionary, shared: Array, is_h_wall: bool) -> bool:
        for c in shared:
                var seg: int = int(c) - int(w.pos.x) if is_h_wall else int(c) - int(w.pos.y)
                var broken := int(w.get("broken", -1))
                if not (broken == seg or broken == 2):
                        return false
        return true


## Validate a wall placement (geometric + path rules; no turn check,
## so it is reusable for enumeration/UI previews).
static func is_valid_wall(state: Dictionary, player: int, anchor: Vector2i, orientation: String) -> Dictionary:
        if anchor.x < 0 or anchor.x > 7 or anchor.y < 0 or anchor.y > 7:
                return _fail(E_OUT_OF_BOARD)
        if orientation != WALL_H and orientation != WALL_V:
                return _fail(E_INVALID_ORIENTATION)
        if int(state.walls_left.get(player, 0)) <= 0:
                return _fail(E_NO_WALLS_LEFT)
        if _wall_conflicts(state, anchor, orientation):
                return _fail(E_WALL_OVERLAP)
        var sim := clone_state(state)
        sim.walls.append({"pos": anchor, "o": orientation})
        for pid in [1, 2]:
                if not PF.path_exists(sim, pid):
                        return _fail(E_WALL_BLOCKS_ALL_PATHS)
        return {"ok": true}


## Apply a wall placement. Returns a NEW state (input untouched).
## On success the turn switches; on failure the state is unchanged.
## Placing on the anchor of a fully-gap wall repairs/replaces that wall entry
## with the new owner's wall; otherwise the wall is appended.
static func place_wall(state: Dictionary, player: int, anchor: Vector2i, orientation: String) -> Dictionary:
        if state.winner != 0:
                return _fail(E_GAME_OVER)
        if state.turn != player:
                return _fail(E_NOT_YOUR_TURN)
        var check := is_valid_wall(state, player, anchor, orientation)
        if not check.ok:
                return check
        var new_state := clone_state(state)
        var replaced := false
        for i in new_state.walls.size():
                var w: Dictionary = new_state.walls[i]
                if w.pos == anchor and w.o == orientation:
                        # Only reachable when the old wall had gaps (validated
                        # above): the new wall covers them — new owner wins it.
                        new_state.walls[i] = {"pos": anchor, "o": orientation,
                                "by": player, "broken": -1}
                        replaced = true
                        break
        if not replaced:
                new_state.walls.append({"pos": anchor, "o": orientation, "by": player, "broken": -1})
        new_state.walls_left[player] = int(new_state.walls_left[player]) - 1
        new_state.turn = opponent_of(player)
        return {"ok": true, "state": new_state}


# ------------------------------------------------------------------- hammer

## Inspect the wall at `anchor` for hammer targeting (UI highlighting).
##   found      — a wall exists on this anchor
##   hammerable — a player-owned wall with at least one intact segment
##   segs       — intact segment indices that may be destroyed
static func hammer_target_at(state: Dictionary, anchor: Vector2i) -> Dictionary:
        for w in state.walls:
                if w.pos == anchor:
                        var segs: Array = []
                        var broken := int(w.get("broken", -1))
                        for seg in [0, 1]:
                                if not (broken == seg or broken == 2):
                                        segs.append(seg)
                        return {
                                "found": true,
                                "wall": w,
                                "system": int(w.get("by", 0)) == 0,
                                "segs": segs,
                                "hammerable": int(w.get("by", 0)) != 0 and not segs.is_empty(),
                        }
        return {"found": false, "wall": null, "system": false, "segs": [], "hammerable": false}


## All hammerable targets (player walls with an intact segment) for highlighting.
static func hammerable_targets(state: Dictionary) -> Array:
        var out: Array = []
        for w in state.walls:
                if int(w.get("by", 0)) == 0:
                        continue
                var broken := int(w.get("broken", -1))
                if broken == 2:
                        continue
                out.append({"pos": Vector2i(w.pos), "o": str(w.o)})
        return out


## Validate a hammer strike: `seg` 0/1 selects which house of the wall breaks.
static func is_valid_hammer(state: Dictionary, player: int, anchor: Vector2i, seg: int) -> Dictionary:
        if state.winner != 0:
                return _fail(E_GAME_OVER)
        if state.turn != player:
                return _fail(E_NOT_YOUR_TURN)
        if not bool(state.get("hammer_enabled", false)):
                return _fail(E_HAMMER_DISABLED)
        if int(state.hammer_left.get(player, 0)) <= 0:
                return _fail(E_NO_HAMMER)
        if seg < 0 or seg > 1:
                return _fail(E_INVALID_ACTION)
        var target := hammer_target_at(state, anchor)
        if not bool(target["found"]):
                return _fail(E_NO_WALL_TARGET)
        if bool(target["system"]):
                return _fail(E_WALL_SYSTEM)
        if not (seg in target["segs"]):
                return _fail(E_NO_WALL_TARGET)
        return {"ok": true, "seg": seg}


## Apply a hammer strike. Replaces one normal action: the destroyed segment
## becomes a passable gap, the rest of the wall keeps blocking, the hammer is
## consumed and the turn passes. Destruction only ever OPENS passages, so it
## can never block anyone's path — no path validation required.
static func hammer_wall(state: Dictionary, player: int, anchor: Vector2i, seg: int) -> Dictionary:
        var check := is_valid_hammer(state, player, anchor, seg)
        if not check.ok:
                return check
        var new_state := clone_state(state)
        for i in new_state.walls.size():
                var w: Dictionary = new_state.walls[i]
                if w.pos == anchor:
                        var broken := int(w.get("broken", -1))
                        if broken == -1 or broken == seg:
                                w["broken"] = seg
                        else:
                                w["broken"] = 2   # both segments now destroyed
                        break
        new_state.hammer_left[player] = int(new_state.hammer_left[player]) - 1
        new_state.turn = opponent_of(player)
        return {"ok": true, "state": new_state}


# ---------------------------------------------------- preplaced system walls

## Deterministic (per seed) generator for SYSTEM walls. Every candidate is
## validated incrementally — no overlap with previous walls and both players
## keep a path to their mode goal — so the final layout is always legal.
static func generate_preplaced(board_mode: String, seed_value: int) -> Dictionary:
        var rng := RandomNumberGenerator.new()
        var used_seed := seed_value
        if used_seed <= 0:
                used_seed = int(rng.randi_range(SEED_MIN, SEED_MAX))
        rng.seed = used_seed
        var preset: Dictionary = MODES.get(board_mode, MODES[MODE_CLASSIC])
        var sim := {
                "pawns": {1: Vector2i(preset["pawns"][1]), 2: Vector2i(preset["pawns"][2])},
                "walls": [],
                "walls_left": {1: 99, 2: 99},
                "turn": 1,
                "winner": 0,
                "goal": preset["goal"].duplicate(true),
                "hammer_left": {1: 0, 2: 0},
                "hammer_enabled": false,
                "board_mode": board_mode,
                "seed": used_seed,
        }
        var attempts := 0
        while sim.walls.size() < PREPLACED_WALL_COUNT and attempts < 600:
                attempts += 1
                var anchor := Vector2i(rng.randi_range(0, 7), rng.randi_range(0, 7))
                var o := WALL_H if rng.randi_range(0, 1) == 0 else WALL_V
                var check := is_valid_wall(sim, 1, anchor, o)
                if check.ok:
                        sim.walls.append({"pos": anchor, "o": o, "by": 0, "broken": -1})
        var walls: Array = []
        for w in sim.walls:
                walls.append({"pos": Vector2i(w.pos), "o": str(w.o), "by": 0, "broken": -1})
        return {"walls": walls, "seed": used_seed}


# ------------------------------------------------------------- convenience

## Every legal wall placement for `player` (used by AI / UI hints).
static func get_legal_wall_placements(state: Dictionary, player: int) -> Array:
        var out: Array = []
        if state.winner != 0 or int(state.walls_left.get(player, 0)) <= 0:
                return out
        for y in range(8):
                for x in range(8):
                        for o in [WALL_H, WALL_V]:
                                if is_valid_wall(state, player, Vector2i(x, y), o).ok:
                                        out.append({"pos": Vector2i(x, y), "o": o})
        return out


## Dispatch a generic action: {"type": "move", "dest": Vector2i}
##                       or  {"type": "wall", "pos": Vector2i, "o": "H"|"V"}
##                       or  {"type": "hammer", "pos": Vector2i, "seg": 0|1}
static func apply_action(state: Dictionary, player: int, action: Dictionary) -> Dictionary:
        var type: String = str(action.get("type", ""))
        if type == "move":
                return move_pawn(state, player, action.get("dest", Vector2i(-9, -9)))
        elif type == "wall":
                return place_wall(state, player, action.get("pos", Vector2i(-9, -9)), str(action.get("o", "")))
        elif type == "hammer":
                return hammer_wall(state, player, action.get("pos", Vector2i(-9, -9)),
                        int(action.get("seg", -1)))
        return _fail(E_INVALID_ACTION)


static func get_winner(state: Dictionary) -> int:
        return state.winner


static func is_game_over(state: Dictionary) -> bool:
        return state.winner != 0
