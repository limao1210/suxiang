class_name PuzzleGame
extends Control

## 拼图完成时发出（供其他系统监听，例如结算、跳转等）。
signal puzzle_completed

## 当前使用的图片 ID（预留，后续可按此加载不同拼图资源）。
@export var image_id: int = 0

## 拼图原图（正方形图片，可直接在编辑器里替换为你自己的图片）。
@export var puzzle_texture: Texture2D

## 碎片行列数（简单模式固定为 3）。
@export var grid_size: int = 3

## 拼图区域显示边长（逻辑像素，建议能被 grid_size 整除）。
@export var board_size: float = 540.0

## 是否已完成（预留变量）。
var is_completed: bool = false

var _board: Control
var _pieces: Array[PuzzlePiece] = []
var _piece_size: float = 0.0
var _restart_button: Button
var _show_image_button: Button
var _completion_dialog: AcceptDialog
var _preview_overlay: Control


func _ready() -> void:
	_piece_size = board_size / float(grid_size)
	_ensure_texture()
	if puzzle_texture == null:
		return
	_build_background()
	_build_board()
	_build_buttons()
	_build_completion_dialog()
	_build_preview_overlay()
	_shuffle_pieces()


## 若未在编辑器里指定图片，则回退到占位原图。
func _ensure_texture() -> void:
	if puzzle_texture == null:
		puzzle_texture = load("res://assets/art/sprites/puzzle/puzzle_source.png") as Texture2D
	if puzzle_texture == null:
		push_error("PuzzleGame: 未找到拼图原图，请在编辑器中为 puzzle_texture 赋值。")


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)


## 构建中央拼图工作区，并生成 9 块碎片。
func _build_board() -> void:
	_board = Control.new()
	_board.name = "Board"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.anchor_left = 0.5
	_board.anchor_top = 0.5
	_board.anchor_right = 0.5
	_board.anchor_bottom = 0.5
	var half: float = board_size * 0.5
	_board.offset_left = -half
	_board.offset_top = -half
	_board.offset_right = half
	_board.offset_bottom = half
	add_child(_board)

	var cell_size: float = board_size / float(grid_size)
	var tex_size: Vector2 = puzzle_texture.get_size()
	for index in range(grid_size * grid_size):
		var piece := PuzzlePiece.new()
		piece.name = "Piece%d" % index
		piece.setup(index, _make_atlas_texture(index, tex_size), cell_size, grid_size)
		piece.swap_requested.connect(_on_swap_requested)
		_board.add_child(piece)
		_pieces.append(piece)


## 用 AtlasTexture 从原图裁切出第 index 块碎片。
func _make_atlas_texture(index: int, tex_size: Vector2) -> AtlasTexture:
	var cell: float = tex_size.x / float(grid_size)
	var col: int = index % grid_size
	var row: int = index / grid_size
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

	_show_image_button = Button.new()
	_show_image_button.name = "ShowImageButton"
	_show_image_button.text = "查看原图"
	_show_image_button.pressed.connect(_on_show_image_pressed)
	buttons.add_child(_show_image_button)


func _build_completion_dialog() -> void:
	_completion_dialog = AcceptDialog.new()
	_completion_dialog.name = "CompletionDialog"
	_completion_dialog.title = "提示"
	_completion_dialog.dialog_text = "拼图完成"
	add_child(_completion_dialog)


## 查看原图：全屏遮罩 + 等比缩放完整原图 + 关闭按钮，点击遮罩或按钮均可关闭。
func _build_preview_overlay() -> void:
	_preview_overlay = Control.new()
	_preview_overlay.name = "PreviewOverlay"
	_preview_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.visible = false
	add_child(_preview_overlay)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_preview_overlay_input)
	_preview_overlay.add_child(dim)

	var tex_rect := TextureRect.new()
	tex_rect.name = "PreviewTexture"
	tex_rect.texture = puzzle_texture
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_overlay.add_child(tex_rect)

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


## 随机打乱碎片。尽量不处于完成状态，且已归位碎片不超过 2 块。
func _shuffle_pieces() -> void:
	var n: int = _pieces.size()
	var order: Array[int] = []
	for i in range(n):
		order.append(i)
	var attempts: int = 0
	while attempts < 100:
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
	_completion_dialog.popup_centered()


func _on_restart_pressed() -> void:
	is_completed = false
	_completion_dialog.hide()
	_shuffle_pieces()


func _on_show_image_pressed() -> void:
	_preview_overlay.show()
