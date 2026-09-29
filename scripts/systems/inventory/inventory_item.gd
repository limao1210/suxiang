class_name InventoryItem
extends Button

## 仓库单个道具格子：复用 PrizeIcon，显示图标 / 名称 / 数量。

## 点击道具时发出（供仓库页面处理使用道具 / 查看详情）。
signal item_clicked(item: Dictionary)

var _prize_icon: PrizeIcon
var _name_label: Label
var _count_label: Label
var _item_data: Dictionary = {}


func _ready() -> void:
	_build()


func _build() -> void:
	custom_minimum_size = Vector2(120, 140)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	_prize_icon = PrizeIcon.new()
	_prize_icon.name = "PrizeIcon"
	_prize_icon.custom_minimum_size = Vector2(64, 64)
	_prize_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_prize_icon)

	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 14)
	box.add_child(_name_label)

	_count_label = Label.new()
	_count_label.name = "CountLabel"
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_label.add_theme_font_size_override("font_size", 14)
	box.add_child(_count_label)


## 接收单个道具数据：设置图标、名称、数量，并连接点击信号。
func setup(item: Dictionary) -> void:
	_item_data = item
	if _prize_icon != null:
		_prize_icon.set_prize(item)
	if _name_label != null:
		_name_label.text = str(item.get("item_name", "未知道具"))
	if _count_label != null:
		_count_label.text = "x%d" % int(item.get("quantity", 0))
	pressed.connect(_on_pressed)


func _on_pressed() -> void:
	item_clicked.emit(_item_data)
