class_name ShopScene
extends Control

## 商店页面：左上角返回、右上角点券、免费/点券/人民币三分区礼包列表、底部「+100 点券」。
## 数据全部来自服务端 /api/shop，客户端不直连数据库。

var _coupon_label: Label
var _free_list: VBoxContainer
var _coupon_list: VBoxContainer
var _rmb_list: VBoxContainer
var _status_label: Label
var _notice_overlay: Control
var _notice_label: Label
var _confirm_dialog: AcceptDialog
var _pending_rmb_id: String = ""


func _ready() -> void:
	_build_ui()
	PlayerManager.player_data_updated.connect(_refresh_coupon_from_player)
	await _load_shop()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# 顶部栏：返回 + 标题 + 右上角点券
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
	title.text = "商店"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var coupon_box := HBoxContainer.new()
	coupon_box.name = "CouponBox"
	coupon_box.add_theme_constant_override("separation", 2)
	top.add_child(coupon_box)
	var coupon_name := Label.new()
	coupon_name.text = "点券 "
	coupon_name.add_theme_color_override("font_color", Color(1.0, 0.84, 0.31))
	coupon_box.add_child(coupon_name)
	_coupon_label = Label.new()
	_coupon_label.text = "0"
	coupon_box.add_child(_coupon_label)

	# 滚动列表（免费 / 点券 / 人民币 三个分区）
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollContainer"
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 0.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 24.0
	scroll.offset_right = -24.0
	scroll.offset_top = 66.0
	scroll.offset_bottom = -64.0
	add_child(scroll)

	var box := VBoxContainer.new()
	box.name = "PackagesBox"
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	box.add_child(_make_section_label("免费礼包"))
	_free_list = _make_list()
	box.add_child(_free_list)

	box.add_child(_make_section_label("点券礼包"))
	_coupon_list = _make_list()
	box.add_child(_coupon_list)

	box.add_child(_make_section_label("人民币礼包"))
	_rmb_list = _make_list()
	box.add_child(_rmb_list)

	# 底部：增加 100 点券（测试）
	var add_btn := Button.new()
	add_btn.name = "AddCouponButton"
	add_btn.text = "增加 100 点券"
	add_btn.anchor_left = 0.0
	add_btn.anchor_right = 1.0
	add_btn.anchor_top = 1.0
	add_btn.anchor_bottom = 1.0
	add_btn.offset_left = 24.0
	add_btn.offset_right = -24.0
	add_btn.offset_top = -52.0
	add_btn.offset_bottom = -16.0
	add_btn.pressed.connect(_on_add_coupon_pressed)
	add_child(add_btn)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(_status_label)

	_confirm_dialog = AcceptDialog.new()
	_confirm_dialog.name = "ConfirmDialog"
	_confirm_dialog.title = "确认购买"
	_confirm_dialog.confirmed.connect(_on_confirm_dialog_confirmed)
	add_child(_confirm_dialog)

	_build_notice_overlay()


func _make_section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95))
	return label


func _make_list() -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return list


## 请求商店数据并渲染。
func _load_shop() -> void:
	_status_label.text = "加载中…"
	var res := await PlayerManager.get_shop()
	if not res.get("success", false):
		_status_label.text = str(res.get("message", "商店加载失败"))
		return
	_status_label.text = ""
	var data: Dictionary = res["data"]
	_coupon_label.text = str(int(data.get("coupon_count", 0)))
	_render_packages(data.get("packages", []))


## 渲染三分区礼包列表。
func _render_packages(packages: Array) -> void:
	_clear_list(_free_list)
	_clear_list(_coupon_list)
	_clear_list(_rmb_list)
	for pkg in packages:
		var price_type := str(pkg.get("price_type", ""))
		var item := ShopPackageItem.new()
		item.action_requested.connect(_on_action_requested)
		# 先加入节点树（触发 _ready 构建子节点），再 setup 填充内容
		if price_type == "free":
			_free_list.add_child(item)
		elif price_type == "coupon":
			_coupon_list.add_child(item)
		elif price_type == "rmb":
			_rmb_list.add_child(item)
		item.setup(pkg)


func _clear_list(list: VBoxContainer) -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()


## 处理礼包点击：免费领取 / 点券购买 / 人民币弹确认框。
func _on_action_requested(package: Dictionary) -> void:
	var price_type := str(package.get("price_type", ""))
	var package_id := str(package.get("package_id", ""))
	if price_type == "free":
		await _claim_free()
	elif price_type == "coupon":
		await _buy_coupon(package_id)
	elif price_type == "rmb":
		_confirm_rmb(package_id, package)


func _claim_free() -> void:
	var res := await PlayerManager.claim_free_package()
	await _handle_purchase_result(res)


func _buy_coupon(package_id: String) -> void:
	var res := await PlayerManager.buy_coupon_package(package_id)
	await _handle_purchase_result(res)


func _buy_rmb(package_id: String) -> void:
	var res := await PlayerManager.buy_rmb_package(package_id)
	await _handle_purchase_result(res)


func _handle_purchase_result(res: Dictionary) -> void:
	if res.get("success", false):
		var data: Dictionary = res["data"]
		_coupon_label.text = str(int(data.get("coupon_count", 0)))
		_render_packages(data.get("packages", []))
		_show_notice(str(res.get("message", "购买成功")))
	else:
		_show_notice(str(res.get("message", "操作失败")))


func _confirm_rmb(package_id: String, package: Dictionary) -> void:
	_pending_rmb_id = package_id
	_confirm_dialog.dialog_text = "确认购买「%s」？（开发阶段模拟支付）" % str(package.get("title", ""))
	_confirm_dialog.popup_centered()


func _on_confirm_dialog_confirmed() -> void:
	if _pending_rmb_id != "":
		await _buy_rmb(_pending_rmb_id)
		_pending_rmb_id = ""


func _on_add_coupon_pressed() -> void:
	var res := await PlayerManager.add_coupons(100)
	if res.get("success", false):
		await _load_shop()
	else:
		_show_notice(str(res.get("message", "加点券失败")))


## 玩家数据变化时用本地缓存刷新点券。
func _refresh_coupon_from_player() -> void:
	_coupon_label.text = str(PlayerManager.current_data.coupon_count)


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
