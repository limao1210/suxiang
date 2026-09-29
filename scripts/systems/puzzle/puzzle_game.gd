class_name PuzzleGame
extends Control

## 难度枚举：简单 3x3 / 普通 4x4 / 困难 5x5。
enum Difficulty { EASY, NORMAL, HARD }

## 各难度对应的网格行列数（与 Difficulty 枚举顺序一致）。
const GRID_SIZES: Array[int] = [3, 4, 5]

## 各难度对应的显示名称。
const DIFFICULTY_NAMES: Array[String] = ["简单 3×3", "普通 4×4", "困难 5×5"]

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

## 难度对应的 API 字符串（与服务端一致）。
const DIFFICULTY_API: Array[String] = ["easy", "normal", "hard"]

## 拼图完成时发出（供其他系统监听）。
signal puzzle_completed

## 当前难度（简单 3x3 / 普通 4x4 / 困难 5x5）。
var difficulty: Difficulty = Difficulty.EASY

## 当前使用的图片 ID（对应 IMAGE_IDS，即服务端图鉴里的图片 ID；-1 表示尚未选择）。
var image_id: int = -1

## 拼图区域显示边长（逻辑像素，所有难度统一）。
@export var board_size: float = 540.0

## 是否已完成（预留变量）。
var is_completed: bool = false

## 当前使用的拼图原图（运行时从 assets/art/sprites/puzzle 随机加载）。
var puzzle_texture: Texture2D

var _board: Control
var _pieces: Array[PuzzlePiece] = []
var _piece_size: float = 0.0
var _restart_button: Button
var _show_image_button: Button
var _completion_dialog: AcceptDialog
var _preview_overlay: Control
var _preview_texture_rect: TextureRect
var _difficulty_group: ButtonGroup


func _ready() -> void:
	_build_background()
	_build_difficulty_bar()
	_build_back_button()
	_build_buttons()
	_build_completion_dialog()
	_build_preview_overlay()
	_start_new_game()


## 开始新的一局：随机选图 + 按当前难度重建棋盘 + 打乱。
func _start_new_game() -> void:
	is_completed = false
	_completion_dialog.hide()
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


## 难度选择栏：位于拼图工作区上方，水平居中。
func _build_difficulty_bar() -> void:
	_difficulty_group = ButtonGroup.new()

	var viewport: Vector2 = get_viewport_rect().size
	var board_top: float = (viewport.y - board_size) * 0.5
	var bar_height := 40.0
	var gap := 12.0

	var bar := HBoxContainer.new()
	bar.name = "DifficultyBar"
	bar.add_theme_constant_override("separation", 12)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.offset_bottom = board_top - gap
	bar.offset_top = bar.offset_bottom - bar_height
	add_child(bar)

	var label := Label.new()
	label.name = "DifficultyLabel"
	label.text = "难度："
	bar.add_child(label)

	_add_difficulty_button(bar, Difficulty.EASY)
	_add_difficulty_button(bar, Difficulty.NORMAL)
	_add_difficulty_button(bar, Difficulty.HARD)


func _add_difficulty_button(bar: HBoxContainer, diff: Difficulty) -> void:
	var btn := Button.new()
	btn.name = "DifficultyButton%d" % diff
	btn.text = DIFFICULTY_NAMES[diff]
	btn.toggle_mode = true
	btn.button_group = _difficulty_group
	btn.button_pressed = (diff == difficulty)
	btn.pressed.connect(_on_difficulty_pressed.bind(diff))
	bar.add_child(btn)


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


func _on_difficulty_pressed(diff: Difficulty) -> void:
	if diff == difficulty:
		return
	difficulty = diff
	_start_new_game()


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

	var gs: int = GRID_SIZES[difficulty]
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
	_completion_dialog.popup_centered()
	_submit_clear_async()


## 通关后异步向服务端提交（服务端负责扣体力、加积分、记录图鉴）。
func _submit_clear_async() -> void:
	var res: Dictionary = await PlayerManager.submit_clear(image_id, DIFFICULTY_API[difficulty])
	if res.get("success", false):
		print("通关已提交：", res.get("message", ""))
	else:
		push_warning("通关提交失败：" + str(res.get("message", "")))


## 重新开始：只重新打乱，不换图、不换难度。
func _on_restart_pressed() -> void:
	is_completed = false
	_completion_dialog.hide()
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
