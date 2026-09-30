/**
 * 业务路由：注册、登录、玩家数据、通关、抽奖、兑换、道具、体力、点券、图鉴。
 * 全部使用参数化查询防 SQL 注入；涉及多表变更的使用数据库事务。
 */
const express = require("express");
const crypto = require("crypto");
const { pool } = require("./db");
const { hashPassword, verifyPassword, signToken, authMiddleware } = require("./auth");
const { initLotteryPool, drawOnePrize } = require("./lottery_pool");
const { initShopPackages, grantItems, loadShopPackages, saveShopPackages } = require("./shop_packages");

const router = express.Router();

const STAMINA_COST_PER_CLEAR = 1; // 每次通关消耗的体力

const DIFFICULTY_POINTS = { easy: 1, normal: 2, hard: 3 };

/** 货币类型 -> 玩家表字段名 的白名单映射（避免拼接注入）。 */
const CURRENCY_COLUMNS = { S: "currency_s", A: "currency_a", B: "currency_b" };

/** 货币等级（用于兑换方向校验：只允许向下兑换 S→A、A→B）。 */
const CURRENCY_RANK = { S: 3, A: 2, B: 1 };

/** 抽奖奖池（启动时读取并合并 lottery_pool.json）。 */
const lotteryPool = initLotteryPool();

/** 商店礼包（启动时读取并合并 shop_packages.json，可热重载）。 */
let shopPackages = initShopPackages();

/** 保底阈值：每 30 抽必出 A，每 300 抽必出 S。 */
const PITY_A_DRAWS = 30;
const PITY_S_DRAWS = 300;

/** 把奖品转成返回给客户端的结构（icon_url 拼完整 URL）。 */
function toPrizeDto(prize, baseUrl) {
  return {
    prize_id: prize.prize_id,
    type: prize.type,
    currency_type: prize.currency_type || null,
    item_id: prize.item_id || null,
    display_name: prize.display_name || "未知奖品",
    icon_type: prize.icon_type || "text",
    icon_char: prize.icon_char || "?",
    icon_url: prize.icon_url ? baseUrl + prize.icon_url : null,
    icon_color: prize.icon_color || "#FFFFFF",
    amount: prize.amount || 1,
  };
}

/** 从奖池中按货币类型找奖品（保底用）。 */
function findPrizeByCurrency(pool, currencyType) {
  return (
    pool.prizes.find(
      (p) => p.enabled && p.type === "currency" && p.currency_type === currencyType && Number(p.weight) > 0
    ) || null
  );
}

/** 从候选奖品中按权重随机抽一个。 */
function weightedPick(candidates) {
  let total = 0;
  for (const p of candidates) total += Number(p.weight) || 0;
  let roll = Math.random() * total;
  for (const p of candidates) {
    roll -= Number(p.weight) || 0;
    if (roll < 0) return p;
  }
  return candidates[candidates.length - 1];
}

/** 判断奖品是否为 S 级货币。 */
function isS(prize) {
  return prize.type === "currency" && prize.currency_type === "S";
}

/** 判断奖品是否为 A 级货币。 */
function isA(prize) {
  return prize.type === "currency" && prize.currency_type === "A";
}

/**
 * 带保底的单次抽奖：权重随机 + 兜底。
 * counters 为 { draws_since_last_a, draws_since_last_s }，本函数只读。
 * 返回 { prize, forced }，forced 为 's' | 'a' | null。
 */
function drawWithPity(pool, counters) {
  // 300 抽保底：强制 S
  if (counters.draws_since_last_s >= PITY_S_DRAWS - 1) {
    const s = findPrizeByCurrency(pool, "S");
    if (s) return { prize: s, forced: "s" };
  }
  // 30 抽保底：若前面 29 抽没 A，本抽强制 A 或 S（S 概率照算，不计算其他道具）
  if (counters.draws_since_last_a >= PITY_A_DRAWS - 1) {
    const s = findPrizeByCurrency(pool, "S");
    const a = findPrizeByCurrency(pool, "A");
    const candidates = [s, a].filter(Boolean);
    if (candidates.length > 0) {
      const chosen = weightedPick(candidates);
      return { prize: chosen, forced: chosen.currency_type === "S" ? "s" : "a" };
    }
  }
  // 正常权重随机
  return { prize: drawOnePrize(pool), forced: null };
}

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
  const useSkipCard =
    req.body.use_skip_card === true || req.body.use_skip_card === 1 || req.body.use_skip_card === "true";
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
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    const player = rows[0];
    // 使用跳过卡：仍需判断体力是否足够，且需持有跳过卡（跳过卡只代替过程，不代替体力）
    if (useSkipCard) {
      if (player.stamina < STAMINA_COST_PER_CLEAR) {
        await conn.rollback();
        return res.json({ success: false, message: "体力不足，无法使用跳过卡", code: "NOT_ENOUGH_STAMINA" });
      }
      const [skipRows] = await conn.query(
        "SELECT quantity FROM player_items WHERE player_id = ? AND item_id = 'skip_card' FOR UPDATE",
        [req.player_id]
      );
      if (skipRows.length === 0 || skipRows[0].quantity < 1) {
        await conn.rollback();
        return res.json({ success: false, message: "跳过卡不足", code: "NOT_ENOUGH_SKIP_CARD" });
      }
      await conn.query(
        "UPDATE player_items SET quantity = quantity - 1 WHERE player_id = ? AND item_id = 'skip_card'",
        [req.player_id]
      );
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
      message: firstClear
        ? "通关成功，获得 " + points + " 积分，已收录图鉴"
        : "通关成功，获得 " + points + " 积分",
    });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

// 5. 抽奖奖池（仅展示字段，不含权重，供客户端滚动动画使用）
router.get("/lottery/pool", authMiddleware, (req, res) => {
  const baseUrl = req.protocol + "://" + req.get("host");
  const prizes = lotteryPool.prizes.filter((p) => p.enabled).map((p) => toPrizeDto(p, baseUrl));
  res.json({ success: true, data: { prizes } });
});

// 6. 抽奖（1 次或 5 次）
router.post("/lottery/draw", authMiddleware, async (req, res) => {
  const times = Number(req.body.times);
  if (times !== 1 && times !== 5) {
    return res.json({ success: false, message: "抽奖次数只能是 1 或 5", code: "INVALID_TIMES" });
  }
  const cost = times;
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
    // 读取保底计数器（不存在则初始化，并用行锁避免并发超扣）
    await conn.query(
      "INSERT IGNORE INTO player_lottery_counters (player_id, total_draws, draws_since_last_a, draws_since_last_s) VALUES (?, 0, 0, 0)",
      [req.player_id]
    );
    const [counterRows] = await conn.query(
      "SELECT total_draws, draws_since_last_a, draws_since_last_s FROM player_lottery_counters WHERE player_id = ? FOR UPDATE",
      [req.player_id]
    );
    const counters = {
      total_draws: Number(counterRows[0].total_draws) || 0,
      draws_since_last_a: Number(counterRows[0].draws_since_last_a) || 0,
      draws_since_last_s: Number(counterRows[0].draws_since_last_s) || 0,
    };
    const baseUrl = req.protocol + "://" + req.get("host");
    const results = [];
    const logResults = [];
    for (let i = 0; i < times; i++) {
      const { prize } = drawWithPity(lotteryPool, counters);
      if (!prize) {
        await conn.rollback();
        return res.json({ success: false, message: "奖池配置错误", code: "LOTTERY_POOL_ERROR" });
      }
      // 发奖
      if (prize.type === "currency") {
        const col = CURRENCY_COLUMNS[prize.currency_type];
        if (col) {
          await conn.query("UPDATE players SET " + col + " = " + col + " + ? WHERE player_id = ?", [
            prize.amount,
            req.player_id,
          ]);
        }
      } else if (prize.type === "item") {
        await conn.query(
          "INSERT INTO player_items (player_id, item_id, quantity) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE quantity = quantity + ?",
          [req.player_id, prize.item_id, prize.amount, prize.amount]
        );
      }
      results.push(toPrizeDto(prize, baseUrl));
      logResults.push({ prize_id: prize.prize_id, amount: prize.amount });
      // 更新保底计数器：出 S 全清零；出 A 只清 A 计数
      counters.total_draws += 1;
      counters.draws_since_last_a += 1;
      counters.draws_since_last_s += 1;
      if (isS(prize)) {
        counters.draws_since_last_a = 0;
        counters.draws_since_last_s = 0;
      } else if (isA(prize)) {
        counters.draws_since_last_a = 0;
      }
    }
    // 写回计数器
    await conn.query(
      "UPDATE player_lottery_counters SET total_draws = ?, draws_since_last_a = ?, draws_since_last_s = ? WHERE player_id = ?",
      [counters.total_draws, counters.draws_since_last_a, counters.draws_since_last_s, req.player_id]
    );
    // 写日志（只存 prize_id + amount）
    await conn.query(
      "INSERT INTO lottery_logs (player_id, draw_times, cost_points, results_json) VALUES (?, ?, ?, ?)",
      [req.player_id, times, cost, JSON.stringify(logResults)]
    );
    await conn.commit();
    const data = await getPlayerData(req.player_id);
    res.json({
      success: true,
      data: { times, cost_points: cost, remaining_points: data.remaining_points, results, player: data },
    });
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

/** 查询玩家仓库数据（货币 + 道具列表），icon_url 拼完整 URL（空则返回空串）。 */
async function getInventoryData(playerId, baseUrl) {
  const [players] = await pool.query(
    "SELECT coupon_count, currency_s, currency_a, currency_b FROM players WHERE player_id = ?",
    [playerId]
  );
  const currencies = { coupon_count: 0, currency_s: 0, currency_a: 0, currency_b: 0 };
  if (players.length > 0) {
    const p = players[0];
    currencies.coupon_count = p.coupon_count;
    currencies.currency_s = p.currency_s;
    currencies.currency_a = p.currency_a;
    currencies.currency_b = p.currency_b;
  }
  const [rows] = await pool.query(
    `SELECT id.item_id, id.item_name, id.description, id.icon_type, id.icon_char, id.icon_url, id.icon_color,
            COALESCE(pi.quantity, 0) AS quantity
     FROM item_definitions id
     LEFT JOIN player_items pi ON pi.item_id = id.item_id AND pi.player_id = ?
     WHERE id.is_active = 1
     ORDER BY id.sort_order ASC, id.item_id ASC`,
    [playerId]
  );
  const items = rows.map((r) => ({
    item_id: r.item_id,
    item_name: r.item_name,
    description: r.description || "",
    quantity: r.quantity,
    icon_type: r.icon_type,
    icon_char: r.icon_char,
    icon_url: r.icon_url ? baseUrl + r.icon_url : "",
    icon_color: r.icon_color,
  }));
  return { currencies, items };
}

// 15. 获取仓库（货币 + 道具列表）
router.get("/inventory", authMiddleware, async (req, res) => {
  const baseUrl = req.protocol + "://" + req.get("host");
  const data = await getInventoryData(req.player_id, baseUrl);
  res.json({ success: true, data });
});

// 16. 使用道具（事务 + 行锁扣数量，返回最新仓库数据；道具具体效果后续接入）
router.post("/inventory/use", authMiddleware, async (req, res) => {
  const itemId = String(req.body.item_id || "");
  const amount = Number(req.body.amount);
  if (!Number.isInteger(amount) || amount <= 0) {
    return res.json({ success: false, message: "使用数量无效", code: "INVALID_AMOUNT" });
  }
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
    const baseUrl = req.protocol + "://" + req.get("host");
    const data = await getInventoryData(req.player_id, baseUrl);
    res.json({ success: true, data, message: "道具使用成功" });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

/** 查询玩家兑换数据（三种货币 + 三分区兑换项），icon_url 拼完整 URL。 */
async function getExchangeData(playerId, baseUrl) {
  const [players] = await pool.query(
    "SELECT currency_s, currency_a, currency_b FROM players WHERE player_id = ?",
    [playerId]
  );
  const currencies = { currency_s: 0, currency_a: 0, currency_b: 0 };
  if (players.length > 0) {
    currencies.currency_s = players[0].currency_s;
    currencies.currency_a = players[0].currency_a;
    currencies.currency_b = players[0].currency_b;
  }
  const [rows] = await pool.query(
    `SELECT exchange_id, zone, title, description, cost_currency, cost_amount,
            reward_type, reward_currency, reward_item_id, reward_amount,
            icon_type, icon_char, icon_url, icon_color
     FROM exchange_definitions
     WHERE is_active = 1
     ORDER BY sort_order ASC, exchange_id ASC`
  );
  const toDto = (r) => ({
    exchange_id: r.exchange_id,
    zone: r.zone,
    title: r.title,
    description: r.description || "",
    cost_currency: r.cost_currency,
    cost_amount: r.cost_amount,
    reward_type: r.reward_type,
    reward_currency: r.reward_currency,
    reward_item_id: r.reward_item_id,
    reward_amount: r.reward_amount,
    icon_type: r.icon_type,
    icon_char: r.icon_char,
    icon_url: r.icon_url ? baseUrl + r.icon_url : "",
    icon_color: r.icon_color,
  });
  const zones = { S: [], A: [], B: [] };
  for (const r of rows) {
    if (zones[r.zone]) zones[r.zone].push(toDto(r));
  }
  return { currencies, zones };
}

// 17. 获取兑换配置（三种货币 + S/A/B 三分区兑换项）
router.get("/exchange", authMiddleware, async (req, res) => {
  const baseUrl = req.protocol + "://" + req.get("host");
  const data = await getExchangeData(req.player_id, baseUrl);
  res.json({ success: true, data });
});

// 18. 执行兑换（事务 + 行锁；只允许向下兑换 S→A、A→B，禁止向上兑换）
router.post("/exchange/execute", authMiddleware, async (req, res) => {
  const exchangeId = String(req.body.exchange_id || "");
  const times = Number(req.body.times);
  if (!Number.isInteger(times) || times <= 0 || times > 100) {
    return res.json({ success: false, message: "兑换次数无效", code: "INVALID_TIMES" });
  }
  const [defs] = await pool.query(
    "SELECT * FROM exchange_definitions WHERE exchange_id = ? AND is_active = 1",
    [exchangeId]
  );
  if (defs.length === 0) {
    return res.json({ success: false, message: "兑换项不存在", code: "EXCHANGE_NOT_FOUND" });
  }
  const def = defs[0];
  // 方向校验：货币兑换只允许向下（cost 等级 > reward 等级），禁止向上或同级
  if (def.reward_type === "currency") {
    const costRank = CURRENCY_RANK[def.cost_currency];
    const rewardRank = CURRENCY_RANK[def.reward_currency];
    if (!(costRank !== undefined && rewardRank !== undefined && costRank > rewardRank)) {
      return res.json({ success: false, message: "不支持向上兑换", code: "INVALID_DIRECTION" });
    }
  }
  const totalCost = def.cost_amount * times;
  const totalReward = def.reward_amount * times;
  const costCol = CURRENCY_COLUMNS[def.cost_currency];

  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    const player = rows[0];
    if (costCol && player[costCol] < totalCost) {
      await conn.rollback();
      const currencyNames = { S: "S级货币", A: "A级货币", B: "B级货币" };
      return res.json({
        success: false,
        message: (currencyNames[def.cost_currency] || "货币") + "不足",
        code: "NOT_ENOUGH_CURRENCY",
      });
    }
    // 扣除消耗货币
    if (costCol) {
      await conn.query("UPDATE players SET " + costCol + " = " + costCol + " - ? WHERE player_id = ?", [
        totalCost,
        req.player_id,
      ]);
    }
    // 发放奖励
    if (def.reward_type === "currency") {
      const rewardCol = CURRENCY_COLUMNS[def.reward_currency];
      if (rewardCol) {
        await conn.query(
          "UPDATE players SET " + rewardCol + " = " + rewardCol + " + ? WHERE player_id = ?",
          [totalReward, req.player_id]
        );
      }
    } else if (def.reward_type === "item") {
      await conn.query(
        "INSERT INTO player_items (player_id, item_id, quantity) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE quantity = quantity + ?",
        [req.player_id, def.reward_item_id, totalReward, totalReward]
      );
    }
    // 写兑换日志
    await conn.query("INSERT INTO exchange_logs (player_id, exchange_id, times) VALUES (?, ?, ?)", [
      req.player_id,
      def.exchange_id,
      times,
    ]);
    await conn.commit();
    const baseUrl = req.protocol + "://" + req.get("host");
    const data = await getExchangeData(req.player_id, baseUrl);
    res.json({
      success: true,
      data,
      message: "兑换成功",
      result: {
        exchange_id: def.exchange_id,
        reward_type: def.reward_type,
        reward_currency: def.reward_currency,
        reward_item_id: def.reward_item_id,
        reward_amount: totalReward,
      },
    });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
});

/** 查询商店数据（点券 + 礼包列表，含每日限购状态），icon_url 拼完整 URL。 */
async function getShopData(playerId, baseUrl) {
  const [players] = await pool.query("SELECT coupon_count FROM players WHERE player_id = ?", [playerId]);
  const couponCount = players.length > 0 ? Number(players[0].coupon_count) : 0;
  const [limitRows] = await pool.query(
    "SELECT package_id, purchase_count FROM shop_daily_limits WHERE player_id = ? AND purchase_date = CURDATE()",
    [playerId]
  );
  const purchasedMap = {};
  for (const r of limitRows) purchasedMap[r.package_id] = Number(r.purchase_count);
  const packages = shopPackages.packages.map((p) => {
    const dailyLimit = Number(p.daily_limit) || 0;
    const purchased = Number(purchasedMap[p.package_id]) || 0;
    const price = Number(p.price) || 0;
    const dto = {
      package_id: p.package_id,
      title: p.title || "未命名礼包",
      description: p.description || "",
      price_type: p.price_type || "coupon",
      price: price,
      daily_limit: dailyLimit,
      purchased_today: purchased,
      can_buy: dailyLimit === 0 || purchased < dailyLimit,
      icon_type: p.icon_type || "text",
      icon_char: p.icon_char || "?",
      icon_url: p.icon_url ? baseUrl + p.icon_url : "",
      icon_color: p.icon_color || "#FFFFFF",
      items: Array.isArray(p.items) ? p.items : [],
    };
    if (p.price_type === "coupon") {
      dto.coupon_enough = couponCount >= price;
    }
    if (p.price_type === "free") {
      dto.can_claim = dailyLimit === 0 || purchased < dailyLimit;
    }
    return dto;
  });
  return { coupon_count: couponCount, packages };
}

/** 通用购买/领取处理：free 直接领、coupon 扣点券、rmb 模拟支付直接发。 */
async function purchasePackage(req, res, expectedPriceType) {
  let packageId = String(req.body.package_id || "");
  // 免费礼包固定唯一，客户端 claim-free 不传 package_id 时回退到 free_package
  if (expectedPriceType === "free" && packageId === "") {
    packageId = "free_package";
  }
  const pkg = shopPackages.packages.find((p) => p.package_id === packageId);
  if (!pkg) {
    return res.json({ success: false, message: "礼包不存在", code: "PACKAGE_NOT_FOUND" });
  }
  if (pkg.price_type !== expectedPriceType) {
    return res.json({ success: false, message: "礼包类型不匹配", code: "WRONG_PACKAGE_TYPE" });
  }
  const dailyLimit = Number(pkg.daily_limit) || 0;
  const price = Number(pkg.price) || 0;
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query("SELECT * FROM players WHERE player_id = ? FOR UPDATE", [req.player_id]);
    if (rows.length === 0) {
      await conn.rollback();
      return res.json({ success: false, message: "玩家不存在", code: "PLAYER_NOT_FOUND" });
    }
    const player = rows[0];
    // 每日限购校验
    const [limitRows] = await conn.query(
      "SELECT purchase_count FROM shop_daily_limits WHERE player_id = ? AND package_id = ? AND purchase_date = CURDATE()",
      [req.player_id, packageId]
    );
    const purchased = limitRows.length > 0 ? Number(limitRows[0].purchase_count) : 0;
    if (dailyLimit > 0 && purchased >= dailyLimit) {
      await conn.rollback();
      return res.json({ success: false, message: "今日购买次数已达上限", code: "DAILY_LIMIT_REACHED" });
    }
    // 扣费：仅点券礼包扣点券；免费/人民币礼包不扣（rmb 开发阶段模拟支付）
    if (expectedPriceType === "coupon") {
      if (player.coupon_count < price) {
        await conn.rollback();
        return res.json({ success: false, message: "点券不足", code: "NOT_ENOUGH_COUPON" });
      }
      await conn.query("UPDATE players SET coupon_count = coupon_count - ? WHERE player_id = ?", [
        price,
        req.player_id,
      ]);
    }
    // 发放礼包内容（统一 grantItems，不写死道具类型）
    await grantItems(conn, req.player_id, pkg.items || []);
    // 更新每日限购
    await conn.query(
      "INSERT INTO shop_daily_limits (player_id, package_id, purchase_date, purchase_count) VALUES (?, ?, CURDATE(), 1) ON DUPLICATE KEY UPDATE purchase_count = purchase_count + 1",
      [req.player_id, packageId]
    );
    // 写购买日志
    await conn.query(
      "INSERT INTO shop_purchase_logs (player_id, package_id, price_type, price_amount, items_json) VALUES (?, ?, ?, ?, ?)",
      [req.player_id, packageId, pkg.price_type, price, JSON.stringify(pkg.items || [])]
    );
    await conn.commit();
    const baseUrl = req.protocol + "://" + req.get("host");
    const data = await getShopData(req.player_id, baseUrl);
    res.json({ success: true, data, message: "购买成功" });
  } catch (e) {
    await conn.rollback();
    throw e;
  } finally {
    conn.release();
  }
}

// 19. 获取商店（点券 + 免费/点券/人民币礼包，含限购状态）
router.get("/shop", authMiddleware, async (req, res) => {
  const baseUrl = req.protocol + "://" + req.get("host");
  const data = await getShopData(req.player_id, baseUrl);
  res.json({ success: true, data });
});

// 20. 领取免费礼包
router.post("/shop/claim-free", authMiddleware, async (req, res) => {
  await purchasePackage(req, res, "free");
});

// 21. 购买点券礼包
router.post("/shop/buy-coupon", authMiddleware, async (req, res) => {
  await purchasePackage(req, res, "coupon");
});

// 22. 购买人民币礼包（开发阶段模拟支付，直接发放）
router.post("/shop/buy-rmb", authMiddleware, async (req, res) => {
  await purchasePackage(req, res, "rmb");
});

// 23. 管理员热重载礼包配置（普通客户端不可调用）
router.post("/admin/shop/reload", (req, res) => {
  const adminToken = process.env.ADMIN_TOKEN || "admin123";
  if (req.get("X-Admin-Token") !== adminToken) {
    return res.json({ success: false, message: "无权限", code: "FORBIDDEN" });
  }
  shopPackages = loadShopPackages();
  saveShopPackages(shopPackages);
  res.json({ success: true, data: { package_count: shopPackages.packages.length }, message: "礼包配置已重载" });
});

module.exports = router;
