# Wall Tactics — integration test: full simulated games + save round-trip.
#
# Run with:
#   godot --headless --path . -s res://tests/integration_game.gd
#
# Simulates complete greedy-vs-greedy games through the real rules API
# (apply_action / turn switching / win detection) and verifies the
# SaveManager JSON round-trip. Exit code: 0 = pass, 1 = fail.
extends SceneTree

const Rules := preload("res://scripts/game/QuoridorRules.gd")
const PF := preload("res://scripts/board/Pathfinding.gd")
const SaveManagerScript := preload("res://scripts/game/SaveManager.gd")

var _passed := 0
var _failed := 0


func _check(cond: bool, label: String) -> void:
        if cond:
                _passed += 1
                print("  [PASS] %s" % label)
        else:
                _failed += 1
                print("  [FAIL] %s" % label)


func _init() -> void:
        _run_game_simulation()
        _run_save_roundtrip()
        print("\n============================================")
        print("INTEGRATION — PASSED: %d   FAILED: %d" % [_passed, _failed])
        print("============================================")
        quit(0 if _failed == 0 else 1)


## Greedy player: shorten own shortest path; occasionally drop a wall.
func _greedy_action(state: Dictionary, player: int, rng: RandomNumberGenerator) -> Dictionary:
        var moves: Array = Rules.get_legal_pawn_moves(state, player)
        var best_dest := Vector2i(-9, -9)
        var best_len := 9999
        for dest in moves:
                var sim := Rules.clone_state(state)
                var res: Dictionary = Rules.move_pawn(sim, player, dest)
                if res.ok and int(res.state.winner) == player:
                        return {"type": "move", "dest": dest}  # take the win
                var l: int = PF.shortest_path_len(res.state if res.ok else sim, player)
                if l >= 0 and l < best_len:
                        best_len = l
                        best_dest = dest
        if best_dest.x != -9 and (rng.randf() > 0.25 or int(state.walls_left[player]) <= 0):
                return {"type": "move", "dest": best_dest}
        # Try a random legal wall.
        var walls: Array = Rules.get_legal_wall_placements(state, player)
        if not walls.is_empty():
                var w: Dictionary = walls[rng.randi() % walls.size()]
                return {"type": "wall", "pos": w.pos, "o": w.o}
        return {"type": "move", "dest": best_dest}


func _run_game_simulation() -> void:
        print("\n--- full game simulation (greedy vs greedy) ---")
        var rng := RandomNumberGenerator.new()
        rng.seed = 20261208
        var state := Rules.create_game()
        var actions := 0
        var wall_count := 0
        while not Rules.is_game_over(state) and actions < 400:
                var player := int(state.turn)
                var action := _greedy_action(state, player, rng)
                var res: Dictionary = Rules.apply_action(state, player, action)
                if not res.ok:
                        _check(false, "action rejected mid-game: %s (%s)" % [str(res.error), str(action)])
                        break
                state = res.state
                actions += 1
                wall_count = state.walls.size()
                _check_silent(PF.path_exists(state, 1) and PF.path_exists(state, 2),
                                "both players always keep a path")
        _check(Rules.is_game_over(state), "game reached completion (winner declared)")
        _check(int(state.winner) in [1, 2], "winner is a valid player: %d" % int(state.winner))
        _check(wall_count <= 20, "wall count never exceeded 20")
        print("  info: game finished in %d actions, %d walls placed, winner=P%d"
                        % [actions, wall_count, int(state.winner)])
        _check(actions < 400, "game terminated well before the action cap")


var _last_path_ok := true

func _check_silent(cond: bool, label: String) -> void:
        _last_path_ok = _last_path_ok and cond
        if not cond:
                _failed += 1
                print("  [FAIL] %s" % label)
        else:
                _passed += 1


func _run_save_roundtrip() -> void:
        print("\n--- SaveManager JSON round-trip ---")
        var sm: Node = SaveManagerScript.new()
        var state := Rules.create_game()
        state = Rules.move_pawn(state, 1, Vector2i(4, 7)).state
        state = Rules.place_wall(state, 2, Vector2i(2, 3), "V").state
        var ok: bool = sm.save_game(state, {"types": {"1": 0, "2": 1}})
        _check(ok, "save_game succeeded")
        _check(sm.has_save(), "save file exists")
        var loaded: Dictionary = sm.load_game()
        _check(not loaded.is_empty(), "load_game returned a state")
        _check(loaded.pawns[1] == Vector2i(4, 7), "P1 position survived round-trip")
        _check(loaded.walls.size() == 1 and loaded.walls[0].pos == Vector2i(2, 3)
                        and loaded.walls[0].o == "V", "wall data survived round-trip")
        _check(int(loaded.turn) == int(state.turn) and int(loaded.winner) == 0, "turn/winner survived")
        _check(int(loaded.walls_left[1]) == 10 and int(loaded.walls_left[2]) == 9, "wall counts survived")
        sm.clear_save()
        _check(not sm.has_save(), "clear_save removed the file")
        sm.free()
