# CharacterArtist — programmatic character / outfit / wall-skin art (v0.5.0).
#
# Pure vector drawing, no binary assets: every player pawn becomes a small
# stylized character (Knight / Warrior / Soldier / Robot / Ninja / Mage) drawn
# in the player's color. Outfits add a visual layer; wall skins re-tint the
# owner's walls while ownership stays readable (red stays reddish, blue blue).
#
# IMPORTANT: cosmetics are presentation-only. Nothing here is consulted by the
# rules engine — selection lives in SaveManager customization settings.
class_name CharacterArtist
extends RefCounted

const TB := preload("res://scripts/ui/ThemeBuilder.gd")

const CHARACTERS := ["knight", "warrior", "soldier", "robot", "ninja", "mage"]
const OUTFITS := ["classic", "armor", "war", "fantasy"]
const WALL_SKINS := ["wood", "dark_wood", "gold", "stone", "metal", "fantasy"]

# Locked cosmetics are visible but marked "به‌زودی" — expandable item system
# with NO real payments.
const LOCKED_CHARACTERS := ["mage"]
const LOCKED_OUTFITS := ["fantasy"]
const LOCKED_SKINS := ["fantasy"]


static func is_locked(kind: String, id: String) -> bool:
        match kind:
                "character":
                        return id in LOCKED_CHARACTERS
                "outfit":
                        return id in LOCKED_OUTFITS
                "wall_skin":
                        return id in LOCKED_SKINS
        return false


## How a skin modifies the owner's wall palette. Ownership stays visible:
## the returned colors are the owner color pushed toward the skin tint.
static func wall_palette(owner: int, skin: String) -> Array:
        var body: Color = TB.COL_RED if owner == 1 else TB.COL_PAWN_BLUE
        var deep: Color = TB.COL_RED_DEEP if owner == 1 else TB.COL_PAWN_BLUE_DEEP
        match skin:
                "dark_wood":
                        body = body.lerp(Color("5a4634"), 0.45)
                        deep = deep.lerp(Color("3a2c1e"), 0.5)
                "gold":
                        body = body.lerp(TB.COL_GOLD, 0.55)
                        deep = deep.lerp(Color("b8860b"), 0.45)
                "stone":
                        body = body.lerp(Color("8f95a6"), 0.55)
                        deep = deep.lerp(Color("565d6e"), 0.5)
                "metal":
                        body = body.lerp(Color("9fb4c9"), 0.5)
                        deep = deep.lerp(Color("4a5866"), 0.5)
                "fantasy":
                        body = body.lerp(TB.COL_PURPLE, 0.5)
                        deep = deep.lerp(TB.COL_PURPLE_DEEP, 0.5)
                _:  # wood (natural) — near the owner color with a warm hint
                        body = body.lerp(Color("b07a4a"), 0.18)
                        deep = deep.lerp(Color("7a4f2c"), 0.22)
        return [body, deep]


# ================================================================== drawing

## Draw a full character inside `rect` of the given canvas item (Control or
## Node2D — both inherit CanvasItem). body/deep are the player colors; the
## head-gear differs per character and the outfit adds chest details.
## Everything scales with rect size.
static func draw_character(canvas: CanvasItem, rect: Rect2, character: String,
                outfit: String, body: Color, deep: Color) -> void:
        var u := minf(rect.size.x, rect.size.y)
        var cx := rect.position.x + rect.size.x * 0.5
        var base := rect.position.y + rect.size.y * 0.86     # feet line
        var head_r := u * 0.19
        var head := Vector2(cx, base - u * 0.58)
        var body_rect := Rect2(cx - u * 0.20, base - u * 0.42, u * 0.40, u * 0.40)

        # Ground shadow.
        canvas.draw_circle(Vector2(cx, base + u * 0.03), u * 0.24, Color(0, 0, 0.05, 0.20))

        # Legs.
        var leg_w := u * 0.09
        canvas.draw_rect(Rect2(cx - u * 0.14, base - u * 0.10, leg_w, u * 0.12), deep)
        canvas.draw_rect(Rect2(cx + u * 0.05, base - u * 0.10, leg_w, u * 0.12), deep)

        # Torso (tunic) with a darker base edge.
        var tunic := StyleBoxFlat.new()
        tunic.bg_color = body
        tunic.set_corner_radius_all(u * 0.08)
        canvas.draw_style_box(tunic, body_rect)
        canvas.draw_rect(Rect2(body_rect.position.x, body_rect.end.y - u * 0.05,
                body_rect.size.x, u * 0.05), Color(deep.r, deep.g, deep.b, 0.8))

        # Outfit layer (chest details only — never affects gameplay).
        _draw_outfit(canvas, outfit, body_rect, u, deep, body)

        # Head.
        canvas.draw_circle(head, head_r, Color("f6d7b0"))
        # Face hint: two eyes (skip for robot — visor — and ninja — hood).
        if character != "robot" and character != "ninja":
                var eye := Color(0.15, 0.16, 0.2)
                canvas.draw_circle(head + Vector2(-head_r * 0.35, -head_r * 0.05), head_r * 0.10, eye)
                canvas.draw_circle(head + Vector2(head_r * 0.35, -head_r * 0.05), head_r * 0.10, eye)

        # Character head-gear.
        match character:
                "knight":
                        _helmet(canvas, head, head_r, deep, body)
                        _plume(canvas, head, head_r, body)
                "warrior":
                        _horned_helm(canvas, head, head_r, deep)
                "soldier":
                        _cap(canvas, head, head_r, deep)
                "robot":
                        _robot_head(canvas, head, head_r, body, deep)
                "ninja":
                        _hood(canvas, head, head_r, deep, body)
                "mage":
                        _wizard_hat(canvas, head, head_r, deep, body)
                        _beard(canvas, head, head_r)
                _:
                        _helmet(canvas, head, head_r, deep, body)


static func _draw_outfit(canvas: CanvasItem, outfit: String, torso: Rect2, u: float,
                deep: Color, body: Color) -> void:
        match outfit:
                "armor":
                        # Chest plate bands + rivets.
                        var band := Color(deep.r, deep.g, deep.b, 0.9)
                        canvas.draw_rect(Rect2(torso.position.x, torso.position.y + torso.size.y * 0.28,
                                torso.size.x, u * 0.05), band)
                        canvas.draw_rect(Rect2(torso.position.x, torso.position.y + torso.size.y * 0.55,
                                torso.size.x, u * 0.05), band)
                        for i in 3:
                                var rx := torso.position.x + torso.size.x * (0.2 + 0.3 * i)
                                canvas.draw_circle(Vector2(rx, torso.position.y + torso.size.y * 0.42),
                                        u * 0.025, Color(1, 1, 1, 0.65))
                "war":
                        # Cross strap + belt.
                        var strap := Color(deep.r, deep.g, deep.b, 0.85)
                        canvas.draw_line(torso.position + Vector2(u * 0.02, u * 0.04),
                                torso.end - Vector2(u * 0.02, u * 0.10), strap, u * 0.045, true)
                        canvas.draw_rect(Rect2(torso.position.x, torso.end.y - u * 0.09,
                                torso.size.x, u * 0.045), Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9))
                "fantasy":
                        # Rune dot + trim.
                        canvas.draw_circle(torso.position + torso.size * 0.5, u * 0.05,
                                Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9))
                        canvas.draw_rect(Rect2(torso.position.x, torso.position.y,
                                torso.size.x, u * 0.035), Color(1, 1, 1, 0.35))
                _:  # classic — plain tunic trim
                        canvas.draw_rect(Rect2(torso.position.x, torso.position.y,
                                torso.size.x, u * 0.04), Color(deep.r, deep.g, deep.b, 0.7))


static func _helmet(canvas: CanvasItem, head: Vector2, r: float, deep: Color, body: Color) -> void:
        var dome := Rect2(head + Vector2(-r * 1.06, -r * 1.12), Vector2(r * 2.12, r * 1.30))
        var sb := StyleBoxFlat.new()
        sb.bg_color = deep
        sb.corner_radius_top_left = r
        sb.corner_radius_top_right = r
        sb.corner_radius_bottom_left = r * 0.2
        sb.corner_radius_bottom_right = r * 0.2
        canvas.draw_style_box(sb, dome)
        # Nose guard.
        canvas.draw_rect(Rect2(head + Vector2(-r * 0.10, -r * 0.35), Vector2(r * 0.2, r * 0.8)),
                Color(deep.r, deep.g, deep.b, 0.9))


static func _plume(canvas: CanvasItem, head: Vector2, r: float, body: Color) -> void:
        canvas.draw_colored_polygon(PackedVector2Array([
                head + Vector2(0, -r * 1.05),
                head + Vector2(-r * 0.22, -r * 1.55),
                head + Vector2(r * 0.16, -r * 1.62),
                head + Vector2(r * 0.30, -r * 1.02),
        ]), body)


static func _horned_helm(canvas: CanvasItem, head: Vector2, r: float, deep: Color) -> void:
        var band := Rect2(head + Vector2(-r * 1.05, -r * 1.10), Vector2(r * 2.10, r * 0.55))
        canvas.draw_rect(band, deep)
        for side in [-1.0, 1.0]:
                var tip := head + Vector2(side * r * 1.5, -r * 1.5)
                var root := head + Vector2(side * r * 0.95, -r * 0.9)
                canvas.draw_colored_polygon(PackedVector2Array([
                        root + Vector2(0, -r * 0.2), tip, root + Vector2(0, r * 0.2),
                ]), Color("e8d9b5"))


static func _cap(canvas: CanvasItem, head: Vector2, r: float, deep: Color) -> void:
        canvas.draw_rect(Rect2(head + Vector2(-r * 1.02, -r * 1.15), Vector2(r * 2.04, r * 0.62)), deep)
        canvas.draw_rect(Rect2(head + Vector2(-r * 1.02, -r * 0.62), Vector2(r * 1.45, r * 0.16)),
                Color(deep.r, deep.g, deep.b, 0.8))


static func _robot_head(canvas: CanvasItem, head: Vector2, r: float, body: Color, deep: Color) -> void:
        var sq := Rect2(head + Vector2(-r * 0.95, -r * 1.0), Vector2(r * 1.9, r * 1.8))
        var sb := StyleBoxFlat.new()
        sb.bg_color = body.lerp(Color("c9d4e4"), 0.35)
        sb.set_corner_radius_all(r * 0.3)
        canvas.draw_style_box(sb, sq)
        # Visor.
        canvas.draw_rect(Rect2(head + Vector2(-r * 0.7, -r * 0.5), Vector2(r * 1.4, r * 0.42)),
                Color(0.10, 0.14, 0.22, 0.95))
        # Antenna.
        canvas.draw_line(head + Vector2(0, -r * 1.0), head + Vector2(0, -r * 1.55), deep, r * 0.10, true)
        canvas.draw_circle(head + Vector2(0, -r * 1.62), r * 0.16, body)


static func _hood(canvas: CanvasItem, head: Vector2, r: float, deep: Color, body: Color) -> void:
        var hood := StyleBoxFlat.new()
        hood.bg_color = deep
        hood.set_corner_radius_all(r * 0.9)
        canvas.draw_style_box(hood, Rect2(head + Vector2(-r * 1.12, -r * 1.15),
                Vector2(r * 2.24, r * 2.05)))
        # Eye slit.
        canvas.draw_rect(Rect2(head + Vector2(-r * 0.62, -r * 0.28), Vector2(r * 1.24, r * 0.34)),
                Color(0.07, 0.08, 0.12, 0.95))
        canvas.draw_circle(head + Vector2(-r * 0.28, -r * 0.11), r * 0.07, Color(1, 1, 1, 0.85))
        canvas.draw_circle(head + Vector2(r * 0.28, -r * 0.11), r * 0.07, Color(1, 1, 1, 0.85))
        # Headband tails.
        canvas.draw_line(head + Vector2(r * 1.1, -r * 0.1), head + Vector2(r * 1.7, r * 0.2), body, r * 0.12, true)


static func _wizard_hat(canvas: CanvasItem, head: Vector2, r: float, deep: Color, body: Color) -> void:
        canvas.draw_colored_polygon(PackedVector2Array([
                head + Vector2(-r * 1.25, -r * 0.72),
                head + Vector2(r * 1.25, -r * 0.72),
                head + Vector2(r * 0.15, -r * 2.1),
        ]), deep)
        canvas.draw_rect(Rect2(head + Vector2(-r * 1.35, -r * 0.86), Vector2(r * 2.7, r * 0.24)), body)


static func _beard(canvas: CanvasItem, head: Vector2, r: float) -> void:
        canvas.draw_colored_polygon(PackedVector2Array([
                head + Vector2(-r * 0.55, r * 0.25),
                head + Vector2(r * 0.55, r * 0.25),
                head + Vector2(0, r * 1.15),
        ]), Color("e8e4da"))
