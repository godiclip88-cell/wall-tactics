# WallManager — wall geometry & presentation helpers (validation lives in
# QuoridorRules; this module owns pixel-space geometry and tap -> anchor mapping).
class_name WallManager
extends RefCounted

const WALL_THICKNESS := 10.0


## Pixel rect of a wall inside the board area.
## H(x, y): horizontal segment on the line between rows y/y+1, spanning cols x..x+1
## V(x, y): vertical segment on the line between cols x/x+1, spanning rows y..y+1
static func wall_rect(anchor: Vector2i, orientation: String, cell: float, origin: Vector2) -> Rect2:
	var t := WALL_THICKNESS
	if orientation == "H":
		return Rect2(
			origin + Vector2(anchor.x * cell, (anchor.y + 1) * cell - t * 0.5),
			Vector2(cell * 2.0, t)
		)
	return Rect2(
		origin + Vector2((anchor.x + 1) * cell - t * 0.5, anchor.y * cell),
		Vector2(t, cell * 2.0)
	)


## Map a tap position (board-local pixels) to the nearest wall anchor (0..7).
## Both orientations anchor on the 2x2 cell block whose center intersection
## is nearest to the tap.
static func anchor_from_point(local: Vector2, cell: float) -> Vector2i:
	var ax := clampi(roundi(local.x / cell) - 1, 0, 7)
	var ay := clampi(roundi(local.y / cell) - 1, 0, 7)
	return Vector2i(ax, ay)


static func orientation_label(o: String) -> String:
	return "افقی" if o == "H" else "عمودی"
