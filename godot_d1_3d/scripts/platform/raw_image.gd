extends RefCounted

## A picture of the project, straight from its file, so that a fresh checkout needs no import pass. A package has only
## the imported form of it (plan item 88).


static func load_image(path: String) -> Image:
	if FileAccess.file_exists(path):
		return Image.load_from_file(ProjectSettings.globalize_path(path) if OS.has_feature("editor") else path)
	return from_import(path)


static func has_image(path: String) -> bool:
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


static func from_import(path: String) -> Image:
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	return tex.get_image() if tex != null else null
