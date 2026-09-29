/**
 * 数据库模块：连接 MySQL、自动建库、自动建表、初始化默认数据。
 * 本文件包含 MySQL 连接信息，只运行在服务端，客户端永远不可见。
 */
require("dotenv").config();
const mysql = require("mysql2/promise");
const crypto = require("crypto");
const { hashPassword } = require("./auth");

const DB_NAME = process.env.DB_NAME || "puzzle_game";

/** 以「不指定数据库」的方式连接，创建数据库（若不存在）。 */
async function createDatabaseIfNotExists() {
  const conn = await mysql.createConnection({
    host: process.env.DB_HOST || "127.0.0.1",
    port: Number(process.env.DB_PORT || 3306),
    user: process.env.DB_USER || "root",
    password: process.env.DB_PASSWORD || "",
  });
  await conn.query(
    "CREATE DATABASE IF NOT EXISTS `" + DB_NAME + "` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
  );
  await conn.end();
}

/** 连接池（指定数据库）。 */
const pool = mysql.createPool({
  host: process.env.DB_HOST || "127.0.0.1",
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || "root",
  password: process.env.DB_PASSWORD || "",
  database: DB_NAME,
  dateStrings: true,
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
});

const TABLE_SQL = [
  `CREATE TABLE IF NOT EXISTS players (
    player_id VARCHAR(36) PRIMARY KEY,
    player_name VARCHAR(50) NOT NULL UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    salt VARCHAR(64) NOT NULL,
    avatar VARCHAR(255) DEFAULT 'res://assets/avatar/default.png',
    total_points INT NOT NULL DEFAULT 0,
    remaining_points INT NOT NULL DEFAULT 0,
    stamina INT NOT NULL DEFAULT 0,
    currency_s INT NOT NULL DEFAULT 0,
    currency_a INT NOT NULL DEFAULT 0,
    currency_b INT NOT NULL DEFAULT 0,
    coupon_count INT NOT NULL DEFAULT 0,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
  `CREATE TABLE IF NOT EXISTS player_cleared_images (
    id INT AUTO_INCREMENT PRIMARY KEY,
    player_id VARCHAR(36) NOT NULL,
    image_id INT NOT NULL,
    cleared_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_player_image (player_id, image_id),
    FOREIGN KEY (player_id) REFERENCES players(player_id) ON DELETE CASCADE
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
  `CREATE TABLE IF NOT EXISTS player_items (
    id INT AUTO_INCREMENT PRIMARY KEY,
    player_id VARCHAR(36) NOT NULL,
    item_id VARCHAR(50) NOT NULL,
    quantity INT NOT NULL DEFAULT 0,
    UNIQUE KEY uk_player_item (player_id, item_id),
    FOREIGN KEY (player_id) REFERENCES players(player_id) ON DELETE CASCADE
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
  `CREATE TABLE IF NOT EXISTS item_definitions (
    item_id VARCHAR(50) PRIMARY KEY,
    item_name VARCHAR(50) NOT NULL,
    description VARCHAR(255) DEFAULT '',
    currency_type ENUM('S','A','B') NOT NULL,
    price INT NOT NULL,
    icon_type ENUM('text','texture') NOT NULL DEFAULT 'text',
    icon_char VARCHAR(10) DEFAULT '?',
    icon_url VARCHAR(255) DEFAULT '',
    icon_color VARCHAR(20) DEFAULT '#FFFFFF',
    sort_order INT NOT NULL DEFAULT 0,
    is_active TINYINT(1) NOT NULL DEFAULT 1
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
  `CREATE TABLE IF NOT EXISTS lottery_logs (
    id INT AUTO_INCREMENT PRIMARY KEY,
    player_id VARCHAR(36) NOT NULL,
    draw_times INT NOT NULL,
    cost_points INT NOT NULL,
    results_json JSON NOT NULL,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (player_id) REFERENCES players(player_id) ON DELETE CASCADE
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
  `CREATE TABLE IF NOT EXISTS puzzle_images (
    image_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(100) NOT NULL,
    description VARCHAR(255) DEFAULT '',
    image_path VARCHAR(255) NOT NULL,
    thumbnail_path VARCHAR(255) DEFAULT '',
    difficulty ENUM('easy','normal','hard') NOT NULL DEFAULT 'easy',
    sort_order INT NOT NULL DEFAULT 0,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME DEFAULT CURRENT_TIMESTAMP
  ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4`,
];

/** 默认道具定义：[item_id, item_name, currency_type, price, description, icon_type, icon_char, icon_color, sort_order]。 */
const DEFAULT_ITEMS = [
  ["hint", "提示道具", "B", 10, "查看一块碎片的位置", "text", "提", "#66CCFF", 1],
  ["shuffle", "洗牌道具", "B", 15, "重新打乱当前碎片", "text", "洗", "#42A5F5", 2],
  ["extra_stamina", "体力药水", "A", 20, "恢复 10 点体力", "text", "体", "#66BB6A", 3],
  ["rare_box", "稀有宝箱", "S", 50, "随机获得稀有奖励", "text", "宝", "#FFD700", 4],
  ["grand_1", "奖品1", "S", 0, "抽奖大奖道具", "text", "奖1", "#FFAA00", 5],
  ["grand_2", "奖品2", "S", 0, "抽奖大奖道具", "text", "奖2", "#FF7043", 6],
];

/** 默认图鉴图片数据（image_id 与客户端拼图 IMAGE_IDS 对应）。 */
const DEFAULT_IMAGES = [
  [1, "拼图 1", "简单拼图", "/images/puzzle_1.png", "/thumbs/puzzle_1.png", "easy", 1],
  [2, "拼图 2", "普通拼图", "/images/puzzle_2.png", "/thumbs/puzzle_2.png", "normal", 2],
  [3, "拼图 3", "困难拼图", "/images/puzzle_3.png", "/thumbs/puzzle_3.png", "hard", 3],
  [4, "拼图 4", "简单拼图", "/images/puzzle_4.png", "/thumbs/puzzle_4.png", "easy", 4],
];

/** 测试玩家数据 [玩家名, 密码, 总积分]，用于排行榜测试。 */
const TEST_PLAYERS = [
  ["test1", "123456", 120],
  ["test2", "123456", 95],
  ["test3", "123456", 70],
  ["test4", "123456", 45],
  ["test5", "123456", 20],
];

/** 检查并创建排行榜查询索引。 */
async function ensureIndexes() {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM information_schema.STATISTICS WHERE table_schema = ? AND table_name = 'players' AND index_name = 'idx_players_total_points'",
    [DB_NAME]
  );
  if (rows[0].cnt === 0) {
    await pool.query("CREATE INDEX idx_players_total_points ON players (total_points)");
    console.log("[db] 已创建排行榜索引 idx_players_total_points");
  }
}

/** 插入测试玩家（若不存在，密码哈希加盐存储）。 */
async function seedTestPlayers() {
  for (const [name, password, points] of TEST_PLAYERS) {
    const { salt, hash } = hashPassword(password);
    const playerId = crypto.randomUUID();
    await pool.query(
      "INSERT IGNORE INTO players (player_id, player_name, password_hash, salt, total_points, remaining_points) VALUES (?, ?, ?, ?, ?, ?)",
      [playerId, name, hash, salt, points, points]
    );
  }
  console.log("[db] 测试玩家数据检查完成");
}

/** 迁移旧表结构（旧版 lottery_logs 含 reward_type/reward_amount，已废弃）。 */
async function migrateLegacyTables() {
  const [rows] = await pool.query(
    "SELECT COUNT(*) AS cnt FROM information_schema.COLUMNS WHERE table_schema = ? AND table_name = 'lottery_logs' AND column_name = 'reward_type'",
    [DB_NAME]
  );
  if (rows[0].cnt > 0) {
    await pool.query("DROP TABLE lottery_logs");
    console.log("[db] 已删除旧版 lottery_logs 表");
  }
}

/** 补齐 item_definitions 缺失的展示字段（不覆盖已有数据，只补默认值）。 */
async function ensureItemDefinitionColumns() {
  const [cols] = await pool.query(
    "SELECT column_name FROM information_schema.COLUMNS WHERE table_schema = ? AND table_name = 'item_definitions'",
    [DB_NAME]
  );
  const existing = new Set(cols.map((c) => String(c.column_name).toLowerCase()));
  const addColumns = [
    ["icon_type", "ENUM('text','texture') NOT NULL DEFAULT 'text'"],
    ["icon_char", "VARCHAR(10) DEFAULT '?'"],
    ["icon_url", "VARCHAR(255) DEFAULT ''"],
    ["icon_color", "VARCHAR(20) DEFAULT '#FFFFFF'"],
    ["sort_order", "INT NOT NULL DEFAULT 0"],
    ["is_active", "TINYINT(1) NOT NULL DEFAULT 1"],
  ];
  for (const [name, definition] of addColumns) {
    if (!existing.has(name)) {
      await pool.query("ALTER TABLE item_definitions ADD COLUMN " + name + " " + definition);
      console.log("[db] item_definitions 已补齐字段 " + name);
    }
  }
}

/** 建库 + 建表 + 补齐字段 + 插入默认道具与图鉴数据。 */
async function initDatabase() {
  await createDatabaseIfNotExists();
  await migrateLegacyTables();
  for (const sql of TABLE_SQL) {
    await pool.query(sql);
  }
  await ensureItemDefinitionColumns();
  for (const it of DEFAULT_ITEMS) {
    await pool.query(
      "INSERT INTO item_definitions (item_id, item_name, currency_type, price, description, icon_type, icon_char, icon_color, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE item_name = VALUES(item_name), description = VALUES(description), icon_type = VALUES(icon_type), icon_char = VALUES(icon_char), icon_color = VALUES(icon_color), sort_order = VALUES(sort_order)",
      it
    );
  }
  for (const img of DEFAULT_IMAGES) {
    await pool.query(
      "INSERT IGNORE INTO puzzle_images (image_id, title, description, image_path, thumbnail_path, difficulty, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?)",
      img
    );
  }
  await ensureIndexes();
  await seedTestPlayers();
  console.log("[db] 数据库与数据表检查完成");
}

module.exports = { pool, initDatabase };
