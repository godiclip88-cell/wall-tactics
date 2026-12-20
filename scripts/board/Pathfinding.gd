# Pathfinding — BFS traversal over the Quoridor wall model.
# Self-contained: knows nothing about UI or GameManager.
# Coordinate convention: Vector2i(x = column, y = row); row 0 = TOP of the board.
#
# v0.5.0 additions:
#   - wall gaps: a wall may have ONE destroyed segment ("broken": 0|1) or both
#     ("broken": 2). A destroyed segment no longer blocks its passage, so pawns
#     can walk straight through the gap.
#   - goal specs: a state may carry "goal" = {"rows": {1: y, 2: y}} (classic /
#     row goals) or {"cells": {1: [Vector2i, ..], 2: [..]}} (corner / center
#     modes). Without a spec the classic rows {1: 0, 2: 8} are assumed, so every
#     legacy state keeps working unchanged.
class_name Pathfinding
extends RefCounted

const SIZE := 9

const DIRS := [
        Vector2i(0, -1),  # up
        Vector2i(0, 1),   # down
        Vector2i(-1, 0),  # left
        Vector2i(1, 0),   # right
]

# Goal rows: player 1 starts at bottom (y=8) and wants the top row (y=0).
const GOAL_ROW := {1: 0, 2: 8}

const CLASSIC_GOAL := {"rows": {1: 0, 2: 8}}


static func goal_row(player: int) -> int:
        return GOAL_ROW[player]


## Y coordinate of the player's goal for progress heuristics. For cell-based
## goals this is the Y of the first target cell (good enough for AI scoring).
static func goal_y(state: Dictionary, player: int) -> int:
        var goal: Dictionary = state.get("goal", CLASSIC_GOAL)
        if goal.has("cells"):
                var cells: Array = goal["cells"].get(player, [])
                if not cells.is_empty():
                        return Vector2i(cells[0]).y
                return GOAL_ROW[player]
        return int(goal.get("rows", GOAL_ROW).get(player, GOAL_ROW[player]))


## Has the pawn cell reached the player's goal (row spec or exact cell spec)?
static func goal_reached(state: Dictionary, player: int, cell: Vector2i) -> bool:
        var goal: Dictionary = state.get("goal", CLASSIC_GOAL)
        if goal.has("cells"):
                var targets: Array = goal["cells"].get(player, [])
                for t in targets:
                        if Vector2i(t) == cell:
                                return true
                return false
        return cell.y == int(goal.get("rows", GOAL_ROW).get(player, GOAL_ROW[player]))


static func in_board(cell: Vector2i) -> bool:
        return cell.x >= 0 and cell.x < SIZE and cell.y >= 0 and cell.y < SIZE


## Segment index of a wall that blocks a given passage, or -1 when the wall
## does not cover that passage at all.
##   H wall anchored at (wx, wy) covers vertical passages at columns wx / wx+1
##   on the line between rows wy / wy+1  -> seg = col_x - wx (0 or 1).
##   V wall anchored at (wx, wy) covers horizontal passages at rows wy / wy+1
##   on the line between columns wx / wx+1 -> seg = row_y - wy (0 or 1).
static func _wall_segment_for(w: Dictionary, line: int, cross: int, horizontal_wall: bool) -> int:
        var pos: Vector2i = w.pos
        if horizontal_wall:
                if w.o != "H" or pos.y != line:
                        return -1
                if pos.x == cross or pos.x == cross - 1:
                        return cross - pos.x
                return -1
        if w.o != "V" or pos.x != line:
                return -1
        if pos.y == cross or pos.y == cross - 1:
                return cross - pos.y
        return -1


## Is a wall segment destroyed? ("broken": -1 none, 0/1 one segment, 2 both)
static func _seg_destroyed(w: Dictionary, seg: int) -> bool:
        if seg < 0:
                return false
        var broken := int(w.get("broken", -1))
        return broken == seg or broken == 2


## Is the vertical passage between rows (line_y) and (line_y + 1) at column col_x
## blocked? A horizontal wall anchored at (wx, wy) blocks the two vertical
## passages at columns wx and wx + 1 on line wy — unless that exact segment
## was destroyed by a hammer.
static func passage_v_blocked(state: Dictionary, line_y: int, col_x: int) -> bool:
        for w in state.walls:
                var seg := _wall_segment_for(w, line_y, col_x, true)
                if seg >= 0 and not _seg_destroyed(w, seg):
                        return true
        return false


## Is the horizontal passage between columns (line_x) and (line_x + 1) at row row_y
## blocked? A vertical wall anchored at (wx, wy) blocks the two horizontal
## passages at rows wy and wy + 1 on line wx — unless destroyed.
static func passage_h_blocked(state: Dictionary, line_x: int, row_y: int) -> bool:
        for w in state.walls:
                var seg := _wall_segment_for(w, line_x, row_y, false)
                if seg >= 0 and not _seg_destroyed(w, seg):
                        return true
        return false


## Can a pawn move one step from `from` in direction `dir`?
## Returns true when a wall (or the board edge) blocks that step.
static func edge_blocked(state: Dictionary, from: Vector2i, dir: Vector2i) -> bool:
        var x: int = from.x
        var y: int = from.y
        if dir == Vector2i(0, -1):
                return y == 0 or passage_v_blocked(state, y - 1, x)
        elif dir == Vector2i(0, 1):
                return y == SIZE - 1 or passage_v_blocked(state, y, x)
        elif dir == Vector2i(-1, 0):
                return x == 0 or passage_h_blocked(state, x - 1, y)
        elif dir == Vector2i(1, 0):
                return x == SIZE - 1 or passage_h_blocked(state, x, y)
        return true


## BFS: shortest number of steps for `player` to reach their goal.
## Supports row goals (classic) and exact-cell goals (corner / center modes).
## Returns -1 when no path exists. Other pawns do not block BFS.
static func shortest_path_len(state: Dictionary, player: int) -> int:
        var start: Vector2i = state.pawns[player]
        if goal_reached(state, player, start):
                return 0
        var visited := {start: true}
        var dist := {start: 0}
        var queue: Array = [start]
        while queue.size() > 0:
                var cur: Vector2i = queue.pop_front()
                for d in DIRS:
                        var nxt: Vector2i = cur + d
                        if not in_board(nxt):
                                continue
                        if visited.has(nxt):
                                continue
                        if edge_blocked(state, cur, d):
                                continue
                        visited[nxt] = true
                        dist[nxt] = dist[cur] + 1
                        if goal_reached(state, player, nxt):
                                return dist[nxt]
                        queue.append(nxt)
        return -1


static func path_exists(state: Dictionary, player: int) -> bool:
        return shortest_path_len(state, player) >= 0
