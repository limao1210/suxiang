# 拼图游戏服务端

Node.js + Express + MySQL 实现的玩家系统后端。客户端（Godot）只通过 HTTP API 访问，不直连数据库。

## 环境要求

- Node.js 20+
- MySQL 5.7+ / 8.0+

## 启动步骤

```bash
cd server
npm install                      # 安装依赖
cp .env.example .env             # 复制环境变量模板
# 编辑 .env，填入你的 MySQL 账号密码，并修改 JWT_SECRET
npm start                        # 启动服务（默认 3000 端口）
```

启动时会自动：

1. 创建数据库 `puzzle_game`（若不存在）。
2. 创建 `players`、`player_cleared_images`、`player_items`、`item_definitions`、`lottery_logs` 表。
3. 插入默认道具定义。

## API 基础地址

`http://127.0.0.1:3000/api`

## 安全说明

- MySQL 连接信息只存在于 `.env`，客户端不包含任何数据库信息。
- 密码使用 `crypto.scrypt` 哈希 + 独立盐，不存明文。
- 登录成功后签发 JWT，后续请求带 `Authorization: Bearer <token>`。
- 服务端从 JWT 解析 `player_id`，不信任客户端传入的 ID。
- 关键业务使用数据库事务，全部参数化查询防 SQL 注入。
- 暂未接入真实头像上传与真实支付（点券仅提供增/扣/查接口）。
