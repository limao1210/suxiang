class_name LotteryScene
extends Control

## 抽奖页面：剩余积分、抽 1 次/5 次、老虎机式减速动画、结果弹窗。

const ROLLING_PHASE := 1.2   # 滚动（减速）阶段时长
const REVEAL_GAP := 0.8      # 定格阶段总时长（在 times 张卡间分摊）

var _points_label: Label
var _status_label: Label
var _draw_one_button: Button
var _draw_five_button: Button
var _result_container: HBoxContainer

var _rolling := false
var _rolling_icons: Array[Dictionary] = []
var _roll_timer: Timer
var _roll_interval := 0.05
var _result_cards: Array[LotteryResultItem] = []

var _result_popup: Control
var _result_box: VBoxContainer


func _ready() -> void:
	_build_ui()
	_refresh_points()
	await _load_pool()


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
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var title := Label.new()
	title.name = "TitleLabel"
	title.text = "抽奖"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var spacer2 := Control.new()
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer2)

	_points_label = Label.new()
	_points_label.name = "PointsLabel"
	_points_label.text = "剩余积分：-"
	top.add_child(_points_label)

	var buttons := HBoxContainer.new()
	buttons.name = "ButtonsBox"
	buttons.add_theme_constant_override("separation", 16)
	buttons.anchor_left = 0.5
	buttons.anchor_right = 0.5
	buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	buttons.offset_top = 110.0
	buttons.offset_bottom = 150.0
	add_child(buttons)

	_draw_one_button = Button.new()
	_draw_one_button.name = "DrawOneButton"
	_draw_one_button.text = "抽取1次"
	_draw_one_button.pressed.connect(_on_draw_one_pressed)
	buttons.add_child(_draw_one_button)

	_draw_five_button = Button.new()
	_draw_five_button.name = "DrawFiveButton"
	_draw_five_button.text = "抽取5次"
	_draw_five_button.pressed.connect(_on_draw_five_pressed)
	buttons.add_child(_draw_five_button)

	var anim := Control.new()
	anim.name = "AnimationArea"
	anim.anchor_left = 0.0
	anim.anchor_right = 1.0
	anim.anchor_top = 0.0
	anim.anchor_bottom = 1.0
	anim.offset_left = 32.0
	anim.offset_right = -32.0
	anim.offset_top = 200.0
	anim.offset_bottom = -90.0
	add_child(anim)

	_result_container = HBoxContainer.new()
	_result_container.name = "ResultContainer"
	_result_container.add_theme_constant_override("separation", 16)
	_result_container.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anim.add_child(_result_container)

	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.anchor_left = 0.0
	_status_label.anchor_right = 1.0
	_status_label.anchor_top = 1.0
	_status_label.anchor_bottom = 1.0
	_status_label.offset_top = -70.0
	_status_label.offset_bottom = -24.0
	add_child(_status_label)

	_roll_timer = Timer.new()
	_roll_timer.name = "RollTimer"
	_roll_timer.one_shot = true
	_roll_timer.wait_time = 0.05
	_roll_timer.timeout.connect(_on_roll_tick)
	add_child(_roll_timer)

	_build_result_popup()


## 抽中奖弹窗（全屏遮罩 + 居中面板）。
func _build_result_popup() -> void:
	_result_popup = Control.new()
	_result_popup.name = "ResultPopup"
	_result_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_popup.z_index = 100
	_result_popup.visible = false
	_result_popup.modulate.a = 0.0
	add_child(_result_popup)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_popup.add_child(dim)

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
	_result_popup.add_child(panel)

	_result_box = VBoxContainer.new()
	_result_box.name = "ResultBox"
	_result_box.add_theme_constant_override("separation", 6)
	panel.add_child(_result_box)


func _on_draw_one_pressed() -> void:
	await _start_draw(1)


func _on_draw_five_pressed() -> void:
	await _start_draw(5)


func _start_draw(times: int) -> void:
	if _rolling:
		return
	# 积分不足：直接提示，不建卡片、不启动动画、不发请求
	if PlayerManager.current_data.remaining_points < times:
		_status_label.text = "剩余积分不足"
		return
	_rolling = true
	_set_buttons_disabled(true)
	_status_label.text = "抽奖中…"
	_clear_cards()
	for i in range(times):
		var card := LotteryResultItem.new()
		_result_cards.append(card)
		_result_container.add_child(card)
		_set_random_placeholder(card)

	_start_rolling()

	var start_ms := Time.get_ticks_msec()
	var res := await PlayerManager.draw_lottery(times)

	if not res.get("success", false):
		_stop_rolling()
		_status_label.text = str(res.get("message", "抽奖失败"))
		_set_buttons_disabled(false)
		_rolling = false
		return

	# 保证滚动（减速）阶段至少 ROLLING_PHASE 秒
	var elapsed := float(Time.get_ticks_msec() - start_ms) / 1000.0
	if elapsed < ROLLING_PHASE:
		await get_tree().create_timer(ROLLING_PHASE - elapsed).timeout

	_stop_rolling()

	# 逐个定格（总时长 REVEAL_GAP，在 times 张卡间分摊）
	var data: Dictionary = res["data"]
	var results: Array = data.get("results", [])
	var per_card := REVEAL_GAP / float(maxi(1, times))
	for i in range(_result_cards.size()):
		if i < results.size():
			_result_cards[i].set_result(results[i])
		await get_tree().create_timer(per_card).timeout

	_refresh_points()
	_status_label.text = ""
	_set_buttons_disabled(false)
	_rolling = false

	_show_result_popup(results)


func _start_rolling() -> void:
	_roll_interval = 0.05
	_roll_timer.wait_time = _roll_interval
	_roll_timer.start()


func _stop_rolling() -> void:
	_roll_timer.stop()


func _on_roll_tick() -> void:
	for card in _result_cards:
		_set_random_placeholder(card)
	# 逐渐减慢：增大间隔（近似老虎机）
	_roll_interval = minf(_roll_interval * 1.15, 0.5)
	_roll_timer.wait_time = _roll_interval
	_roll_timer.start()


func _set_random_placeholder(card: LotteryResultItem) -> void:
	var icon := _random_icon()
	card.set_placeholder_char(str(icon.get("char", "?")), str(icon.get("color", "#FFFFFF")))


func _random_icon() -> Dictionary:
	if _rolling_icons.is_empty():
		return {"char": "?", "color": "#FFFFFF"}
	return _rolling_icons[randi() % _rolling_icons.size()]


func _clear_cards() -> void:
	for card in _result_cards:
		_result_container.remove_child(card)
		card.queue_free()
	_result_cards.clear()


func _set_buttons_disabled(disabled: bool) -> void:
	_draw_one_button.disabled = disabled
	_draw_five_button.disabled = disabled


func _refresh_points() -> void:
	_points_label.text = "剩余积分：%d" % PlayerManager.current_data.remaining_points


## 从奖池接口获取 enabled 奖品的 icon_char/icon_color，供滚动动画使用。
func _load_pool() -> void:
	var res := await PlayerManager.get_lottery_pool()
	if res.get("success", false):
		var data: Dictionary = res["data"]
		var prizes: Array = data.get("prizes", [])
		_rolling_icons.clear()
		for p in prizes:
			_rolling_icons.append({
				"char": str(p.get("icon_char", "?")),
				"color": str(p.get("icon_color", "#FFFFFF")),
			})


## 抽中奖弹窗：渐入 → 保持 → 渐出，共约 1 秒。
func _show_result_popup(results: Array) -> void:
	for child in _result_box.get_children():
		_result_box.remove_child(child)
		child.queue_free()
	var title := Label.new()
	title.text = "恭喜获得"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	_result_box.add_child(title)
	for r in results:
		var line := Label.new()
		line.text = "%s x%d" % [str(r.get("display_name", "未知")), int(r.get("amount", 1))]
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_result_box.add_child(line)

	_result_popup.modulate.a = 0.0
	_result_popup.visible = true
	var tween := create_tween()
	tween.tween_property(_result_popup, "modulate:a", 1.0, 0.25)
	tween.tween_interval(0.5)
	tween.tween_property(_result_popup, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func() -> void: _result_popup.visible = false)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")
