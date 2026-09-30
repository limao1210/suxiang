class_name ShopPackageItem
extends PanelContainer

## 单个商店礼包：复用 PrizeIcon，显示标题 / 描述 / 价格 / 限购 / 领取或购买按钮。
## 按钮置灰状态由服务端返回的 can_buy / can_claim / coupon_enough 决定。

## 点击按钮时发出（供商店页面处理领取/购买）。
signal action_requested(package: Dictionary)

var _prize_icon: PrizeIcon
var _title_label: Label
var _desc_label: Label
var _price_label: Label
var _limit_label: Label
var _action_button: Button
var _package: Dictionary = {}


func _ready() -> void:
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(0, 92)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.19, 0.26)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.name = "HBox"
	hbox.add_theme_constant_override("separation", 14)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hbox)

	_prize_icon = PrizeIcon.new()
	_prize_icon.name = "PrizeIcon"
	_prize_icon.custom_minimum_size = Vector2(56, 56)
	_prize_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prize_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(_prize_icon)

	var info := VBoxContainer.new()
	info.name = "InfoBox"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	hbox.add_child(info)

	_title_label = Label.new()
	_title_label.name = "TitleLabel"
	_title_label.add_theme_font_size_override("font_size", 15)
	info.add_child(_title_label)

	_desc_label = Label.new()
	_desc_label.name = "DescLabel"
	_desc_label.add_theme_font_size_override("font_size", 12)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_desc_label)

	_price_label = Label.new()
	_price_label.name = "PriceLabel"
	_price_label.add_theme_font_size_override("font_size", 13)
	info.add_child(_price_label)

	_limit_label = Label.new()
	_limit_label.name = "LimitLabel"
	_limit_label.add_theme_font_size_override("font_size", 12)
	_limit_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	info.add_child(_limit_label)

	_action_button = Button.new()
	_action_button.name = "ActionButton"
	_action_button.custom_minimum_size = Vector2(88, 40)
	_action_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action_button.pressed.connect(_on_action_pressed)
	hbox.add_child(_action_button)


## 接收单个礼包数据，填充图标、标题、描述、价格、限购、按钮状态。
func setup(package: Dictionary) -> void:
	_package = package
	var price_type := str(package.get("price_type", ""))
	if _prize_icon != null:
		_prize_icon.set_prize(package)
	if _title_label != null:
		_title_label.text = str(package.get("title", ""))
	if _desc_label != null:
		_desc_label.text = str(package.get("description", ""))
	if _price_label != null:
		_price_label.text = _price_text(package)
	if _limit_label != null:
		_limit_label.text = _limit_text(package)
	if _action_button != null:
		_action_button.text = "领取" if price_type == "free" else "购买"
		_action_button.disabled = not _is_enabled(package)


func _price_text(package: Dictionary) -> String:
	var price_type := str(package.get("price_type", ""))
	var price := int(package.get("price", 0))
	if price_type == "free":
		return "免费"
	if price_type == "coupon":
		return "%d 点券" % price
	return "¥%d" % price


func _limit_text(package: Dictionary) -> String:
	var daily_limit := int(package.get("daily_limit", 0))
	if daily_limit <= 0:
		return "不限购"
	var purchased := int(package.get("purchased_today", 0))
	return "今日已购 %d/%d" % [purchased, daily_limit]


func _is_enabled(package: Dictionary) -> bool:
	var price_type := str(package.get("price_type", ""))
	if price_type == "free":
		return bool(package.get("can_claim", false))
	if price_type == "coupon":
		return bool(package.get("can_buy", false)) and bool(package.get("coupon_enough", true))
	return bool(package.get("can_buy", true))


func _on_action_pressed() -> void:
	action_requested.emit(_package)
