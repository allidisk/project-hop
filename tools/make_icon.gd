extends SceneTree
## Builds assets/icon.ico (16-256 px, for the Windows .exe) from assets/icon.png.
## Rerun after changing the icon:
##   Godot --headless --path . -s res://tools/make_icon.gd

const SRC := "res://assets/icon.png"
const DST := "res://assets/icon.ico"
const SIZES := [16, 24, 32, 48, 64, 128, 256]


func _initialize() -> void:
	var src := Image.load_from_file(ProjectSettings.globalize_path(SRC))
	if src == null or src.is_empty():
		print("Can't read ", SRC)
		quit(1)
		return
	src.convert(Image.FORMAT_RGBA8)
	# square it up (centred on transparent) if it isn't already
	if src.get_width() != src.get_height():
		var side := maxi(src.get_width(), src.get_height())
		var sq := Image.create(side, side, false, Image.FORMAT_RGBA8)
		sq.fill(Color(0, 0, 0, 0))
		sq.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), (Vector2i(side, side) - src.get_size()) / 2)
		src = sq
	var pngs: Array[PackedByteArray] = []
	for s: int in SIZES:
		var img := src.duplicate() as Image
		img.resize(s, s, Image.INTERPOLATE_LANCZOS)
		pngs.append(img.save_png_to_buffer())

	# ICO = header, one 16-byte entry per size, then the PNG data (PNG-in-ICO)
	var out := StreamPeerBuffer.new()
	out.big_endian = false
	out.put_u16(0)
	out.put_u16(1)
	out.put_u16(SIZES.size())
	var offset := 6 + 16 * SIZES.size()
	for i in SIZES.size():
		var s: int = SIZES[i]
		out.put_u8(0 if s >= 256 else s)
		out.put_u8(0 if s >= 256 else s)
		out.put_u8(0)
		out.put_u8(0)
		out.put_u16(1)
		out.put_u16(32)
		out.put_u32(pngs[i].size())
		out.put_u32(offset)
		offset += pngs[i].size()
	for p in pngs:
		out.put_data(p)
	var f := FileAccess.open(DST, FileAccess.WRITE)
	f.store_buffer(out.data_array)
	f.close()
	print("Wrote ", DST, " (", SIZES, " px, ", out.data_array.size(), " bytes)")
	quit()
