class_name InventoryScene
extends Control

## 仓库页面：左上角返回、右上角货币（点券/S/A/B）、滚动网格道具列表。
## 数据全部来自服务端 /api/inventory，客户端不直连数据库。

var _status_label: Label
var _coupon_label: Label
var _currency_s_label: Label
var _currency_a_label: Label
var _currency_b_label: Label
var _grid: GridContainer
var _notice_overlay: Control
var _notice_label: Label


func _ready() -> void:
	_build_ui()
	PlayerManager.player_data_updated.connect(_refresh_currencies_from_player)
	await _load_inventory()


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
	title.text = "仓库"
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

	_coupon_label = _add_currency(currency_box, "点券", Color(1.0, 0.84, 0.31))
	_currency_s_label = _add_currency(currency_box, "S", Color(1.0, 0.84, 0.0))
	_currency_a_label = _add_currency(currency_box, "A", Color(0.7, 0.53, 1.0))
	_currency_b_label = _add_currency(currency_box, "B", Color(0.39, 0.71, 0.96))

	# 滚动网格
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollContainer"
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 0.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 24.0
	scroll.offset_right = -24.0
	scroll.offset_top = 70.0
	scroll.offset_bottom = -24.0
	add_child(scroll)

	_grid = GridContainer.new()
	_grid.name = "GridContainer"
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)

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


## 请求仓库数据并渲染。
func _load_inventory() -> void:
	_status_label.text = "加载中…"
	var res := await PlayerManager.get_inventory()
	if not res.get("success", false):
		_status_label.text = str(res.get("message", "仓库加载失败"))
		return
	_status_label.text = ""
	var data: Dictionary = res["data"]
	_update_currencies(data.get("currencies", {}))
	_render_items(data.get("items", []))


func _update_currencies(currencies: Dictionary) -> void:
	_coupon_label.text = str(int(currencies.get("coupon_count", 0)))
	_currency_s_label.text = str(int(currencies.get("currency_s", 0)))
	_currency_a_label.text = str(int(currencies.get("currency_a", 0)))
	_currency_b_label.text = str(int(currencies.get("currency_b", 0)))


## 渲染道具网格：数量为 0 的道具默认隐藏。
func _render_items(items: Array) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for item in items:
		if int(item.get("quantity", 0)) <= 0:
			continue
		var cell := InventoryItem.new()
		cell.item_clicked.connect(_on_item_clicked)
		_grid.add_child(cell)
		cell.setup(item)


## 玩家数据变化时用本地缓存刷新货币（不重新请求）。
func _refresh_currencies_from_player() -> void:
	var d := PlayerManager.current_data
	_coupon_label.text = str(d.coupon_count)
	_currency_s_label.text = str(d.currency_s)
	_currency_a_label.text = str(d.currency_a)
	_currency_b_label.text = str(d.currency_b)


## 点击道具：使用 1 个并刷新仓库。
func _on_item_clicked(item: Dictionary) -> void:
	var res := await PlayerManager.use_inventory_item(str(item.get("item_id", "")), 1)
	if res.get("success", false):
		var data: Dictionary = res["data"]
		_update_currencies(data.get("currencies", {}))
		_render_items(data.get("items", []))
		_show_notice(str(res.get("message", "道具使用成功")))
	else:
		_show_notice(str(res.get("message", "道具使用失败")))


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
