# OptionPickerDialog — reusable modal list picker.
#
# Used for the real in-app choosers: AI difficulty, training lessons and
# challenge scenarios. Every option is a real selectable row (title +
# optional subtitle + optional badge); picking emits `picked(index)`.
class_name OptionPickerDialog
extends Control

signal picked(index: int)
signal cancelled

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

var _card: PanelContainer
var _title: Label
var _note: Label
var _list: VBoxContainer
var _close: Button


func _init() -> void:
        theme = TB.shared()
        set_anchors_preset(Control.PRESET_FULL_RECT)
        mouse_filter = Control.MOUSE_FILTER_STOP
        visible = false
        process_mode = Node.PROCESS_MODE_ALWAYS

        var dim := ColorRect.new()
        dim.color = Color(0, 0, 0, 0.62)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(dim)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        _card = PanelContainer.new()
        _card.theme_type_variation = "DarkPanel"
        center.add_child(_card)

        var vb := VBoxContainer.new()
        vb.custom_minimum_size = Vector2(480, 0)
        vb.add_theme_constant_override("separation", 12)
        _card.add_child(vb)

        _title = W.label("", "Subtitle")
        vb.add_child(_title)

        _note = W.label("", "Caption")
        _note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _note.visible = false
        vb.add_child(_note)

        var scroll := ScrollContainer.new()
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        scroll.custom_minimum_size = Vector2(0, 0)
        vb.add_child(scroll)

        _list = VBoxContainer.new()
        _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _list.add_theme_constant_override("separation", 8)
        scroll.add_child(_list)

        _close = W.button("", "BtnGhost")
        _close.custom_minimum_size = Vector2(0, 50)
        _close.pressed.connect(func() -> void:
                visible = false
                cancelled.emit())
        vb.add_child(_close)


## options: [{title, subtitle?, badge?, disabled?, icon?}] — plain dicts.
func open(title_text: String, options: Array, close_label: String, note := "") -> void:
        _title.text = title_text
        _note.text = note
        _note.visible = not note.is_empty()
        _close.text = close_label
        for child in _list.get_children():
                child.queue_free()
        var index := 0
        for option in options:
                _list.add_child(_option_row(index, option))
                index += 1
        visible = true
        _card.pivot_offset = _card.size * 0.5
        _card.scale = Vector2(0.85, 0.85)
        _card.modulate.a = 0.0
        var tw := create_tween().set_parallel()
        tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
        tw.tween_property(_card, "scale", Vector2.ONE, 0.22)
        tw.tween_property(_card, "modulate:a", 1.0, 0.15)


func _option_row(index: int, option: Dictionary) -> Button:
        var row := W.button("", "BtnGhost")
        row.custom_minimum_size = Vector2(0, 64)
        row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.disabled = bool(option.get("disabled", false))
        row.focus_mode = Control.FOCUS_NONE

        var hb := HBoxContainer.new()
        hb.set_anchors_preset(Control.PRESET_FULL_RECT)
        hb.offset_left = 14
        hb.offset_right = -14
        hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
        hb.add_theme_constant_override("separation", 10)
        row.add_child(hb)

        var vb := VBoxContainer.new()
        vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        vb.alignment = BoxContainer.ALIGNMENT_CENTER
        vb.add_theme_constant_override("separation", 2)
        vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
        hb.add_child(vb)

        var title := W.label(str(option.get("title", "")), "Body", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(title)

        var subtitle := str(option.get("subtitle", ""))
        if not subtitle.is_empty():
                var sub := W.label(subtitle, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
                sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
                vb.add_child(sub)

        var badge_text := str(option.get("badge", ""))
        if not badge_text.is_empty():
                var b := W.badge(badge_text, TB.COL_GOLD if bool(option.get("gold_badge", false)) else TB.COL_PURPLE)
                b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
                hb.add_child(b)

        row.pressed.connect(func() -> void:
                visible = false
                picked.emit(index))
        return row


## Convenience for tests: number of rows currently offered.
func option_count() -> int:
        var n := 0
        for child in _list.get_children():
                if child is Button and not child.is_queued_for_deletion():
                        n += 1
        return n
