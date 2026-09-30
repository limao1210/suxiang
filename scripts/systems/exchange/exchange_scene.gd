class_name ExchangeScene
extends Control

## 兑换页面：左上角返回、右上角三种货币、S/A/B 分区切换（默认 S 区）、滚动兑换列表。
## 数据全部来自服务端 /api/exchange，客户端不直连数据库。

const CURRENCY_NAMES: Dictionary = {"S": "S级", "A": "A级", "B": "B级"}

var _status_label: Label
var _currency_s_label: Label
var _currency_a_label: Label
var _currency_b_label: Label
var _zone_s_button: Button
var _zone_a_button: Button
var _zone_b_button: Button
var _list: VBoxContainer
var _notice_overlay: Control
var _notice_label: Label

var _zones: Dictionary = {}        # zone -> Array[Dictionary]
var _currencies: Dictionary = {}    # {currency_s, currency_a, currency_b}
var _current_zone: String = "S"


func _ready() -> void:
	_build_ui()
	PlayerManager.player_data_updated.connect(_refresh_currencies_from_player)
	await _load_exchange()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 顶部栏：返回 + 标题 + 右上角货币
	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.add_theme_constant_override("separation", 10)
	top.anchor_left = 0.0
	top.anchor_right = 1.0
	top.offset_left = 16.0
	top.offset_right = -16.0
	top.offset_top = 12.0
	top.offset_bottom = 56.0
	add_child(top)

	var back_btn := Button.new()
	back_btn.name = "BackButton"
	back_btn.text = "返回"
	back_btn.pressed.connect(_on_back_pressed)
	top.add_child(back_btn)

	var title := Label.new()
	title.name = "TitleLabel"
	title.text = "兑换"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var currency_box := HBoxContainer.new()
	currency_box.name = "CurrencyBox"
	currency_box.add_theme_constant_override("separation", 14)
	top.add_child(currency_box)

	_currency_s_label = _add_currency(currency_box, "S", Color(1.0, 0.84, 0.0))
	_currency_a_label = _add_currency(currency_box, "A", Color(0.7, 0.53, 1.0))
	_currency_b_label = _add_currency(currency_box, "B", Color(0.39, 0.71, 0.96))

	# 分区切换标签
	var tabs := HBoxContainer.new()
	tabs.name = "ZoneTabs"
	tabs.add_theme_constant_override("separation", 12)
	tabs.anchor_left = 0.0
	tabs.anchor_right = 1.0
	tabs.offset_left = 24.0
	tabs.offset_right = -24.0
	tabs.offset_top = 66.0
	tabs.offset_bottom = 106.0
	add_child(tabs)

	_zone_s_button = Button.new()
	_zone_s_button.name = "ZoneSButton"
	_zone_s_button.text = "S 区"
	_zone_s_button.toggle_mode = true
	_zone_s_button.button_pressed = true
	_zone_s_button.pressed.connect(_on_zone_pressed.bind("S"))
	tabs.add_child(_zone_s_button)

	_zone_a_button = Button.new()
	_zone_a_button.name = "ZoneAButton"
	_zone_a_button.text = "A 区"
	_zone_a_button.toggle_mode = true
	_zone_a_button.pressed.connect(_on_zone_pressed.bind("A"))
	tabs.add_child(_zone_a_button)

	_zone_b_button = Button.new()
	_zone_b_button.name = "ZoneBButton"
	_zone_b_button.text = "B 区"
	_zone_b_button.toggle_mode = true
	_zone_b_button.pressed.connect(_on_zone_pressed.bind("B"))
	tabs.add_child(_zone_b_button)

	# 滚动列表
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollContainer"
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 0.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 24.0
	scroll.offset_right = -24.0
	scroll.offset_top = 114.0
	scroll.offset_bottom = -24.0
	add_child(scroll)

	_list = VBoxContainer.new()
	_list.name = "ExchangeList"
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(_status_label)

	_build_notice_overlay()


## 在货币区域加一项「名称 + 数值」，返回数值 Label 供刷新。
func _add_currency(parent: HBoxContainer, label_text: String, color: Color) -> Label:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	parent.add_child(box)

	var name_label := Label.new()
	name_label.text = label_text + " "
	name_label.add_theme_color_override("font_color", color)
	box.add_child(name_label)

	var value_label := Label.new()
	value_label.text = "0"
	box.add_child(value_label)
	return value_label


## 请求兑换配置并渲染。
func _load_exchange() -> void:
	_status_label.text = "加载中…"
	var res := await PlayerManager.get_exchange()
	if not res.get("success", false):
		_status_label.text = str(res.get("message", "兑换配置加载失败"))
		return
	_status_label.text = ""
	var data: Dictionary = res["data"]
	_currencies = data.get("currencies", {})
	_zones = data.get("zones", {})
	_update_currency_labels()
	_render_list()


func _update_currency_labels() -> void:
	_currency_s_label.text = str(int(_currencies.get("currency_s", 0)))
	_currency_a_label.text = str(int(_currencies.get("currency_a", 0)))
	_currency_b_label.text = str(int(_currencies.get("currency_b", 0)))


## 渲染当前分区的兑换项。
func _render_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var items: Array = _zones.get(_current_zone, [])
	if items.is_empty():
		_status_label.text = "该分区暂无兑换项"
	else:
		_status_label.text = ""
	for item in items:
		var cell := ExchangeItem.new()
		cell.exchange_requested.connect(_on_exchange_requested)
		_list.add_child(cell)
		cell.setup(item)
		cell.set_affordable(_is_affordable(item))


## 判断某兑换项当前货币是否足够。
func _is_affordable(item: Dictionary) -> bool:
	var cost_currency := str(item.get("cost_currency", ""))
	var cost_amount := int(item.get("cost_amount", 1))
	var balance := 0
	match cost_currency:
		"S":
			balance = int(_currencies.get("currency_s", 0))
		"A":
			balance = int(_currencies.get("currency_a", 0))
		"B":
			balance = int(_currencies.get("currency_b", 0))
	return balance >= cost_amount


func _on_zone_pressed(zone: String) -> void:
	if _current_zone == zone:
		return
	_current_zone = zone
	_render_list()


## 处理兑换请求：执行兑换，成功后刷新货币与列表。
func _on_exchange_requested(exchange_id: String) -> void:
	var res := await PlayerManager.execute_exchange(exchange_id, 1)
	if res.get("success", false):
		var data: Dictionary = res["data"]
		_currencies = data.get("currencies", {})
		_update_currency_labels()
		_render_list()
		_show_notice(str(res.get("message", "兑换成功")))
	else:
		_show_notice(str(res.get("message", "兑换失败")))


## 玩家数据变化时用本地缓存刷新货币（不重新请求）。
func _refresh_currencies_from_player() -> void:
	var d := PlayerManager.current_data
	_currency_s_label.text = str(d.currency_s)
	_currency_a_label.text = str(d.currency_a)
	_currency_b_label.text = str(d.currency_b)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")


## 居中计时提示弹窗（渐入渐出约 1s，无需点击）。
func _build_notice_overlay() -> void:
	_notice_overlay = Control.new()
	_notice_overlay.name = "NoticeOverlay"
	_notice_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_notice_overlay.z_index = 100
	_notice_overlay.visible = false
	_notice_overlay.modulate.a = 0.0
	_notice_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice_overlay)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_notice_overlay.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(300, 0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.18, 0.19, 0.26)
	panel_style.corner_radius_top_left = 12
	panel_style.corner_radius_top_right = 12
	panel_style.corner_radius_bottom_left = 12
	panel_style.corner_radius_bottom_right = 12
	panel_style.content_margin_left = 24.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_top = 20.0
	panel_style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_notice_overlay.add_child(panel)

	_notice_label = Label.new()
	_notice_label.name = "NoticeLabel"
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.add_theme_font_size_override("font_size", 18)
	panel.add_child(_notice_label)


func _show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_overlay.modulate.a = 0.0
	_notice_overlay.visible = true
	var tween := create_tween()
	tween.tween_property(_notice_overlay, "modulate:a", 1.0, 0.25)
	tween.tween_interval(0.5)
	tween.tween_property(_notice_overlay, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func() -> void: _notice_overlay.visible = false)
