extends RefCounted
# Builds an item's inventory picture by stacking every art piece the item is made of (a sweater's
# body, chest and both sleeves, say) into one square texture, cropped to the pieces' combined bounds.
# Layers come from ClothingManager.item_icon_layers() already sorted back to front.

const PADDING := 0.07 # fraction of the icon left empty on each side


# Returns null when the item has no readable art.
static func build(layers: Array, size: int = 128) -> ImageTexture:
	var parts: Array = []
	var bounds := Rect2()
	for layer in layers:
		var texture: Texture2D = layer["texture"]
		var image := texture.get_image()
		if image == null or image.is_empty():
			continue
		if image.is_compressed():
			image.decompress()
		var used := image.get_used_rect()
		if used.size == Vector2i.ZERO:
			continue
		var placed := Rect2(Vector2(used.position) + Vector2(layer["offset"]), Vector2(used.size))
		bounds = placed if parts.is_empty() else bounds.merge(placed)
		# Keep only the trimmed piece so the full 2600x3600 canvas can be freed right away.
		parts.append({"image": image.get_region(used), "placed": placed})
	if parts.is_empty():
		return null
	var factor := float(size) * (1.0 - 2.0 * PADDING) / maxf(bounds.size.x, bounds.size.y)
	var origin := (Vector2(size, size) - bounds.size * factor) * 0.5
	var canvas := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for part in parts:
		var piece: Image = part["image"]
		var placed: Rect2 = part["placed"]
		var width := maxi(1, roundi(placed.size.x * factor))
		var height := maxi(1, roundi(placed.size.y * factor))
		piece.convert(Image.FORMAT_RGBA8)
		piece.fix_alpha_edges() # stops dark fringes when shrinking
		piece.resize(width, height, Image.INTERPOLATE_LANCZOS)
		var at := origin + (placed.position - bounds.position) * factor
		canvas.blend_rect(piece, Rect2i(0, 0, width, height), Vector2i(at.round()))
	return ImageTexture.create_from_image(canvas)
