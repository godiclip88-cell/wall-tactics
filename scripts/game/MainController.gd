# MainController — composition root of the app.
#
# Owns screen routing (menu / game / settings / stats / how-to), the game
# wiring (Board <-> GameManager <-> HUD <-> AI through signals only), the
# pause + end-game overlays, confirm dialogs and toasts.
extends Control

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const Rules := preload("res://scripts/game/QuoridorRules.gd")

@onready var board: BoardManager = $Board
@onready var hud: UIManager = $HUD
@onready var ai: AIController = $AIController

# screens / overlays (built in _ready)
var menu_screen: MainMenuScreen
var modes_screen: ModesScreen
var customize_screen: CustomizationScreen
var settings_screen: SettingsScreen
var stats_screen: StatsScreen
var howto_screen: HowToPlayScreen
var pause_overlay: PauseOverlay
var end_overlay: EndGameOverlay
var toast_view: W.Toast
var confirm: W.ConfirmDialog
var picker: OptionPickerDialog
var training: TrainingController

var wall_orientation := "H"
var _last_turn_player := 0   # for the auto-reset-to-move rule on turn change
var _selected_for_player := 0
var _ai_gen := -1
var _game_ui_ready := false


func _ready() -> void:
        # Shared theme for everything directly under this Control.
        theme = TB.shared()

        # Gradient backdrop above the flat Background color.
        var backdrop := TB.Backdrop.new()
        backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
        backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(backdrop)
        move_child(backdrop, 1)

        _build_screens()
        _build_overlays()
        _build_helpers()
        _wire_game()
        _show_screen("menu")
        _refresh_hud()


# ---------------------------------------------------------------- routing

func _build_screens() -> void:
        # Plain Controls under Main: the canvas_items stretch applies to the
        # whole tree (CanvasLayer would live in unscaled window space).
        menu_screen = MainMenuScreen.new()
        menu_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        menu_screen.start_training.connect(_on_pick_training)
        menu_screen.start_challenge.connect(_on_pick_challenge)
        menu_screen.continue_game.connect(_on_continue_game)
        menu_screen.open_modes.connect(func() -> void: _show_screen("modes"))
        menu_screen.open_customize.connect(func() -> void: _show_screen("customize"))
        menu_screen.open_stats.connect(func() -> void: _show_screen("stats"))
        menu_screen.open_settings.connect(func() -> void: _show_screen("settings"))
        menu_screen.open_howto.connect(func() -> void: _show_screen("howto"))
        add_child(menu_screen)
        move_child(menu_screen, get_child_count() - 1)

        modes_screen = ModesScreen.new()
        modes_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        modes_screen.back_requested.connect(func() -> void: _show_screen("menu"))
        modes_screen.start_requested.connect(_on_modes_start)
        add_child(modes_screen)

        customize_screen = CustomizationScreen.new()
        customize_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        customize_screen.back_requested.connect(func() -> void:
                board.refresh_customization()
                _show_screen("menu"))
        add_child(customize_screen)

        stats_screen = StatsScreen.new()
        stats_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        stats_screen.back_requested.connect(func() -> void: _show_screen("menu"))
        add_child(stats_screen)

        settings_screen = SettingsScreen.new()
        settings_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        settings_screen.back_requested.connect(func() -> void: _show_screen("menu"))
        add_child(settings_screen)

        howto_screen = HowToPlayScreen.new()
        howto_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
        howto_screen.back_requested.connect(func() -> void: _show_screen("menu"))
        add_child(howto_screen)


func _build_overlays() -> void:
        pause_overlay = PauseOverlay.new()
        pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
        pause_overlay.resumed.connect(_on_resume)
        pause_overlay.restart_requested.connect(_confirm_restart)
        pause_overlay.main_menu_requested.connect(_confirm_exit_to_menu)
        add_child(pause_overlay)

        end_overlay = EndGameOverlay.new()
        end_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
        end_overlay.play_again_requested.connect(_on_play_again)
        end_overlay.main_menu_requested.connect(_on_exit_to_menu)
        add_child(end_overlay)

        toast_view = W.Toast.new()
        toast_view.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
        toast_view.offset_top = -170
        toast_view.offset_bottom = -122
        add_child(toast_view)

        confirm = W.ConfirmDialog.new()
        confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
        add_child(confirm)


## Runtime helpers created in code: the option picker (difficulty / lesson /
## challenge choosers) and the training controller + its banner.
func _build_helpers() -> void:
        picker = OptionPickerDialog.new()
        picker.set_anchors_preset(Control.PRESET_FULL_RECT)
        add_child(picker)

        training = TrainingController.new()
        add_child(training)
        training.lesson_started.connect(_on_lesson_started)
        training.lesson_completed.connect(_on_lesson_completed)
        training.lesson_feedback.connect(func(text: String) -> void: toast(text))


func _show_screen(screen_name: String) -> void:
        var targets := {
                "menu": menu_screen,
                "modes": modes_screen,
                "customize": customize_screen,
                "settings": settings_screen,
                "stats": stats_screen,
                "howto": howto_screen,
        }
        for key in targets.keys():
                var node: Control = targets[key]
                node.visible = key == screen_name
        var game_ui_visible := screen_name == "game"
        board.visible = game_ui_visible
        hud.visible = game_ui_visible
        _game_ui_ready = game_ui_visible
        if not game_ui_visible:
                board.set_input_enabled(false)
        if screen_name == "stats":
                stats_screen.call_deferred("_build")   # fresh numbers
        if screen_name == "menu":
                menu_screen.call_deferred("_build")    # fresh level/record


func toast(text: String) -> void:
        if toast_view != null:
                toast_view.show_message(text)


# ------------------------------------------------------------ game entry

## Game Modes screen — the v0.6.0 flow: mode, opponent and difficulty are ALL
## decided on that page, and Start starts the REAL match immediately (no
## second modal step, which was the on-device dead end of the old flow).
## The options dictionary maps 1:1 into GameManager.start_match:
##   board_mode / preplaced / wall_breaker / seed -> QuoridorRules.create_game
##   opponent + difficulty -> match mode and the AI's real behavior.
func _on_modes_start(options: Dictionary) -> void:
        var opponent := str(options.get("opponent", "ai"))
        var difficulty := str(options.get("difficulty", "medium"))
        ai.enabled = true
        ai.difficulty = difficulty
        ai.think_time = float(GameManager.config.get("ai_think_time", 0.6))
        ai.config = GameManager.ai_config()
        if opponent == "local":
                GameManager.start_match(PlayerManager.MODE_LOCAL, "medium", "classic", {}, options)
        elif str(options.get("board_mode", "classic")) == "classic" \
                        and not bool(options.get("preplaced", false)) \
                        and not bool(options.get("wall_breaker", false)):
                # Classic card + computer = the tournament-style classic match
                # (standard rules, no undo — the old menu entry's behavior).
                GameManager.start_match(PlayerManager.MODE_CLASSIC, difficulty, "classic", {}, options)
        else:
                GameManager.start_match(PlayerManager.MODE_AI, difficulty, "classic", {}, options)
        _enter_game()


func _on_pick_training() -> void:
        var done: Array = []
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null:
                done = sm.stats.get("training_lessons", [])
        var options := []
        for id in TrainingLessons.ORDER:
                var spec := TrainingLessons.lesson(id)
                var opt := {
                        "title": _loc(str(spec.get("title_key", id))),
                        "subtitle": _loc(str(spec.get("hint_key", ""))),
                }
                if id in done:
                        opt["badge"] = _loc("train_done_badge")
                        opt["gold_badge"] = true
                options.append(opt)
        picker.open(_loc("train_pick_title"), options, _loc("cancel"), _loc("train_pick_note"))
        var on_lesson := func(index: int) -> void:
                var ids: Array = TrainingLessons.ORDER
                if index >= 0 and index < ids.size():
                        _start_training_lesson(str(ids[index]))
        picker.picked.connect(on_lesson, CONNECT_ONE_SHOT)


func _start_training_lesson(lesson_id: String) -> void:
        if not training.start_lesson(lesson_id):
                return
        ai.enabled = true
        GameManager.start_match(PlayerManager.MODE_TRAINING, "medium",
                "training_%s" % lesson_id, training.current_layout())
        _enter_game()


func _on_pick_challenge() -> void:
        var challenges: Array = GameManager.list_challenges()
        if challenges.is_empty():
                toast(_loc("err_INVALID_ACTION"))
                return
        var done: Array = []
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null:
                done = sm.stats.get("challenges_done", [])
        var options := []
        for ch in challenges:
                var opt := {
                        "title": str(ch.get("name", {}).get(L.locale, ch.get("name", {}).get("fa", ""))),
                        "subtitle": str(ch.get("desc", {}).get(L.locale, ch.get("desc", {}).get("fa", ""))),
                }
                if str(ch.get("id", "")) in done:
                        opt["badge"] = _loc("challenge_done_badge")
                        opt["gold_badge"] = true
                options.append(opt)
        picker.open(_loc("challenge_pick_title"), options, _loc("cancel"), _loc("challenge_pick_note"))
        var on_challenge := func(index: int) -> void:
                if index >= 0 and index < challenges.size():
                        _start_challenge(challenges[index])
        picker.picked.connect(on_challenge, CONNECT_ONE_SHOT)


func _start_challenge(meta: Dictionary) -> void:
        var level_name := str(meta.get("id", "challenge_1"))
        var difficulty := str(meta.get("ai_difficulty", "medium"))
        ai.difficulty = difficulty
        ai.think_time = float(GameManager.config.get("ai_think_time", 0.6))
        ai.config = GameManager.ai_config()
        GameManager.start_match(PlayerManager.MODE_CHALLENGE, difficulty, level_name)
        _enter_game()


func _on_continue_game() -> void:
        if not GameManager.resume_saved():
                toast(_loc("toast_undo_unavailable"))
                return
        ai.enabled = true
        ai.difficulty = GameManager.difficulty
        ai.think_time = float(GameManager.config.get("ai_think_time", 0.6))
        ai.config = GameManager.ai_config()
        _enter_game()


func _enter_game() -> void:
        _show_screen("game")
        ai.reset_match()   # fresh strategy style + repetition memory per match
        board.wall_mode = false
        board.hammer_mode = false
        board.set_hammer_targets([])
        hud.set_action_mode(UIManager.MODE_MOVE, false)
        wall_orientation = "H"
        board.set_meta("wall_orientation", wall_orientation)
        board.clear_preview()
        board.set_input_enabled(true)
        _selected_for_player = 0
        _last_turn_player = TurnManager.current_player
        end_overlay.visible = false
        pause_overlay.close()
        get_tree().paused = false
        training.ensure_banner_parent(self)
        if GameManager.match_mode == PlayerManager.MODE_TRAINING and training.active:
                training.show_banner()
                hud.set_training_lock(not training.allows_wall())
                hud.show_message(training.hint_text())
        else:
                training.hide_banner()
                hud.set_training_lock(false)
        _refresh_hud()
        _maybe_auto_select()
        _maybe_trigger_ai(TurnManager.current_player)


func _on_exit_to_menu() -> void:
        get_tree().paused = false
        GameManager.action_generation += 1   # drop any in-flight AI action
        _show_screen("menu")


func _on_play_again() -> void:
        _restart_current()
        _enter_game()


## Restart the SAME kind of match (keeps mode / difficulty / level; in
## training it replays the current lesson).
func _restart_current() -> void:
        if GameManager.match_mode == PlayerManager.MODE_TRAINING and not training.current_lesson_id().is_empty():
                var lesson_id := training.current_lesson_id()
                training.start_lesson(lesson_id)
                GameManager.start_match(PlayerManager.MODE_TRAINING, "medium",
                        "training_%s" % lesson_id, training.current_layout())
                return
        GameManager.start_match(GameManager.match_mode, GameManager.difficulty,
                GameManager.current_level, {}, GameManager.match_options)


# ---------------------------------------------------------------- wiring

func _wire_game() -> void:
        board.cell_tapped.connect(_on_cell_tapped)
        board.wall_anchor_tapped.connect(_on_wall_anchor_tapped)
        board.wall_preview_changed.connect(_on_wall_preview_changed)
        board.hammer_target_tapped.connect(_on_hammer_target_tapped)

        hud.action_mode_changed.connect(_on_action_mode_changed)
        hud.restart_requested.connect(_confirm_restart)
        hud.undo_requested.connect(_on_undo_requested)
        hud.pause_requested.connect(_on_pause_requested)
        hud.guide_toggled.connect(_on_guide_toggled)

        GameManager.state_changed.connect(_on_state_changed)
        GameManager.action_failed.connect(func(_code: String, msg: String) -> void: toast(msg))
        GameManager.notice.connect(func(text: String) -> void: toast(text))
        GameManager.match_finished.connect(_on_match_finished)

        TurnManager.turn_changed.connect(_on_turn_changed)

        ai.action_ready.connect(_on_ai_action_ready)


# ------------------------------------------------------------- board input

func _on_cell_tapped(cell: Vector2i) -> void:
        if not _game_ui_ready or not GameManager.is_game_active():
                return
        var player := TurnManager.current_player
        if not PlayerManager.is_human(player):
                return

        # Training policy: some lessons only train one skill.
        if GameManager.match_mode == PlayerManager.MODE_TRAINING and training.active:
                var action_type := "wall" if board.wall_mode else "move"
                if action_type == "move" and not training.allows_move():
                        toast(training.rejection_text("move"))
                        return

        var pawn: Vector2i = GameManager.get_pawn(player)
        if cell == pawn:
                _selected_for_player = player
                board.set_selection(GameManager.get_legal_moves(player), cell)
                hud.show_message(_loc("toast_pawn_selected"))
                AudioManager.play("select")
                return

        if _selected_for_player == player and cell in board.legal_cells:
                GameManager.request_move(player, cell)
                return

        # Forgiving UX: tapping a legal-looking cell without selection still
        # attempts the move; the rules engine reports precise errors.
        var res := GameManager.request_move(player, cell, true)
        if res.ok:
                return
        board.clear_selection()
        _selected_for_player = 0
        hud.show_message("")


func _on_wall_anchor_tapped(anchor: Vector2i) -> void:
        if not _game_ui_ready or not GameManager.is_game_active():
                return
        var player := TurnManager.current_player
        if not PlayerManager.is_human(player):
                return
        if GameManager.match_mode == PlayerManager.MODE_TRAINING and training.active and not training.allows_wall():
                toast(training.rejection_text("wall"))
                return
        GameManager.request_wall(player, anchor, wall_orientation)


func _on_wall_preview_changed(anchor: Vector2i, orientation: String, valid: bool, armed: bool) -> void:
        if not _game_ui_ready:
                return
        if valid and armed:
                hud.show_message("%s (%s)" % [_loc("orientation_h") if orientation == "H" else _loc("orientation_v"), _loc("confirm")])
        elif valid:
                hud.show_message("")
        else:
                var player := TurnManager.current_player
                var res: Dictionary = Rules.is_valid_wall(GameManager.get_state(), player, anchor, orientation)
                hud.show_message(_loc_err(str(res.get("error", "INVALID_ACTION"))))


## Hammer strike: replaces the player's action, breaks ONE wall segment and
## passes the turn. Rejections (system wall / spent / empty spot) surface as
## precise toasts through the rules engine — nothing is consumed on failure.
func _on_hammer_target_tapped(anchor: Vector2i, seg: int) -> void:
        if not _game_ui_ready or not GameManager.is_game_active():
                return
        var player := TurnManager.current_player
        if not PlayerManager.is_human(player):
                return
        var res := GameManager.request_hammer(player, anchor, seg)
        if res.ok:
                hud.show_message("")
                toast(_loc("toast_hammer_used"))
        # Re-highlight what is still hammerable for the NEXT player's turn
        # (state_changed also fires; this keeps the outline live locally).
        if hud.action_mode == UIManager.MODE_HAMMER:
                board.set_hammer_targets(
                        Rules.hammerable_targets(GameManager.get_state()))


# ------------------------------------------------------------- HUD events

## Segmented action control: "move" disables wall input, "wall_v" / "wall_h"
## enable it with the matching orientation. Any switch clears the pawn
## selection and wall preview so the board always matches the active mode.
func _on_action_mode_changed(mode: String) -> void:
        match mode:
                UIManager.MODE_WALL_V:
                        _enter_wall_mode("V")
                        hud.show_message(_loc("toast_wall_mode"))
                UIManager.MODE_WALL_H:
                        _enter_wall_mode("H")
                        hud.show_message(_loc("toast_wall_mode"))
                UIManager.MODE_HAMMER:
                        # Hammer replaces a normal action; cancelling (re-tap or
                        # switching modes) never consumes it.
                        board.wall_mode = false
                        board.hammer_mode = true
                        board.clear_selection()
                        _selected_for_player = 0
                        board.clear_preview()
                        board.set_hammer_targets(
                                Rules.hammerable_targets(GameManager.get_state()))
                        hud.show_message(_loc("toast_hammer_mode"))
                _:
                        board.wall_mode = false
                        board.hammer_mode = false
                        board.set_hammer_targets([])
                        board.clear_selection()
                        _selected_for_player = 0
                        board.clear_preview()
                        hud.show_message(_loc("toast_move_mode"))


func _enter_wall_mode(orientation: String) -> void:
        board.wall_mode = true
        board.hammer_mode = false
        board.set_hammer_targets([])
        wall_orientation = orientation
        board.set_meta("wall_orientation", wall_orientation)
        board.clear_selection()
        _selected_for_player = 0
        board.clear_preview()


func _on_undo_requested() -> void:
        if not GameManager.undo():
                toast(_loc("toast_undo_unavailable"))
        else:
                _selected_for_player = 0


func _on_guide_toggled(enabled: bool) -> void:
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("set_setting"):
                sm.set_setting("guide_enabled", enabled)
        if not enabled:
                board.clear_selection()
                _selected_for_player = 0
        else:
                _maybe_auto_select()


func _on_pause_requested() -> void:
        get_tree().paused = true
        pause_overlay.open()
        AudioManager.play("click")


func _on_resume() -> void:
        pause_overlay.close()
        get_tree().paused = false


func _confirm_restart() -> void:
        confirm.open(_loc("restart_confirm_title"), _loc("restart_confirm_text"),
                _loc("yes"), _loc("cancel"))
        confirm.decided.connect(_on_restart_confirmed, CONNECT_ONE_SHOT)


func _confirm_exit_to_menu() -> void:
        confirm.open(_loc("exit_confirm_title"), _loc("exit_confirm_text"),
                _loc("yes"), _loc("cancel"))
        confirm.decided.connect(_on_exit_confirmed, CONNECT_ONE_SHOT)


func _on_restart_confirmed(ok: bool) -> void:
        if not ok:
                return
        get_tree().paused = false
        end_overlay.visible = false
        GameManager.start_match(GameManager.match_mode, GameManager.difficulty,
                GameManager.current_level, {}, GameManager.match_options)
        _enter_game()


func _on_exit_confirmed(ok: bool) -> void:
        if ok:
                _on_exit_to_menu()


# --------------------------------------------------------- game responses

func _on_state_changed(_state: Dictionary) -> void:
        board.clear_selection()
        _selected_for_player = 0
        if hud.action_mode == UIManager.MODE_HAMMER:
                board.set_hammer_targets(
                        Rules.hammerable_targets(GameManager.get_state()))
        _refresh_hud()
        if GameManager.match_mode == PlayerManager.MODE_TRAINING and training.active:
                training.on_action_applied(GameManager.get_state())
        _maybe_auto_select()


func _on_turn_changed(player_id: int) -> void:
        # Requirement: the default action mode is always MOVE — whenever the turn
        # actually passes to the other player, snap the control back to MOVE so
        # the next player never has to re-select it (training keeps the turn
        # with one player, so the learner's wall mode survives there).
        if player_id != _last_turn_player and hud.action_mode != UIManager.MODE_MOVE:
                hud.set_action_mode(UIManager.MODE_MOVE)
        _last_turn_player = player_id
        _refresh_hud()
        _maybe_trigger_ai(player_id)


func _on_match_finished(summary: Dictionary) -> void:
        _refresh_hud()
        # Training ends with its own celebration dialog, not the match overlay.
        if GameManager.match_mode == PlayerManager.MODE_TRAINING:
                hud.set_turn_text(_loc("game_over_label"))
                hud.show_message("")
                board.set_input_enabled(false)
                return
        hud.set_turn_text(_loc("game_over_label"))
        hud.show_message("")
        board.set_input_enabled(false)
        var timer := get_tree().create_timer(0.7, false)
        timer.timeout.connect(func() -> void:
                if not GameManager.is_game_active():
                        end_overlay.show_summary(summary))


# ------------------------------------------------------------------- AI

func _maybe_trigger_ai(player_id: int) -> void:
        if not _game_ui_ready:
                return
        # The training opponent never acts.
        if GameManager.match_mode == PlayerManager.MODE_TRAINING:
                return
        if GameManager.is_game_active() and PlayerManager.is_ai(player_id):
                _ai_gen = GameManager.action_generation
                hud.show_message(_loc("toast_ai_thinking"))
                ai.request_action(GameManager.get_state(), player_id)
        elif PlayerManager.is_human(player_id):
                hud.show_message("")


func _on_ai_action_ready(action: Dictionary) -> void:
        if _ai_gen != GameManager.action_generation:
                return  # stale (game restarted / undone)
        var player := TurnManager.current_player
        if GameManager.is_game_active() and PlayerManager.is_ai(player):
                var res: Dictionary = GameManager.request_action(player, action, true)
                if not res.ok:
                        _ai_fallback(player)


## Safety net required by the design spec: the AI's action is always routed
## through the rules engine; in the (theoretically impossible) event of a
## rejection, play any legal pawn move so the match never stalls.
func _ai_fallback(player: int) -> void:
        var moves: Array = GameManager.get_legal_moves(player)
        if not moves.is_empty():
                var dest: Vector2i = moves[randi() % moves.size()]
                GameManager.request_move(player, dest, true)


# --------------------------------------------------------------- training

func _on_lesson_started(lesson: Dictionary) -> void:
        training.ensure_banner_parent(self)
        training.show_banner()
        hud.set_training_lock(not bool(lesson.get("allow_wall", false)))
        hud.show_message(training.hint_text())
        if board.wall_mode and not bool(lesson.get("allow_wall", false)):
                board.wall_mode = false
                hud.set_action_mode(UIManager.MODE_MOVE, false)


func _on_lesson_completed(lesson: Dictionary) -> void:
        AudioManager.play("win")
        hud.set_training_lock(false)
        var next_id := training.next_incomplete_lesson_id()
        var text := _loc("train_complete")
        if next_id.is_empty():
                text = _loc("train_all_done")
        confirm.open(_loc(str(lesson.get("title_key", "train_pick_title"))), text,
                _loc("train_next") if not next_id.is_empty() else _loc("btn_main_menu"),
                _loc("train_finish"))
        confirm.decided.connect(_on_lesson_after_dialog.bind(next_id), CONNECT_ONE_SHOT)


func _on_lesson_after_dialog(go_next: bool, next_id: String) -> void:
        if not go_next or next_id.is_empty():
                training.stop()
                _on_exit_to_menu()
                return
        _start_training_lesson(next_id)


# ------------------------------------------------------------------ HUD

func _refresh_hud() -> void:
        if GameManager.state.is_empty():
                return
        var state: Dictionary = GameManager.get_state()
        var current := TurnManager.current_player

        hud.set_mode_name(_mode_label())

        if GameManager.is_game_active():
                hud.set_turn_text(_loc("turn_of_fmt") % PlayerManager.name_of(current))
        else:
                hud.set_turn_text(_loc("game_over_label"))

        for pid in [1, 2]:
            hud.update_player(pid, PlayerManager.name_of(pid),
                    int(state.walls_left[pid]), int(GameManager.walls_total[pid]),
                    pid == current and GameManager.is_game_active())

        hud.set_undo_enabled(GameManager.can_undo())
        hud.set_buttons_locked(not PlayerManager.is_human(current) or not GameManager.is_game_active())
        hud.set_hammer_state(bool(state.get("hammer_enabled", false)),
                int(state.get("hammer_left", {}).get(current, 0)))


func _mode_label() -> String:
        match GameManager.match_mode:
                PlayerManager.MODE_CLASSIC:
                        return _loc("mode_classic")
                PlayerManager.MODE_LOCAL:
                        return _loc("mode_local")
                PlayerManager.MODE_TRAINING:
                        return _loc("mode_training")
                PlayerManager.MODE_CHALLENGE:
                        return "%s — %s" % [_loc("mode_challenge"), _challenge_name()]
        var mode_text := _loc("mode_ai")
        var base := "%s — %s" % [mode_text, _diff_label()]
        # Board-layout suffix so the player always sees the active game mode.
        match GameManager.board_mode:
                "corner":
                        base += " • " + _loc("gmode_corner")
                "center":
                        base += " • " + _loc("gmode_center")
                "classic":
                        # Option modes live on classic rules but change the setup.
                        if bool(GameManager.match_options.get("preplaced", false)):
                                base += " • " + _loc("gmode_preplaced")
                        elif bool(GameManager.match_options.get("wall_breaker", false)):
                                base += " • " + _loc("gmode_breaker")
        return base


func _challenge_name() -> String:
        var meta := GameManager.load_challenge_meta(GameManager.current_level)
        if meta.is_empty():
                return GameManager.current_level
        var name: Dictionary = meta.get("name", {})
        return str(name.get(L.locale, name.get("fa", GameManager.current_level)))


func _maybe_auto_select() -> void:
        var sm := get_node_or_null("/root/SaveManager")
        var guide := true
        if sm != null and sm.has_method("get_setting"):
                guide = bool(sm.get_setting("guide_enabled", true))
        if not guide or not _game_ui_ready or not GameManager.is_game_active():
                return
        var player := TurnManager.current_player
        if PlayerManager.is_human(player) and player != _selected_for_player:
                _selected_for_player = player
                board.set_selection(GameManager.get_legal_moves(player), GameManager.get_pawn(player))


func _diff_label() -> String:
        match GameManager.difficulty:
                "easy":
                        return _loc("difficulty_easy")
                "hard":
                        return _loc("difficulty_hard")
        return _loc("difficulty_medium")


func _loc_err(code: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("err"):
                return l.err(code)
        return code


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key
