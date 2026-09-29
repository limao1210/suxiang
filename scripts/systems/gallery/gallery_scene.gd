class_name GalleryScene
extends Control

## 图鉴页面：左上返回、右上计数、滚动网格、未解锁黑底问号、已解锁缩略图可点预览。

const DIFFICULTY_CN: Dictionary = {"easy": "简单", "normal": "普通", "hard": "困难"}

var _count_label: Label
var _grid: GridContainer
var _preview_overlay: Control
var _preview_texture: TextureRect
var _preview_title: Label
var _preview_detail: Label


func _ready() -> void:
	_build_ui()
	await _load_gallery()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.add_theme_constant_override("separation", 12)
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 16.0
	top.offset_right = -16.0
	top.offset_top = 12.0
	top.offset_bottom = 52.0
	add_child(top)

	var back_btn := Button.new()
	back_btn.name = "BackButton"
	back_btn.text = "返回"
	back_btn.pressed.connect(_on_back_pressed)
	top.add_child(back_btn)

	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.text = "加载中…"
	top.add_child(_count_label)

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 0.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 16.0
	scroll.offset_right = -16.0
	scroll.offset_top = 64.0
	scroll.offset_bottom = -16.0
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

	_build_preview_overlay()


func _build_preview_overlay() -> void:
	_preview_overlay = Control.new()
	_preview_overlay.name = "PreviewOverlay"
	_preview_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.z_index = 100
	_preview_overlay.visible = false
	add_child(_preview_overlay)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_preview_input)
	_preview_overlay.add_child(dim)

	var center := VBoxContainer.new()
	center.name = "Center"
	center.add_theme_constant_override("separation", 8)
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.grow_vertical = Control.GROW_DIRECTION_BOTH
	_preview_overlay.add_child(center)

	_preview_texture = TextureRect.new()
	_preview_texture.name = "PreviewTexture"
	_preview_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_texture.custom_minimum_size = Vector2(520, 520)
	center.add_child(_preview_texture)

	_preview_title = Label.new()
	_preview_title.name = "PreviewTitle"
	_preview_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_title.add_theme_font_size_override("font_size", 24)
	center.add_child(_preview_title)

	_preview_detail = Label.new()
	_preview_detail.name = "PreviewDetail"
	_preview_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_preview_detail)

	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	close_btn.text = "关闭"
	close_btn.pressed.connect(_hide_preview)
	center.add_child(close_btn)


## 请求图鉴数据并渲染格子。
func _load_gallery() -> void:
	var res := await PlayerManager.get_gallery()
	if not res.get("success", false):
		_count_label.text = "加载失败"
		return
	var data: Dictionary = res["data"]
	_count_label.text = "已收集：%d / %d" % [int(data.get("cleared_count", 0)), int(data.get("total_count", 0))]
	var images: Array = data.get("images", [])
	for img in images:
		var item := GalleryItem.new()
		item.setup(img)
		item.preview_requested.connect(_on_preview_requested)
		_grid.add_child(item)
		if item.unlocked:
			var tex: Texture2D = await PlayerManager.load_image(str(img.get("thumbnail_url", "")))
			if tex != null:
				item.set_thumbnail(tex)


func _on_preview_requested(data: Dictionary) -> void:
	_preview_title.text = str(data.get("title", ""))
	_preview_detail.text = "难度：" + str(DIFFICULTY_CN.get(str(data.get("difficulty", "")), "?")) + "　通关时间：" + str(data.get("cleared_at", ""))
	_preview_texture.texture = null
	_preview_overlay.show()
	var tex: Texture2D = await PlayerManager.load_image(str(data.get("image_url", "")))
	if tex != null:
		_preview_texture.texture = tex


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_hide_preview()


func _hide_preview() -> void:
	_preview_overlay.hide()


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")
