extends RefCounted
## The one look for every control: dark stone panels, gold trim.

const STONE := Color(0.10, 0.09, 0.11, 0.88)
const STONE_LIGHT := Color(0.20, 0.17, 0.18, 0.95)
const GOLD := Color(0.84, 0.64, 0.24)
const CREAM := Color(0.94, 0.90, 0.80)


static func box(fill: Color, border: Color = Color.TRANSPARENT, width: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	if border.a > 0:
		style.border_color = border
		style.set_border_width_all(width)
	return style


static func build() -> Theme:
	var theme := Theme.new()
	theme.set_stylebox("panel", "PanelContainer", box(STONE, GOLD.darkened(0.5)))
	theme.set_stylebox("panel", "TooltipPanel", box(STONE_LIGHT, GOLD))
	theme.set_stylebox("normal", "Button", box(STONE_LIGHT, GOLD.darkened(0.35)))
	theme.set_stylebox("hover", "Button", box(STONE_LIGHT.lightened(0.12), GOLD))
	theme.set_stylebox("pressed", "Button", box(GOLD.darkened(0.55), GOLD))
	theme.set_stylebox("disabled", "Button", box(Color(0.1, 0.1, 0.11, 0.8), Color(0.3, 0.28, 0.26)))
	theme.set_stylebox("focus", "Button", box(Color.TRANSPARENT, CREAM, 1))
	theme.set_color("font_color", "Button", CREAM)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	theme.set_constant("outline_size", "Label", 4)
	return theme
