/**
 * 抽奖奖池模块：读取、合并、保存奖池 JSON，并提供按权重随机抽取。
 *
 * 合并规则（保证不覆盖用户已有配置）：
 * 1. 已有奖品：weight 与 icon_url 绝不覆盖，其余缺失字段用默认值补齐。
 * 2. 默认池新增的奖品自动追加。
 * 3. 不删除 JSON 中额外存在的奖品。
 */
const fs = require("fs");
const path = require("path");

const POOL_PATH = path.join(__dirname, "..", "config", "lottery_pool.json");

/** 内置默认奖池。 */
const DEFAULT_POOL = {
  version: 2,
  updated_at: "",
  prizes: [
    { prize_id: "currency_s", type: "currency", currency_type: "S", display_name: "S级货币", icon_type: "text", icon_char: "S", icon_url: "", icon_color: "#FFD700", amount: 1, weight: 1, enabled: true },
    { prize_id: "currency_a", type: "currency", currency_type: "A", display_name: "A级货币", icon_type: "text", icon_char: "A", icon_url: "", icon_color: "#B388FF", amount: 1, weight: 30, enabled: true },
    { prize_id: "currency_b", type: "currency", currency_type: "B", display_name: "B级货币", icon_type: "text", icon_char: "B", icon_url: "", icon_color: "#64B5F6", amount: 1, weight: 270, enabled: true },
    { prize_id: "grand_1", type: "item", item_id: "grand_1", display_name: "奖品1", icon_type: "text", icon_char: "奖1", icon_url: "", icon_color: "#FF7043", amount: 1, weight: 1, enabled: true },
    { prize_id: "grand_2", type: "item", item_id: "grand_2", display_name: "奖品2", icon_type: "text", icon_char: "奖2", icon_url: "", icon_color: "#FF7043", amount: 1, weight: 1, enabled: true },
  ],
};

/** 单个奖品字段的默认值（补缺失字段用）。 */
const PRIZE_DEFAULTS = {
  type: "currency",
  display_name: "未知奖品",
  icon_type: "text",
  icon_char: "?",
  icon_url: "",
  icon_color: "#FFFFFF",
  amount: 1,
  weight: 1,
  enabled: true,
};

/** 读取奖池；文件不存在则写入默认奖池。 */
function loadLotteryPool() {
  if (!fs.existsSync(POOL_PATH)) {
    const dir = path.dirname(POOL_PATH);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(POOL_PATH, JSON.stringify(DEFAULT_POOL, null, 2));
    return JSON.parse(JSON.stringify(DEFAULT_POOL));
  }
  try {
    const raw = fs.readFileSync(POOL_PATH, "utf8");
    const existing = JSON.parse(raw);
    return mergeLotteryPool(DEFAULT_POOL, existing);
  } catch (e) {
    console.error("[lottery] 奖池 JSON 解析失败，使用默认奖池：", e);
    return JSON.parse(JSON.stringify(DEFAULT_POOL));
  }
}

/** 合并默认奖池与已有奖池（weight/icon_url 不覆盖）。 */
function mergeLotteryPool(defaultPool, existingPool) {
  const existingPrizes = Array.isArray(existingPool.prizes) ? existingPool.prizes : [];
  const existingMap = new Map();
  for (const p of existingPrizes) {
    if (p && p.prize_id) existingMap.set(p.prize_id, p);
  }
  const merged = [];
  for (const def of defaultPool.prizes) {
    const old = existingMap.get(def.prize_id);
    // 已有：以 old 为准（weight/icon_url 保留），缺失字段用 def 补齐
    merged.push(old ? { ...def, ...old } : { ...def });
  }
  const defIds = new Set(defaultPool.prizes.map((d) => d.prize_id));
  for (const p of existingPrizes) {
    if (p && p.prize_id && !defIds.has(p.prize_id)) {
      merged.push({ ...PRIZE_DEFAULTS, ...p });
    }
  }
  return { ...defaultPool, ...existingPool, prizes: merged };
}

/** 保存奖池 JSON。 */
function saveLotteryPool(pool) {
  fs.writeFileSync(POOL_PATH, JSON.stringify(pool, null, 2));
}

/** 按权重随机抽取一个奖品（仅 enabled 且 weight>0）。 */
function drawOnePrize(pool) {
  const enabled = pool.prizes.filter((p) => p.enabled && Number(p.weight) > 0);
  if (enabled.length === 0) return null;
  let total = 0;
  for (const p of enabled) total += Number(p.weight) || 0;
  let roll = Math.random() * total;
  for (const p of enabled) {
    roll -= Number(p.weight) || 0;
    if (roll < 0) return p;
  }
  return enabled[enabled.length - 1];
}

/** 初始化奖池：读取 + 合并 + 回写。 */
function initLotteryPool() {
  const pool = loadLotteryPool();
  saveLotteryPool(pool);
  console.log("[lottery] 奖池初始化完成，奖品数：" + pool.prizes.length);
  return pool;
}

module.exports = { DEFAULT_POOL, loadLotteryPool, mergeLotteryPool, saveLotteryPool, drawOnePrize, initLotteryPool };
