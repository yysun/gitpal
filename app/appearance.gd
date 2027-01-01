# Global background and motion are independent so another window can change
# one without undoing the other. Keep a local PNG snapshot of a chosen image.
extends RefCounted

const EARTH = preload("res://earth.png")
const ALPINE = preload("res://alpine.png")
const BUILT_INS = ["Earth","Alpine","Solid"]
var folder := ""
var name := "Earth"
var custom: Texture2D
var reduced := false

func texture(palette: Dictionary) -> Texture2D:
	match name:
		"Alpine": return ALPINE
		"Custom": return custom
		"Solid":
			var image := Image.create(1,1,false,Image.FORMAT_RGB8)
			image.fill(palette.PANEL_BACKGROUND)
			return ImageTexture.create_from_image(image)
	return EARTH

func write(key: String, bytes: PackedByteArray) -> Error:
	if folder.is_empty():
		return OK
	var path := folder.path_join(key)
	var temp := path+".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	var ok := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error() if ok else ERR_FILE_CANT_WRITE
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temp,path)
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error

func motion(value: bool) -> Error:
	var error := write("motion",PackedByteArray([int(value)]))
	if error == OK:
		reduced = value
	return error

func choose(title: String, picture: Texture2D = null) -> Error:
	var bytes := title.to_utf8_buffer()
	if title == "Custom" and picture:
		bytes = picture.get_image().save_png_to_buffer()
		if bytes.is_empty() or bytes.size() > 68000000:
			return ERR_INVALID_DATA
	elif title not in BUILT_INS:
		return ERR_INVALID_PARAMETER
	var error := write("background",bytes)
	if error == OK:
		name = title
		custom = picture
	return error

func restore(location: String):
	folder = location
	name = "Earth"
	custom = null
	var flag := FileAccess.open(folder.path_join("motion"),FileAccess.READ)
	reduced = flag != null and flag.get_length() == 1 and flag.get_8() == 1
	var file := FileAccess.open(folder.path_join("background"),FileAccess.READ)
	if not file:
		return
	var length := file.get_length()
	if length <= 6:
		var title := file.get_as_text()
		if title in BUILT_INS:
			name = title
		return
	# Bound the stored PNG's IHDR before allocating pixels, even after corruption.
	if length < 33 or length > 68000000 or file.get_buffer(16).hex_encode() != "89504e470d0a1a0a0000000d49484452":
		return
	file.big_endian = true
	var width := file.get_32()
	var height := file.get_32()
	if width < 1 or height < 1 or width > 8192 or height > 8192 or width*height > 16000000:
		return
	file.seek(0)
	var image := Image.new()
	if image.load_png_from_buffer(file.get_buffer(length)) == OK:
		custom = ImageTexture.create_from_image(image)
		name = "Custom"
