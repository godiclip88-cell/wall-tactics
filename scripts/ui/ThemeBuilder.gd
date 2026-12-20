# ThemeBuilder — the WALL TACTICS visual identity, built in code.
#
# Style: modern, minimal, soft-3D. Blue / red / white / purple palette,
# soft shadows, rounded prominent buttons, readable Vazirmatn typography.
# Everything is resolution-independent (design space 720x1280, stretch
# canvas_items), so the theme scales cleanly across Android screens.
class_name ThemeBuilder
extends RefCounted

const FONT_REGULAR := "res://assets/fonts/Vazir-Regular.ttf"
const FONT_BOLD := "res://assets/fonts/Vazir-Bold.ttf"

# ------------------------------------------------------------------ palette
const COL_BG_TOP := Color("1a1f33")
const COL_BG_BOTTOM := Color("221740")
const COL_SURFACE := Color("232a45")
const COL_SURFACE_LIGHT := Color("2b3354")
const COL_CARD := Color(0.137, 0.161, 0.271, 0.96)
const COL_PRIMARY := Color("4c7dff")
const COL_PRIMARY_DEEP := Color("3151c9")
const COL_PURPLE := Color("8b5cf6")
const COL_PURPLE_DEEP := Color("6438d8")
const COL_RED := Color("e85a5a")
const COL_RED_DEEP := Color("c23e3e")
const COL_PAWN_BLUE := Color("4d9fff")
const COL_PAWN_BLUE_DEEP := Color("2c66c4")
const COL_TEXT := Color("f2f4fa")
const COL_TEXT_DIM := Color("9aa3bc")
const COL_TEXT_FAINT := Color("6d7690")
const COL_VALID := Color("43d68d")
const COL_DANGER := Color("ff5a5a")
const COL_GOLD := Color("ffc857")
const COL_SHADOW := Color(0.0, 0.0, 0.05, 0.38)
const COL_WALL := Color("333b5e")
const COL_WALL_EDGE := Color("4c567f")
const COL_FRAME := Color("2e3550")

static var _shared: Theme

const RADIUS_SM := 10
const RADIUS_MD := 16
const RADIUS_LG := 24


static func load_font(path: String) -> Font:
        if ResourceLoader.exists(path):
                var res: Variant = load(path)
                if res is Font:
                        return res
        var sf := SystemFont.new()
        sf.font_names = PackedStringArray(["Vazirmatn", "Noto Sans Arabic", "DejaVu Sans"])
        return sf


## Cached theme instance — assign to every top-level Control because
## CanvasLayer breaks Control theme propagation.
static func shared() -> Theme:
        if _shared == null:
                _shared = build()
        return _shared


static func build() -> Theme:
        var theme := Theme.new()
        var regular := load_font(FONT_REGULAR)
        var bold := load_font(FONT_BOLD)
        theme.default_font = regular
        theme.default_font_size = 17

        # ------------------------------------------------------------ Button
        theme.set_stylebox("normal", "Button", _btn_box(COL_SURFACE_LIGHT, RADIUS_MD))
        theme.set_stylebox("hover", "Button", _btn_box(COL_SURFACE_LIGHT.lightened(0.08), RADIUS_MD))
        theme.set_stylebox("pressed", "Button", _btn_box(COL_SURFACE.darkened(0.15), RADIUS_MD))
        theme.set_stylebox("disabled", "Button", _btn_box(Color("1d2236"), RADIUS_MD))
        theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
        theme.set_color("font_color", "Button", COL_TEXT)
        theme.set_color("font_hover_color", "Button", COL_TEXT)
        theme.set_color("font_pressed_color", "Button", COL_TEXT_DIM)
        theme.set_color("font_disabled_color", "Button", COL_TEXT_FAINT)
        theme.set_font("font", "Button", bold)
        theme.set_font_size("font_size", "Button", 18)

        # Type variations for the distinct button roles.
        _variation(theme, "BtnPrimary", "Button")
        theme.set_stylebox("normal", "BtnPrimary", _btn_box(COL_PRIMARY, RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("hover", "BtnPrimary", _btn_box(COL_PRIMARY.lightened(0.09), RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("pressed", "BtnPrimary", _btn_box(COL_PRIMARY_DEEP, RADIUS_MD))
        theme.set_stylebox("disabled", "BtnPrimary", _btn_box(Color("31394f"), RADIUS_MD))
        theme.set_color("font_pressed_color", "BtnPrimary", Color(1, 1, 1, 0.85))
        theme.set_font_size("font_size", "BtnPrimary", 20)

        _variation(theme, "BtnPurple", "Button")
        theme.set_stylebox("normal", "BtnPurple", _btn_box(COL_PURPLE, RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("hover", "BtnPurple", _btn_box(COL_PURPLE.lightened(0.09), RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("pressed", "BtnPurple", _btn_box(COL_PURPLE_DEEP, RADIUS_MD))
        theme.set_font_size("font_size", "BtnPurple", 20)

        # Big green confirmation button (main-menu "Continue", reference style).
        _variation(theme, "BtnSuccess", "Button")
        theme.set_stylebox("normal", "BtnSuccess", _btn_box(COL_VALID, RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("hover", "BtnSuccess", _btn_box(COL_VALID.lightened(0.09), RADIUS_MD, COL_SHADOW))
        theme.set_stylebox("pressed", "BtnSuccess", _btn_box(COL_VALID.darkened(0.2), RADIUS_MD))
        theme.set_font_size("font_size", "BtnSuccess", 20)

        _variation(theme, "BtnGhost", "Button")
        theme.set_stylebox("normal", "BtnGhost", _ghost_box(RADIUS_MD))
        theme.set_stylebox("hover", "BtnGhost", _ghost_box(RADIUS_MD, true))
        theme.set_stylebox("pressed", "BtnGhost", _ghost_box(RADIUS_MD, true))
        theme.set_stylebox("disabled", "BtnGhost", _ghost_box(RADIUS_MD))
        theme.set_color("font_color", "BtnGhost", COL_TEXT_DIM)
        theme.set_color("font_hover_color", "BtnGhost", COL_TEXT)
        theme.set_font_size("font_size", "BtnGhost", 17)

        _variation(theme, "BtnIcon", "Button")
        theme.set_stylebox("normal", "BtnIcon", _btn_box(COL_SURFACE_LIGHT, RADIUS_SM))
        theme.set_stylebox("hover", "BtnIcon", _btn_box(COL_SURFACE_LIGHT.lightened(0.08), RADIUS_SM))
        theme.set_stylebox("pressed", "BtnIcon", _btn_box(COL_SURFACE.darkened(0.15), RADIUS_SM))
        theme.set_stylebox("disabled", "BtnIcon", _btn_box(Color("1d2236"), RADIUS_SM))
        theme.set_font_size("font_size", "BtnIcon", 18)

        _variation(theme, "BtnDanger", "Button")
        theme.set_stylebox("normal", "BtnDanger", _btn_box(COL_DANGER, RADIUS_MD))
        theme.set_stylebox("hover", "BtnDanger", _btn_box(COL_DANGER.lightened(0.08), RADIUS_MD))
        theme.set_stylebox("pressed", "BtnDanger", _btn_box(COL_RED_DEEP, RADIUS_MD))

        # Bottom segmented action control (Move / Vertical Wall / Horizontal Wall).
        # Same identity as BtnPrimary/BtnGhost but tighter margins so three
        # segments fit side by side on narrow phone screens.
        _variation(theme, "SegOn", "Button")
        theme.set_stylebox("normal", "SegOn", _seg_box(COL_PRIMARY, COL_SHADOW, true))
        theme.set_stylebox("hover", "SegOn", _seg_box(COL_PRIMARY.lightened(0.09), COL_SHADOW, true))
        theme.set_stylebox("pressed", "SegOn", _seg_box(COL_PRIMARY_DEEP, COL_SHADOW, true))
        theme.set_stylebox("disabled", "SegOn", _seg_box(Color("31394f"), COL_SHADOW, true))
        theme.set_color("font_color", "SegOn", Color(1, 1, 1))
        theme.set_color("font_disabled_color", "SegOn", Color(1, 1, 1, 0.5))
        theme.set_font_size("font_size", "SegOn", 16)

        _variation(theme, "SegOff", "Button")
        theme.set_stylebox("normal", "SegOff", _seg_box(Color(1, 1, 1, 0.05), COL_SHADOW, false))
        theme.set_stylebox("hover", "SegOff", _seg_box(Color(1, 1, 1, 0.10), COL_SHADOW, false))
        theme.set_stylebox("pressed", "SegOff", _seg_box(Color(1, 1, 1, 0.10), COL_SHADOW, false))
        theme.set_stylebox("disabled", "SegOff", _seg_box(Color(1, 1, 1, 0.04), COL_SHADOW, false))
        theme.set_color("font_color", "SegOff", COL_TEXT_DIM)
        theme.set_color("font_hover_color", "SegOff", COL_TEXT)
        theme.set_color("font_disabled_color", "SegOff", COL_TEXT_FAINT)
        theme.set_font_size("font_size", "SegOff", 16)

        _variation(theme, "ChipOn", "Button")
        theme.set_stylebox("normal", "ChipOn", _btn_box(COL_PRIMARY, RADIUS_SM))
        theme.set_stylebox("hover", "ChipOn", _btn_box(COL_PRIMARY.lightened(0.08), RADIUS_SM))
        theme.set_stylebox("pressed", "ChipOn", _btn_box(COL_PRIMARY_DEEP, RADIUS_SM))
        theme.set_stylebox("disabled", "ChipOn", _btn_box(Color("31394f"), RADIUS_SM))
        theme.set_font_size("font_size", "ChipOn", 16)

        _variation(theme, "ChipOff", "Button")
        theme.set_stylebox("normal", "ChipOff", _btn_box(Color("2a314d"), RADIUS_SM))
        theme.set_stylebox("hover", "ChipOff", _btn_box(Color("333b5e"), RADIUS_SM))
        theme.set_stylebox("pressed", "ChipOff", _btn_box(Color("232a45"), RADIUS_SM))
        theme.set_stylebox("disabled", "ChipOff", _btn_box(Color("1d2236"), RADIUS_SM))
        theme.set_color("font_color", "ChipOff", COL_TEXT_DIM)
        theme.set_color("font_disabled_color", "ChipOff", COL_TEXT_FAINT)
        theme.set_font_size("font_size", "ChipOff", 16)

        # ------------------------------------------------------------- Label
        _variation(theme, "Title", "Label")
        theme.set_font("font", "Title", bold)
        theme.set_font_size("font_size", "Title", 34)
        theme.set_color("font_color", "Title", COL_TEXT)

        _variation(theme, "Subtitle", "Label")
        theme.set_font("font", "Subtitle", bold)
        theme.set_font_size("font_size", "Subtitle", 21)
        theme.set_color("font_color", "Subtitle", COL_TEXT)

        _variation(theme, "Body", "Label")
        theme.set_font_size("font_size", "Body", 17)
        theme.set_color("font_color", "Body", COL_TEXT)

        _variation(theme, "Caption", "Label")
        theme.set_font_size("font_size", "Caption", 14)
        theme.set_color("font_color", "Caption", COL_TEXT_DIM)

        _variation(theme, "GoldText", "Label")
        theme.set_font("font", "GoldText", bold)
        theme.set_font_size("font_size", "GoldText", 18)
        theme.set_color("font_color", "GoldText", COL_GOLD)

        # ------------------------------------------------- panels and cards
        _variation(theme, "Card", "PanelContainer")
        theme.set_stylebox("panel", "Card", _card_box(COL_CARD, RADIUS_LG))

        _variation(theme, "DarkPanel", "PanelContainer")
        theme.set_stylebox("panel", "DarkPanel", _card_box(Color(0.043, 0.051, 0.09, 0.92), RADIUS_LG))

        _variation(theme, "HudBar", "PanelContainer")
        theme.set_stylebox("panel", "HudBar", _card_box(Color(0.09, 0.105, 0.19, 0.85), RADIUS_MD))

        # -------------------------------------------------------- separators
        theme.set_stylebox("separator", "HSeparator", _sep_box())
        theme.set_stylebox("separator", "VSeparator", _sep_box(true))
        return theme


# ---------------------------------------------------------------- helpers

static func _variation(theme: Theme, name: String, base: String) -> void:
        theme.set_type_variation(name, base)


static func _btn_box(bg: Color, radius: int, shadow := COL_SHADOW) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = bg
        sb.set_corner_radius_all(radius)
        sb.shadow_color = shadow
        sb.shadow_size = 6
        sb.shadow_offset = Vector2(0, 3)
        sb.content_margin_left = 18
        sb.content_margin_right = 18
        sb.content_margin_top = 12
        sb.content_margin_bottom = 12
        return sb


## Stylebox for the segmented action control: compact margins, a glowing
## selected state (border + shadow) and a quiet unselected state.
static func _seg_box(bg: Color, shadow: Color, selected: bool) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = bg
        sb.set_corner_radius_all(RADIUS_MD)
        if selected:
                sb.set_border_width_all(2)
                sb.border_color = Color(1, 1, 1, 0.55)
                sb.shadow_color = Color(COL_PRIMARY.r, COL_PRIMARY.g, COL_PRIMARY.b, 0.45)
                sb.shadow_size = 10
                sb.shadow_offset = Vector2(0, 2)
        else:
                sb.set_border_width_all(1)
                sb.border_color = Color(1, 1, 1, 0.10)
                sb.shadow_color = shadow
                sb.shadow_size = 4
                sb.shadow_offset = Vector2(0, 2)
        sb.content_margin_left = 10
        sb.content_margin_right = 10
        sb.content_margin_top = 10
        sb.content_margin_bottom = 10
        return sb


static func _ghost_box(radius: int, highlight := false) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = Color(1, 1, 1, 0.06) if highlight else Color(1, 1, 1, 0.03)
        sb.set_corner_radius_all(radius)
        sb.set_border_width_all(1)
        sb.border_color = Color(1, 1, 1, 0.14 if highlight else 0.09)
        sb.content_margin_left = 16
        sb.content_margin_right = 16
        sb.content_margin_top = 10
        sb.content_margin_bottom = 10
        return sb


static func _card_box(bg: Color, radius: int) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = bg
        sb.set_corner_radius_all(radius)
        sb.shadow_color = Color(0, 0, 0, 0.35)
        sb.shadow_size = 14
        sb.shadow_offset = Vector2(0, 5)
        sb.content_margin_left = 20
        sb.content_margin_right = 20
        sb.content_margin_top = 16
        sb.content_margin_bottom = 16
        return sb


static func _sep_box(vertical := false) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = Color(1, 1, 1, 0.10)
        if vertical:
                sb.content_margin_left = 1
                sb.content_margin_right = 1
                sb.content_margin_top = 4
                sb.content_margin_bottom = 4
        else:
                sb.content_margin_top = 1
                sb.content_margin_bottom = 1
                sb.content_margin_left = 4
                sb.content_margin_right = 4
        return sb


## Screen background gradient + soft ambient blobs, drawn in one control.
class Backdrop:
        extends Control

        func _draw() -> void:
                # Vertical navy -> purple gradient, drawn as strips (no texture
                # dependency — identical on every renderer and device).
                var steps := 56
                var band := size.y / float(steps) + 1.0
                for i in steps:
                        var t := float(i) / float(steps - 1)
                        draw_rect(Rect2(0.0, size.y * float(i) / float(steps), size.x, band),
                                COL_BG_TOP.lerp(COL_BG_BOTTOM, t))
                # Soft ambient glow blobs (soft-3D depth).
                _blob(Vector2(size.x * 0.15, size.y * 0.12), size.x * 0.42, Color(COL_PURPLE.r, COL_PURPLE.g, COL_PURPLE.b, 0.10))
                _blob(Vector2(size.x * 0.9, size.y * 0.42), size.x * 0.36, Color(COL_PRIMARY.r, COL_PRIMARY.g, COL_PRIMARY.b, 0.08))
                _blob(Vector2(size.x * 0.25, size.y * 0.92), size.x * 0.44, Color(COL_RED.r, COL_RED.g, COL_RED.b, 0.05))


        func _blob(center: Vector2, radius: float, color: Color) -> void:
                var steps := 6
                for i in range(steps, 0, -1):
                        var r := radius * (float(i) / steps)
                        draw_circle(center, r, Color(color.r, color.g, color.b, color.a * (1.0 - float(i) / steps + 0.18)))
