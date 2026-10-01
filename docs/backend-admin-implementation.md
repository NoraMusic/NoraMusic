# 后端管理与用户主题：实现和部署

本次实现覆盖主题上传、发布、下架与客户端下载安装，以及管理登录、访问策略、用户会话、房间、备份和分享元数据、更新下架、诊断和操作记录。管理页面与 Go API 同源，嵌入 Go 二进制；使用原生 HTML/CSS/JavaScript，不需要额外 Node 服务、CDN 或前端构建流程。

客户端继续负责音乐目录、平台搜索、歌词、封面、音频解析和播放资源获取，管理端没有接管这些功能。

## 已实现的行为

| 模块 | 管理页面能力 |
| --- | --- |
| 概览 | 当前数据库中的用户、会话、主题、房间与备份数量 |
| 主题库 | 按主题聚合展示，上传包、草稿、版本哈希和大小、发布、下架、删除主题及全部版本；版本不可覆盖 |
| 用户与会话 | 查看用户、创建普通用户、启用/禁用、撤销云端和管理会话 |
| 一起听 | 查看房间及成员数量，关闭房间并断开连接 |
| 备份与分享 | 查看元数据、撤销分享；不读取或下载用户备份内容 |
| 更新 | 查看已签名版本，Owner 验证密码后下架；签名发布继续使用 CLI，构建产物随镜像启动时自动导入 |
| 安全与配置 | 主题启用、匿名/登录访问、离线策略、包大小、注册策略、MFA |
| 诊断 | 数据库连接、进程信息、失败请求计数 |
| 操作记录 | 管理写操作的操作者、动作、对象与时间 |

管理列表支持每页 200 条分页。客户端主题目录本期最多显示 200 个已发布主题。管理权限为 Owner、Admin、Themes、Reader，服务端逐请求读取当前授权；普通 App Bearer Token 不能登录管理接口。网页创建用户默认不授予管理权限，管理 API 创建管理员需 Owner 密码确认。

服务端和 APK 不携带用户主题包，也不种入主题记录。App 只保留程序默认外观用于首次使用、连接和错误恢复；原有五套可选内置配色和本地主题导入入口已移除。旧主题需要在后端重新上传，然后从商店下载安装。

## 公网与 NAS 配置

网络限制由部署环境决定，网页展示其来源，修改后重启生效。业务策略保存在 SQLite，使用版本号避免互相覆盖，并要求 Owner 密码确认修改。

| 环境变量 | 作用与默认值 |
| --- | --- |
| `PUBLIC_BASE_URL` | App 可访问的服务器地址；Compose LAN 默认 `http://127.0.0.1:8090/` |
| `SERVER_INSTANCE_ID` | 稳定、唯一的实例标识；Compose 默认 `noramusic-local` |
| `NORA_DEPLOY_MODE` | Compose 默认 `lan`，公网部署改为 `public` |
| `ALLOW_LAN_HTTP` | Compose LAN 默认 `true`；公网部署必须为 `false` |
| `ADMIN_ALLOWED_CIDRS` | 管理页面/API 来源网段；Compose 默认允许常见私有网段 |
| `TRUSTED_PROXY_CIDRS` | 明确受信代理网段，默认不信任代理头 |
| `BIND_ADDRESS` | Compose 宿主机发布地址，默认 `0.0.0.0` |
| `REGISTRATION_INVITE_CODE` | 可选；配置后网页才能选择邀请码注册 |

公网模式要求管理入口使用 HTTPS、TOTP 双因素认证，主题默认要求 App 登录。反向代理必须覆盖 `X-Real-IP` 和 `X-Forwarded-Proto`，只把实际代理地址加入受信网段；`ADMIN_ALLOWED_CIDRS` 设置管理员来源网段。Docker 反向代理场景先确认容器看到的代理地址，不能直接假设它是宿主机 loopback。默认 Compose 端口发布到所有宿主机地址；公网部署请在防火墙或反向代理限制管理入口。

NAS 的显式 HTTP 配置示例：

```dotenv
PUBLIC_BASE_URL=http://192.168.1.10:8090/
SERVER_INSTANCE_ID=home-nas-unique-id
NORA_DEPLOY_MODE=lan
ALLOW_LAN_HTTP=true
BIND_ADDRESS=192.168.1.10
ADMIN_ALLOWED_CIDRS=192.168.1.0/24,127.0.0.0/8,::1/128
```

LAN HTTP 仅接受私有或 loopback **IP 字面量**作为服务器地址，并要求管理请求来源属于私有或 loopback 网段。局域网也可以使用 HTTPS。没有自动探测公网或自动降级认证的逻辑。

```sh
cp .env.example .env
docker compose up -d
```

Compose 默认拉取已发布镜像，因此部署机只需要 `.env` 和 `docker-compose.yml`。需要部署自己的镜像时，在 `.env` 设置 `NORA_IMAGE=registry.example.com/noramusic:tag`。完整数据和 MFA 加密密钥都保存在 `./backend/data`，升级前请备份该目录。

本次修复了 Dockerfile 中未创建 `/opt/noramusic` 就执行 `chown` 的问题，删除了草稿 Compose 中未使用的 JWT 密钥变量及主题挂载目录，数据统一保存在 `/data`。镜像按构建目标架构编译，支持 amd64/arm64；`.dockerignore` 排除运行数据库、主题上传目录和部署密钥。

## 创建与恢复管理账号

无默认管理密码。旧草稿中的 `admins`、旧管理会话在增量迁移中禁用，数据保留；已存在的 `users.role=admin` 会获得 Owner 授权。新增管理员使用现有用户账号体系。

把至少 12 位、最多 256 位的密码通过部署 Secret 注入 `ADMIN_BOOTSTRAP_PASSWORD`，然后运行：

```sh
DATABASE_PATH=/data/noramusic.db noramusic-maint init-admin --email owner@example.com
```

Docker 可使用 `docker compose exec -e ADMIN_BOOTSTRAP_PASSWORD noramusic-backend noramusic-maint init-admin --email owner@example.com` 传入当前终端已设置的环境变量。对已存在邮箱执行此命令会更新密码和 Owner 授权，并撤销其会话；它不清除原有 TOTP。

进入服务器地址下的 `admin/`。数据库没有管理员时会显示一次性注册页；注册可以选择绑定 MFA，绑定流程会返回 `otpauth://` URI 和可扫描二维码，输入验证码后才完成绑定。创建首位管理员后，注册接口返回 `ADMIN_ALREADY_INITIALIZED` 并永久关闭。公网首次登录必须绑定 MFA。密钥使用 `/data/admin-mfa.key` 加密后保存，管理 Cookie 为 HttpOnly、SameSite Strict，在 HTTPS 下标记 Secure；没有把令牌写进浏览器 LocalStorage。管理会话 30 分钟不活动或 8 小时后失效。TOTP 按 30 秒计数器验证，拒绝重放，每个挑战最多尝试 5 次。

丢失验证器时，通过有数据库权限的服务器终端恢复：

```sh
DATABASE_PATH=/data/noramusic.db noramusic-maint reset-admin-mfa --email owner@example.com
```

此操作清除该管理员的 MFA 与管理挑战/会话，记录维护事件；下次公网登录必须重新绑定。备份实例时保留完整 `/data`，包括数据库、主题文件和 `admin-mfa.key`。

## 上传主题

用户在自己的目录制作 ZIP，扩展名为 `.noratheme`，根目录必须包含 `manifest.json` 和 `theme.json`。

`manifest.json` 示例：

```json
{
  "schemaVersion": 2,
  "id": "my-paper-theme",
  "name": "纸间青绿",
  "version": "1.0.0",
  "author": {"name": "你的名字"},
  "description": "我上传的浅色主题",
  "tags": ["浅色", "青绿"]
}
```

`theme.json` 使用客户端现有 Token 格式，至少提供非空 `colors`：

```json
{
  "id": "my-paper-theme",
  "name": "纸间青绿",
  "brightness": "light",
  "colors": {
    "canvas": "#F7F8F2",
    "accent": "#315B45",
    "textPrimary": "#243529"
  }
}
```

```sh
zip user-theme.noratheme manifest.json theme.json
```

资源可使用相对路径，例如 `assets/background.png`、`fonts/body.ttf`。支持 JSON、PNG、JPEG、WebP、TTF、OTF；拒绝 Lua、脚本字段、外部 URL、路径穿越、符号链接及重名路径。最多 512 个归档条目，单文件解压不超过 32 MiB，总解压不超过 128 MiB，压缩膨胀比不超过 200。上传大小按实例策略限制，公网默认 32 MiB，LAN 默认 64 MiB，可设置 1–128 MiB。

上传只创建草稿。发布后 App 可浏览下载；下架后新下载与授权验证均失败。相同包 ID 和版本不能覆盖，需要上传新版本；已下架版本不能重新发布。下架不删除文件，也不自动选择旧版；可以明确发布另一个未下架版本。包文件按 SHA-256 保存，版本不可变，App 在临时目录校验大小、哈希和归档，完成校验后再安装。

## App 授权和迁移

主题商店读取当前云服务器的 `/api/v1/capabilities`，再使用同一来源的主题 API，不使用远端返回的任意下载 URL。未配置、未登录、功能关闭、不支持接口、空主题库分别展示状态。更换服务器取消旧请求，下载和安装再次检查连接代次。

本地 ID 根据服务器地址、实例标识、主题标识、版本和哈希生成，不直接使用上传者的 ID 作为目录名。资源保留在版本目录中，已安装主题和授权元数据持久化。

- **允许离线**：成功下载的主题在原后端不可达时仍可使用；在线检测到下架、身份失效、实例变化或功能关闭时回退默认外观。
- **严格连接**：冷启动与激活时必须在线验证，每 4 分钟重新检查，在应用恢复前台时检查；服务端授权租期为 5 分钟。失败时回退默认外观。

本期只接入静态主题。远程主题激活不会运行 Lua；图片、字体和现有 Token 样式由客户端加载。

## 验证与本期边界

已通过 Go 全部测试和 `go vet`；新增管理测试覆盖登录、真实 MFA 与重放、CSRF、权限实时变化、策略冲突、上传/发布/下架及恶意压缩包。客户端新增 7 个仓储与归档测试、3 个页面状态测试；云服务回归测试通过。Android 调试 APK 构建成功，并检查没有包含主题资源。

### Android 物理机验收

已使用 Android 12 物理机 `TFY-AN00`（ADB 序列号 `<redacted-device-serial>`，1080×2388）完成局域网链路验收：

1. 后端以 `NORA_DEPLOY_MODE=lan`、`ALLOW_LAN_HTTP=true` 绑定 `0.0.0.0:18767`，地址为 `http://10.100.1.112:18767/`。
2. 管理端上传并发布用户主题“局域网青绿”。
3. 物理机配置后端并测试连接成功，主题商店只显示后端返回的这一套主题。
4. 下载、校验、安装并立即应用成功，页面颜色切换为青绿色。
5. 强制停止并重启 App 后，主题仍保持生效，证明安装元数据和激活状态已持久化。

验收过程中发现主题卡片窄屏元数据行会产生 `RenderFlex overflow`，已改为可换行的元数据布局，并增加窄屏 widget 回归测试。物理机证明包位于 `docs/backend-admin-implementation-images/physical-device-proof/`，最终主题商店截图为 `current.png`。

本期保留离线签名发布更新的 CLI；未加入网页签名私钥上传、自动备份计划、备份内容管理、主题评分/评论、Lua 主题和存储配额。主题删除会同时删除主题目录下的全部版本，并清理不再被其他主题引用的内容寻址包。客户端完整静态分析仍有仓库已有脚本测试等问题，定向分析的本次生产代码无错误，尚有风格提示。Linux amd64/arm64 的 Go 服务交叉编译和 Compose 配置检查均通过。实际 NAS/公网部署还需验证反向代理和来源网段设置。

截图来自本地测试实例和 Android 物理机，测试上传的主题不随后端或 APK 发布。

![真实管理概览](backend-admin-implementation-images/admin-overview.png)

![用户上传并发布的主题](backend-admin-implementation-images/admin-themes.png)
