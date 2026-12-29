# Wall Tactics — rules test suite (headless).
#
# Run with:
#   godot --headless --path . -s res://tests/run_tests.gd
#
# Covers the 11 required Quoridor scenarios + extras (turn logic,
# apply_action, clone isolation, legal enumerations).
# Exit code: 0 = all passed, 1 = failures.
extends SceneTree

const Rules := preload("res://scripts/game/QuoridorRules.gd")
const PF := preload("res://scripts/board/Pathfinding.gd")

var _passed := 0
var _failed := 0


func _init() -> void:
        _run("01 initial state", _test_initial_state)
        _run("02 normal moves & bounds", _test_normal_moves)
        _test_occupied_and_diagonal_wrap()
        _run("04 straight jump", _test_straight_jump)
        _run("05 diagonal jump (wall & edge behind)", _test_diagonal_jump)
        _run("06 horizontal wall", _test_horizontal_wall)
        _run("07 vertical wall", _test_vertical_wall)
        _run("08 wall overlap & crossing", _test_wall_overlap)
        _run("09 wall out of board", _test_wall_out_of_board)
        _run("10 wall blocking all paths", _test_wall_blocks_all_paths)
        _run("11 walls exhausted", _test_walls_exhausted)
        _run("12 win detection", _test_win_detection)
        _run("13 turn enforcement", _test_turn_enforcement)
        _run("14 legal enumerations", _test_legal_enumerations)
        _run("15 clone isolation", _test_clone_isolation)
        _run("16 apply_action dispatch", _test_apply_action)
        _run("17 hammer opens one segment", _test_hammer_one_segment)
        _run("18 hammer rejects system walls", _test_hammer_system)
        _run("19 hammer keeps the other segment", _test_hammer_other_segment)
        _run("20 pawn passes through the gap", _test_gap_passage)
        _run("21 rebuild by either player", _test_rebuild)
        _run("22 hammer consumed once + cancel", _test_hammer_once_and_cancel)
        _run("23 corner mode", _test_corner_mode)
        _run("24 center mode", _test_center_mode)
        _run("25 preplaced walls + seed", _test_preplaced_seed)
        _run("26 wall metadata survives clone/save", _test_wall_metadata_roundtrip)
        _run("27 customization save/restore (cosmetics only)", _test_customization)
        _run("28 feature ticks combine with every board mode", _test_feature_combination)

        print("\n============================================")
        print("PASSED: %d   FAILED: %d" % [_passed, _failed])
        print("============================================")
        quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------- helpers

func _run(name: String, fn: Callable) -> void:
        print("\n--- %s ---" % name)
        fn.call()


func _check(cond: bool, label: String) -> void:
        if cond:
                _passed += 1
                print("  [PASS] %s" % label)
        else:
                _failed += 1
                print("  [FAIL] %s" % label)


func _fresh() -> Dictionary:
        return Rules.create_game()


func _place_ok(state: Dictionary, player: int, x: int, y: int, o: String) -> Dictionary:
        var res: Dictionary = Rules.place_wall(state, player, Vector2i(x, y), o)
        _check(res.ok, "wall %s(%d,%d) placed by P%d" % [o, x, y, player])
        return res


# ------------------------------------------------------------------ tests

func _test_initial_state() -> void:
        var s := _fresh()
        _check(s.pawns[1] == Vector2i(4, 8), "P1 starts at bottom-center (4,8)")
        _check(s.pawns[2] == Vector2i(4, 0), "P2 starts at top-center (4,0)")
        _check(int(s.walls_left[1]) == 10 and int(s.walls_left[2]) == 10, "both players have 10 walls")
        _check(int(s.turn) == 1, "player 1 starts")
        _check(int(s.winner) == 0, "no winner yet")
        _check(s.walls.is_empty(), "no walls on board")


func _test_normal_moves() -> void:
        var s := _fresh()
        # P1 (4,8): up OK, down out of board.
        var up: Dictionary = Rules.move_pawn(s, 1, Vector2i(4, 7))
        _check(up.ok, "P1 moves up")
        _check(up.state.pawns[1] == Vector2i(4, 7), "P1 now at (4,7)")
        _check(int(up.state.turn) == 2, "turn switched to P2 after move")
        _check(Rules.move_pawn(s, 1, Vector2i(4, 9)).error == Rules.E_OUT_OF_BOARD, "moving off bottom edge rejected")

        # P2 (4,0): up is out of board, left/right OK (use up.state where turn = 2).
        _check(Rules.move_pawn(up.state, 2, Vector2i(4, -1)).error == Rules.E_OUT_OF_BOARD, "P2 moving off top edge rejected")
        var left: Dictionary = Rules.move_pawn(up.state, 2, Vector2i(3, 0))
        _check(left.ok, "P2 moves left")
        var back_state: Dictionary = left.state
        back_state.turn = 2
        var right: Dictionary = Rules.move_pawn(back_state, 2, Vector2i(4, 0))
        _check(right.ok, "P2 moves right back")

        # Sideways at bottom row works too (P1 from fresh state).
        var s2 := _fresh()
        var m: Dictionary = Rules.move_pawn(s2, 1, Vector2i(3, 8))
        _check(m.ok, "P1 moves left along bottom row")


func _test_occupied_and_diagonal_wrap() -> void:
        var s := _fresh()
        s.pawns[1] = Vector2i(4, 4)
        s.pawns[2] = Vector2i(4, 5)
        s.turn = 1
        _check(Rules.is_valid_move(s, 1, Vector2i(4, 5)).error == Rules.E_CELL_OCCUPIED,
                        "moving onto opponent's cell rejected (CELL_OCCUPIED)")
        _check(Rules.is_valid_move(s, 1, Vector2i(3, 5)).error == Rules.E_DIAGONAL_NOT_ALLOWED,
                        "plain diagonal move rejected (DIAGONAL_NOT_ALLOWED)")
        # With a straight jump available, a diagonal sidestep must NOT be legal.
        var wall_res := _place_ok(s, 1, 4, 4, "H")  # not adjacent to path P1 uses; turn -> 2
        s.turn = 1
        var legal: Array = Rules.get_legal_pawn_moves(s, 1)
        _check(Vector2i(4, 6) in legal, "straight jump over opponent available")
        _check(not (Vector2i(3, 5) in legal), "diagonal rejected while straight jump is open")
        _check(not (Vector2i(5, 5) in legal), "other diagonal rejected while straight jump is open")


func _test_straight_jump() -> void:
        var s := _fresh()
        s.pawns[1] = Vector2i(4, 4)
        s.pawns[2] = Vector2i(4, 5)
        s.turn = 1
        var res: Dictionary = Rules.move_pawn(s, 1, Vector2i(4, 6))
        _check(res.ok, "straight jump over opponent allowed")
        _check(res.state.pawns[1] == Vector2i(4, 6), "pawn landed behind opponent")


func _test_diagonal_jump() -> void:
        # Behind blocked by a WALL -> both diagonals open (side edges free).
        var s := _fresh()
        s.pawns[1] = Vector2i(4, 4)
        s.pawns[2] = Vector2i(4, 5)
        s.turn = 1
        var w1 := _place_ok(s, 1, 4, 5, "H")  # H(x=4,y=5) blocks the passage right below P2
        var s1: Dictionary = w1.state
        s1.turn = 1
        var legal: Array = Rules.get_legal_pawn_moves(s1, 1)
        _check(not (Vector2i(4, 6) in legal), "straight jump NOT available (wall behind opponent)")
        _check(Vector2i(3, 5) in legal, "left diagonal sidestep available")
        _check(Vector2i(5, 5) in legal, "right diagonal sidestep available")

        # Side wall closes one diagonal only.
        var s2 := _fresh()
        s2.pawns[1] = Vector2i(4, 4)
        s2.pawns[2] = Vector2i(4, 5)
        var w1b := _place_ok(s2, 1, 4, 5, "H")  # behind blocked
        var s2b: Dictionary = w1b.state
        s2b.turn = 2
        var w2 := _place_ok(s2b, 2, 4, 4, "V")  # V(x=4,y=4) blocks right edge of P2's cell
        var s2c: Dictionary = w2.state
        s2c.turn = 1
        var legal2: Array = Rules.get_legal_pawn_moves(s2c, 1)
        _check(Vector2i(3, 5) in legal2, "open-side diagonal still available")
        _check(not (Vector2i(5, 5) in legal2), "wall-side diagonal blocked")

        # Behind blocked by the BOARD EDGE -> diagonals.
        var s3 := _fresh()
        s3.pawns[1] = Vector2i(4, 7)
        s3.pawns[2] = Vector2i(4, 8)
        s3.turn = 1
        var legal3: Array = Rules.get_legal_pawn_moves(s3, 1)
        _check(not (Vector2i(4, 9) in legal3), "no straight jump off the board")
        _check(Vector2i(3, 8) in legal3 and Vector2i(5, 8) in legal3, "edge-backed diagonals available")


func _test_horizontal_wall() -> void:
        var s := _fresh()
        var res := _place_ok(s, 1, 3, 4, "H")  # H(x=3,y=4) blocks v(4,4) & v(4,3)... blocks vertical passages at cols 3,4
        _check(int(res.state.walls_left[1]) == 9, "walls_left decremented")
        _check(int(res.state.turn) == 2, "turn switched after wall")
        _check(res.state.walls.size() == 1, "wall stored")

        # P1 pawn at (4,4): moving DOWN (crossing line y=4 at col 4) is now blocked.
        var s2 := _fresh()
        s2.pawns[1] = Vector2i(4, 4)
        s2.turn = 1
        var hw := _place_ok(s2, 1, 3, 4, "H")
        s2 = hw.state
        s2.turn = 1
        _check(Rules.is_valid_move(s2, 1, Vector2i(4, 5)).error == Rules.E_WALL_BLOCKED,
                        "moving down through horizontal wall rejected")
        _check(Rules.is_valid_move(s2, 1, Vector2i(4, 3)).ok, "moving up still allowed")
        _check(not (Vector2i(4, 5) in Rules.get_legal_pawn_moves(s2, 1)), "blocked cell not in legal moves")


func _test_vertical_wall() -> void:
        var s := _fresh()
        var res := _place_ok(s, 1, 4, 4, "V")  # blocks horizontal passages at rows 4,5 on line x=4
        _check(res.ok, "vertical wall placed")

        var s2 := _fresh()
        s2.pawns[1] = Vector2i(4, 4)
        var vw := _place_ok(s2, 1, 4, 4, "V")
        s2 = vw.state
        s2.turn = 1
        _check(Rules.is_valid_move(s2, 1, Vector2i(5, 4)).error == Rules.E_WALL_BLOCKED,
                        "moving right through vertical wall rejected")
        _check(Rules.is_valid_move(s2, 1, Vector2i(3, 4)).ok, "moving left still allowed")


func _test_wall_overlap() -> void:
        var s := _fresh()
        var w1 := _place_ok(s, 1, 3, 3, "H")
        var s2: Dictionary = w1.state
        s2.turn = 2
        _check(Rules.place_wall(s2, 2, Vector2i(3, 3), "H").error == Rules.E_WALL_OVERLAP,
                        "same anchor same orientation rejected")
        _check(Rules.place_wall(s2, 2, Vector2i(3, 3), "V").error == Rules.E_WALL_OVERLAP,
                        "perpendicular wall on same anchor (crossing) rejected")
        _check(Rules.place_wall(s2, 2, Vector2i(4, 3), "H").error == Rules.E_WALL_OVERLAP,
                        "adjacent horizontal wall sharing a segment rejected")
        _check(Rules.place_wall(s2, 2, Vector2i(2, 3), "H").error == Rules.E_WALL_OVERLAP,
                        "adjacent horizontal wall (other side) rejected")
        var w2 := _place_ok(s2, 2, 5, 3, "H")  # touches at a point -> legal
        _check(w2.ok, "end-to-end touching wall allowed")
        _check(Rules.place_wall(w2.state, 1, Vector2i(3, 4), "V").ok, "T-junction with vertical wall allowed")


func _test_wall_out_of_board() -> void:
        var s := _fresh()
        _check(Rules.place_wall(s, 1, Vector2i(8, 0), "H").error == Rules.E_OUT_OF_BOARD, "anchor x=8 rejected")
        _check(Rules.place_wall(s, 1, Vector2i(0, 8), "V").error == Rules.E_OUT_OF_BOARD, "anchor y=8 rejected")
        _check(Rules.place_wall(s, 1, Vector2i(-1, 0), "H").error == Rules.E_OUT_OF_BOARD, "anchor x=-1 rejected")
        _check(Rules.place_wall(s, 1, Vector2i(0, -1), "V").error == Rules.E_OUT_OF_BOARD, "anchor y=-1 rejected")
        _check(Rules.place_wall(s, 1, Vector2i(7, 7), "H").ok, "anchor (7,7) is the valid maximum")


func _test_wall_blocks_all_paths() -> void:
        # Cage P2 sitting at (4,4): H(3,3)+H(4,4)+V(3,4) leaves only the right edge;
        # the 4th wall must be rejected.
        var s := _fresh()
        s.pawns[2] = Vector2i(4, 4)
        var a := _place_ok(s, 1, 3, 3, "H")
        var b := _place_ok(a.state, 2, 4, 4, "H")
        var c := _place_ok(b.state, 1, 3, 4, "V")
        var s3: Dictionary = c.state
        s3.turn = 2
        _check(PF.path_exists(s3, 2), "P2 still has one exit before the final wall")
        var bad: Dictionary = Rules.place_wall(s3, 2, Vector2i(4, 3), "V")
        _check(bad.error == Rules.E_WALL_BLOCKS_ALL_PATHS, "final cage wall rejected (WALL_BLOCKS_ALL_PATHS)")
        _check(int(s3.turn) == 2, "rejected wall did NOT switch the turn")
        _check(int(s3.walls_left[2]) == 9, "rejected wall did NOT consume a wall")

        # Prove the cage is real by forcing the wall into a simulation.
        var sim := Rules.clone_state(s3)
        sim.walls.append({"pos": Vector2i(4, 3), "o": "V"})
        _check(not PF.path_exists(sim, 2), "P2 fully caged in forced simulation")
        _check(PF.path_exists(sim, 1), "P1 still has a path in the same simulation")


func _test_walls_exhausted() -> void:
        var s := _fresh()
        s.walls_left[1] = 0
        s.turn = 1
        var res: Dictionary = Rules.place_wall(s, 1, Vector2i(0, 0), "H")
        _check(res.error == Rules.E_NO_WALLS_LEFT, "placing with 0 walls rejected (NO_WALLS_LEFT)")
        _check(int(s.turn) == 1, "turn unchanged after rejection")
        _check(s.walls.is_empty(), "no wall added after rejection")


func _test_win_detection() -> void:
        var s := _fresh()
        s.pawns[1] = Vector2i(4, 1)  # one step from the top goal
        s.pawns[2] = Vector2i(0, 0)  # clear the goal cell
        s.turn = 1
        var res: Dictionary = Rules.move_pawn(s, 1, Vector2i(4, 0))
        _check(res.ok, "P1 reaches the top row")
        _check(int(res.state.winner) == 1, "winner is player 1")
        _check(Rules.is_game_over(res.state), "game over reported")
        _check(Rules.get_winner(res.state) == 1, "get_winner returns 1")
        _check(Rules.move_pawn(res.state, 2, Vector2i(4, 1)).error == Rules.E_GAME_OVER,
                        "actions after game over rejected (GAME_OVER)")

        var s2 := _fresh()
        s2.pawns[2] = Vector2i(4, 7)  # one step from the bottom goal
        s2.pawns[1] = Vector2i(0, 8)  # clear the goal cell
        s2.turn = 2
        var res2: Dictionary = Rules.move_pawn(s2, 2, Vector2i(4, 8))
        _check(res2.ok and int(res2.state.winner) == 2, "P2 wins by reaching the bottom row")


func _test_turn_enforcement() -> void:
        var s := _fresh()
        _check(Rules.move_pawn(s, 2, Vector2i(4, 1)).error == Rules.E_NOT_YOUR_TURN,
                        "move by wrong player rejected (NOT_YOUR_TURN)")
        _check(Rules.place_wall(s, 2, Vector2i(0, 0), "H").error == Rules.E_NOT_YOUR_TURN,
                        "wall by wrong player rejected (NOT_YOUR_TURN)")
        var m: Dictionary = Rules.move_pawn(s, 1, Vector2i(4, 7))
        _check(int(m.state.turn) == 2, "turn is now P2")
        var w: Dictionary = Rules.place_wall(m.state, 2, Vector2i(0, 0), "H")
        _check(w.ok, "P2 places a wall on their turn")
        _check(int(w.state.turn) == 1, "turn back to P1")
        _check(Rules.move_pawn(m.state, 1, Vector2i(4, 6)).error == Rules.E_NOT_YOUR_TURN,
                        "P1 cannot move while it is P2's turn (stale state)")


func _test_legal_enumerations() -> void:
        var s := _fresh()
        var moves: Array = Rules.get_legal_pawn_moves(s, 1)
        _check(moves.size() == 3, "3 legal moves from the start corner")
        _check(Vector2i(4, 7) in moves and Vector2i(3, 8) in moves and Vector2i(5, 8) in moves,
                        "legal moves are up/left/right")
        var walls: Array = Rules.get_legal_wall_placements(s, 1)
        _check(walls.size() == 128, "all 128 wall slots are legal on an empty board (8x8x2)")
        var w2 := Rules.place_wall(s, 1, Vector2i(0, 0), "H")
        _check(Rules.get_legal_wall_placements(w2.state, 1).size() == 125,
                        "one H wall removes 3 slots: itself + adjacent H + crossing V")

        # Path lengths are sane on an open board.
        _check(PF.shortest_path_len(s, 1) == 8, "P1 shortest path = 8 steps on empty board")
        _check(PF.shortest_path_len(s, 2) == 8, "P2 shortest path = 8 steps on empty board")


func _test_clone_isolation() -> void:
        var s := _fresh()
        var c := Rules.clone_state(s)
        c.pawns[1] = Vector2i(0, 0)
        c.walls.append({"pos": Vector2i(0, 0), "o": "H"})
        c.walls_left[1] = 5
        c.turn = 2
        c.winner = 1
        _check(s.pawns[1] == Vector2i(4, 8), "original pawns untouched")
        _check(s.walls.is_empty(), "original walls untouched")
        _check(int(s.walls_left[1]) == 10, "original walls_left untouched")
        _check(int(s.turn) == 1 and int(s.winner) == 0, "original turn/winner untouched")


func _test_apply_action() -> void:
        var s := _fresh()
        var r1: Dictionary = Rules.apply_action(s, 1, {"type": "move", "dest": Vector2i(4, 7)})
        _check(r1.ok, "apply_action(move) works")
        var r2: Dictionary = Rules.apply_action(r1.state, 2, {"type": "wall", "pos": Vector2i(1, 1), "o": "V"})
        _check(r2.ok, "apply_action(wall) works")
        _check(r2.state.walls.size() == 1, "wall recorded via apply_action")
        var r3: Dictionary = Rules.apply_action(r2.state, 1, {"type": "teleport"})
        _check(r3.error == Rules.E_INVALID_ACTION, "unknown action type rejected")
        _check(Rules.apply_action(r2.state, 1, {"type": "move", "dest": Vector2i(4, 6)}).ok,
                        "P1 moves again after the cycle")


# -------------------------------------------------- v0.5.0: hammer / modes

func _hammer_fixture() -> Dictionary:
    # P1 wall H(3,4) then P2 has the turn with a hammer.
    var s := _fresh()
    var w := _place_ok(s, 1, 3, 4, "H")
    var st: Dictionary = w.state
    st.hammer_enabled = true
    st.hammer_left = {1: 1, 2: 1}
    st.turn = 2
    return st


func _test_hammer_one_segment() -> void:
    var s := _hammer_fixture()
    # H(3,4) blocks vertical passages at cols 3 and 4 on line y=4.
    var res: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    _check(res.ok, "hammer breaks segment 0 of the wall")
    var w: Dictionary = res.state.walls[0]
    _check(int(w["broken"]) == 0, "wall recorded with broken=0")
    _check(not PF.passage_v_blocked(res.state, 4, 3), "column 3 passage is OPEN after the break")
    _check(PF.passage_v_blocked(res.state, 4, 4), "column 4 passage still blocked (other segment)")
    _check(int(res.state.hammer_left[2]) == 0, "hammer consumed")
    _check(int(res.state.turn) == 1, "turn passed after the hammer")
    _check(int(res.state.walls_left[2]) == 10, "hammer did NOT consume a wall")

    # Invalid targets on the same fixture.
    _check(Rules.is_valid_hammer(s, 2, Vector2i(6, 6), 0).error == Rules.E_NO_WALL_TARGET,
            "hammer on empty anchor rejected (NO_WALL_TARGET)")
    var sys: Dictionary = s.duplicate(true)
    sys.walls.append({"pos": Vector2i(6, 6), "o": "V", "by": 0, "broken": -1})
    _check(Rules.is_valid_hammer(sys, 2, Vector2i(6, 6), 0).error == Rules.E_WALL_SYSTEM,
            "hammer on SYSTEM wall rejected (WALL_SYSTEM)")
    var no_hammer: Dictionary = s.duplicate(true)
    no_hammer.hammer_left = {1: 0, 2: 0}
    _check(Rules.is_valid_hammer(no_hammer, 2, Vector2i(3, 4), 0).error == Rules.E_NO_HAMMER,
            "hammer with 0 left rejected (NO_HAMMER)")
    var disabled: Dictionary = s.duplicate(true)
    disabled.hammer_enabled = false
    _check(Rules.is_valid_hammer(disabled, 2, Vector2i(3, 4), 0).error == Rules.E_HAMMER_DISABLED,
            "hammer disabled without Wall Breaker (HAMMER_DISABLED)")


func _test_hammer_system() -> void:
    var s := _hammer_fixture()
    s.walls.append({"pos": Vector2i(5, 5), "o": "H", "by": 0, "broken": -1})
    _check(Rules.hammer_wall(s, 2, Vector2i(5, 5), 0).error == Rules.E_WALL_SYSTEM,
            "black system wall can NEVER be destroyed")
    # Rejection does not consume the hammer or change the turn.
    _check(int(s.hammer_left[2]) == 1, "failed hammer left the hammer intact")
    _check(int(s.turn) == 2, "failed hammer did not pass the turn")


func _test_hammer_other_segment() -> void:
    var s := _hammer_fixture()
    var r1: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    _check(r1.ok, "first break ok")
    # Second player (P1) hammers the remaining segment -> both open.
    r1.state.hammer_left[1] = 1
    r1.state.turn = 1
    var r2: Dictionary = Rules.hammer_wall(r1.state, 1, Vector2i(3, 4), 1)
    _check(r2.ok, "remaining segment broken by the other player")
    _check(int(r2.state.walls[0]["broken"]) == 2, "wall recorded with broken=2 (both)")
    _check(not PF.passage_v_blocked(r2.state, 4, 3) and not PF.passage_v_blocked(r2.state, 4, 4),
            "both passages open — wall fully gone in practice")
    _check(r2.state.walls.size() == 1, "the two-segment wall is NOT removed from the list")


func _test_gap_passage() -> void:
    var s := _hammer_fixture()
    s.pawns[2] = Vector2i(3, 4)   # just above the H(3,4) wall
    s.pawns[1] = Vector2i(0, 0)
    s.turn = 2
    _check(Rules.is_valid_move(s, 2, Vector2i(3, 5)).error == Rules.E_WALL_BLOCKED,
            "before the hammer the wall blocks P2 (crossing col 3, line 4)")
    var res: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    _check(res.ok, "hammer breaks segment 0 (column 3)")
    var st: Dictionary = res.state
    st.turn = 2
    _check(PF.edge_blocked(st, Vector2i(3, 4), Vector2i(0, 1)) == false,
            "after the break the pawn can step through the gap")
    var mv: Dictionary = Rules.move_pawn(st, 2, Vector2i(3, 5))
    _check(mv.ok, "pawn physically crosses the gap")
    _check(PF.path_exists(res.state, 1) and PF.path_exists(res.state, 2),
            "destruction never blocks anyone (both paths still open)")


func _test_rebuild() -> void:
    var s := _hammer_fixture()
    var broken: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    var st: Dictionary = broken.state
    st.turn = 1
    # Same anchor, same orientation: repair placement is legal.
    var repair: Dictionary = Rules.place_wall(st, 1, Vector2i(3, 4), "H")
    _check(repair.ok, "P1 rebuilds the gap with a normal wall placement")
    # P1 had already spent 1 wall (the one that was broken) -> 10-1-1 = 8.
    _check(int(repair.state.walls_left[1]) == 8, "rebuild consumes one wall")
    _check(PF.passage_v_blocked(repair.state, 4, 3), "gap sealed again")
    _check(int(repair.state.walls[0]["by"]) == 1, "rebuilt wall now owned by P1 (new color)")
    _check(int(repair.state.walls[0]["broken"]) == -1, "rebuilt wall fully intact")

    # An intact wall can NOT be "taken over" — standard overlap rule.
    var st2: Dictionary = repair.state
    st2.turn = 2
    _check(Rules.place_wall(st2, 2, Vector2i(3, 4), "H").error == Rules.E_WALL_OVERLAP,
            "intact wall cannot be taken over (WALL_OVERLAP)")

    # The VICTIM of a hammer can rebuild their own broken wall: P2's V(5,5)
    # gets broken by P1, then P2 seals the gap again.
    var s5 := _fresh()
    s5.turn = 2                              # P2 owns the first wall here
    var w2 := _place_ok(s5, 2, 5, 5, "V")   # turn -> 1
    var st5: Dictionary = w2.state
    st5.hammer_enabled = true
    st5.hammer_left = {1: 1, 2: 1}
    st5.turn = 1
    var br: Dictionary = Rules.hammer_wall(st5, 1, Vector2i(5, 5), 0)
    _check(br.ok, "P1 breaks a segment of P2's wall")
    _check(not PF.passage_h_blocked(br.state, 5, 5), "row-5 passage opened by the break")
    var rep: Dictionary = Rules.place_wall(br.state, 2, Vector2i(5, 5), "V")
    _check(rep.ok, "P2 (the victim) rebuilds the same spot")
    _check(int(rep.state.walls[0]["by"]) == 2, "rebuild restores P2 ownership")
    # P2 spent 1 wall placing V(5,5) + 1 wall rebuilding -> 10-2 = 8.
    _check(int(rep.state.walls_left[2]) == 8, "rebuild cost P2 one wall")
    _check(PF.passage_h_blocked(rep.state, 5, 5), "gap sealed (passage blocked again)")

    # Adjacent anchor covering only the gap is also a valid rebuild.
    var s2 := _hammer_fixture()
    var b2: Dictionary = Rules.hammer_wall(s2, 2, Vector2i(3, 4), 0)
    var st3: Dictionary = b2.state
    st3.turn = 1
    var shifted: Dictionary = Rules.place_wall(st3, 1, Vector2i(2, 4), "H")
    _check(shifted.ok, "adjacent anchor covering only the gap is legal")
    _check(shifted.state.walls.size() == 2, "both wall entries kept (old intact seg + new wall)")

    # Overlapping the INTACT segment of the broken wall stays illegal.
    var s3 := _hammer_fixture()
    var b3: Dictionary = Rules.hammer_wall(s3, 2, Vector2i(3, 4), 0)
    var st4: Dictionary = b3.state
    st4.turn = 1
    _check(Rules.place_wall(st4, 1, Vector2i(4, 4), "H").error == Rules.E_WALL_OVERLAP,
            "overlapping the remaining segment is still rejected")


func _test_hammer_once_and_cancel() -> void:
    var s := _hammer_fixture()
    var first: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    _check(first.ok, "first hammer ok")
    var st: Dictionary = first.state
    st.turn = 2
    _check(Rules.hammer_wall(st, 2, Vector2i(3, 4), 1).error == Rules.E_NO_HAMMER,
            "second hammer rejected — ONE hammer per match")
    # Cancel semantics: validation is pure, so an abandoned attempt mutates
    # nothing (the UI only ever applies hammer_wall after a successful tap).
    var probe := Rules.is_valid_hammer(s, 2, Vector2i(3, 4), 0)
    _check(bool(probe.ok), "validation does not mutate the state")
    _check(int(s.hammer_left[2]) == 1 and int(s.turn) == 2,
            "state unchanged after a cancelled hammer attempt")


func _test_corner_mode() -> void:
    var s: Dictionary = Rules.create_game({"board_mode": "corner"})
    _check(s.pawns[1] == Vector2i(0, 8), "corner: P1 starts bottom-left")
    _check(s.pawns[2] == Vector2i(8, 0), "corner: P2 starts top-right")
    _check(PF.goal_reached(s, 1, Vector2i(8, 0)), "corner: P1 goal = top-right corner")
    _check(not PF.goal_reached(s, 1, Vector2i(4, 0)), "corner: top row alone is NOT the goal")
    _check(PF.shortest_path_len(s, 1) == 16, "corner: empty-board diagonal path = 16 steps")
    # Win by reaching the exact corner cell.
    var s2: Dictionary = Rules.create_game({"board_mode": "corner"})
    s2.pawns[2] = Vector2i(4, 0)   # clear the corner cell
    s2.pawns[1] = Vector2i(8, 1)
    s2.turn = 1
    var mv: Dictionary = Rules.move_pawn(s2, 1, Vector2i(8, 0))
    _check(mv.ok and int(mv.state.winner) == 1, "corner: P1 wins at the corner cell")
    var s3: Dictionary = Rules.create_game({"board_mode": "corner"})
    s3.pawns[1] = Vector2i(4, 0)
    s3.turn = 1
    var mv2: Dictionary = Rules.move_pawn(s3, 1, Vector2i(5, 0))
    _check(mv2.ok and int(mv2.state.winner) == 0,
            "corner: ordinary top-row cells do NOT win")


func _test_center_mode() -> void:
    var s: Dictionary = Rules.create_game({"board_mode": "center"})
    _check(s.pawns[1] == Vector2i(0, 4), "center: P1 starts on the left edge")
    _check(s.pawns[2] == Vector2i(8, 4), "center: P2 starts on the right edge")
    _check(PF.goal_reached(s, 1, Vector2i(4, 4)) and PF.goal_reached(s, 2, Vector2i(4, 4)),
            "center: both goals = the center cell")
    _check(PF.shortest_path_len(s, 1) == 4, "center: 4 steps to the middle on an empty board")
    var s2: Dictionary = Rules.create_game({"board_mode": "center"})
    s2.pawns[1] = Vector2i(3, 4)
    s2.turn = 1
    var mv: Dictionary = Rules.move_pawn(s2, 1, Vector2i(4, 4))
    _check(mv.ok and int(mv.state.winner) == 1, "center: first pawn into the middle wins")


func _test_preplaced_seed() -> void:
    var a: Dictionary = Rules.create_game({"board_mode": "classic", "preplaced": true, "seed": 42})
    var b: Dictionary = Rules.create_game({"board_mode": "classic", "preplaced": true, "seed": 42})
    _check(not a.walls.is_empty(), "preplaced: layout generated")
    _check(a.walls.size() == b.walls.size(), "seed 42 twice -> same wall count")
    var same: bool = true
    for i in a.walls.size():
        if Vector2i(a.walls[i]["pos"]) != Vector2i(b.walls[i]["pos"]) or str(a.walls[i]["o"]) != str(b.walls[i]["o"]):
            same = false
    _check(same, "seed 42 twice -> IDENTICAL layout")
    _check(int(a.seed) == int(b.seed), "resolved seed recorded in state")
    for w in a.walls:
        _check(int(w.get("by", 1)) == 0, "preplaced walls are SYSTEM (black, by=0)")
        _check(Vector2i(w["pos"]).x >= 0 and Vector2i(w["pos"]).x <= 7, "anchor in range")
    _check(PF.path_exists(a, 1) and PF.path_exists(a, 2), "every preplaced layout keeps BOTH paths open")
    # Different seeds differ (probabilistic but overwhelmingly true over 6 walls).
    var c: Dictionary = Rules.create_game({"board_mode": "classic", "preplaced": true, "seed": 777})
    var differs: bool = a.walls.size() != c.walls.size()
    if not differs:
        for i in a.walls.size():
            if Vector2i(a.walls[i]["pos"]) != Vector2i(c.walls[i]["pos"]):
                differs = true
    _check(differs, "different seed -> different layout")
    # Seed validation.
    _check(Rules.normalize_seed("419").ok, "seed 419 accepted")
    _check(Rules.normalize_seed("").ok and int(Rules.normalize_seed("").seed) == 0,
            "empty seed -> random (0)")
    _check(Rules.normalize_seed("5001").error == Rules.E_INVALID_SEED, "seed > 5000 rejected")
    _check(Rules.normalize_seed("0").ok, "seed 0 = random")
    _check(Rules.normalize_seed("abc").error == Rules.E_INVALID_SEED, "non-numeric seed rejected")
    # Seed works together with the new board modes.
    var corner_seeded: Dictionary = Rules.create_game({"board_mode": "corner", "preplaced": true, "seed": 9})
    _check(PF.path_exists(corner_seeded, 1) and PF.path_exists(corner_seeded, 2),
            "corner mode + preplaced keeps both paths open")


func _test_feature_combination() -> void:
    # Wall Breaker tick + Corner mode (the user's example scenario).
    var s: Dictionary = Rules.create_game({"board_mode": "corner", "hammer": true})
    _check(str(s.board_mode) == "corner" and int(s.hammer_left[1]) == 1 and int(s.hammer_left[2]) == 1,
            "corner + breaker: hammer available on the corner board")
    _check(s.pawns[1] == Vector2i(0, 8) and s.pawns[2] == Vector2i(8, 0),
            "corner + breaker: corner start positions kept")
    # The hammer really breaks a player wall on a corner board.
    s.turn = 2
    var wall: Dictionary = Rules.place_wall(s, 2, Vector2i(0, 6), "H")
    _check(wall.ok, "corner + breaker: player wall placed")
    var hm: Dictionary = Rules.hammer_wall(wall.state, 1, Vector2i(0, 6), 0)
    _check(hm.ok, "corner + breaker: hammer breaks the player wall")
    _check(PF.path_exists(hm.state, 1), "corner + breaker: path open after the break")
    # Preplaced tick + Center mode.
    var c: Dictionary = Rules.create_game({"board_mode": "center", "preplaced": true, "seed": 31})
    _check(str(c.board_mode) == "center" and not c.walls.is_empty(),
            "center + preplaced: system walls on the center board")
    _check(PF.path_exists(c, 1) and PF.path_exists(c, 2),
            "center + preplaced: both goal paths stay open")
    for w in c.walls:
        _check(int(w.get("by", 1)) == 0, "center + preplaced: system walls are black (by=0)")
    # Center + preplaced is reproducible per seed.
    var c2: Dictionary = Rules.create_game({"board_mode": "center", "preplaced": true, "seed": 31})
    var same: bool = c.walls.size() == c2.walls.size()
    if same:
        for i in c.walls.size():
            if Vector2i(c.walls[i]["pos"]) != Vector2i(c2.walls[i]["pos"]) or str(c.walls[i]["o"]) != str(c2.walls[i]["o"]):
                same = false
    _check(same, "center + preplaced: seed 31 twice -> IDENTICAL layout")
    # All features at once: corner + preplaced + breaker.
    var t: Dictionary = Rules.create_game({"board_mode": "corner", "hammer": true,
            "preplaced": true, "seed": 77})
    _check(str(t.board_mode) == "corner" and bool(t.hammer_enabled) and not t.walls.is_empty(),
            "corner + preplaced + breaker: all features combined")
    _check(PF.path_exists(t, 1) and PF.path_exists(t, 2),
            "corner + preplaced + breaker: both paths open")
    # A preplaced SYSTEM wall can never be hammered (even in combined modes).
    var sysw: Dictionary = t.walls[0]
    var hm2: Dictionary = Rules.hammer_wall(t, 1, Vector2i(sysw["pos"]), 0)
    _check(not hm2.ok and str(hm2.get("error", "")) == Rules.E_WALL_SYSTEM,
            "corner + preplaced + breaker: system wall rejects the hammer")


func _test_wall_metadata_roundtrip() -> void:
    var s := _hammer_fixture()
    var res: Dictionary = Rules.hammer_wall(s, 2, Vector2i(3, 4), 0)
    var clone := Rules.clone_state(res.state)
    _check(int(clone.walls[0]["broken"]) == 0, "clone keeps the broken flag")
    _check(int(clone.walls[0]["by"]) == 1, "clone keeps the owner")
    _check(bool(clone.get("hammer_enabled", false)), "clone keeps hammer_enabled")
    _check(int(clone.hammer_left[2]) == 0, "clone keeps hammer_left")
    _check(clone.has("goal") and clone.has("board_mode"), "clone keeps goal + board_mode")

    # Save v3 roundtrip (SceneTree scripts have no autoloads — load fresh).
    var sm: Node = load("res://scripts/game/SaveManager.gd").new()
    var jsonable: Dictionary = sm._state_to_jsonable(res.state)
    var restored: Dictionary = sm._jsonable_to_state(jsonable)
    sm.free()
    _check(int(restored.walls[0]["broken"]) == 0, "save keeps the broken flag")
    _check(int(restored.get("hammer_left", {}).get(2, -1)) == 0, "save keeps hammer_left")
    _check(str(restored.get("board_mode", "")) == "classic", "save keeps board_mode")
    _check(restored.has("goal"), "save keeps the goal spec")


func _test_customization() -> void:
    var sm: Node = load("res://scripts/game/SaveManager.gd").new()
    # Defaults exist for both players.
    var d1: Dictionary = sm.get_customization(1)
    _check(str(d1.get("character", "")) == "knight" and str(d1.get("wall_skin", "")) == "wood",
            "default customization is knight + wood")
    # Change and read back.
    sm.set_customization(1, "character", "ninja")
    sm.set_customization(1, "outfit", "armor")
    sm.set_customization(2, "wall_skin", "gold")
    var c1: Dictionary = sm.get_customization(1)
    var c2: Dictionary = sm.get_customization(2)
    _check(str(c1.get("character", "")) == "ninja", "red player character saved")
    _check(str(c1.get("outfit", "")) == "armor", "red player outfit saved")
    _check(str(c2.get("wall_skin", "")) == "gold", "blue player wall skin saved")
    # Players are independent.
    _check(str(sm.get_customization(2).get("character", "")) == "knight",
            "blue player keeps its own character")
    # Cosmetics NEVER touch the rules state.
    var s := Rules.create_game({"board_mode": "center", "hammer": true, "preplaced": true, "seed": 5})
    sm.set_customization(1, "character", "robot")
    _check(int(s.winner) == 0 and s.pawns[1] == Vector2i(0, 4)
            and int(s.hammer_left[1]) == 1 and not s.walls.is_empty(),
            "customization changes leave the rules state untouched")
    # Item catalogue + lock flags (expandable, no payments).
    _check(CharacterArtist.CHARACTERS.size() == 6 and CharacterArtist.OUTFITS.size() == 4
            and CharacterArtist.WALL_SKINS.size() == 6,
            "6 characters, 4 outfits, 6 wall skins available")
    _check(CharacterArtist.is_locked("character", "mage"), "locked items are marked")
    _check(not CharacterArtist.is_locked("character", "knight"), "base items are free")
    sm.free()
