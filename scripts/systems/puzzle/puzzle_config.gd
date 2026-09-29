class_name PuzzleConfig
extends RefCounted

## 拼图玩法共享配置：难度枚举 + 网格尺寸 + 名称 + API 映射。
## 主界面（难度选择）与拼图场景共同引用，保证难度定义单一来源。

enum Difficulty { EASY, NORMAL, HARD }

## 各难度对应的网格行列数（与 Difficulty 枚举顺序一致）。
const GRID_SIZES: Array[int] = [3, 4, 5]

## 各难度对应的显示名称。
const DIFFICULTY_NAMES: Array[String] = ["简单 3×3", "普通 4×4", "困难 5×5"]

## 各难度对应的 API 字符串（与服务端一致）。
const DIFFICULTY_API: Array[String] = ["easy", "normal", "hard"]
