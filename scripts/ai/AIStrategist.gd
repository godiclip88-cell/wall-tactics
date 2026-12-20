# AIStrategist — pure decision engine for the AI opponent (no nodes, no timers).
#
# Difficulty tiers (per design spec):
#   easy   — simple greedy walking with controlled mistakes; walls are rare
#            and random; never plays a fully-blocking idea.
#   medium — inspects BOTH shortest paths (own + opponent), uses walls
#            logically (only when the swing is worth it), always takes an
#            immediate win and always answers an opponent win-threat.
#   hard   — depth-limited Minimax with alpha-beta pruning over candidate
#            actions (best pawn moves + the strongest wall candidates),
#            evaluates both players' positions, blocks the opponent's win
#            and prioritizes the shortest path.
#
# Rules compliance: every returned action is generated from the legal move /
# wall sets, and the real game still routes it through GameManager ->
# QuoridorRules for authoritative validation. The fast simulation helpers
# below replicate the rules engine exactly (fuzz-verified in
# tests/phase3_tests.gd) so search stays fast on mobile hardware.
class_name AIStrategist
extends RefCounted

const Rules := preload("res://scripts/game/QuoridorRules.gd")
const PF := preload("res://scripts/board/Pathfinding.gd")

const DIRS4: Array[Vector2i] = [
        Vector2i(0, -1),
        Vector2i(0, 1),
        Vector2i(-1, 0),
        Vector2i(1, 0),
]

const WIN_SCORE := 100000.0
const LOSS_SCORE := -100000.0

const DEFAULT_CFG := {
        "ai_max_depth": 3,          # plies of minimax for hard
        "ai_node_budget": 280,      # max states expanded per hard decision
        "ai_root_wall_cap": 6,      # wall candidates kept at the hard root
        "ai_moves_cap": 4,          # pawn-move candidates kept at the hard root
        "ai_easy_wall_chance": 0.08,
        "ai_easy_mistake": 0.25,
        "ai_medium_wall_sample": 20,
        "ai_max_decision_ms": 250,  # QC: hard-search wall-clock deadline — bounds
                                    # the main-thread hitch that would drop frames
}


# ============================================================ strategic styles
# v0.6.0 — the AI no longer plays one fixed pattern. Every decision first
# classifies the position (pick_style) and the chosen style reweights the
# evaluation (STYLE_WEIGHTS) and the wall policy, so matches between the same
# difficulty tier still differ. Styles only reweight LEGAL candidates — the
# rules engine stays the single source of truth for legality.
const STYLE_LIST := ["aggressive", "defensive", "balanced", "strategic"]
const STYLE_WEIGHTS := {
        "aggressive": {"gap": 14.0, "progress": 4.0, "resource": 0.6,
                "wall_cost": 4.5, "threat_wall_bonus": 30.0},
        "defensive": {"gap": 9.0, "progress": 1.5, "resource": 1.8,
                "wall_cost": 1.5, "threat_wall_bonus": 110.0},
        "balanced": {"gap": 12.0, "progress": 2.0, "resource": 1.2,
                "wall_cost": 3.0, "threat_wall_bonus": 60.0},
        "strategic": {"gap": 11.0, "progress": 2.0, "resource": 2.4,
                "wall_cost": 2.0, "threat_wall_bonus": 60.0},
}


## Weight table for `style` (balanced is the safe fallback).
static func weights_for(style: String) -> Dictionary:
        return STYLE_WEIGHTS.get(style, STYLE_WEIGHTS["balanced"])


## Classify the position into a strategic style:
##   defensive  — the opponent stands at its goal's doorstep: block first.
##   aggressive — clearly ahead in the path race: push toward the goal.
##   strategic  — behind on wall resources against a close race: manage them.
##   balanced   — everything else.
## Controlled randomness (18% re-roll) keeps matches varied; hysteresis keeps
## the current style across plies unless the board category really flips, so
## behavior does not flip-flop every turn.
static func pick_style(state: Dictionary, player: int, rng: RandomNumberGenerator,
                current := "") -> String:
        var opp := Rules.opponent_of(player)
        var maps := passage_maps(state)
        var my_len := shortest_len_m(state, player, maps)
        var opp_len := shortest_len_m(state, opp, maps)
        var category := "balanced"
        if opp_len >= 0 and opp_len <= 2 and (my_len > opp_len or my_len < 0):
                category = "defensive"
        elif my_len >= 0 and opp_len >= 0 and my_len + 2 <= opp_len:
                category = "aggressive"
        elif int(state.walls_left[player]) < int(state.walls_left[opp]) - 1 \
                        and opp_len >= 0 and opp_len <= 6 and my_len >= 0:
                category = "strategic"
        if rng.randf() < 0.18:
                var pool := STYLE_LIST.duplicate()
                pool.erase(category)
                if not current.is_empty():
                        pool.erase(current)
                if not pool.is_empty():
                        category = pool[rng.randi() % pool.size()]
        elif not current.is_empty() and category != current \
                        and category != "defensive" and rng.randf() >= 0.35:
                category = current   # hysteresis: gradual strategy transitions
        return category


## Stable signature of an action (repetition-memory key).
static func action_signature(action: Dictionary) -> String:
        var t := str(action.get("type", ""))
        if t == "move":
                var d: Vector2i = action.get("dest", Vector2i(-9, -9))
                return "m:%d,%d" % [d.x, d.y]
        if t == "wall":
                var p: Vector2i = action.get("pos", Vector2i(-9, -9))
                return "w:%d,%d,%s" % [p.x, p.y, str(action.get("o", ""))]
        if t == "hammer":
                var p2: Vector2i = action.get("pos", Vector2i(-9, -9))
                return "h:%d,%d,%d" % [p2.x, p2.y, int(action.get("seg", -1))]
        return t


## Score penalty for repeating one of the AI's own last actions: strongly
## discourage the last two plies, mildly the ones before — without ever
## making an otherwise winning line illegal (the best action can still win
## on raw score when the margin is big).
static func rep_penalty(action: Dictionary, recent: Array) -> float:
        if recent.is_empty():
                return 0.0
        var sig := action_signature(action)
        for i in mini(recent.size(), 4):
                if str(recent[i]) == sig:
                        return -8.0 if i < 2 else -3.0
        return 0.0


# =============================================================== public API

## Choose an action for `player` in `state`. Never returns an illegal action.
## difficulty: "easy" / "medium" / "hard" (legacy "normal" maps to medium).
## cfg: optional overrides merged over DEFAULT_CFG (ai_* keys); v0.6.0 also
##      accepts "style" (force a style), "last_style" (hysteresis) and
##      "recent" (the AI's last action signatures for anti-repetition).
## rng: optional seeded RandomNumberGenerator for reproducible simulations.
static func choose_action(state: Dictionary, player: int, difficulty: String,
                cfg: Dictionary = {}, rng: RandomNumberGenerator = null) -> Dictionary:
        if rng == null:
                rng = RandomNumberGenerator.new()
                rng.randomize()
        var c := DEFAULT_CFG.duplicate(true)
        for key in cfg.keys():
                c[key] = cfg[key]
        var diff := difficulty
        if diff == "normal":
                diff = "medium"
        var style := str(c.get("style", ""))
        if style.is_empty():
                style = pick_style(state, player, rng, str(c.get("last_style", "")))
        c["style"] = style
        match diff:
                "easy":
                        return _easy(state, player, c, rng)
                "hard":
                        return _hard(state, player, c, rng)
        return _medium(state, player, c, rng)


# ==================================================== fast BFS / wall checks
# These replicate Pathfinding + QuoridorRules semantics with O(walls) passage
# maps instead of scanning the wall list on every edge check.

## Build blocked-passage dictionaries once per position.
## Integer keys (index = a + b * 16) are ~4x faster than string keys in
## GDScript dictionaries — this is the AI's hot path.
##   "v" : vertical passage (col) across grid line (line)  -> col + line * 16
##   "h" : horizontal passage (line) across grid line (row) -> line + row * 16
static func passage_maps(state: Dictionary) -> Dictionary:
        var v := {}
        var h := {}
        for w in state.walls:
                var p: Vector2i = w.pos
                var broken := int(w.get("broken", -1))
                if w.o == "H":
                        # seg 0 = column x, seg 1 = column x+1; destroyed segments
                        # (hammer gaps) no longer block.
                        if not (broken == 0 or broken == 2):
                                v[p.x + p.y * 16] = true
                        if not (broken == 1 or broken == 2):
                                v[p.x + 1 + p.y * 16] = true
                else:
                        if not (broken == 0 or broken == 2):
                                h[p.x + p.y * 16] = true
                        if not (broken == 1 or broken == 2):
                                h[p.x + (p.y + 1) * 16] = true
        return {"v": v, "h": h}


static func _edge_blocked_m(maps: Dictionary, from: Vector2i, dir: Vector2i) -> bool:
        var x := from.x
        var y := from.y
        if dir == Vector2i(0, -1):
                return y == 0 or maps["v"].has(x + (y - 1) * 16)
        elif dir == Vector2i(0, 1):
                return y == PF.SIZE - 1 or maps["v"].has(x + y * 16)
        elif dir == Vector2i(-1, 0):
                return x == 0 or maps["h"].has((x - 1) + y * 16)
        elif dir == Vector2i(1, 0):
                return x == PF.SIZE - 1 or maps["h"].has(x + y * 16)
        return true


## BFS shortest path length with prebuilt maps. -1 when unreachable.
## Uses a flat int array (index = y * 9 + x) instead of a Vector2i-keyed
## dictionary — measurably faster on the 81-cell board.
static func shortest_len_m(state: Dictionary, player: int, maps: Dictionary) -> int:
        var start: Vector2i = state.pawns[player]
        var goal: Dictionary = state.get("goal", {})
        var cells := {}
        var goal_y := -1
        if goal.has("cells"):
                for c in goal["cells"].get(player, []):
                        cells[Vector2i(c)] = true
        else:
                goal_y = int(goal.get("rows", PF.GOAL_ROW).get(player, PF.goal_row(player)))
        if (goal_y >= 0 and start.y == goal_y) or cells.has(start):
                return 0
        var seen := PackedInt32Array()
        seen.resize(PF.SIZE * PF.SIZE)
        seen.fill(-1)
        seen[start.y * PF.SIZE + start.x] = 0
        # Head-pointer queue (Array.pop_front is an O(n) shift — with a BFS
        # this hot that measurably hurts; index order keeps results identical).
        var queue: Array = [start]
        var head := 0
        while head < queue.size():
                var cur: Vector2i = queue[head]
                head += 1
                var d0: int = seen[cur.y * PF.SIZE + cur.x]
                for d in DIRS4:
                        var nx := cur.x + d.x
                        var ny := cur.y + d.y
                        if nx < 0 or nx >= PF.SIZE or ny < 0 or ny >= PF.SIZE:
                                continue
                        var idx := ny * PF.SIZE + nx
                        if seen[idx] >= 0:
                                continue
                        if _edge_blocked_m(maps, cur, d):
                                continue
                        seen[idx] = d0 + 1
                        if (goal_y >= 0 and ny == goal_y) or (goal_y < 0 and cells.has(Vector2i(nx, ny))):
                                return d0 + 1
                        queue.append(Vector2i(nx, ny))
        return -1


## Insert / remove a candidate wall's two blocked passages into passage maps.
## Returns the map dict actually touched ("v" or "h") so removal is exact.
static func _insert_wall_passages(maps: Dictionary, pos: Vector2i, o: String) -> String:
        if o == "H":
                var v: Dictionary = maps["v"]
                v[pos.x + pos.y * 16] = true
                v[pos.x + 1 + pos.y * 16] = true
                return "v"
        var h: Dictionary = maps["h"]
        h[pos.x + pos.y * 16] = true
        h[pos.x + (pos.y + 1) * 16] = true
        return "h"


static func _remove_wall_passages(maps: Dictionary, pos: Vector2i, o: String, touched: String) -> void:
        var d: Dictionary = maps[touched]
        if touched == "v":
                d.erase(pos.x + pos.y * 16)
                d.erase(pos.x + 1 + pos.y * 16)
        else:
                d.erase(pos.x + pos.y * 16)
                d.erase(pos.x + (pos.y + 1) * 16)


## Replicates QuoridorRules._wall_conflicts (gap-aware: rebuilding over a
## hammer gap is allowed; direct overlay on a gapped wall repairs it).
static func wall_conflicts(state: Dictionary, anchor: Vector2i, o: String) -> bool:
        for w in state.walls:
                if w.o == o:
                        if o == "H":
                                if w.pos.y != anchor.y:
                                        continue
                                if w.pos == anchor and int(w.get("broken", -1)) != -1:
                                        continue
                                if absi(w.pos.x - anchor.x) <= 1:
                                        if not _shared_all_gaps(w, [anchor.x, anchor.x + 1], true):
                                                return true
                        else:
                                if w.pos.x != anchor.x:
                                        continue
                                if w.pos == anchor and int(w.get("broken", -1)) != -1:
                                        continue
                                if absi(w.pos.y - anchor.y) <= 1:
                                        if not _shared_all_gaps(w, [anchor.y, anchor.y + 1], false):
                                                return true
                else:
                        if w.pos == anchor:
                                return true
        return false


## True when every passage in `cands` that the candidate wall shares with the
## stored wall is currently a destroyed gap on the stored wall.
static func _shared_all_gaps(w: Dictionary, cands: Array, is_h: bool) -> bool:
        var broken := int(w.get("broken", -1))
        var base: int = w.pos.x if is_h else w.pos.y
        for c in cands:
                if c == base or c == base + 1:
                        var seg: int = c - base
                        if not (broken == seg or broken == 2):
                                return false
        return true


## Fast equivalent of QuoridorRules.is_valid_wall (geometric + path rules).
static func fast_wall_ok(state: Dictionary, player: int, anchor: Vector2i, o: String) -> bool:
        if anchor.x < 0 or anchor.x > 7 or anchor.y < 0 or anchor.y > 7:
                return false
        if o != "H" and o != "V":
                return false
        if int(state.walls_left[player]) <= 0:
                return false
        if wall_conflicts(state, anchor, o):
                return false
        var sim := Rules.clone_state(state)
        sim.walls.append({"pos": anchor, "o": o})
        var maps := passage_maps(sim)
        return shortest_len_m(sim, 1, maps) >= 0 and shortest_len_m(sim, 2, maps) >= 0


## Fast enumeration of every legal wall placement (rules-equivalent).
## Incremental passage maps: each candidate's two blocked passages are
## inserted into the base maps for the path check and removed again, so no
## per-candidate state clone / map rebuild happens (128 candidates -> 2 BFS
## each, nothing else). Fuzz-verified equal to QuoridorRules enumeration in
## tests/phase3_tests.gd.
static func fast_legal_walls(state: Dictionary, player: int) -> Array:
        var out: Array = []
        if int(state.winner) != 0 or int(state.walls_left[player]) <= 0:
                return out
        var maps := passage_maps(state)
        var v: Dictionary = maps["v"]
        var h: Dictionary = maps["h"]
        for y in range(8):
                for x in range(8):
                        var anchor := Vector2i(x, y)
                        # Horizontal candidate: blocks vertical passages at cols x, x+1, line y.
                        if not wall_conflicts(state, anchor, "H"):
                                var k0 := x + y * 16
                                var k1 := x + 1 + y * 16
                                v[k0] = true
                                v[k1] = true
                                if _both_paths_open_m(state, maps):
                                        out.append({"pos": anchor, "o": "H"})
                                v.erase(k0)
                                v.erase(k1)
                        # Vertical candidate: blocks horizontal passages at rows y, y+1, line x.
                        if not wall_conflicts(state, anchor, "V"):
                                var k2 := x + y * 16
                                var k3 := x + (y + 1) * 16
                                h[k2] = true
                                h[k3] = true
                                if _both_paths_open_m(state, maps):
                                        out.append({"pos": anchor, "o": "V"})
                                h.erase(k2)
                                h.erase(k3)
        return out


## Both players must still have a path with these (already-mutated) maps.
static func _both_paths_open_m(state: Dictionary, maps: Dictionary) -> bool:
        return shortest_len_m(state, 1, maps) >= 0 and shortest_len_m(state, 2, maps) >= 0


## Rules-equivalent action application used inside the search.
## Returns {"ok": bool, "state": Dictionary} exactly like Rules.apply_action.
static func fast_apply(state: Dictionary, player: int, action: Dictionary) -> Dictionary:
        var type := str(action.get("type", ""))
        if type == "move":
                var dest: Vector2i = action.get("dest", Vector2i(-9, -9))
                if dest in Rules.get_legal_pawn_moves(state, player):
                        return {"ok": true, "state": _apply_move_child(state, player, dest)}
                return {"ok": false, "state": state}
        elif type == "wall":
                var pos: Vector2i = action.get("pos", Vector2i(-9, -9))
                var o := str(action.get("o", ""))
                if int(state.winner) != 0 or int(state.turn) != player:
                        return {"ok": false, "state": state}
                if o != "H" and o != "V":
                        return {"ok": false, "state": state}
                if int(state.walls_left[player]) <= 0:
                        return {"ok": false, "state": state}
                if wall_conflicts(state, pos, o):
                        return {"ok": false, "state": state}
                if pos.x < 0 or pos.x > 7 or pos.y < 0 or pos.y > 7:
                        return {"ok": false, "state": state}
                # Incremental path check (no clone / map rebuild for the probe).
                var maps := passage_maps(state)
                var inserted := _insert_wall_passages(maps, pos, o)
                var ok := _both_paths_open_m(state, maps)
                _remove_wall_passages(maps, pos, o, inserted)
                if not ok:
                        return {"ok": false, "state": state}
                var ns := Rules.clone_state(state)
                # Gap-repair semantics (mirrors Rules.place_wall): placing on
                # the anchor of a gapped wall REPLACES that entry.
                var replaced := false
                for i in ns.walls.size():
                        var existing: Dictionary = ns.walls[i]
                        if existing.pos == pos and existing.o == o:
                                ns.walls[i] = {"pos": pos, "o": o, "by": player, "broken": -1}
                                replaced = true
                                break
                if not replaced:
                        ns.walls.append({"pos": pos, "o": o, "by": player, "broken": -1})
                ns.walls_left[player] = int(ns.walls_left[player]) - 1
                ns.turn = Rules.opponent_of(player)
                return {"ok": true, "state": ns}
        return {"ok": false, "state": state}


## Child-state construction for a pawn move. The caller MUST have taken
## `dest` from Rules.get_legal_pawn_moves(state, player) for the SAME state —
## the search always does, so re-enumerating inside fast_apply (the old
## behavior) was pure overhead. Rules semantics: identical to fast_apply's
## move branch (clone, position, winner, turn).
static func _apply_move_child(state: Dictionary, player: int, dest: Vector2i) -> Dictionary:
        var ns := Rules.clone_state(state)
        ns.pawns[player] = dest
        if PF.goal_reached(ns, player, dest):
                ns.winner = player
        ns.turn = Rules.opponent_of(player)
        return ns


# ============================================================== evaluation

## Static evaluation from `me`'s perspective. Both shortest paths are compared
## (the core Quoridor heuristic), plus absolute progress and wall resources.
## v0.6.0: the weights come from the active strategic style, so the same
## position scores differently for an aggressive vs a defensive AI.
static func evaluate(state: Dictionary, me: int, maps: Dictionary,
                style := "balanced") -> float:
        var w := int(state.winner)
        if w == me:
                return WIN_SCORE
        if w != 0:
                return LOSS_SCORE
        var opp := Rules.opponent_of(me)
        var my_len := shortest_len_m(state, me, maps)
        var opp_len := shortest_len_m(state, opp, maps)
        if my_len < 0:
                return LOSS_SCORE
        if opp_len < 0:
                return WIN_SCORE
        var wt := weights_for(style)
        var score := float(opp_len - my_len) * float(wt["gap"])
        score += float(16 - my_len) * float(wt["progress"])
        score += float(int(state.walls_left[me]) - int(state.walls_left[opp])) * float(wt["resource"])
        return score


## Does `mover` reach its goal (row or exact cell) with a single pawn move?
static func has_immediate_win(state: Dictionary, mover: int) -> bool:
        if int(state.winner) != 0:
                return false
        for dest in Rules.get_legal_pawn_moves(state, mover):
                if PF.goal_reached(state, mover, dest):
                        return true
        return false


# ==================================================================== easy

static func _easy(state: Dictionary, player: int, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
        var moves: Array = Rules.get_legal_pawn_moves(state, player)
        if moves.is_empty():
                return {}
        # Never miss an on-board win (looks broken otherwise).
        for dest in moves:
                if PF.goal_reached(state, player, dest):
                        return {"type": "move", "dest": dest}
        # Controlled mistake: a plain random legal move.
        if rng.randf() < float(cfg["ai_easy_mistake"]):
                return {"type": "move", "dest": moves[rng.randi() % moves.size()]}
        # Rare, unsophisticated wall usage.
        if int(state.walls_left[player]) > 0 and rng.randf() < float(cfg["ai_easy_wall_chance"]):
                var walls := fast_legal_walls(state, player)
                if not walls.is_empty():
                        var w: Dictionary = walls[rng.randi() % walls.size()]
                        return {"type": "wall", "pos": w.pos, "o": w.o}
        # Simple greed: walk toward the goal with a bit of noise.
        var best_dest := Vector2i(-9, -9)
        var best_score := -INF
        for dest in moves:
                var child: Dictionary = fast_apply(state, player, {"type": "move", "dest": dest})
                if not child.ok:
                        continue
                var l := shortest_len_m(child.state, player, passage_maps(child.state))
                var score := -float(maxi(l, 0)) + rng.randf() * 1.5
                if score > best_score:
                        best_score = score
                        best_dest = dest
        if best_dest.x == -9:
                return {"type": "move", "dest": moves[rng.randi() % moves.size()]}
        return {"type": "move", "dest": best_dest}


# ================================================================== medium

## Normal difficulty: balanced style-aware play. Inspects BOTH shortest
## paths, samples legal walls, considers the hammer when behind (Wall
## Breaker), penalizes repeating its recent actions, and deliberately picks
## among near-equally good candidates so its play is hard to predict.
static func _medium(state: Dictionary, player: int, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
        var opp := Rules.opponent_of(player)
        var style := str(cfg.get("style", "balanced"))
        var wt := weights_for(style)
        var recent: Array = cfg.get("recent", [])
        var opp_threatened := has_immediate_win(state, opp)
        var candidates: Array = []   # [{action, score}]

        # --- pawn moves (always considered).
        for dest in Rules.get_legal_pawn_moves(state, player):
                var action := {"type": "move", "dest": dest}
                var child: Dictionary = fast_apply(state, player, action)
                if not child.ok:
                        continue
                var maps := passage_maps(child.state)
                var score := evaluate(child.state, player, maps, style)
                if int(child.state.winner) == player:
                        return {"type": "move", "dest": dest}  # immediate win
                if has_immediate_win(child.state, opp):
                        score -= 500.0
                score += rng.randf() * 0.4
                score += rep_penalty(action, recent)
                candidates.append({"action": action, "score": score})

        # --- walls (logical use: sampled normally, exhaustive when threatened).
        if int(state.walls_left[player]) > 0:
                var walls: Array = fast_legal_walls(state, player)
                var sample: Array = walls if opp_threatened else \
                        _rng_sample(walls, int(cfg["ai_medium_wall_sample"]), rng)
                var opp_len := shortest_len_m(state, opp, passage_maps(state))
                for w in sample:
                        var action := {"type": "wall", "pos": w.pos, "o": w.o}
                        var child: Dictionary = fast_apply(state, player, action)
                        if not child.ok:
                                continue
                        var maps := passage_maps(child.state)
                        var score := evaluate(child.state, player, maps, style)
                        # A wall costs a resource; the price depends on the style
                        # (defensive walls cheap, aggressive hoarding expensive).
                        score -= float(wt["wall_cost"])
                        if has_immediate_win(child.state, opp):
                                score -= 500.0
                        # Walls that delay an opponent sprint matter more when
                        # the style defends; the bonus scales per style.
                        if opp_len >= 1 and opp_len <= 2 \
                                        and shortest_len_m(child.state, opp, maps) > opp_len:
                                score += float(wt["threat_wall_bonus"])
                        score += rng.randf() * 0.4
                        score += rep_penalty(action, recent)
                        candidates.append({"action": action, "score": score})

        # --- hammer (Wall Breaker): replaces the normal action exactly like
        # the hard tier; considered when behind in the path race. Rebuilding a
        # destroyed segment is a normal wall placement and is covered by the
        # wall sampling above (gap anchors are legal anchors).
        if bool(state.get("hammer_enabled", false)) \
                        and int(state.hammer_left.get(player, 0)) > 0:
                var maps0 := passage_maps(state)
                var my_len0 := shortest_len_m(state, player, maps0)
                var opp_len0 := shortest_len_m(state, opp, maps0)
                if my_len0 > opp_len0 or opp_len0 <= 2:
                        for t in Rules.hammerable_targets(state):
                                for seg in [0, 1]:
                                        if not Rules.is_valid_hammer(state, player, t.pos, seg).ok:
                                                continue
                                        var child: Dictionary = Rules.hammer_wall(state, player, t.pos, seg)
                                        if not child.ok:
                                                continue
                                        var action := {"type": "hammer", "pos": t.pos, "seg": seg}
                                        var score := evaluate(child.state, player, passage_maps(child.state), style)
                                        score += rng.randf() * 0.4
                                        score += rep_penalty(action, recent)
                                        candidates.append({"action": action, "score": score})

        if candidates.is_empty():
                return {}
        candidates.sort_custom(func(a, b): return float(a.score) > float(b.score))
        # Choose among the good candidates instead of always the same one:
        # the runner-up (and occasionally the 3rd) is taken when it sits within
        # a small score margin — legal, sensible, and much harder to read.
        var pick := 0
        var roll := rng.randf()
        if candidates.size() > 1 and roll < 0.22 \
                        and float(candidates[0].score) - float(candidates[1].score) <= 2.0:
                pick = 1
        elif candidates.size() > 2 and roll >= 0.22 and roll < 0.32 \
                        and float(candidates[0].score) - float(candidates[2].score) <= 1.2:
                pick = 2
        return candidates[pick].action


# ==================================================================== hard

static func _hard(state: Dictionary, player: int, cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
        var ctx := {
                "me": player,
                "nodes": 0,
                "budget": int(cfg["ai_node_budget"]),
                "depth": int(cfg["ai_max_depth"]),
                "moves_cap": int(cfg["ai_moves_cap"]),
                "wall_cap": int(cfg["ai_root_wall_cap"]),
                "walls": [],       # top wall candidates, reused inside the tree
                "rng": rng,
                "style": str(cfg.get("style", "balanced")),
                "recent": cfg.get("recent", []),
                # QC: wall-clock deadline — when hit, _search degrades to a static
                # evaluation instead of expanding further nodes, so the frame hitch
                # is bounded even on slow devices.
                "deadline_ms": Time.get_ticks_msec() + int(cfg["ai_max_decision_ms"]),
        }
        var root := _root_candidates(state, player, ctx)
        if root.is_empty():
                return {}
        var best_action: Dictionary = root[0]["action"]
        var best_value := -INF
        var alpha := -INF
        for c in root:
                # Children are pre-applied by _root_candidates (no re-apply).
                var child_state: Dictionary = c.get("state", {})
                if child_state.is_empty():
                        var applied: Dictionary = fast_apply(state, player, c["action"])
                        if not applied.ok:
                                continue
                        child_state = applied.state
                var value := _search(child_state, player, int(ctx["depth"]) - 1, alpha, INF, ctx,
                        c.get("maps", {}))
                if value > best_value:
                        best_value = value
                        best_action = c["action"]
                alpha = maxf(alpha, best_value)
        return best_action


## Root candidates: best pawn moves + strongest walls, ordered best-first
## (ordering is what makes alpha-beta pruning effective). Each entry carries
## its pre-applied child state so the search never re-applies it.
static func _root_candidates(state: Dictionary, player: int, ctx: Dictionary) -> Array:
        var opp := Rules.opponent_of(player)
        var maps := passage_maps(state)
        var opp_len := shortest_len_m(state, opp, maps)
        var scored: Array = []

        # Immediate win dominates everything; the same enumeration feeds the
        # pawn-move candidates below (single pass).
        var legal_dests: Array = Rules.get_legal_pawn_moves(state, player)
        for dest in legal_dests:
                if PF.goal_reached(state, player, dest):
                        var win_state := _apply_move_child(state, player, dest)
                        return [{"action": {"type": "move", "dest": dest}, "score": WIN_SCORE,
                                "state": win_state, "maps": maps}]

        # --- pawn moves. Maps are IDENTICAL to the parent's (no wall placed),
        # so parent maps are reused for evaluation and passed down to _search.
        var move_cands: Array = []
        var style: String = str(ctx.get("style", "balanced"))
        for dest in legal_dests:
                var child_state := _apply_move_child(state, player, dest)
                var s := evaluate(child_state, player, maps, style)
                if has_immediate_win(child_state, opp):
                        s -= 800.0
                s += rep_penalty({"type": "move", "dest": dest}, ctx.get("recent", []))
                move_cands.append({"action": {"type": "move", "dest": dest},
                        "score": s, "state": child_state, "maps": maps})
        move_cands.sort_custom(func(a, b): return float(a.score) > float(b.score))
        var kept := mini(int(ctx["moves_cap"]), move_cands.size())
        for i in kept:
                scored.append(move_cands[i])

        # --- wall candidates (full fast enumeration, keep the strongest).
        if int(state.walls_left[player]) > 0:
                var wall_cands: Array = []
                for w in fast_legal_walls(state, player):
                        var action := {"type": "wall", "pos": w.pos, "o": w.o}
                        var child: Dictionary = fast_apply(state, player, action)
                        if not child.ok:
                                continue
                        var cmap := passage_maps(child.state)
                        var s := evaluate(child.state, player, cmap, style)
                        # Reward walls that break an active opponent threat; the
                        # bonus scales with the style's defensive appetite.
                        if opp_len >= 1 and opp_len <= 2 and shortest_len_m(child.state, opp, cmap) > opp_len:
                                s += float(weights_for(style)["threat_wall_bonus"])
                        if has_immediate_win(child.state, opp):
                                s -= 800.0
                        s += rep_penalty(action, ctx.get("recent", []))
                        wall_cands.append({"action": action, "score": s, "state": child.state})
                wall_cands.sort_custom(func(a, b): return float(a.score) > float(b.score))
                var kept_w := mini(int(ctx["wall_cap"]), wall_cands.size())
                for i in kept_w:
                        scored.append(wall_cands[i])
                        ctx["walls"].append(wall_cands[i]["action"])

        # --- hammer candidates (Wall Breaker): breaking a wall segment is a
        # root-only option so the minimax budget stays bounded. The AI only
        # considers the hammer when it is behind on the path race.
        if bool(state.get("hammer_enabled", false)) and int(state.hammer_left.get(player, 0)) > 0:
                var my_len0 := shortest_len_m(state, player, maps)
                if my_len0 > opp_len or opp_len <= 2:
                        var hammer_cands: Array = []
                        for t in Rules.hammerable_targets(state):
                                for seg in [0, 1]:
                                        if not Rules.is_valid_hammer(state, player, t.pos, seg).ok:
                                                continue
                                        var child: Dictionary = Rules.hammer_wall(state, player, t.pos, seg)
                                        if not child.ok:
                                                continue
                                        var cmap := passage_maps(child.state)
                                        var s := evaluate(child.state, player, cmap, style)
                                        s += rep_penalty({"type": "hammer", "pos": t.pos, "seg": seg}, ctx.get("recent", []))
                                        hammer_cands.append({"action": {"type": "hammer", "pos": t.pos, "seg": seg},
                                                "score": s, "state": child.state})
                        hammer_cands.sort_custom(func(a, b): return float(a.score) > float(b.score))
                        if not hammer_cands.is_empty():
                                scored.append(hammer_cands[0])

        scored.sort_custom(func(a, b): return float(a.score) > float(b.score))
        return scored


## Deterministic rng-driven sampling of `k` items (replaces Array.shuffle
## which uses the global rng and would break reproducible simulations).
static func _rng_sample(arr: Array, k: int, rng: RandomNumberGenerator) -> Array:
        if arr.size() <= k:
                return arr.duplicate()
        var pool := arr.duplicate()
        var out: Array = []
        for i in k:
                var idx := rng.randi() % pool.size()
                out.append(pool[idx])
                pool.remove_at(idx)
        return out


## Depth-limited minimax with alpha-beta pruning.
## `me` maximizes, the opponent minimizes; terminal states return ±WIN_SCORE.
## Children are built once per node (action + cached state + heuristic score);
## at the final ply no ordering is needed, deeper nodes order best-first.
## `pre_maps`: the caller's passage maps for this state when already built
## (pawn-move children share the parent's maps; walls never changed on the
## way in) — avoids an O(walls) rebuild at every node.
static func _search(state: Dictionary, me: int, depth: int, alpha: float, beta: float,
                ctx: Dictionary, pre_maps: Dictionary = {}) -> float:
        ctx["nodes"] = int(ctx["nodes"]) + 1
        var w := int(state.winner)
        if w != 0:
                return WIN_SCORE if w == me else LOSS_SCORE
        var maps := pre_maps
        if maps.is_empty():
                maps = passage_maps(state)
        if depth <= 0 or int(ctx["nodes"]) > int(ctx["budget"]) \
                                or (ctx.has("deadline_ms") and Time.get_ticks_msec() > int(ctx["deadline_ms"])):
                return evaluate(state, me, maps, str(ctx.get("style", "balanced")))
        var mover := int(state.turn)
        var style: String = str(ctx.get("style", "balanced"))
        var children := _inner_children(state, mover, ctx, maps)
        if children.is_empty():
                return evaluate(state, me, maps, style)

        if depth == 1:
                # Leaf pass: evaluate children directly (no ordering value).
                if mover == me:
                        var best := -INF
                        for c in children:
                                best = maxf(best, evaluate(c["state"], me, c["maps"], style))
                                alpha = maxf(alpha, best)
                                if beta <= alpha:
                                        break
                        return best if best > -INF else evaluate(state, me, maps, style)
                else:
                        var worst := INF
                        for c in children:
                                worst = minf(worst, evaluate(c["state"], me, c["maps"], style))
                                beta = minf(beta, worst)
                                if beta <= alpha:
                                        break
                        return worst if worst < INF else evaluate(state, me, maps, style)

        # Deeper plies: order best-first for the mover, then recurse.
        children.sort_custom(func(a, b):
                if mover == me:
                        return float(a.score) > float(b.score)
                return float(a.score) < float(b.score))
        if mover == me:
                var best2 := -INF
                for c in children:
                        var v := _search(c["state"], me, depth - 1, alpha, beta, ctx, c["maps"])
                        best2 = maxf(best2, v)
                        alpha = maxf(alpha, best2)
                        if beta <= alpha:
                                break
                return best2 if best2 > -INF else evaluate(state, me, maps, style)
        else:
                var worst2 := INF
                for c in children:
                        var v := _search(c["state"], me, depth - 1, alpha, beta, ctx, c["maps"])
                        worst2 = minf(worst2, v)
                        beta = minf(beta, worst2)
                        if beta <= alpha:
                                break
                return worst2 if worst2 < INF else evaluate(state, me, maps, style)


## Candidate children at inner nodes: all pawn moves + the root wall list
## (re-validated cheaply against the current position), each carrying its
## pre-applied child state and passage maps for the leaf evaluation.
## Pawn-move children reuse the PARENT's maps (walls unchanged); only wall
## children get their own maps built.
static func _inner_children(state: Dictionary, mover: int, ctx: Dictionary,
                parent_maps: Dictionary) -> Array:
        var scored: Array = []
        var style: String = str(ctx.get("style", "balanced"))
        for dest in Rules.get_legal_pawn_moves(state, mover):
                var action := {"type": "move", "dest": dest}
                var child_state := _apply_move_child(state, mover, dest)
                scored.append({
                        "action": action,
                        "state": child_state,
                        "score": evaluate(child_state, mover, parent_maps, style),
                        "maps": parent_maps,
                })
                ctx["nodes"] = int(ctx["nodes"]) + 1
        if int(state.walls_left[mover]) > 0:
                for a in ctx["walls"]:
                        if wall_conflicts(state, a["pos"], a["o"]):
                                continue
                        var child2: Dictionary = fast_apply(state, mover, a)
                        if not child2.ok:
                                continue
                        var cmap2 := passage_maps(child2.state)
                        scored.append({
                                "action": a,
                                "state": child2.state,
                                "score": evaluate(child2.state, mover, cmap2, style),
                                "maps": cmap2,
                        })
                        ctx["nodes"] = int(ctx["nodes"]) + 1
        return scored
