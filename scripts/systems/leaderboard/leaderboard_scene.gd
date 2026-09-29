class_name LeaderboardScene
extends Control

## 排行榜页面（表格样式）：固定表头、滚动列表、斑马纹、当前玩家高亮、底部悬浮我的排名。

var _list: VBoxContainer
var _my_rank_cell: Label
var _my_avatar: TextureRect
var _my_name_label: Label
var _my_score_cell: Label


func _ready() -> void:
	_build_ui()
	await _load_leaderboard()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_build_top_bar()
	_build_table_header()
	_build_scroll()
	_build_my_bar()


func _build_top_bar() -> void:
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
	spacer.name = "Spacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)

	var title := Label.new()
	title.name = "TitleLabel"
	title.text = "排行榜"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	top.add_child(title)

	var spacer2 := Control.new()
	spacer2.name = "Spacer2"
	spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer2)


## 固定表头：名次 / 玩家 / 积分，下方带分隔线。
func _build_table_header() -> void:
	var header := PanelContainer.new()
	header.name = "TableHeader"
	header.anchor_left = 0.0
	header.anchor_right = 1.0
	header.offset_left = 16.0
	header.offset_right = -16.0
	header.offset_top = 56.0
	header.offset_bottom = 92.0
	var header_style := StyleBoxFlat.new()
	header_style.bg_color = Color(0.16, 0.17, 0.22)
	header_style.content_margin_left = 12.0
	header_style.content_margin_right = 12.0
	header_style.content_margin_top = 8.0
	header_style.content_margin_bottom = 8.0
	header.add_theme_stylebox_override("panel", header_style)
	add_child(header)

	var header_row := HBoxContainer.new()
	header_row.name = "HeaderRow"
	header_row.add_theme_constant_override("separation", 12)
	header.add_child(header_row)

	var rank_header := Label.new()
	rank_header.name = "RankHeader"
	rank_header.text = "名次"
	rank_header.custom_minimum_size = Vector2(90, 0)
	rank_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(rank_header)

	var player_header := Label.new()
	player_header.name = "PlayerHeader"
	player_header.text = "玩家"
	player_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(player_header)

	var score_header := Label.new()
	score_header.name = "ScoreHeader"
	score_header.text = "积分"
	score_header.custom_minimum_size = Vector2(100, 0)
	score_header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(score_header)

	var separator := ColorRect.new()
	separator.name = "HeaderSeparator"
	separator.color = Color(1, 1, 1, 0.18)
	separator.anchor_left = 0.0
	separator.anchor_right = 1.0
	separator.offset_left = 16.0
	separator.offset_right = -16.0
	separator.offset_top = 93.0
	separator.offset_bottom = 94.0
	add_child(separator)


func _build_scroll() -> void:
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollContainer"
	scroll.anchor_left = 0.0
	scroll.anchor_right = 1.0
	scroll.anchor_top = 0.0
	scroll.anchor_bottom = 1.0
	scroll.offset_left = 16.0
	scroll.offset_right = -16.0
	scroll.offset_top = 100.0
	scroll.offset_bottom = -76.0
	add_child(scroll)

	_list = VBoxContainer.new()
	_list.name = "RowsContainer"
	_list.add_theme_constant_override("separation", 0)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)


## 底部悬浮：我的排名（表格样式，略微放大）。
func _build_my_bar() -> void:
	var bar := PanelContainer.new()
	bar.name = "MyBar"
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.offset_left = 16.0
	bar.offset_right = -16.0
	bar.offset_top = -72.0
	bar.offset_bottom = -12.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.18, 0.28)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	bar.add_theme_stylebox_override("panel", style)
	add_child(bar)

	var main_row := HBoxContainer.new()
	main_row.name = "MainRow"
	main_row.add_theme_constant_override("separation", 12)
	bar.add_child(main_row)

	_my_rank_cell = Label.new()
	_my_rank_cell.name = "RankCell"
	_my_rank_cell.custom_minimum_size = Vector2(90, 0)
	_my_rank_cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_my_rank_cell.text = "第-名"
	main_row.add_child(_my_rank_cell)

	var player_cell := HBoxContainer.new()
	player_cell.name = "PlayerCell"
	player_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_cell.add_theme_constant_override("separation", 8)
	main_row.add_child(player_cell)

	_my_avatar = TextureRect.new()
	_my_avatar.name = "AvatarTexture"
	_my_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_my_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_my_avatar.custom_minimum_size = Vector2(48, 48)
	player_cell.add_child(_my_avatar)

	_my_name_label = Label.new()
	_my_name_label.name = "NameLabel"
	_my_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_my_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_my_name_label.clip_text = true
	player_cell.add_child(_my_name_label)

	_my_score_cell = Label.new()
	_my_score_cell.name = "ScoreCell"
	_my_score_cell.custom_minimum_size = Vector2(100, 0)
	_my_score_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_my_score_cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	main_row.add_child(_my_score_cell)


func _load_leaderboard() -> void:
	var res := await PlayerManager.get_leaderboard(100, 0)
	if not res.get("success", false):
		_my_rank_cell.text = "第-名"
		_my_name_label.text = "排行榜加载失败"
		_my_score_cell.text = ""
		return
	var data: Dictionary = res["data"]
	var my_id: String = PlayerManager.current_data.player_id
	var entries: Array = data.get("entries", [])
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		var row := LeaderboardRow.new()
		row.setup(entry, str(entry.get("player_id", "")) == my_id, i)
		_list.add_child(row)
		row.set_avatar(await _load_avatar(str(entry.get("avatar_url", ""))))
	var my_entry: Dictionary = data.get("my_entry", {})
	if not my_entry.is_empty():
		_my_rank_cell.text = "第%d名" % int(my_entry.get("rank", 0))
		_my_name_label.text = str(my_entry.get("player_name", ""))
		_my_score_cell.text = str(int(my_entry.get("total_points", 0)))
		_my_avatar.texture = await _load_avatar(str(my_entry.get("avatar_url", "")))
	else:
		_my_rank_cell.text = "第-名"
		_my_name_label.text = PlayerManager.current_data.player_name
		_my_score_cell.text = str(PlayerManager.current_data.total_points)


## 下载头像，失败时回退到本地默认头像。
func _load_avatar(url: String) -> Texture2D:
	var tex: Texture2D = await PlayerManager.load_image(url)
	if tex == null:
		tex = load("res://assets/avatar/default.png") as Texture2D
	return tex


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")
