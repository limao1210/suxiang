class_name GalleryItem
extends Control

## 点击已解锁图鉴项时发出，携带该图片的服务端数据。
signal preview_requested(data: Dictionary)

## 是否已解锁。
var unlocked: bool = false

var _data: Dictionary = {}
var _thumbnail: TextureRect
var _lock_bg: ColorRect
var _question: Label
var _click: Button


## 根据服务端返回的图片数据初始化格子的显示状态。
func setup(data: Dictionary) -> void:
	_data = data
	unlocked = bool(data.get("unlocked", false))
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(150, 150)

	_thumbnail = TextureRect.new()
	_thumbnail.name = "Thumbnail"
	_thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_thumbnail.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_thumbnail.visible = unlocked
	add_child(_thumbnail)

	_lock_bg = ColorRect.new()
	_lock_bg.name = "LockBg"
	_lock_bg.color = Color(0.03, 0.03, 0.03)
	_lock_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_bg.visible = not unlocked
	add_child(_lock_bg)

	_question = Label.new()
	_question.name = "Question"
	_question.text = "？"
	_question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_question.add_theme_font_size_override("font_size", 44)
	_question.visible = not unlocked
	add_child(_question)

	_click = Button.new()
	_click.name = "ClickArea"
	_click.flat = true
	_click.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_click.disabled = not unlocked
	_click.pressed.connect(_on_clicked)
	add_child(_click)


## 已解锁时由外部设置缩略图。
func set_thumbnail(tex: Texture2D) -> void:
	if _thumbnail != null and tex != null:
		_thumbnail.texture = tex


func _on_clicked() -> void:
	if unlocked:
		preview_requested.emit(_data)
