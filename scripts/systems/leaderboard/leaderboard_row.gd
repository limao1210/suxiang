class_name LeaderboardRow
extends PanelContainer

## 排行榜单行（表格样式）：名次 + 玩家(头像+姓名) + 积分。
## 支持斑马纹、当前玩家高亮、底部 1px 分隔线。

var _rank_cell: Label
var _avatar: TextureRect
var _name_label: Label
var _score_cell: Label


## [param entry] 服务端返回的单行数据。
## [param is_me] 是否为当前玩家（高亮）。
## [param index] 行序号，用于斑马纹奇偶。
func setup(entry: Dictionary, is_me: bool, index: int) -> void:
	_build_if_needed()
	_rank_cell.text = "第%d名" % int(entry.get("rank", 0))
	_name_label.text = str(entry.get("player_name", ""))
	_score_cell.text = str(int(entry.get("total_points", 0)))
	_apply_background(is_me, index % 2 == 1)


func _apply_background(is_me: bool, zebra_odd: bool) -> void:
	var style := StyleBoxFlat.new()
	if is_me:
		style.bg_color = Color(0.44, 0.38, 0.15)   # 当前玩家：淡金色高亮
	elif zebra_odd:
		style.bg_color = Color(0.17, 0.18, 0.23)   # 奇数行斑马纹
	else:
		style.bg_color = Color(0.14, 0.15, 0.19)   # 偶数行斑马纹
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)


func _build_if_needed() -> void:
	if _rank_cell != null:
		return
	var row_box := VBoxContainer.new()
	row_box.name = "RowBox"
	add_child(row_box)

	var main_row := HBoxContainer.new()
	main_row.name = "MainRow"
	main_row.add_theme_constant_override("separation", 12)
	row_box.add_child(main_row)

	_rank_cell = Label.new()
	_rank_cell.name = "RankCell"
	_rank_cell.custom_minimum_size = Vector2(90, 0)
	_rank_cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	main_row.add_child(_rank_cell)

	var player_cell := HBoxContainer.new()
	player_cell.name = "PlayerCell"
	player_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_cell.add_theme_constant_override("separation", 8)
	main_row.add_child(player_cell)

	_avatar = TextureRect.new()
	_avatar.name = "AvatarTexture"
	_avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_avatar.custom_minimum_size = Vector2(44, 44)
	player_cell.add_child(_avatar)

	_name_label = Label.new()
	_name_label.name = "NameLabel"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.clip_text = true
	player_cell.add_child(_name_label)

	_score_cell = Label.new()
	_score_cell.name = "ScoreCell"
	_score_cell.custom_minimum_size = Vector2(100, 0)
	_score_cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	main_row.add_child(_score_cell)

	var separator := ColorRect.new()
	separator.name = "RowSeparator"
	separator.color = Color(1, 1, 1, 0.08)
	separator.custom_minimum_size = Vector2(0, 1)
	row_box.add_child(separator)


func set_avatar(tex: Texture2D) -> void:
	if _avatar != null and tex != null:
		_avatar.texture = tex
