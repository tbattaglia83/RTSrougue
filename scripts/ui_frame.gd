class_name UIFrame
extends StyleBox
## A frame made from a rendered picture: corners keep their size, sides and middle stretch.
## The pictures are drawn at twice the size of the 1600 x 900 screen, so that they are sharp on big ones.

## name -> [left, top, right, bottom that must not stretch, padding: left, top, right, bottom], in screen units
const CUTS := {
	"panel": [60, 60, 60, 60, 44, 40, 44, 40], "inset": [16, 16, 16, 16, 14, 10, 14, 10],
	"paper": [22, 22, 22, 22, 16, 11, 16, 13], "strip": [22, 14, 22, 14, 8, 3, 14, 5], "notice": [30, 28, 30, 22, 28, 24, 24, 20], "scroll": [34, 34, 34, 34, 36, 34, 36, 34],
	"sign": [64, 99, 64, 0, 64, 40, 64, 14], "tab": [24, 14, 24, 14, 16, 7, 16, 9],
	"btn_wood": [17, 17, 17, 17, 20, 9, 20, 12], "btn_blue": [17, 17, 17, 17, 20, 9, 20, 12], "btn_red": [17, 17, 17, 17, 20, 9, 20, 12],
	"card": [14, 14, 14, 14, 6, 6, 6, 6], "card_off": [14, 14, 14, 14, 6, 6, 6, 6], "frame": [20, 20, 20, 20, 9, 9, 9, 9],
	"bar": [8, 6, 8, 6, 0, 0, 0, 0], "fill": [0, 0, 0, 0, 0, 0, 0, 0],
	"flag_red": [84, 24, 84, 24, 92, 14, 92, 18], "flag_blue": [84, 24, 84, 24, 92, 14, 92, 18], "flag_gold": [84, 24, 84, 24, 92, 14, 92, 18],
	"bar_mid": [60, 60, 60, 40, 0, 0, 0, 0], "bar_right": [60, 60, 60, 60, 31, 31, 31, 31], "bar_left": [60, 60, 60, 60, 26, 26, 26, 26],
}

var tex: Texture2D
var cuts: Array
var tint := Color.WHITE
var zoom := 1.0                # draws the frame thinner than it was made
var inset := Vector4.ZERO      # keeps clear of the edge of the control: left, top, right, bottom


static func make(name_: String, pad := -1.0, state := "") -> UIFrame:
	var s := UIFrame.new()
	s.tex = load("res://assets/ui/%s%s.png" % ["paper" if name_ == "strip" else name_, state])
	s.cuts = CUTS[name_]
	for i in 4:
		s.set_content_margin(i, s.cuts[4 + i] if pad < 0 else pad)
	return s


func _draw(to: RID, r: Rect2) -> void:
	r = Rect2(r.position + Vector2(inset.x, inset.y), r.size - Vector2(inset.x + inset.z, inset.y + inset.w))
	if r.size.x <= 0 or r.size.y <= 0:
		return
	var full := tex.get_size()
	var fit := minf(zoom, minf(r.size.x / maxf(1.0, cuts[0] + cuts[2]), r.size.y / maxf(1.0, cuts[1] + cuts[3])))
	var xs := [0.0, cuts[0] * fit, r.size.x - cuts[2] * fit, r.size.x]
	var ys := [0.0, cuts[1] * fit, r.size.y - cuts[3] * fit, r.size.y]
	var us := [0.0, cuts[0] * 2.0, full.x - cuts[2] * 2.0, full.x]
	var vs := [0.0, cuts[1] * 2.0, full.y - cuts[3] * 2.0, full.y]
	for i in 3:
		for j in 3:
			var size := Vector2(xs[i + 1] - xs[i], ys[j + 1] - ys[j])
			if size.x > 0.01 and size.y > 0.01 and us[i + 1] > us[i] and vs[j + 1] > vs[j]:
				RenderingServer.canvas_item_add_texture_rect_region(to, Rect2(r.position + Vector2(xs[i], ys[j]), size), tex.get_rid(),
					Rect2(us[i], vs[j], us[i + 1] - us[i], vs[j + 1] - vs[j]), tint)
