/**
 * 服务端入口：初始化数据库 -> 挂载路由 -> 启动监听。
 */
require("dotenv").config();
const path = require("path");
const express = require("express");
const { initDatabase } = require("./db");
const routes = require("./routes");

const PORT = Number(process.env.PORT || 3000);

const app = express();
app.use(express.json());

// 允许跨域（Web 导出时使用）
app.use((req, res, next) => {
  res.header("Access-Control-Allow-Origin", "*");
  res.header("Access-Control-Allow-Headers", "Content-Type, Authorization");
  res.header("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  if (req.method === "OPTIONS") return res.sendStatus(204);
  next();
});

// 静态图片资源（图鉴缩略图与原图）
app.use("/images", express.static(path.join(__dirname, "..", "public", "images")));
app.use("/thumbs", express.static(path.join(__dirname, "..", "public", "thumbs")));
app.use("/avatars", express.static(path.join(__dirname, "..", "public", "avatars")));
app.use("/prize_icons", express.static(path.join(__dirname, "..", "public", "prize_icons")));
app.use("/item_icons", express.static(path.join(__dirname, "..", "public", "item_icons")));
app.use("/exchange_icons", express.static(path.join(__dirname, "..", "public", "exchange_icons")));
app.use("/shop_icons", express.static(path.join(__dirname, "..", "public", "shop_icons")));

app.use("/api", routes);

// 统一错误处理
app.use((err, _req, res, _next) => {
  console.error("[error]", err);
  res.status(500).json({ success: false, message: "服务器内部错误", code: "INTERNAL_ERROR" });
});

async function main() {
  try {
    await initDatabase();
    app.listen(PORT, () => {
      console.log("[server] 服务端已启动，监听端口 " + PORT);
    });
  } catch (e) {
    console.error("[server] 启动失败：", e);
    process.exit(1);
  }
}

main();
