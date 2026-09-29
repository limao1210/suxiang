class_name LotteryResultItem
extends PanelContainer

## 抽奖结果卡片：图标（PrizeIcon）+ 名称（display_name）+ 数量。

var _prize_icon: PrizeIcon
var _name_label: Label
var _amount_label: Label


func _ready() -> void:
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(120, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.19, 0.24)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.name = "VBox"
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)

	_prize_icon = PrizeIcon.new()
	_prize_icon.name = "PrizeIcon"
	_prize_icon.custom_minimum_size = Vector2(72, 72)
	box.add_child(_prize_icon)

	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.clip_text = true
	box.add_child(_name_label)

	_amount_label = Label.new()
	_amount_label.name = "AmountLabel"
	_amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_amount_label)


## 设置真实结果。
func set_result(prize: Dictionary) -> void:
	_prize_icon.set_prize(prize)
	_name_label.text = str(prize.get("display_name", "未知奖品"))
	_amount_label.text = "x%d" % int(prize.get("amount", 1))


## 滚动占位。
func set_placeholder_char(char_text: String, color_hex: String = "#FFFFFF") -> void:
	_prize_icon.set_placeholder_char(char_text, color_hex)
	_name_label.text = ""
	_amount_label.text = ""
