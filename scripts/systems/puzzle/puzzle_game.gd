class_name PuzzleGame
extends Control

## 预注册的拼图图片路径列表（相对 res://，导出发布版也可正常使用）。
## 添加图片：把图片放到 assets/art/sprites/puzzle/ 下，然后在此列表加一行路径，如 "res://assets/art/sprites/puzzle/新图.png"。
## 删除图片：删除对应的那一行即可。
const IMAGE_PATHS: Array[String] = [
	"res://assets/art/sprites/puzzle/1.png",
	"res://assets/art/sprites/puzzle/2.png",
	"res://assets/art/sprites/puzzle/3.png",
	"res://assets/art/sprites/puzzle/4.png",
]

## 与 IMAGE_PATHS 一一对应的图片 ID（用于服务端图鉴/通关记录，与服务端 image_id 一致）。
const IMAGE_IDS: Array[int] = [1, 2, 3, 4]

## 拼图完成时发出（供其他系统监听）。
signal puzzle_completed

## 当前难度索引（0=简单 3x3 / 1=普通 4x4 / 2=困难 5x5，对应 PuzzleConfig.Difficulty）。
## 由主界面选择后经 PlayerManager 传入。
var difficulty: int = 0

## 当前使用的图片 ID（对应 IMAGE_IDS，即服务端图鉴里的图片 ID；-1 表示尚未选择）。
var image_id: int = -1

## 拼图区域显示边长（逻辑像素，所有难度统一）。
@export var board_size: float = 540.0

## 是否已完成当前一局（用于锁定交换、阻止重复结算）。
var is_completed: bool = false

## 本局是否已获得过积分（一次进入拼图场景只加一次分）。
var _points_awarded: bool = false

## 当前使用的拼图原图（运行时从 assets/art/sprites/puzzle 随机加载）。
var puzzle_texture: Texture2D

var _board: Control
var _pieces: Array[PuzzlePiece] = []
var _piece_size: float = 0.0
var _restart_button: Button
var _show_image_button: Button
var _preview_overlay: Control
var _preview_texture_rect: TextureRect
var _notice_overlay: Control
var _notice_label: Label


func _ready() -> void:
	difficulty = PlayerManager.selected_puzzle_difficulty
	_build_background()
	_build_back_button()
	_build_buttons()
	_build_notice_overlay()
	_build_preview_overlay()
	_start_new_game()


## 开始新的一局：随机选图 + 按当前难度重建棋盘 + 打乱。
func _start_new_game() -> void:
	is_completed = false
	_pick_random_image()
	if puzzle_texture == null:
		return
	_rebuild_board()
	_shuffle_pieces()


## 从预注册列表 IMAGE_PATHS 中随机选取一张图（避免与上一张重复）。
func _pick_random_image() -> void:
	if IMAGE_PATHS.is_empty():
		puzzle_texture = null
		push_error("PuzzleGame: IMAGE_PATHS 为空，请在脚本中预注册图片路径。")
		return
	var new_index: int = 0
	if IMAGE_PATHS.size() == 1:
		new_index = 0
	else:
		var current_index: int = IMAGE_IDS.find(image_id)
		var candidates: Array[int] = []
		for i in range(IMAGE_PATHS.size()):
			if i != current_index:
				candidates.append(i)
		new_index = candidates[randi_range(0, candidates.size() - 1)]
	image_id = IMAGE_IDS[new_index]
	puzzle_texture = load(IMAGE_PATHS[new_index]) as Texture2D
	if puzzle_texture == null:
		push_error("PuzzleGame: 加载图片失败：" + IMAGE_PATHS[new_index])
	elif _preview_texture_rect != null:
		_preview_texture_rect.texture = puzzle_texture


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)


## 左上角返回主界面按钮。
func _build_back_button() -> void:
	var back_button := Button.new()
	back_button.name = "BackButton"
	back_button.text = "返回"
	back_button.anchor_left = 0.0
	back_button.anchor_top = 0.0
	back_button.offset_left = 16.0
	back_button.offset_top = 16.0
	back_button.pressed.connect(_on_back_pressed)
	add_child(back_button)


func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")


## 构建中央拼图工作区，并按当前难度生成碎片。
func _rebuild_board() -> void:
	for piece in _pieces:
		piece.visible = false
		piece.queue_free()
	_pieces.clear()

	if _board == null:
		_board = Control.new()
		_board.name = "Board"
		_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_board.anchor_left = 0.5
		_board.anchor_top = 0.5
		_board.anchor_right = 0.5
		_board.anchor_bottom = 0.5
		add_child(_board)
	var half: float = board_size * 0.5
	_board.offset_left = -half
	_board.offset_top = -half
	_board.offset_right = half
	_board.offset_bottom = half

	var gs: int = PuzzleConfig.GRID_SIZES[difficulty]
	_piece_size = board_size / float(gs)
	var tex_size: Vector2 = puzzle_texture.get_size()
	for index in range(gs * gs):
		var piece := PuzzlePiece.new()
		piece.name = "Piece%d" % index
		piece.setup(index, _make_atlas_texture(index, gs, tex_size), _piece_size, gs)
		piece.swap_requested.connect(_on_swap_requested)
		_board.add_child(piece)
		_pieces.append(piece)


## 用 AtlasTexture 从原图裁切出第 index 块碎片。
func _make_atlas_texture(index: int, gs: int, tex_size: Vector2) -> AtlasTexture:
	var cell: float = tex_size.x / float(gs)
	var col: int = index % gs
	var row: int = index / gs
	var atlas := AtlasTexture.new()
	atlas.atlas = puzzle_texture
	atlas.region = Rect2(col * cell, row * cell, cell, cell)
	atlas.filter_clip = true
	return atlas


## 左下角按钮：重新开始拼图 / 查看原图。
func _build_buttons() -> void:
	var buttons := HBoxContainer.new()
	buttons.name = "Buttons"
	buttons.add_theme_constant_override("separation", 12)
	buttons.anchor_top = 1.0
	buttons.anchor_bottom = 1.0
	buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	buttons.offset_left = 20.0
	buttons.offset_top = -20.0
	buttons.offset_bottom = -20.0
	add_child(buttons)

	_restart_button = Button.new()
	_restart_button.name = "RestartButton"
	_restart_button.text = "重新开始拼图"
	_restart_button.pressed.connect(_on_restart_pressed)
	buttons.add_child(_restart_button)

	var complete_button := Button.new()
	complete_button.name = "CompleteButton"
	complete_button.text = "一键完成"
	complete_button.pressed.connect(_on_complete_pressed)
	buttons.add_child(complete_button)

	_show_image_button = Button.new()
	_show_image_button.name = "ShowImageButton"
	_show_image_button.text = "查看原图"
	_show_image_button.pressed.connect(_on_show_image_pressed)
	buttons.add_child(_show_image_button)

	var skip_card_button := Button.new()
	skip_card_button.name = "SkipCardButton"
	skip_card_button.text = "跳过卡"
	skip_card_button.pressed.connect(_on_skip_card_pressed)
	buttons.add_child(skip_card_button)


## 居中计时提示弹窗（全屏遮罩 + 居中面板 + 文本），渐入渐出、无需点击确定。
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


## 弹出一条提示：渐入 → 保持 → 渐出，共约 1 秒。
func _show_notice(text: String) -> void:
	_notice_label.text = text
	_notice_overlay.modulate.a = 0.0
	_notice_overlay.visible = true
	var tween := create_tween()
	tween.tween_property(_notice_overlay, "modulate:a", 1.0, 0.25)
	tween.tween_interval(0.5)
	tween.tween_property(_notice_overlay, "modulate:a", 0.0, 0.25)
	tween.tween_callback(func() -> void: _notice_overlay.visible = false)


## 查看原图：全屏遮罩 + 等比缩放完整原图 + 关闭按钮，点击遮罩或按钮均可关闭。
func _build_preview_overlay() -> void:
	_preview_overlay = Control.new()
	_preview_overlay.name = "PreviewOverlay"
	_preview_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.z_index = 100
	_preview_overlay.visible = false
	add_child(_preview_overlay)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_preview_overlay_input)
	_preview_overlay.add_child(dim)

	_preview_texture_rect = TextureRect.new()
	_preview_texture_rect.name = "PreviewTexture"
	_preview_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.add_child(_preview_texture_rect)

	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = "关闭"
	close_button.anchor_left = 1.0
	close_button.anchor_top = 1.0
	close_button.anchor_right = 1.0
	close_button.anchor_bottom = 1.0
	close_button.offset_left = -120.0
	close_button.offset_top = -56.0
	close_button.offset_right = -24.0
	close_button.offset_bottom = -24.0
	close_button.pressed.connect(_hide_preview)
	_preview_overlay.add_child(close_button)


## 点击遮罩任意位置关闭原图预览。
func _on_preview_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_hide_preview()


func _hide_preview() -> void:
	_preview_overlay.hide()


## 随机打乱碎片。尽量不直接完成，且已归位碎片不超过 2 块。
func _shuffle_pieces() -> void:
	var n: int = _pieces.size()
	var order: Array[int] = []
	for i in range(n):
		order.append(i)
	var attempts: int = 0
	while attempts < 200:
		order.shuffle()
		if _count_fixed_points(order) <= 2:
			break
		attempts += 1
	for i in range(n):
		var piece := _pieces[i]
		piece.current_slot = order[i]
		piece.modulate = Color.WHITE
		piece.apply_position()
	_refresh_locks()
	_check_completion()


func _count_fixed_points(order: Array[int]) -> int:
	var count: int = 0
	for i in range(order.size()):
		if order[i] == i:
			count += 1
	return count


## 处理碎片交换：交换槽位、刷新位置、更新锁定状态并检测完成。
func _on_swap_requested(from: PuzzlePiece, to: PuzzlePiece) -> void:
	if is_completed:
		return
	var tmp: int = from.current_slot
	from.current_slot = to.current_slot
	to.current_slot = tmp
	from.apply_position()
	to.apply_position()
	_refresh_locks()
	_check_completion()


## 刷新每块碎片的锁定与变暗状态。
func _refresh_locks() -> void:
	for piece in _pieces:
		piece.set_locked(piece.current_slot == piece.correct_index)


## 检测是否全部归位，完成则恢复亮度并弹出提示。
func _check_completion() -> void:
	if is_completed:
		return
	for piece in _pieces:
		if piece.current_slot != piece.correct_index:
			return
	is_completed = true
	for piece in _pieces:
		piece.restore_brightness()
	puzzle_completed.emit()
	_show_notice("拼图完成")
	if not _points_awarded:
		_points_awarded = true
		_submit_clear_async()


## 通关后异步向服务端提交（服务端负责扣体力、加积分、记录图鉴）。
func _submit_clear_async() -> void:
	var res: Dictionary = await PlayerManager.submit_clear(image_id, PuzzleConfig.DIFFICULTY_API[difficulty])
	if res.get("success", false):
		print("通关已提交：", res.get("message", ""))
	else:
		push_warning("通关提交失败：" + str(res.get("message", "")))


## 重新开始：只重新打乱，不换图、不换难度。
## 若本局已获得过积分，则弹提示「无法继续获得积分」。
func _on_restart_pressed() -> void:
	if _points_awarded:
		_show_notice("拼图已完成，拼图成功无法继续获得积分")
	is_completed = false
	_shuffle_pieces()


## 一键完成：把所有碎片直接归位并触发完成结算（测试用）。
func _on_complete_pressed() -> void:
	if is_completed:
		return
	for piece in _pieces:
		piece.current_slot = piece.correct_index
		piece.apply_position()
	_refresh_locks()
	_check_completion()


func _on_show_image_pressed() -> void:
	_preview_overlay.show()


## 使用跳过卡：直接完成当前拼图（服务端校验体力、扣跳过卡、扣体力、发积分）。
func _on_skip_card_pressed() -> void:
	if is_completed:
		return
	var res := await PlayerManager.use_skip_card(image_id, PuzzleConfig.DIFFICULTY_API[difficulty])
	if res.get("success", false):
		# 直接归位完成，标记本局已获得积分（重新打乱不再加分）
		_points_awarded = true
		is_completed = true
		for piece in _pieces:
			piece.current_slot = piece.correct_index
			piece.apply_position()
			piece.restore_brightness()
		puzzle_completed.emit()
		_show_notice(str(res.get("message", "使用跳过卡成功")))
	else:
		_show_notice(str(res.get("message", "使用跳过卡失败")))
