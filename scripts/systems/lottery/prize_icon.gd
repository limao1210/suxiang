class_name PrizeIcon
extends Control

## 通用奖品图标组件：根据 icon_url 是否为空决定显示图片还是字符。
## 图片通过 HTTP 下载并缓存，失败自动回退字符；不关心奖品具体是 S/A/B。

var _icon_texture: TextureRect
var _icon_char: Label


func _ready() -> void:
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(64, 64)

	_icon_texture = TextureRect.new()
	_icon_texture.name = "IconTexture"
	_icon_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon_texture.visible = false
	add_child(_icon_texture)

	_icon_char = Label.new()
	_icon_char.name = "IconChar"
	_icon_char.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_icon_char.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_icon_char.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon_char.add_theme_font_size_override("font_size", 40)
	add_child(_icon_char)


## 设置完整奖品：icon_url 非空则异步加载图片，否则显示字符。
func set_prize(prize: Dictionary) -> void:
	var char_text := str(prize.get("icon_char", "?"))
	var color := _parse_hex(str(prize.get("icon_color", "#FFFFFF")))
	_show_char(char_text, color)
	var icon_url := str(prize.get("icon_url", ""))
	if icon_url != "":
		_load_icon(icon_url)


## 滚动占位：只显示字符（动画过程中使用）。
func set_placeholder_char(char_text: String, color_hex: String = "#FFFFFF") -> void:
	_show_char(char_text, _parse_hex(color_hex))


func _show_char(char_text: String, color: Color) -> void:
	if _icon_char != null:
		_icon_char.text = char_text
		_icon_char.add_theme_color_override("font_color", color)
		_icon_char.visible = true
	if _icon_texture != null:
		_icon_texture.visible = false


## 异步下载图片，成功切图片、失败保持字符。
func _load_icon(url: String) -> void:
	var tex: Texture2D = await PlayerManager.load_image(url)
	if tex != null:
		if _icon_texture != null:
			_icon_texture.texture = tex
			_icon_texture.visible = true
		if _icon_char != null:
			_icon_char.visible = false


## 解析 "#RRGGBB" 为 Color。
func _parse_hex(hex_str: String) -> Color:
	var s := hex_str.strip_edges().lstrip("#")
	if s.length() != 6:
		return Color.WHITE
	var r := s.substr(0, 2).hex_to_int()
	var g := s.substr(2, 2).hex_to_int()
	var b := s.substr(4, 2).hex_to_int()
	return Color(r / 255.0, g / 255.0, b / 255.0)
