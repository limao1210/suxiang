class_name ExchangeItem
extends PanelContainer

## 单个兑换项：复用 PrizeIcon，显示标题 / 描述 / 消耗 / 获得 / 兑换按钮。
## 货币不足时由外部调用 set_affordable(false) 置灰按钮。

## 点击兑换按钮时发出（供兑换页面处理）。
signal exchange_requested(exchange_id: String)

var _prize_icon: PrizeIcon
var _title_label: Label
var _desc_label: Label
var _cost_label: Label
var _reward_label: Label
var _exchange_button: Button
var _data: Dictionary = {}

## 货币类型 -> 显示名 映射。
const CURRENCY_NAMES: Dictionary = {"S": "S级", "A": "A级", "B": "B级"}


func _ready() -> void:
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(0, 100)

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
	_prize_icon.custom_minimum_size = Vector2(64, 64)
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
	_title_label.add_theme_font_size_override("font_size", 16)
	info.add_child(_title_label)

	_desc_label = Label.new()
	_desc_label.name = "DescLabel"
	_desc_label.add_theme_font_size_override("font_size", 12)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_desc_label)

	_cost_label = Label.new()
	_cost_label.name = "CostLabel"
	_cost_label.add_theme_font_size_override("font_size", 13)
	info.add_child(_cost_label)

	_reward_label = Label.new()
	_reward_label.name = "RewardLabel"
	_reward_label.add_theme_font_size_override("font_size", 13)
	info.add_child(_reward_label)

	_exchange_button = Button.new()
	_exchange_button.name = "ExchangeButton"
	_exchange_button.text = "兑换"
	_exchange_button.custom_minimum_size = Vector2(88, 40)
	_exchange_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_exchange_button.pressed.connect(_on_exchange_pressed)
	hbox.add_child(_exchange_button)


## 接收单个兑换项数据，填充图标、标题、描述、消耗、获得。
func setup(data: Dictionary) -> void:
	_data = data
	if _prize_icon != null:
		_prize_icon.set_prize(data)
	if _title_label != null:
		_title_label.text = str(data.get("title", ""))
	if _desc_label != null:
		_desc_label.text = str(data.get("description", ""))
	if _cost_label != null:
		_cost_label.text = "消耗：%s ×%d" % [
			str(CURRENCY_NAMES.get(str(data.get("cost_currency", "")), "")),
			int(data.get("cost_amount", 1)),
		]
	if _reward_label != null:
		_reward_label.text = _reward_text(data)


## 设置按钮是否可点（货币不足时置灰）。
func set_affordable(affordable: bool) -> void:
	if _exchange_button != null:
		_exchange_button.disabled = not affordable


func _reward_text(data: Dictionary) -> String:
	var reward_type := str(data.get("reward_type", ""))
	var amount := int(data.get("reward_amount", 1))
	if reward_type == "currency":
		var c := str(data.get("reward_currency", ""))
		return "获得：%s ×%d" % [str(CURRENCY_NAMES.get(c, c)), amount]
	return "获得：%s ×%d" % [str(data.get("reward_item_id", "")), amount]


func _on_exchange_pressed() -> void:
	exchange_requested.emit(str(_data.get("exchange_id", "")))
