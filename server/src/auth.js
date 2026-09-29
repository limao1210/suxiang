/**
 * 鉴权与密码安全模块：
 * - 密码使用 Node 内置 crypto.scrypt 哈希 + 随机盐，绝不存明文。
 * - 登录成功后签发 JWT。
 * - 提供 Express 中间件，从请求头解析 player_id（不信任客户端传入的 ID）。
 */
const crypto = require("crypto");
const jwt = require("jsonwebtoken");

const JWT_SECRET = process.env.JWT_SECRET || "dev_secret_change_me";
const JWT_EXPIRES_IN = process.env.JWT_EXPIRES_IN || "7d";

/** 哈希密码，返回 { salt, hash }。 */
function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString("hex");
  const hash = crypto.scryptSync(password, salt, 64).toString("hex");
  return { salt, hash };
}

/** 校验密码是否匹配。 */
function verifyPassword(password, salt, hash) {
  const candidate = crypto.scryptSync(password, salt, 64).toString("hex");
  return crypto.timingSafeEqual(Buffer.from(candidate, "hex"), Buffer.from(hash, "hex"));
}

/** 签发 JWT。 */
function signToken(playerId) {
  return jwt.sign({ player_id: playerId }, JWT_SECRET, { expiresIn: JWT_EXPIRES_IN });
}

/** Express 鉴权中间件：解析 Authorization: Bearer <token>，写入 req.player_id。 */
function authMiddleware(req, res, next) {
  const header = req.headers.authorization || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) {
    return res.status(401).json({ success: false, message: "未登录", code: "UNAUTHORIZED" });
  }
  try {
    const payload = jwt.verify(token, JWT_SECRET);
    req.player_id = payload.player_id;
    next();
  } catch (e) {
    return res.status(401).json({ success: false, message: "登录已过期，请重新登录", code: "TOKEN_EXPIRED" });
  }
}

module.exports = { hashPassword, verifyPassword, signToken, authMiddleware };
