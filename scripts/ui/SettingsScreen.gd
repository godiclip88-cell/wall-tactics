# SettingsScreen — user preferences, all persisted via SaveManager.
#
# Rows: language (fa/en), sound, AI difficulty, undo toggle, move guide,
# reset progress (with confirm dialog). Every control writes through to
# SaveManager immediately; language changes rebuild all screens.
class_name SettingsScreen
extends Control

signal back_requested

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

var _dialog: W.ConfirmDialog
var _content: VBoxContainer


func _ready() -> void:
        theme = TB.shared()
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


func _build() -> void:
        for child in get_children():
                child.queue_free()

        _content = VBoxContainer.new()
        _content.set_anchors_preset(Control.PRESET_FULL_RECT)
        var margin := MarginContainer.new()
        margin.set_anchors_preset(Control.PRESET_FULL_RECT)
        margin.add_theme_constant_override("margin_left", 28)
        margin.add_theme_constant_override("margin_right", 28)
        margin.add_theme_constant_override("margin_top", 18)
        margin.add_theme_constant_override("margin_bottom", 24)
        add_child(margin)
        margin.add_child(_content)
        _content.add_theme_constant_override("separation", 12)

        # ---- header
        var header := HBoxContainer.new()
        _content.add_child(header)
        var back := W.icon_button(W.Icon.BACK, 50)
        back.pressed.connect(func() -> void: back_requested.emit())
        header.add_child(back)
        var title := W.label(_loc("settings_title"), "Title")
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        header.add_child(title)

        _content.add_child(W.spacer(true, 4))

        # ---- language
        var locale := "fa"
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("get_setting"):
                locale = str(sm.get_setting("locale", "fa"))
        _content.add_child(_row_card(_loc("settings_language"), [
                [_loc("language_fa"), locale == "fa", func() -> void: _set_locale("fa")],
                [_loc("language_en"), locale == "en", func() -> void: _set_locale("en")],
        ]))

        # ---- sound
        var sound := true
        if sm != null and sm.has_method("get_setting"):
                sound = bool(sm.get_setting("sound", true))
        _content.add_child(_row_card(_loc("settings_sound"), [
                [_loc("on"), sound, func() -> void: _set_setting("sound", true)],
                [_loc("off"), not sound, func() -> void: _set_setting("sound", false)],
        ]))

        # ---- difficulty
        var difficulty := "medium"
        if sm != null and sm.has_method("get_setting"):
                difficulty = str(sm.normalize_difficulty(str(sm.get_setting("difficulty", "medium"))))
        _content.add_child(_row_card(_loc("settings_difficulty"), [
                [_loc("difficulty_easy"), difficulty == "easy", func() -> void: _set_setting("difficulty", "easy")],
                [_loc("difficulty_medium"), difficulty == "medium", func() -> void: _set_setting("difficulty", "medium")],
                [_loc("difficulty_hard"), difficulty == "hard", func() -> void: _set_setting("difficulty", "hard")],
        ]))

        # ---- undo
        var undo := true
        if sm != null and sm.has_method("get_setting"):
                undo = bool(sm.get_setting("undo_enabled", true))
        _content.add_child(_row_card(_loc("settings_undo"), [
                [_loc("on"), undo, func() -> void: _set_setting("undo_enabled", true)],
                [_loc("off"), not undo, func() -> void: _set_setting("undo_enabled", false)],
        ]))

        # ---- move guide
        var guide := true
        if sm != null and sm.has_method("get_setting"):
                guide = bool(sm.get_setting("guide_enabled", true))
        _content.add_child(_row_card(_loc("settings_guide"), [
                [_loc("on"), guide, func() -> void: _set_setting("guide_enabled", true)],
                [_loc("off"), not guide, func() -> void: _set_setting("guide_enabled", false)],
        ]))

        _content.add_child(W.spacer(true, 10))

        # ---- reset progress
        var reset := W.button(_loc("settings_reset"), "BtnDanger")
        reset.custom_minimum_size = Vector2(0, 56)
        reset.pressed.connect(_ask_reset)
        _content.add_child(reset)

        # ---- confirm dialog
        _dialog = W.ConfirmDialog.new()
        _dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
        add_child(_dialog)
        _dialog.decided.connect(func(confirmed: bool) -> void:
                if confirmed:
                        if sm != null and sm.has_method("reset_stats"):
                                sm.reset_stats()
                        _toast(_loc("toast_progress_reset"))
        )


func _row_card(title: String, options: Array) -> PanelContainer:
        var card := W.card()
        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 8)
        card.add_child(vb)
        var lbl := W.label(title, "Body", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(lbl)
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 8)
        vb.add_child(row)
        for option in options:
                var text: String = option[0]
                var selected: bool = option[1]
                var action: Callable = option[2]
                var chip := W.button(text, "ChipOn" if selected else "ChipOff")
                chip.custom_minimum_size = Vector2(0, 46)
                chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                chip.disabled = selected
                chip.pressed.connect(action)
                row.add_child(chip)
        return card


func _set_setting(key: String, value: Variant) -> void:
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("set_setting"):
                sm.set_setting(key, value)
        AudioManager.play("click")
        _toast(_loc("toast_settings_saved"))
        _build()


func _set_locale(value: String) -> void:
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("set_setting"):
                sm.set_setting("locale", value)
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("set_locale"):
                l.set_locale(value)


func _ask_reset() -> void:
        _dialog.open(_loc("reset_confirm_title"), _loc("reset_confirm_text"),
                _loc("yes"), _loc("no"))


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


func _toast(text: String) -> void:
        # Toasts are routed through the app shell when available.
        var main := get_node_or_null("/root/Main")
        if main != null and main.has_method("toast"):
                main.toast(text)
