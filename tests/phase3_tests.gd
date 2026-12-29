# Wall Tactics — stage-3 test suite: AI, save system, training, challenges.
#
# Run with:
#   godot --headless --path . -s res://tests/phase3_tests.gd
#
# Covers:
#   A. SaveManager v2 — settings migration (normal -> medium), stats merge,
#      match-context save round-trip, resumable detection, stat recording
#      for all match modes (training excluded), per-difficulty buckets.
#   B. AIStrategist — legality-only actions on random positions, fast_apply
#      equivalence with QuoridorRules, fast wall enumeration equality,
#      hard AI blocks an immediate opponent win (Minimax sanity),
#      easy/medium/hard always find an action when one exists.
#   C. TrainingLessons — scripted solution completes every lesson; wrong
#      actions never complete it; policy gate matches the spec.
#   D. Challenges — JSON files load, layouts are legal for both players,
#      walls_left override honored.
# Exit code: 0 = all passed, 1 = failures.
extends SceneTree

const Rules := preload("res://scripts/game/QuoridorRules.gd")
const PF := preload("res://scripts/board/Pathfinding.gd")
const AI := preload("res://scripts/ai/AIStrategist.gd")
const TL := preload("res://scripts/game/TrainingLessons.gd")
const SaveManagerScript := preload("res://scripts/game/SaveManager.gd")

var _passed := 0
var _failed := 0
var _rng := RandomNumberGenerator.new()


func _check(cond: bool, label: String) -> void:
        if cond:
                _passed += 1
                print("  [PASS] %s" % label)
        else:
                _failed += 1
                print("  [FAIL] %s" % label)


func _section(name: String) -> void:
        print("\n--- %s ---" % name)


func _init() -> void:
        _rng.seed = 20261209
        _test_save_system()
        _test_ai_legality()
        _test_ai_fast_apply()
        _test_ai_blocks_win()
        _test_training_lessons()
        _test_challenges()
        print("\n============================================")
        print("PHASE 3 — PASSED: %d   FAILED: %d" % [_passed, _failed])
        print("============================================")
        quit(0 if _failed == 0 else 1)


# ==================================================================== A
func _test_save_system() -> void:
        _section("A. SaveManager v2")
        var sm: Node = SaveManagerScript.new()

        # migration: legacy "normal" -> "medium"
        sm.settings = {"difficulty": "normal", "locale": "fa"}
        sm.call("_migrate_settings")
        _check(str(sm.settings["difficulty"]) == "medium", "legacy 'normal' difficulty migrates to 'medium'")
        _check(str(sm.normalize_difficulty("normal")) == "medium", "normalize_difficulty maps normal -> medium")
        _check(str(sm.normalize_difficulty("hard")) == "hard", "normalize_difficulty keeps hard")

        # stats merge gains new buckets on old profiles
        sm.stats = {"points": 5, "games": 2}
        var merged: Dictionary = sm.call("_merge", sm.get("DEFAULT_STATS") if sm.get("DEFAULT_STATS") != null else {}, {})
        sm.stats = sm.call("_merge", sm.DEFAULT_STATS, {"points": 5, "games": 2})
        _check(int(sm.stats["points"]) == 5, "stats merge keeps saved values")
        _check(sm.stats.has("by_difficulty") and sm.stats.has("walls_used_total"), "stats merge adds stage-3 fields")

        # save round-trip with match context
        var state := Rules.create_game()
        state = Rules.move_pawn(state, 1, Vector2i(4, 7)).state
        state = Rules.place_wall(state, 2, Vector2i(2, 3), "V").state
        var meta := {"mode": "classic", "difficulty": "medium", "level_name": "classic",
                "challenge_id": "", "moves_count": {"1": 1, "2": 0}}
        _check(sm.save_game(state, {"types": {"1": 0, "2": 1}}, meta), "save_game(v2) succeeded")
        var payload: Dictionary = sm.load_payload()
        _check(int(payload.get("version", 0)) == 3, "payload version is 3 (v0.5.0 fields)")
        _check(payload["state"].pawns[1] == Vector2i(4, 7), "state survived round-trip")
        _check(str(payload["match"]["mode"]) == "classic", "match context survived")
        _check(int(payload["match"]["moves_count"]["1"]) == 1, "move counters survived")
        _check(bool(sm.is_resumable()), "unfinished match detected as resumable")

        # finished match is NOT resumable
        state.winner = 1
        sm.save_game(state, {}, meta)
        _check(not bool(sm.is_resumable()), "finished match is not resumable")

        # zero-move match is NOT resumable
        state.winner = 0
        var meta2 := meta.duplicate(true)
        meta2["moves_count"] = {"1": 0, "2": 0}
        sm.save_game(state, {}, meta2)
        _check(not bool(sm.is_resumable()), "fresh (0-move) match is not resumable")

        # training save is NOT resumable
        var meta3 := meta.duplicate(true)
        meta3["mode"] = "training"
        sm.save_game(state, {}, meta3)
        _check(not bool(sm.is_resumable()), "training save is not resumable")
        sm.clear_save()
        _check(not bool(sm.is_resumable()), "no save -> not resumable")

        # recording: ai medium win
        sm.reset_stats()
        var rec: Dictionary = sm.record_game_end({
                "mode": "ai", "difficulty": "medium", "winner": 1, "human_player": 1,
                "own_moves": 12, "walls_used": {1: 4, 2: 3}, "duration": 90,
        })
        _check(int(sm.stats["games"]) == 1 and int(sm.stats["wins"]) == 1, "ai win recorded")
        _check(int(rec["points_delta"]) == 20, "medium win awards 20 points")
        _check(int(sm.stats["walls_used_total"]) == 4, "walls_used_total counts the human's walls")
        var bucket: Dictionary = sm.stats["by_difficulty"]["medium"]
        _check(int(bucket["games"]) == 1 and int(bucket["wins"]) == 1, "medium bucket updated")

        # recording: hard loss
        rec = sm.record_game_end({
                "mode": "ai", "difficulty": "hard", "winner": 2, "human_player": 1,
                "own_moves": 9, "walls_used": {1: 6, 2: 2}, "duration": 120,
        })
        _check(int(sm.stats["losses"]) == 1, "loss recorded")
        _check(int(rec["points_delta"]) == -10, "hard loss costs 10 points")
        _check(int(sm.stats["points"]) == 10, "points summed correctly (20-10)")

        # recording: legacy 'normal' difficulty name still buckets medium
        sm.record_game_end({
                "mode": "ai", "difficulty": "normal", "winner": 1, "human_player": 1,
                "own_moves": 10, "walls_used": {1: 1, 2: 1}, "duration": 60,
        })
        _check(int(sm.stats["by_difficulty"]["medium"]["games"]) == 2, "legacy difficulty name lands in medium bucket")

        # recording: local two-player
        var walls_before := int(sm.stats["walls_used_total"])
        sm.record_game_end({
                "mode": "local", "difficulty": "medium", "winner": 2, "human_player": 1,
                "own_moves": 0, "walls_used": {1: 5, 2: 4}, "duration": 200,
        })
        _check(int(sm.stats["two_p_games"]) == 1, "two-player game recorded")
        _check(int(sm.stats["walls_used_total"]) - walls_before == 9, "local mode adds both players' walls")

        # recording: training never pollutes the profile
        var before: Dictionary = sm.stats.duplicate(true)
        rec = sm.record_game_end({
                "mode": "training", "difficulty": "medium", "winner": 1, "human_player": 1,
                "own_moves": 3, "walls_used": {1: 0, 2: 0}, "duration": 30,
        })
        _check(rec.is_empty(), "training record returns empty")
        _check(int(sm.stats["games"]) == int(before["games"]), "training does not count as a game")

        # recording: challenge win recorded + bonus + id stored
        sm.reset_stats()
        rec = sm.record_game_end({
                "mode": "challenge", "difficulty": "easy", "winner": 1, "human_player": 1,
                "own_moves": 8, "walls_used": {1: 3, 2: 1}, "duration": 70, "challenge_id": "challenge_1",
        })
        _check(int(rec["points_delta"]) == 10 + 15, "challenge win = difficulty points + bonus")
        _check(bool(rec["challenge_completed"]), "challenge_completed flagged")
        _check("challenge_1" in sm.stats["challenges_done"], "challenge id stored")
        sm.record_game_end({
                "mode": "challenge", "difficulty": "easy", "winner": 1, "human_player": 1,
                "own_moves": 8, "walls_used": {1: 3, 2: 1}, "duration": 70, "challenge_id": "challenge_1",
        })
        _check(sm.stats["challenges_done"].size() == 1, "challenge id stored once (deduped)")

        # training lessons marker
        _check(bool(sm.mark_training_lesson("move")), "first lesson mark returns true")
        _check(not bool(sm.mark_training_lesson("move")), "repeat mark is idempotent")
        _check("move" in sm.stats["training_lessons"], "lesson id persisted")
        sm.clear_all()
        sm.free()


# ==================================================================== B
func _test_ai_legality() -> void:
        _section("B. AI legality on random positions")
        var illegal := 0
        var no_action := 0
        var trials := 0
        for t in 60:
                var st := Rules.create_game()
                # random walk to a varied position
                for k in _rng.randi_range(0, 14):
                        var p := int(st.turn)
                        var acts: Array = []
                        for d in Rules.get_legal_pawn_moves(st, p):
                                acts.append({"type": "move", "dest": d})
                        if int(st.walls_left[p]) > 0:
                                for w in Rules.get_legal_wall_placements(st, p):
                                        acts.append({"type": "wall", "pos": w.pos, "o": w.o})
                        if acts.is_empty() or int(st.winner) != 0:
                                break
                        var res: Dictionary = Rules.apply_action(st, p, acts[_rng.randi() % acts.size()])
                        if not res.ok:
                                break
                        st = res.state
                if int(st.winner) != 0:
                        continue
                var diff: String = ["easy", "medium", "hard"][t % 3]
                trials += 1
                var action: Dictionary = AI.choose_action(st, int(st.turn), diff, {}, _rng)
                if action.is_empty():
                        no_action += 1
                        continue
                var res2: Dictionary = Rules.apply_action(st, int(st.turn), action)
                if not res2.ok:
                        illegal += 1
                        print("      illegal action %s in pos %s" % [str(action), str(st)])
        _check(trials >= 50, "enough legal-position trials ran (%d)" % trials)
        _check(no_action == 0, "AI always produced an action")
        _check(illegal == 0, "AI never produced an illegal action (%d violations)" % illegal)


func _test_ai_fast_apply() -> void:
        _section("B2. fast_apply / fast walls equivalence with the rules engine")
        var mismatch := 0
        for trial in 30:
                var st := Rules.create_game()
                for k in _rng.randi_range(1, 10):
                        var p := int(st.turn)
                        var acts: Array = []
                        for d in Rules.get_legal_pawn_moves(st, p):
                                acts.append({"type": "move", "dest": d})
                        if int(st.walls_left[p]) > 0:
                                for w in Rules.get_legal_wall_placements(st, p):
                                        acts.append({"type": "wall", "pos": w.pos, "o": w.o})
                        if acts.is_empty() or int(st.winner) != 0:
                                break
                        var a: Dictionary = acts[_rng.randi() % acts.size()]
                        var via_rules: Dictionary = Rules.apply_action(st, p, a)
                        var via_fast: Dictionary = AI.fast_apply(st, p, a)
                        if via_rules.ok != via_fast.ok:
                                mismatch += 1
                        elif via_rules.ok and str(via_rules.state) != str(via_fast.state):
                                mismatch += 1
                        if not via_rules.ok:
                                break
                        st = via_rules.state
        _check(mismatch == 0, "fast_apply matches QuoridorRules on 30 random games")

        var eq := true
        for trial in 8:
                var st := Rules.create_game()
                for k in _rng.randi_range(0, 6):
                        if int(st.winner) != 0:
                                break   # walk reached the goal — stop early
                        var p := int(st.turn)
                        var res: Dictionary = Rules.move_pawn(st, p, Rules.get_legal_pawn_moves(st, p)[0])
                        if not res.ok:
                                break
                        st = res.state
                if int(st.winner) != 0:
                        continue   # random walk finished the game — no wall trial
                st.turn = 1   # the wall trial acts as player 1 (place_wall needs the turn)
                if int(st.walls_left[1]) > 0 and _rng.randf() < 0.8:
                        var walls: Array = Rules.get_legal_wall_placements(st, 1)
                        if not walls.is_empty():
                                var w: Dictionary = walls[_rng.randi() % walls.size()]
                                st = Rules.place_wall(st, 1, w.pos, w.o).state
                var slow: Array = Rules.get_legal_wall_placements(st, 2)
                var fast: Array = AI.fast_legal_walls(st, 2)
                var slow_keys := {}
                for w in slow:
                        slow_keys["%d,%d,%s" % [w.pos.x, w.pos.y, w.o]] = true
                var fast_keys := {}
                for w in fast:
                        fast_keys["%d,%d,%s" % [w.pos.x, w.pos.y, w.o]] = true
                if slow_keys != fast_keys:
                        eq = false
        _check(eq, "fast_legal_walls == rules enumeration on random positions")


func _test_ai_blocks_win() -> void:
        _section("B3. Hard AI blocks an immediate opponent win")
        # Blue is one step from its goal (bottom row); red has walls.
        var st := Rules.create_game()
        st.pawns[1] = Vector2i(4, 5)
        st.pawns[2] = Vector2i(4, 7)
        st.turn = 1
        var action: Dictionary = AI.choose_action(st, 1, "hard", {}, _rng)
        _check(not action.is_empty(), "hard AI produced an action")
        var res: Dictionary = Rules.apply_action(st, 1, action)
        _check(res.ok, "hard AI action is rules-valid")
        if res.ok and str(action.get("type", "")) == "wall":
                _check(not AI.has_immediate_win(res.state, 2),
                        "hard AI's wall removed blue's immediate win")
        elif res.ok:
                # If it moved instead, blue must not be able to win next ply
                # unchecked — accept only when red's move also blocks by occupation
                # is impossible (occupying does not stop blue). So red must wall.
                _check(false, "hard AI should have walled, got: %s" % str(action))
        # medium answers the threat too (via its threat penalty)
        var action_m: Dictionary = AI.choose_action(st, 1, "medium", {}, _rng)
        var res_m: Dictionary = Rules.apply_action(st, 1, action_m)
        _check(res_m.ok and str(action_m.get("type", "")) == "wall",
                "medium AI answers the win threat with a wall: %s" % str(action_m))


# ==================================================================== C
func _test_training_lessons() -> void:
        _section("C. Training lessons")
        _check(TL.ORDER.size() == 5, "five lessons defined")

        # --- lesson 1: move — three steps up
        var s1 := Rules.create_game({"layout": TL.lesson("move")["setup"]})
        var base1 := TL.baseline_for("move", s1)
        _check(int(s1.pawns[1].y) == 8, "lesson 1 starts at row 8")
        var r := TL.check("move", s1, base1)
        _check(not bool(r["done"]), "lesson 1 not done at start")
        s1 = Rules.move_pawn(s1, 1, Vector2i(4, 7)).state
        s1.turn = 1
        r = TL.check("move", s1, base1)
        _check(not bool(r["done"]) and int(r["steps"]) == 2, "lesson 1 progress: 2 steps left")
        s1 = Rules.move_pawn(s1, 1, Vector2i(4, 6)).state
        s1.turn = 1
        r = TL.check("move", s1, base1)
        _check(not bool(r["done"]) and int(r["steps"]) == 1, "lesson 1 progress: 1 step left")
        s1 = Rules.move_pawn(s1, 1, Vector2i(4, 5)).state
        r = TL.check("move", s1, base1)
        _check(bool(r["done"]), "lesson 1 completes after 3 steps")

        # --- lesson 2: wall — lengthen blue path by 2
        var s2 := Rules.create_game({"layout": TL.lesson("wall")["setup"]})
        var base2 := TL.baseline_for("wall", s2)
        _check(base2 == 4, "lesson 2 baseline: blue path = 4")
        var wres := Rules.place_wall(s2, 1, Vector2i(3, 4), "H")
        _check(wres.ok, "lesson 2: cutting wall is legal")
        r = TL.check("wall", wres.state, base2)
        _check(not bool(r["done"]), "lesson 2 needs +2: one wall gives +1 only")
        wres.state.turn = 1
        var wres2 := Rules.place_wall(wres.state, 1, Vector2i(4, 5), "H")
        _check(wres2.ok, "lesson 2: second wall is legal")
        r = TL.check("wall", wres2.state, base2)
        _check(bool(r["done"]), "lesson 2 completes when blue path +2 (now %d)" % PF.shortest_path_len(wres2.state, 2))
        # a wall that barely changes the path must NOT complete it
        var s2b := Rules.create_game({"layout": TL.lesson("wall")["setup"]})
        var wfar := Rules.place_wall(s2b, 1, Vector2i(0, 7), "H")
        _check(wfar.ok, "lesson 2: far wall is legal")
        r = TL.check("wall", wfar.state, base2)
        _check(not bool(r["done"]), "lesson 2 NOT completed by an irrelevant wall")

        # --- lesson 3: jump
        var s3 := Rules.create_game({"layout": TL.lesson("jump")["setup"]})
        _check(Vector2i(4, 6) in Rules.get_legal_pawn_moves(s3, 1), "lesson 3: straight jump is legal")
        var mres := Rules.move_pawn(s3, 1, Vector2i(4, 6))
        _check(mres.ok, "lesson 3: jump applied")
        r = TL.check("jump", mres.state, 0)
        _check(bool(r["done"]), "lesson 3 completes on the jump")

        # --- lesson 4: block (+4)
        var s4 := Rules.create_game({"layout": TL.lesson("block")["setup"]})
        var base4 := TL.baseline_for("block", s4)
        _check(base4 == 5, "lesson 4 baseline: blue path = 5")
        var s4cur: Dictionary = s4
        var placed := 0
        # scripted solution: a full fence across line 3 (touching walls),
        # leaving only column 8 open — exactly +4 for blue.
        var walls_plan := [Vector2i(0, 3), Vector2i(2, 3), Vector2i(4, 3), Vector2i(6, 3)]
        for wpos in walls_plan:
                if int(PF.shortest_path_len(s4cur, 2)) - base4 >= 4:
                        break
                var res4: Dictionary = Rules.place_wall(s4cur, 1, wpos, "H")
                if not res4.ok:
                        continue
                s4cur = res4.state
                s4cur.turn = 1
                placed += 1
        var gained := PF.shortest_path_len(s4cur, 2) - base4
        _check(placed >= 1, "lesson 4 scripted walls placed (%d)" % placed)
        r = TL.check("block", s4cur, base4)
        _check(gained >= 4, "lesson 4 gained %d path length" % gained)
        _check(bool(r["done"]), "lesson 4 completes at +4")

        # a fully-blocking wall is rejected by the engine (cage rule demo)
        var s4c := Rules.create_game()
        s4c.pawns[2] = Vector2i(4, 4)
        var a1 := Rules.place_wall(s4c, 1, Vector2i(3, 3), "H")
        var a2 := Rules.place_wall(a1.state, 2, Vector2i(4, 4), "H")
        a2.state.turn = 1
        var a3 := Rules.place_wall(a2.state, 1, Vector2i(3, 4), "V")
        a3.state.turn = 1
        var cage := Rules.place_wall(a3.state, 1, Vector2i(4, 3), "V")
        _check(not cage.ok, "fully blocking wall rejected by the rules engine")

        # --- lesson 5: win
        var s5 := Rules.create_game({"layout": TL.lesson("win")["setup"]})
        var m5 := Rules.move_pawn(s5, 1, Vector2i(4, 0))
        _check(int(m5.state.winner) == 1, "lesson 5: reaching the top row wins")
        r = TL.check("win", m5.state, 0)
        _check(bool(r["done"]), "lesson 5 completes on the winning move")

        # --- policy gate
        _check(TL.action_allowed("move", "move") and not TL.action_allowed("move", "wall"),
                "lesson 1 allows moves only")
        _check(not TL.action_allowed("wall", "move") and TL.action_allowed("wall", "wall"),
                "lesson 2 allows walls only")
        _check(TL.action_allowed("block", "wall"), "lesson 4 allows walls")
        _check(TL.lesson_number("win") == 5, "lesson numbering")


# ==================================================================== D
func _test_challenges() -> void:
        _section("D. Challenge scenarios")
        for i in range(1, 4):
                var f := FileAccess.open("res://levels/challenge_%d.json" % i, FileAccess.READ)
                _check(f != null, "challenge_%d.json exists" % i)
                if f == null:
                        continue
                var meta: Dictionary = JSON.parse_string(f.get_as_text())
                _check(not meta.is_empty(), "challenge_%d.json parses" % i)
                _check(meta.has("name") and meta.has("desc") and meta.has("ai_difficulty"),
                        "challenge_%d has name/desc/difficulty" % i)
                _check(meta["ai_difficulty"] in ["easy", "medium", "hard"],
                        "challenge_%d difficulty valid (%s)" % [i, str(meta["ai_difficulty"])])
                var state := Rules.create_game({"layout": meta})
                _check(int(state.winner) == 0, "challenge_%d starts without a winner" % i)
                _check(int(state.walls_left[1]) == int(meta["walls_left"]["1"])
                        and int(state.walls_left[2]) == int(meta["walls_left"]["2"]),
                        "challenge_%d walls_left override honored" % i)
                var p1 := PF.shortest_path_len(state, 1)
                var p2 := PF.shortest_path_len(state, 2)
                _check(p1 > 0 and p2 > 0, "challenge_%d paths open (p1=%d p2=%d)" % [i, p1, p2])
                # AI can act legally from the scenario position
                var action: Dictionary = AI.choose_action(state, int(state.turn), str(meta["ai_difficulty"]), {}, _rng)
                var res: Dictionary = Rules.apply_action(state, int(state.turn), action)
                _check(res.ok, "challenge_%d: AI action is rules-valid" % i)
