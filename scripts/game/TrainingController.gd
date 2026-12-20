# TrainingController — runtime tutor for the Training mode.
#
# Lives under the Main scene (created in code by MainController). It owns:
#   - the lesson banner (title, guidance text, live progress line)
#   - the lesson policy gate (which action types the lesson allows)
#   - completion detection through TrainingLessons.check()
#
# The banner is a real overlay control: compact panel anchored below the
# HUD cards, mouse-transparent so board input keeps working.
class_name TrainingController
extends Node

signal lesson_started(lesson: Dictionary)
signal lesson_completed(lesson: Dictionary)
signal lesson_feedback(text: String)

const TL := preload("res://scripts/game/TrainingLessons.gd")
const Rules := preload("res://scripts/game/QuoridorRules.gd")
const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

var active := false
var lesson := {}
var baseline := 0
var _banner: PanelContainer
var _title_label: Label
var _text_label: Label
var _progress_label: Label
var _hint := ""


# ----------------------------------------------------------------- lifecycle

func start_lesson(id: String) -> bool:
        var spec := TL.lesson(id)
        if spec.is_empty():
                return false
        lesson = spec
        # Build the real initial state to measure the lesson baseline.
        var initial := _create_state(spec["setup"])
        baseline = TL.baseline_for(id, initial)
        active = true
        _hint = _loc(str(lesson.get("hint_key", "")))
        _rebuild_banner()
        lesson_started.emit(lesson)
        return true


func stop() -> void:
        active = false
        lesson = {}
        if _banner != null:
                _banner.visible = false


## The layout handed to GameManager.start_match for this lesson.
func current_layout() -> Dictionary:
        return lesson.get("setup", {}) if not lesson.is_empty() else {}


func current_lesson_id() -> String:
        return str(lesson.get("id", "")) if not lesson.is_empty() else ""


# ------------------------------------------------------------------- policy

func allows_move() -> bool:
        return active and bool(lesson.get("allow_move", false))


func allows_wall() -> bool:
        return active and bool(lesson.get("allow_wall", false))


## Localized rejection text for a disallowed action type.
func rejection_text(action_type: String) -> String:
        if action_type == "wall":
                return _loc("train_locked_wall")
        return _loc("train_locked_move")


func hint_text() -> String:
        return _hint


# ----------------------------------------------------------------- progress

## Called by MainController after every successful human action in training.
func on_action_applied(state: Dictionary) -> void:
        if not active or lesson.is_empty():
                return
        var result := TL.check(str(lesson.get("id", "")), state, baseline)
        if not str(result.get("progress", "")).is_empty():
                var left := int(result.get("steps", 0))
                _progress_label.text = "%s: %s" % [_loc("train_remaining"), _num(left)]
        if bool(result.get("done", false)):
                active = false
                var sm := get_node_or_null("/root/SaveManager")
                if sm != null and sm.has_method("mark_training_lesson"):
                        sm.mark_training_lesson(str(lesson.get("id", "")))
                lesson_completed.emit(lesson)


func next_incomplete_lesson_id() -> String:
        var done: Array = []
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null:
                done = sm.stats.get("training_lessons", [])
        for id in TL.ORDER:
                if not (id in done):
                        return id
        return ""


# -------------------------------------------------------------------- banner

func _rebuild_banner() -> void:
        if _banner != null and is_instance_valid(_banner):
                _banner.queue_free()
        _banner = PanelContainer.new()
        _banner.theme = TB.shared()
        _banner.theme_type_variation = "DarkPanel"
        _banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
        _banner.offset_left = 16
        _banner.offset_right = -16
        _banner.offset_top = 196
        _banner.mouse_filter = Control.MOUSE_FILTER_IGNORE

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 4)
        vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _banner.add_child(vb)

        var head := HBoxContainer.new()
        head.mouse_filter = Control.MOUSE_FILTER_IGNORE
        head.add_theme_constant_override("separation", 8)
        vb.add_child(head)

        var badge := W.badge("%s %s / %s" % [
                _num(TL.lesson_number(str(lesson.get("id", "")))),
                "/", _num(TL.ORDER.size())])
        badge.modulate = Color(1, 1, 1, 0.95)
        head.add_child(badge)

        _title_label = W.label(_loc(str(lesson.get("title_key", ""))), "Subtitle",
                HORIZONTAL_ALIGNMENT_LEFT)
        _title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        head.add_child(_title_label)

        _text_label = W.label(_loc(str(lesson.get("text_key", ""))), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT)
        _text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _text_label.custom_minimum_size = Vector2(0, 30)
        vb.add_child(_text_label)

        _progress_label = W.label("", "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(_progress_label)

        _banner.visible = true


func ensure_banner_parent(parent: Control) -> void:
        if _banner == null or not is_instance_valid(_banner):
                return
        if _banner.get_parent() == parent:
                return
        if _banner.get_parent() != null:
                _banner.get_parent().remove_child(_banner)
        parent.add_child(_banner)


func show_banner() -> void:
        if _banner != null and is_instance_valid(_banner):
                _banner.visible = true


func hide_banner() -> void:
        if _banner != null and is_instance_valid(_banner):
                _banner.visible = false


func _num(value: int) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("num"):
                return l.num(value)
        return str(value)


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


static func _create_state(setup: Dictionary) -> Dictionary:
        return Rules.create_game({"layout": setup})
