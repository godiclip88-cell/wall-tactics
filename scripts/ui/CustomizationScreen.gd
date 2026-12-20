# CustomizationScreen — characters / outfits / wall skins (v0.5.0).
#
# Per-player cosmetic profile (red & blue handled separately; blue is also
# the computer's look in AI modes). Everything is presentation-only and
# persisted through SaveManager settings; locked items are visible but
# marked "به‌زودی" — an expandable item system with NO real payments.
class_name CustomizationScreen
extends Control

signal back_requested
signal saved

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const CA := preload("res://scripts/ui/CharacterArtist.gd")

var edit_player := 1

var _content: VBoxContainer
var _chip_p1: Button
var _chip_p2: Button
var _preview: CharacterPreview
var _rows := {}      # kind -> {chips: [Button], ids: [String]}
var _note: Label


func _ready() -> void:
        theme = TB.shared()
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


func _build() -> void:
        for child in get_children():
                child.queue_free()

        var margin := MarginContainer.new()
        margin.set_anchors_preset(Control.PRESET_FULL_RECT)
        margin.add_theme_constant_override("margin_left", 24)
        margin.add_theme_constant_override("margin_right", 24)
        margin.add_theme_constant_override("margin_top", 16)
        margin.add_theme_constant_override("margin_bottom", 20)
        add_child(margin)

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 12)
        margin.add_child(vb)

        # ---- header
        var head := HBoxContainer.new()
        head.add_theme_constant_override("separation", 12)
        vb.add_child(head)
        var back := W.icon_button(W.Icon.BACK, 52)
        back.pressed.connect(func() -> void: back_requested.emit())
        head.add_child(back)
        var title := W.label(_loc("customize_title"), "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        head.add_child(title)

        var scroll := ScrollContainer.new()
        scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        vb.add_child(scroll)

        _content = VBoxContainer.new()
        _content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _content.add_theme_constant_override("separation", 10)
        scroll.add_child(_content)

        # ---- player switch
        var player_row := HBoxContainer.new()
        player_row.add_theme_constant_override("separation", 10)
        _content.add_child(player_row)
        _chip_p1 = W.button(_loc("customize_player_red"), "ChipOff")
        _chip_p1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _chip_p1.custom_minimum_size = Vector2(0, 54)
        _chip_p2 = W.button(_loc("customize_player_blue"), "ChipOff")
        _chip_p2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _chip_p2.custom_minimum_size = Vector2(0, 54)
        player_row.add_child(_chip_p1)
        player_row.add_child(_chip_p2)
        _chip_p1.pressed.connect(func() -> void:
                edit_player = 1
                _refresh())
        _chip_p2.pressed.connect(func() -> void:
                edit_player = 2
                _refresh())

        # ---- preview
        var preview_card := W.card()
        _content.add_child(preview_card)
        var pv := HBoxContainer.new()
        pv.add_theme_constant_override("separation", 16)
        preview_card.add_child(pv)
        _preview = CharacterPreview.new()
        _preview.custom_minimum_size = Vector2(140, 150)
        pv.add_child(_preview)
        var pv_text := VBoxContainer.new()
        pv_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        pv_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        pv_text.add_theme_constant_override("separation", 6)
        pv.add_child(pv_text)
        _note = W.label(_loc("customize_note"), "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        _note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        pv_text.add_child(_note)

        # ---- pickers
        _rows["character"] = _picker_row(_loc("customize_characters"),
                CA.CHARACTERS, "character", "char_%s")
        _rows["outfit"] = _picker_row(_loc("customize_outfits"),
                CA.OUTFITS, "outfit", "outfit_%s")
        _rows["wall_skin"] = _picker_row(_loc("customize_wall_skins"),
                CA.WALL_SKINS, "wall_skin", "skin_%s")

        _refresh()


## One labelled row of chip buttons; locked items carry a "قفل" badge and
## ignore presses (no purchases — they are simply not available yet).
func _picker_row(label_text: String, ids: Array, kind: String, key_fmt: String) -> Dictionary:
        var wrap := VBoxContainer.new()
        wrap.add_theme_constant_override("separation", 6)
        _content.add_child(wrap)
        var lbl := W.label(label_text, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        wrap.add_child(lbl)

        var grid := GridContainer.new()
        grid.columns = 3
        grid.add_theme_constant_override("h_separation", 8)
        grid.add_theme_constant_override("v_separation", 8)
        wrap.add_child(grid)

        var chips: Array = []
        for id in ids:
                var locked := CA.is_locked(kind, str(id))
                var b := W.button(_loc(key_fmt % id), "ChipOff")
                b.custom_minimum_size = Vector2(0, 50)
                b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                if locked:
                        b.disabled = true
                        b.text = "%s (%s)" % [_loc(key_fmt % id), _loc("item_locked")]
                var item_id := str(id)
                b.pressed.connect(func() -> void:
                        _pick(kind, item_id))
                grid.add_child(b)
                chips.append(b)
        return {"chips": chips, "ids": ids, "kind": kind}


func _pick(kind: String, id: String) -> void:
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("set_customization"):
                sm.set_customization(edit_player, kind, id)
        AudioManager.play("select")
        saved.emit()
        _refresh()


func _refresh() -> void:
        if _chip_p1 == null:
                return
        _chip_p1.theme_type_variation = "ChipOn" if edit_player == 1 else "ChipOff"
        _chip_p2.theme_type_variation = "ChipOn" if edit_player == 2 else "ChipOff"
        var sm := get_node_or_null("/root/SaveManager")
        var custom := {"character": "knight", "outfit": "classic", "wall_skin": "wood"}
        if sm != null and sm.has_method("get_customization"):
                custom = sm.get_customization(edit_player)
        _preview.pid = edit_player
        _preview.character = str(custom.get("character", "knight"))
        _preview.outfit = str(custom.get("outfit", "classic"))
        _preview.wall_skin = str(custom.get("wall_skin", "wood"))
        _preview.queue_redraw()
        for kind in _rows.keys():
                var row: Dictionary = _rows[kind]
                var current := str(custom.get(kind, ""))
                for i in row["chips"].size():
                        var chip: Button = row["chips"][i]
                        var id := str(row["ids"][i])
                        if not chip.disabled:
                                chip.theme_type_variation = "ChipOn" if id == current else "ChipOff"


# ---------------------------------------------------------------- preview

class CharacterPreview:
        extends Control

        var pid := 1
        var character := "knight"
        var outfit := "classic"
        var wall_skin := "wood"

        func _draw() -> void:
                var body := TB.COL_RED if pid == 1 else TB.COL_PAWN_BLUE
                var deep := TB.COL_RED_DEEP if pid == 1 else TB.COL_PAWN_BLUE_DEEP
                # Character standing on a small board tile.
                var tile := Rect2(Vector2(size.x * 0.12, size.y * 0.72),
                        Vector2(size.x * 0.76, size.y * 0.24))
                var tsb := StyleBoxFlat.new()
                tsb.bg_color = Color("e3e7f2")
                tsb.set_corner_radius_all(8)
                draw_style_box(tsb, tile)
                var sample := Rect2(Vector2(size.x * 0.06, size.y * 0.05),
                        Vector2(size.x * 0.88, size.y * 0.72))
                CharacterArtist.draw_character(self, sample, character, outfit, body, deep)
                # Wall swatch with the selected skin in the player's palette.
                var palette: Array = CharacterArtist.wall_palette(pid, wall_skin)
                var wsb := StyleBoxFlat.new()
                wsb.bg_color = palette[0]
                wsb.set_corner_radius_all(4)
                wsb.shadow_color = Color(0, 0, 0, 0.3)
                wsb.shadow_size = 4
                draw_style_box(wsb, Rect2(Vector2(size.x * 0.12, size.y * 0.82),
                        Vector2(size.x * 0.76, size.y * 0.10)))


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key
