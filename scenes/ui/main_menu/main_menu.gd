class_name MainMenu
extends Control

## 主界面：显示玩家信息 + 6 个功能入口按钮（除拼图外暂为占位）。

var _name_label: Label
var _stats_label: Label


func _ready() -> void:
	_build_ui()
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
	hint.text = "除「拼图游戏」外，其余为占位入口"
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
	get_tree().change_scene_to_file("res://scenes/puzzle/puzzle_game.tscn")


func _on_lottery_pressed() -> void:
	_show_placeholder("抽奖")


func _on_exchange_pressed() -> void:
	_show_placeholder("兑换")


func _on_collection_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/gallery/gallery_scene.tscn")


func _on_leaderboard_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/leaderboard/leaderboard_scene.tscn")


func _on_shop_pressed() -> void:
	_show_placeholder("商店")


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
