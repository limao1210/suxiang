/**
 * 商店礼包模块：读取、合并、保存、热重载礼包 JSON，并提供通用发奖函数 grantItems。
 *
 * 合并规则（保证不覆盖用户已有配置）：
 * 1. 已有礼包：price / items / daily_limit 绝不覆盖，其余缺失字段用默认值补齐。
 * 2. 默认池新增的礼包自动追加。
 * 3. 不删除 JSON 中额外存在的礼包。
 *
 * 发奖规则（版本二核心诉求）：
 * - items 支持 type = stamina / skip_card / item，服务端用统一 grantItems 发放，不写死道具。
 * - 后期加新道具只改 JSON + item_definitions，不改本文件。
 */
const fs = require("fs");
const path = require("path");

const PACKAGES_PATH = path.join(__dirname, "..", "config", "shop_packages.json");

/** 内置默认礼包（与 shop_packages.json 一致）。 */
const DEFAULT_PACKAGES = {
  version: 1,
  packages: [
    { package_id: "free_package", title: "免费礼包", description: "每日免费领取 1 体力", price_type: "free", price: 0, daily_limit: 1, items: [{ type: "stamina", amount: 1 }], icon_type: "text", icon_char: "免", icon_url: "", icon_color: "#66BB6A" },
    { package_id: "coupon_100", title: "100点券礼包", description: "2 体力，每日限购 2 次", price_type: "coupon", price: 100, daily_limit: 2, items: [{ type: "stamina", amount: 2 }], icon_type: "text", icon_char: "体", icon_url: "", icon_color: "#66BB6A" },
    { package_id: "coupon_200", title: "200点券礼包", description: "5 体力，每日限购 1 次", price_type: "coupon", price: 200, daily_limit: 1, items: [{ type: "stamina", amount: 5 }], icon_type: "text", icon_char: "体", icon_url: "", icon_color: "#66BB6A" },
    { package_id: "coupon_500", title: "500点券礼包", description: "10 跳过卡，不限购", price_type: "coupon", price: 500, daily_limit: 0, items: [{ type: "skip_card", amount: 10 }], icon_type: "text", icon_char: "跳", icon_url: "", icon_color: "#00E676" },
    { package_id: "coupon_2000", title: "2000点券礼包", description: "40 跳过卡，不限购", price_type: "coupon", price: 2000, daily_limit: 0, items: [{ type: "skip_card", amount: 40 }], icon_type: "text", icon_char: "跳", icon_url: "", icon_color: "#00E676" },
    { package_id: "rmb_6", title: "6元礼包", description: "1 体力", price_type: "rmb", price: 6, daily_limit: 0, items: [{ type: "stamina", amount: 1 }], icon_type: "text", icon_char: "6", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_30", title: "30元礼包", description: "5 体力 + 1 跳过卡", price_type: "rmb", price: 30, daily_limit: 0, items: [{ type: "stamina", amount: 5 }, { type: "skip_card", amount: 1 }], icon_type: "text", icon_char: "30", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_68", title: "68元礼包", description: "12 体力 + 3 跳过卡", price_type: "rmb", price: 68, daily_limit: 0, items: [{ type: "stamina", amount: 12 }, { type: "skip_card", amount: 3 }], icon_type: "text", icon_char: "68", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_128", title: "128元礼包", description: "24 体力 + 6 跳过卡", price_type: "rmb", price: 128, daily_limit: 0, items: [{ type: "stamina", amount: 24 }, { type: "skip_card", amount: 6 }], icon_type: "text", icon_char: "128", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_198", title: "198元礼包", description: "38 体力 + 10 跳过卡", price_type: "rmb", price: 198, daily_limit: 0, items: [{ type: "stamina", amount: 38 }, { type: "skip_card", amount: 10 }], icon_type: "text", icon_char: "198", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_328", title: "328元礼包", description: "65 体力 + 18 跳过卡", price_type: "rmb", price: 328, daily_limit: 0, items: [{ type: "stamina", amount: 65 }, { type: "skip_card", amount: 18 }], icon_type: "text", icon_char: "328", icon_url: "", icon_color: "#FFD700" },
    { package_id: "rmb_648", title: "648元礼包", description: "130 体力 + 40 跳过卡", price_type: "rmb", price: 648, daily_limit: 0, items: [{ type: "stamina", amount: 130 }, { type: "skip_card", amount: 40 }], icon_type: "text", icon_char: "648", icon_url: "", icon_color: "#FFD700" },
  ],
};

/** 单个礼包字段的默认值（补缺失字段用）。 */
const PACKAGE_DEFAULTS = {
  title: "未命名礼包",
  description: "",
  price_type: "coupon",
  price: 0,
  daily_limit: 0,
  items: [],
  icon_type: "text",
  icon_char: "?",
  icon_url: "",
  icon_color: "#FFFFFF",
};

/** 读取礼包；文件不存在则写入默认配置。 */
function loadShopPackages() {
  if (!fs.existsSync(PACKAGES_PATH)) {
    const dir = path.dirname(PACKAGES_PATH);
    if (!fs.existsSync(dir)) fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(PACKAGES_PATH, JSON.stringify(DEFAULT_PACKAGES, null, 2));
    return JSON.parse(JSON.stringify(DEFAULT_PACKAGES));
  }
  try {
    const raw = fs.readFileSync(PACKAGES_PATH, "utf8");
    const existing = JSON.parse(raw);
    return mergeShopPackages(DEFAULT_PACKAGES, existing);
  } catch (e) {
    console.error("[shop] 礼包 JSON 解析失败，使用默认配置：", e);
    return JSON.parse(JSON.stringify(DEFAULT_PACKAGES));
  }
}

/** 合并默认礼包与已有礼包（price / items / daily_limit 不覆盖）。 */
function mergeShopPackages(defaultPkg, existingPkg) {
  const existingPackages = Array.isArray(existingPkg.packages) ? existingPkg.packages : [];
  const existingMap = new Map();
  for (const p of existingPackages) {
    if (p && p.package_id) existingMap.set(p.package_id, p);
  }
  const merged = [];
  for (const def of defaultPkg.packages) {
    const old = existingMap.get(def.package_id);
    if (old) {
      // 已有：以 old 为准（price/items/daily_limit 保留），缺失字段用 def 补齐
      merged.push({
        ...def,
        ...old,
        price: old.price !== undefined ? old.price : def.price,
        items: old.items !== undefined ? old.items : def.items,
        daily_limit: old.daily_limit !== undefined ? old.daily_limit : def.daily_limit,
      });
    } else {
      merged.push({ ...def });
    }
  }
  const defIds = new Set(defaultPkg.packages.map((d) => d.package_id));
  for (const p of existingPackages) {
    if (p && p.package_id && !defIds.has(p.package_id)) {
      merged.push({ ...PACKAGE_DEFAULTS, ...p });
    }
  }
  return { ...defaultPkg, ...existingPkg, packages: merged };
}

/** 保存礼包 JSON。 */
function saveShopPackages(packages) {
  fs.writeFileSync(PACKAGES_PATH, JSON.stringify(packages, null, 2));
}

/** 初始化礼包：读取 + 合并 + 回写。 */
function initShopPackages() {
  const packages = loadShopPackages();
  saveShopPackages(packages);
  console.log("[shop] 礼包配置初始化完成，礼包数：" + packages.packages.length);
  return packages;
}

/**
 * 通用发奖函数：在事务连接 conn 上发放 items。
 * items 元素支持 type = stamina / skip_card / item（item 需带 item_id）。
 */
async function grantItems(conn, playerId, items) {
  for (const item of items) {
    const amount = Number(item.amount) || 0;
    if (amount <= 0) continue;
    if (item.type === "stamina") {
      await conn.query("UPDATE players SET stamina = stamina + ? WHERE player_id = ?", [amount, playerId]);
    } else if (item.type === "skip_card") {
      await conn.query(
        "INSERT INTO player_items (player_id, item_id, quantity) VALUES (?, 'skip_card', ?) ON DUPLICATE KEY UPDATE quantity = quantity + ?",
        [playerId, amount, amount]
      );
    } else if (item.type === "item") {
      await conn.query(
        "INSERT INTO player_items (player_id, item_id, quantity) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE quantity = quantity + ?",
        [playerId, item.item_id, amount, amount]
      );
    }
  }
}

module.exports = { DEFAULT_PACKAGES, PACKAGE_DEFAULTS, loadShopPackages, mergeShopPackages, saveShopPackages, initShopPackages, grantItems };
