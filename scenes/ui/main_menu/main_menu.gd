class_name MainMenu
extends Control

## 主界面：显示玩家信息 + 6 个功能入口按钮（除拼图外暂为占位）。

var _name_label: Label
var _stats_label: Label
var _difficulty_popup: Control


func _ready() -> void:
	_build_ui()
	_build_difficulty_popup()
	_refresh_player_info()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.name = "RootBox"
	root.add_theme_constant_override("separation", 10)
	root.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.custom_minimum_size = Vector2(320, 0)
	add_child(root)

	var title := Label.new()
	title.name = "Title"
	title.text = "主界面"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	root.add_child(title)

	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_name_label)

	_stats_label = Label.new()
	_stats_label.name = "StatsLabel"
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_stats_label)

	var stamina_btn := Button.new()
	stamina_btn.name = "AddStaminaButton"
	stamina_btn.text = "加体力（测试）"
	stamina_btn.pressed.connect(_on_add_stamina_pressed)
	root.add_child(stamina_btn)

	_add_button(root, "拼图游戏", _on_puzzle_pressed)
	_add_button(root, "抽奖", _on_lottery_pressed)
	_add_button(root, "兑换", _on_exchange_pressed)
	_add_button(root, "仓库", _on_inventory_pressed)
	_add_button(root, "图鉴", _on_collection_pressed)
	_add_button(root, "排行榜", _on_leaderboard_pressed)
	_add_button(root, "商店", _on_shop_pressed)

	var logout_btn := Button.new()
	logout_btn.name = "LogoutButton"
	logout_btn.text = "退出登录"
	logout_btn.pressed.connect(_on_logout_pressed)
	root.add_child(logout_btn)

	var hint := Label.new()
	hint.name = "Hint"
	#hint.text = "除「拼图游戏」外，其余为占位入口"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	root.add_child(hint)


func _add_button(parent: VBoxContainer, text: String, handler: Callable) -> void:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(handler)
	parent.add_child(btn)


func _refresh_player_info() -> void:
	var d := PlayerManager.current_data
	_name_label.text = "玩家：" + d.player_name
	_stats_label.text = "积分 %d（可用 %d） | 体力 %d | 点券 %d" % [
		d.total_points, d.remaining_points, d.stamina, d.coupon_count
	]


func _on_add_stamina_pressed() -> void:
	var res := await PlayerManager.restore_stamina(1)
	if res.get("success", false):
		_refresh_player_info()
	else:
		_show_notice("提示", str(res.get("message", "加体力失败")))


func _on_puzzle_pressed() -> void:
	if PlayerManager.current_data.stamina < PlayerManager.STAMINA_COST_PER_CLEAR:
		_show_notice("体力不足", "体力不足，无法开始拼图。请稍后恢复体力。")
		return
	_difficulty_popup.visible = true


## 居中难度选择弹窗（三个难度按钮，选定后进入拼图）。
func _build_difficulty_popup() -> void:
	_difficulty_popup = Control.new()
	_difficulty_popup.name = "DifficultyPopup"
	_difficulty_popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_difficulty_popup.visible = false
	_difficulty_popup.z_index = 100
	add_child(_difficulty_popup)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_difficulty_popup.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(260, 0)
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
	_difficulty_popup.add_child(panel)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.name = "Title"
	title.text = "选择难度"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)

	for diff: int in range(PuzzleConfig.DIFFICULTY_NAMES.size()):
		var btn := Button.new()
		btn.name = "DifficultyButton%d" % diff
		btn.text = PuzzleConfig.DIFFICULTY_NAMES[diff]
		btn.pressed.connect(_on_difficulty_selected.bind(diff))
		box.add_child(btn)

	var cancel := Button.new()
	cancel.name = "CancelButton"
	cancel.text = "取消"
	cancel.pressed.connect(func() -> void: _difficulty_popup.visible = false)
	box.add_child(cancel)


func _on_difficulty_selected(diff: int) -> void:
	PlayerManager.selected_puzzle_difficulty = diff
	_difficulty_popup.visible = false
	get_tree().change_scene_to_file("res://scenes/puzzle/puzzle_game.tscn")


func _on_lottery_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/lottery/lottery_scene.tscn")


func _on_exchange_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/exchange/exchange_scene.tscn")


func _on_inventory_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/inventory/inventory_scene.tscn")


func _on_collection_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/gallery/gallery_scene.tscn")


func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/leaderboard/leaderboard_scene.tscn")


func _on_shop_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/shop/shop_scene.tscn")


func _on_logout_pressed() -> void:
	PlayerManager.logout()
	get_tree().change_scene_to_file("res://scenes/ui/login/login_scene.tscn")


func _show_placeholder(feature_name: String) -> void:
	_show_notice(feature_name, "「%s」功能开发中，敬请期待" % feature_name)


func _show_notice(title: String, text: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = title
	dialog.dialog_text = text
	add_child(dialog)
	dialog.popup_centered()
