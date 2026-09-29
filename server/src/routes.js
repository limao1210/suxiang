/**
 * 业务路由：注册、登录、玩家数据、通关、抽奖、兑换、道具、体力、点券、图鉴。
 * 全部使用参数化查询防 SQL 注入；涉及多表变更的使用数据库事务。
 */
const express = require("express");
const crypto = require("crypto");
const { pool } = require("./db");
const { hashPassword, verifyPassword, signToken, authMiddleware } = require("./auth");

const router = express.Router();

const STAMINA_COST_PER_CLEAR = 1; // 每次通关消耗的体力

const DIFFICULTY_POINTS = { easy: 1, normal: 2, hard: 3 };

/** 货币类型 -> 玩家表字段名 的白名单映射（避免拼接注入）。 */
const CURRENCY_COLUMNS = { S: "currency_s", A: "currency_a", B: "currency_b" };

/** 查询某个玩家的完整数据（含道具、已通关图片）。 */
async function getPlayerData(playerId) {
  const [rows] = await pool.query("SELECT * FROM players WHERE player_id = ?", [playerId]);
  if (rows.length === 0) return null;
  const player = rows[0];
  const [items] = await pool.query("SELECT item_id, quantity FROM player_items WHERE player_id = ?", [playerId]);
  const [cleared] = await pool.query(
    "SELECT image_id FROM player_cleared_images WHERE player_id = ? ORDER BY image_id",
    [playerId]
  );
  const itemsMap = {};
  for (const it of items) itemsMap[it.item_id] = it.quantity;
  return {
    player_id: player.player_id,
    player_name: player.player_name,
    avatar: player.avatar,
    total_points: player.total_points,
    remaining_points: player.remaining_points,
    stamina: player.stamina,
    items: itemsMap,
    currency_s: player.currency_s,
    currency_a: player.currency_a,
    currency_b: player.currency_b,
    coupon_count: player.coupon_count,
    cleared_image_ids: cleared.map((c) => c.image_id),
  };
}

// 健康检查
router.get("/health", (_req, res) => {
  res.json({ success: true, data: { status: "ok" } });
});

// 1. 注册
router.post("/register", async (req, res) => {
  const playerName = String(req.body.player_name || "").trim();
  const password = String(req.body.password || "");
  if (playerName.length < 2 || playerName.length > 20) {
    return res.json({ success: false, message: "玩家名长度需在 2~20 之间", code: "INVALID_NAME" });
  }
  if (password.length < 6) {
    return res.json({ success: false, message: "密码长度至少 6 位", code: "INVALID_PASSWORD" });
  }
  const { salt, hash } = hashPassword(password);
  const playerId = crypto.randomUUID();
  try {
    await pool.query(
      "INSERT INTO players (player_id, player_name, password_hash, salt) VALUES (?, ?, ?, ?)",
      [playerId, playerName, hash, salt]
    );
  } catch (e) {
    if (e.code === "ER_DUP_ENTRY") {
      return res.json({ success: false, message: "玩家名已存在", code: "NAME_TAKEN" });
    }
    throw e;
  }
  const token = signToken(playerId);
  res.json({ success: true, data: { player_id: playerId, player_name: playerName, token } });
});

// 2. 登录
router.post("/login", async (req, res) => {
  const playerName = String(req.body.player_name || "").trim();
  const password = String(req.body.password || "");
  const [rows] = await pool.query("SELECT * FROM players WHERE player_name = ?", [playerName]);
  if (rows.length === 0 || !verifyPassword(password, rows[0].salt, rows[0].password_hash)) {
    return res.json({ success: false, message: "玩家名或密码错误", code: "BAD_CREDENTIALS" });
  }
  const token = signToken(rows[0].player_id);
  res.json({
    success: true,
    data: { player_id: rows[0].player_id, player_name: rows[0].player_name, token },
  });
});

// 3. 获取当前玩家数据
router.get("/player/me", authMiddleware, async (req, res) => {
  const data = await getPlayerData(req.player_id);
  if (!data) return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
  res.json({ success: true, data });
});

// 4. 提交通关
router.post("/clear", authMiddleware, async (req, res) => {
  const imageId = Number(req.body.image_id);
  const difficulty = String(req.body.difficulty || "easy");
  const points = DIFFICULTY_POINTS[difficulty];
  if (!Number.isInteger(imageId) || imageId <= 0) {
    return res.json({ success: false, message: "图片 ID 无效", code: "INVALID_IMAGE" });
  }
  if (points === undefined) {
    return res.json({ success: false, message: "难度无效", code: "INVALID_DIFFICULTY" });
  }
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT player_id FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    // 记录图鉴（同一图片只记录一次，用于图鉴收集）
    let firstClear = false;
    const [existing] = await conn.query(
      "SELECT id FROM player_cleared_images WHERE player_id = ? AND image_id = ?",
      [req.player_id, imageId]
    );
    if (existing.length === 0) {
      firstClear = true;
      await conn.query(
        "INSERT INTO player_cleared_images (player_id, image_id) VALUES (?, ?)",
        [req.player_id, imageId]
      );
    }
    // 每次通关都按难度发放积分（1/2/3）
    await conn.query(
      "UPDATE players SET total_points = total_points + ?, remaining_points = remaining_points + ? WHERE player_id = ?",
      [points, points, req.player_id]
    );
    // 扣一点体力（不低于 0）
    await conn.query(
      "UPDATE players SET stamina = GREATEST(stamina - ?, 0) WHERE player_id = ?",
      [STAMINA_COST_PER_CLEAR, req.player_id]
    );
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({
      success: true,
      data,
      message: firstClear ? "通关成功，获得 " + points + " 积分，已收录图鉴" : "通关成功，获得 " + points + " 积分",
    });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 5. 抽奖
router.post("/lottery", authMiddleware, async (req, res) => {
  const cost = Math.max(1, Number(req.body.cost) || 1);
  const roll = Math.random();
  let rewardType;
  let rewardAmount;
  if (roll < 0.05) {
    rewardType = "S";
    rewardAmount = 10;
  } else if (roll < 0.3) {
    rewardType = "A";
    rewardAmount = 20;
  } else {
    rewardType = "B";
    rewardAmount = 30;
  }
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    if (rows[0].remaining_points < cost) {
      await conn.rollback();
      return res.json({ success: false, message: "剩余积分不足", code: "NOT_ENOUGH_POINTS" });
    }
    await conn.query("UPDATE players SET remaining_points = remaining_points - ? WHERE player_id = ?", [
      cost,
      req.player_id,
    ]);
    const col = CURRENCY_COLUMNS[rewardType];
    await conn.query("UPDATE players SET " + col + " = " + col + " + ? WHERE player_id = ?", [
      rewardAmount,
      req.player_id,
    ]);
    await conn.query("INSERT INTO lottery_logs (player_id, reward_type, reward_amount) VALUES (?, ?, ?)", [
      req.player_id,
      rewardType,
      rewardAmount,
    ]);
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data, message: "抽中 " + rewardType + " 级货币 x" + rewardAmount });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 6. 兑换道具
router.post("/exchange", authMiddleware, async (req, res) => {
  const itemId = String(req.body.item_id || "");
  const currencyType = String(req.body.currency_type || "").toUpperCase();
  const amount = Math.max(1, Number(req.body.amount) || 1);
  if (!CURRENCY_COLUMNS[currencyType]) {
    return res.json({ success: false, message: "货币类型无效", code: "INVALID_CURRENCY" });
  }
  const [defs] = await pool.query("SELECT * FROM item_definitions WHERE item_id = ?", [itemId]);
  if (defs.length === 0) {
    return res.json({ success: false, message: "道具不存在", code: "ITEM_NOT_FOUND" });
  }
  const totalCost = defs[0].price * amount;
  const col = CURRENCY_COLUMNS[currencyType];
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    if (rows[0][col] < totalCost) {
      await conn.rollback();
      return res.json({ success: false, message: "货币不足", code: "NOT_ENOUGH_CURRENCY" });
    }
    await conn.query("UPDATE players SET " + col + " = " + col + " - ? WHERE player_id = ?", [
      totalCost,
      req.player_id,
    ]);
    await conn.query(
      "INSERT INTO player_items (player_id, item_id, quantity) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE quantity = quantity + ?",
      [req.player_id, itemId, amount, amount]
    );
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data, message: "兑换成功" });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 7. 使用道具
router.post("/use-item", authMiddleware, async (req, res) => {
  const itemId = String(req.body.item_id || "");
  const amount = Math.max(1, Number(req.body.amount) || 1);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query(
      "SELECT quantity FROM player_items WHERE player_id = ? AND item_id = ? FOR UPDATE",
      [req.player_id, itemId]
    );
    if (rows.length === 0 || rows[0].quantity < amount) {
      await conn.rollback();
      return res.json({ success: false, message: "道具数量不足", code: "NOT_ENOUGH_ITEM" });
    }
    await conn.query(
      "UPDATE player_items SET quantity = quantity - ? WHERE player_id = ? AND item_id = ?",
      [amount, req.player_id, itemId]
    );
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data, message: "道具使用成功" });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 8. 消耗体力
router.post("/stamina/consume", authMiddleware, async (req, res) => {
  const amount = Math.max(1, Number(req.body.amount) || 1);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    if (rows[0].stamina < amount) {
      await conn.rollback();
      return res.json({ success: false, message: "体力不足", code: "NOT_ENOUGH_STAMINA" });
    }
    await conn.query("UPDATE players SET stamina = stamina - ? WHERE player_id = ?", [amount, req.player_id]);
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 9. 恢复体力
router.post("/stamina/restore", authMiddleware, async (req, res) => {
  const amount = Math.max(1, Number(req.body.amount) || 1);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    await conn.query("UPDATE players SET stamina = stamina + ? WHERE player_id = ?", [
      amount,
      req.player_id,
    ]);
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 10. 增加点券
router.post("/coupons/add", authMiddleware, async (req, res) => {
  const amount = Math.max(1, Number(req.body.amount) || 1);
  await pool.query("UPDATE players SET coupon_count = coupon_count + ? WHERE player_id = ?", [
    amount,
    req.player_id,
  ]);
  const data = await getPlayerData(req.player_id);
  res.json({ success: true, data });
});

// 11. 扣除点券
router.post("/coupons/spend", authMiddleware, async (req, res) => {
  const amount = Math.max(1, Number(req.body.amount) || 1);
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    if (rows[0].coupon_count < amount) {
      await conn.rollback();
      return res.json({ success: false, message: "点券不足", code: "NOT_ENOUGH_COUPON" });
    }
    await conn.query("UPDATE players SET coupon_count = coupon_count - ? WHERE player_id = ?", [
      amount,
      req.player_id,
    ]);
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({ success: true, data });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 12. 查询图鉴收集
router.get("/collection", authMiddleware, async (req, res) => {
  const [cleared] = await pool.query(
    "SELECT image_id FROM player_cleared_images WHERE player_id = ? ORDER BY image_id",
    [req.player_id]
  );
  const ids = cleared.map((c) => c.image_id);
  res.json({ success: true, data: { cleared_image_ids: ids, cleared_count: ids.length } });
});

// 13. 图鉴列表（未解锁不返回原图/缩略图 URL）
router.get("/gallery", authMiddleware, async (req, res) => {
  const [rows] = await pool.query(
    `SELECT pi.image_id, pi.title, pi.description, pi.image_path, pi.thumbnail_path, pi.difficulty,
            pi.sort_order, pci.cleared_at
     FROM puzzle_images pi
     LEFT JOIN player_cleared_images pci ON pci.image_id = pi.image_id AND pci.player_id = ?
     WHERE pi.is_active = 1
     ORDER BY pi.sort_order ASC, pi.image_id ASC`,
    [req.player_id]
  );
  const baseUrl = req.protocol + "://" + req.get("host");
  let clearedCount = 0;
  const images = rows.map((r) => {
    const unlocked = r.cleared_at != null;
    if (unlocked) clearedCount += 1;
    return {
      image_id: r.image_id,
      title: unlocked ? r.title : "???",
      description: unlocked ? r.description : "",
      difficulty: r.difficulty,
      unlocked: unlocked,
      thumbnail_url: unlocked ? baseUrl + r.thumbnail_path : null,
      image_url: unlocked ? baseUrl + r.image_path : null,
      cleared_at: r.cleared_at,
    };
  });
  res.json({ success: true, data: { total_count: rows.length, cleared_count: clearedCount, images } });
});

// 14. 排行榜（按总积分降序，前 100 名 + 当前玩家排名）
router.get("/leaderboard", authMiddleware, async (req, res) => {
  const limit = Math.min(Math.max(1, Number(req.query.limit) || 50), 100);
  const offset = Math.max(0, Number(req.query.offset) || 0);
  const [[total]] = await pool.query("SELECT COUNT(*) AS cnt FROM players");
  const [rows] = await pool.query(
    "SELECT player_id, player_name, avatar, total_points FROM players ORDER BY total_points DESC, created_at ASC LIMIT ? OFFSET ?",
    [limit, offset]
  );
  const baseUrl = req.protocol + "://" + req.get("host");
  const toAvatarUrl = (avatar) =>
    avatar && avatar.startsWith("/") ? baseUrl + avatar : baseUrl + "/avatars/default.png";
  const entries = rows.map((r, i) => ({
    rank: offset + i + 1,
    player_id: r.player_id,
    player_name: r.player_name,
    avatar_url: toAvatarUrl(r.avatar),
    total_points: r.total_points,
  }));
  // 当前玩家排名
  let my_rank = 0;
  let my_entry = null;
  const [meRows] = await pool.query(
    "SELECT player_id, player_name, avatar, total_points, created_at FROM players WHERE player_id = ?",
    [req.player_id]
  );
  if (meRows.length > 0) {
    const me = meRows[0];
    const [[cntRow]] = await pool.query(
      "SELECT COUNT(*) AS cnt FROM players WHERE total_points > ? OR (total_points = ? AND created_at < ?)",
      [me.total_points, me.total_points, me.created_at]
    );
    my_rank = cntRow.cnt + 1;
    my_entry = {
      rank: my_rank,
      player_id: me.player_id,
      player_name: me.player_name,
      avatar_url: toAvatarUrl(me.avatar),
      total_points: me.total_points,
    };
  }
  res.json({
    success: true,
    data: { total_count: total.cnt, limit, offset, entries, my_rank, my_entry },
  });
});

module.exports = router;
