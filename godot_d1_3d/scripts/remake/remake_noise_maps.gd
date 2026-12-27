extends RefCounted

## The noise pictures of the Mobile renderer's materials (plan item 88, shaders/remake/remake_noise.gdshaderinc). The PC's
## renderer works the noise out in the shader and loads nothing.

const RawImage = preload("res://scripts/platform/raw_image.gd")
const RenderQuality = preload("res://scripts/platform/render_quality.gd")
const DIR := "res://assets/textures/remake/"
const MAPS := {"remake_noise_value": "value.png", "remake_noise_field": "field.png", "remake_noise_cells": "cells.png"}

static var _kept: Array[Texture2D] = []


static func apply() -> void:
	if not RenderQuality.is_mobile() or not _kept.is_empty():
		return
	for key: String in MAPS:
		var img: Image = RawImage.load_image(DIR + MAPS[key])
		if img == null:
			push_error("[Remake] noise picture missing: %s" % MAPS[key])
			continue
		var tex := ImageTexture.create_from_image(img)
		_kept.append(tex)
		RenderingServer.global_shader_parameter_set(key, tex)
