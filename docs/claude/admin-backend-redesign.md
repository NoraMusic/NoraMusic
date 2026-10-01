# NoraMusic 管理后台重构设计方案

## 一、背景与目标

### 1.1 现状问题
- 主题目前内置在 APK 中，增加安装包体积
- 缺乏统一的后端管理入口
- 功能分散，无法可视化管理
- 安全性配置不灵活（公网/局域网部署需求）

### 1.2 设计目标
- **中心化管理**：所有资源（主题、更新包、备份）由后端统一管理
- **安全可配置**：支持公网（带 MFA）和局域网（简化认证）两种部署模式
- **用户自主**：管理员上传主题，无内置资源
- **图形化运维**：可视化管理用户、主题、房间、系统状态

---

## 二、架构设计

### 2.1 部署模式

#### 模式 A：公网部署
```
互联网 → Nginx/Caddy → NoraMusic Backend (HTTPS + MFA)
                           ├── Admin 面板（需 MFA 登录）
                           ├── 主题 API（需用户认证）
                           ├── 一起听房间
                           └── 云同步服务
```

**安全要求**：
- 强制 HTTPS
- 管理员登录需要 TOTP MFA
- API 限流（防暴力破解）
- JWT Token 有效期 1 小时
- 日志审计所有管理操作

#### 模式 B：NAS 局域网部署
```
局域网 → NoraMusic Backend (HTTP/HTTPS)
          ├── Admin 面板（简化认证，可选 MFA）
          ├── 主题 API（需用户认证）
          ├── 一起听房间
          └── 云同步服务
```

**安全配置**：
- 可选 HTTPS
- 管理员登录可关闭 MFA
- 限流阈值放宽
- Token 有效期可配置

### 2.2 核心组件关系

```
┌─────────────────────────────────────────────┐
│         管理后台 Web UI (Vue/React)          │
│  ┌────────┬──────────┬──────────┬─────────┐ │
│  │ 仪表板 │ 用户管理 │ 主题商店 │ 系统设置│ │
│  └────────┴──────────┴──────────┴─────────┘ │
└──────────────────┬──────────────────────────┘
                   │ HTTPS (JWT Auth + MFA)
┌──────────────────▼──────────────────────────┐
│         Go Backend (/admin/v1/*)             │
│  ┌────────────────────────────────────────┐ │
│  │ 管理 API 层                             │ │
│  │ - 认证/MFA  - 用户管理  - 主题审核     │ │
│  │ - 统计分析  - 系统监控  - 日志查询     │ │
│  └────────────────────────────────────────┘ │
│                                              │
│  ┌────────────────────────────────────────┐ │
│  │ 业务 API 层 (/api/v1/*)                │ │
│  │ - 用户认证  - 云同步    - 主题下载     │ │
│  │ - 一起听    - 备份还原  - 版本更新     │ │
│  └────────────────────────────────────────┘ │
└──────────────────┬──────────────────────────┘
                   │
┌──────────────────▼──────────────────────────┐
│  数据存储层                                  │
│  ├── SQLite (用户/歌单/主题元数据/日志)     │
│  ├── 文件存储 (主题包/备份/更新包)          │
│  └── 内存缓存 (会话/房间状态)               │
└─────────────────────────────────────────────┘
```

---

## 三、功能模块设计

### 3.1 管理后台功能清单

#### 📊 仪表板 (Dashboard)
**页面路径**: `/admin/dashboard`

**展示内容**：
- **概览卡片**
  - 注册用户总数 / 今日新增
  - 在线用户数 / 活跃用户（7天）
  - 主题总数（已审核/待审核/已拒绝）
  - 一起听房间数（活跃/总计）
  - 存储使用情况（主题/备份/更新包）

- **趋势图表**
  - 用户增长曲线（30天）
  - 主题下载量 Top 10
  - API 请求量时序图
  - 错误率监控

- **实时动态**
  - 最近登录用户（5条）
  - 最近上传主题（5条）
  - 系统告警（磁盘/内存/失败率）

**API**：
```
GET /admin/v1/dashboard
Response:
{
  "stats": {
    "users": { "total": 1234, "todayNew": 5, "online": 23, "active7d": 456 },
    "themes": { "total": 89, "pending": 3, "approved": 80, "rejected": 6 },
    "rooms": { "active": 2, "total": 145 },
    "storage": { "themes": "245MB", "backups": "1.2GB", "updates": "560MB" }
  },
  "charts": {
    "userGrowth": [{ "date": "2024-01-01", "count": 100 }, ...],
    "topThemes": [{ "id": "theme_xxx", "name": "霓虹脉冲", "downloads": 234 }, ...]
  },
  "activities": [
    { "type": "user_login", "username": "user123", "time": "2024-01-15T10:30:00Z" },
    { "type": "theme_upload", "themeName": "暗夜模式", "author": "admin", "time": "..." }
  ]
}
```

---

#### 👥 用户管理 (Users)
**页面路径**: `/admin/users`

**功能列表**：
1. **用户列表**
   - 搜索：用户名 / 邮箱 / ID
   - 筛选：状态（活跃/封禁）、注册时间、最后登录
   - 排序：注册时间 / 登录时间 / 歌单数
   - 分页：每页 20/50/100

2. **用户详情**
   - 基本信息：ID、用户名、邮箱、注册时间、最后登录
   - 统计数据：歌单数、收藏数、同步次数、上传主题数
   - 操作记录：登录日志、API 调用、主题上传
   - 管理操作：
     - 重置密码（发送重置邮件）
     - 封禁账号（禁止登录）
     - 删除账号（危险操作，需二次确认）

3. **批量操作**
   - 批量导出用户数据（CSV）
   - 批量发送通知

**API**：
```
GET  /admin/v1/users?q=search&status=active&page=1&limit=20
GET  /admin/v1/users/{userId}
PUT  /admin/v1/users/{userId}      # 更新用户信息
POST /admin/v1/users/{userId}/ban  # 封禁
POST /admin/v1/users/{userId}/reset-password
DELETE /admin/v1/users/{userId}
```

---

#### 🎨 主题商店管理 (Themes)
**页面路径**: `/admin/themes`

**核心改造**：
- ❌ **移除**：APK 和后端不再内置主题
- ✅ **新增**：管理员上传 → 审核 → 发布流程
- ✅ **APP 依赖**：必须连接后端才能获取主题

**功能列表**：

1. **主题列表**（多标签页）
   - **待审核** (Pending)：刚上传的主题，等待管理员审核
   - **已发布** (Published)：审核通过，用户可见
   - **已拒绝** (Rejected)：审核不通过，显示拒绝原因
   - **全部** (All)：所有状态

2. **主题上传**
   - 拖拽上传 `.noratheme` 文件
   - 自动解析主题元数据（名称、作者、版本、预览色）
   - 填写描述、标签（多选）
   - 设置分类：免费 / Pro（需付费/会员）

3. **主题审核**
   - 预览：查看主题配色、效果截图
   - 操作：
     - ✅ **通过**：发布到商店，用户可下载
     - ❌ **拒绝**：填写拒绝原因，通知上传者
     - 📝 **编辑**：修改名称、描述、标签
   - 安全检查：
     - 文件大小限制（< 10MB）
     - 格式验证（ZIP 结构、JSON schema）
     - 恶意脚本扫描（Lua 代码静态分析）

4. **主题统计**
   - 下载量 / 评分 / 评论数
   - 下载趋势图（30天）
   - 用户反馈列表

5. **批量操作**
   - 批量审核通过
   - 批量下架

**API**：
```
GET    /admin/v1/themes?status=pending&page=1
POST   /admin/v1/themes                    # 上传新主题
GET    /admin/v1/themes/{themeId}
PUT    /admin/v1/themes/{themeId}          # 编辑信息
DELETE /admin/v1/themes/{themeId}          # 删除主题
POST   /admin/v1/themes/{themeId}/review   # 审核操作
  Body: { "action": "approve|reject", "reason": "..." }

GET    /admin/v1/themes/{themeId}/stats    # 统计数据
GET    /admin/v1/themes/popular             # 热门主题
```

**移动端 API 改造**：
```
# 旧：内置主题，无需后端
# 新：必须连接后端获取
GET /api/v1/themes?page=1&limit=20
Response:
{
  "themes": [
    {
      "id": "theme_abc123",
      "name": "霓虹脉冲",
      "author": "NoraTeam",
      "description": "赛博朋克风格动态主题",
      "version": "1.0.0",
      "previewColors": [0xFF6366F1, 0xFF8B5CF6, ...],
      "tags": ["动态", "深色", "赛博朋克"],
      "isPro": false,
      "rating": 4.8,
      "downloads": 1234,
      "fileSize": "2.3MB",
      "downloadUrl": "/api/v1/themes/theme_abc123/download"
    }
  ],
  "total": 45,
  "page": 1
}

# 下载主题（需认证）
GET /api/v1/themes/{themeId}/download
Response:
  Content-Type: application/zip
  Content-Disposition: attachment; filename="neon-pulse.noratheme"
```

---

#### 🏠 一起听管理 (Rooms)
**页面路径**: `/admin/rooms`

**功能**：
1. **实时房间列表**
   - 房间 ID、房主、在线人数、创建时间
   - 当前播放歌曲、播放状态
   - 操作：查看详情、强制关闭房间

2. **房间详情**
   - 成员列表（用户名、加入时间、权限）
   - 播放历史
   - 聊天记录（可导出）
   - 操作：踢出成员、禁言、关闭房间

**API**：
```
GET    /admin/v1/rooms?status=active
GET    /admin/v1/rooms/{roomId}
POST   /admin/v1/rooms/{roomId}/close       # 强制关闭
POST   /admin/v1/rooms/{roomId}/kick/{userId}
```

---

#### 🔄 版本更新管理 (Updates)
**页面路径**: `/admin/updates`

**功能**：
1. **版本列表**
   - 版本号、发布时间、下载量、渠道（Android/iOS）
   - 更新类型：强制 / 推荐 / 可选
   - 状态：草稿 / 已发布 / 已下架

2. **发布新版本**
   - 上传 APK/IPA 文件
   - 填写版本号、更新日志（Markdown）
   - 设置更新策略：
     - 强制更新（低于此版本无法使用）
     - 推荐更新（弹窗提示）
     - 灰度发布（按百分比推送）
   - 发布渠道：Google Play、华为、小米、直链下载

**API**：
```
GET    /admin/v1/updates
POST   /admin/v1/updates                    # 发布新版本
PUT    /admin/v1/updates/{updateId}
DELETE /admin/v1/updates/{updateId}
```

---

#### 💾 备份管理 (Backups)
**页面路径**: `/admin/backups`

**功能**：
1. **备份列表**
   - 备份时间、大小、类型（数据库/主题/全量）
   - 操作：下载、删除、还原

2. **创建备份**
   - 手动触发全量备份
   - 定时备份配置（每日/每周）

3. **还原操作**
   - 上传备份文件
   - 选择还原范围（数据库/主题/配置）
   - 二次确认（危险操作）

**API**：
```
GET    /admin/v1/backups
POST   /admin/v1/backups                    # 创建备份
GET    /admin/v1/backups/{backupId}
DELETE /admin/v1/backups/{backupId}
POST   /admin/v1/backups/{backupId}/restore
```

---

#### ⚙️ 系统设置 (Settings)
**页面路径**: `/admin/settings`

**配置项**：

1. **安全设置**
   - 部署模式：公网（强制 MFA）/ 局域网（可选 MFA）
   - 密码策略：最小长度、复杂度要求
   - 会话超时：JWT 有效期（1h / 6h / 24h）
   - API 限流：每 IP 每小时最大请求数

2. **主题商店设置**
   - 审核模式：自动通过 / 人工审核
   - 上传限制：文件大小上限、单用户上传数量
   - Pro 主题：是否启用付费主题功能

3. **存储设置**
   - 主题存储路径
   - 备份存储路径
   - 自动清理策略：旧备份保留天数

4. **通知设置**
   - 邮件服务器配置（SMTP）
   - 推送通知配置（Firebase/极光）

5. **管理员账号**
   - 创建新管理员
   - 修改管理员权限
   - 查看管理员操作日志

**API**：
```
GET  /admin/v1/settings
PUT  /admin/v1/settings                     # 批量更新
GET  /admin/v1/admins
POST /admin/v1/admins                       # 创建管理员
```

---

#### 📝 日志与监控 (Logs)
**页面路径**: `/admin/logs`

**功能**：
1. **活动日志**
   - 管理员操作记录（登录、审核、删除）
   - 用户行为日志（登录、下载、上传）
   - 筛选：时间范围、用户、操作类型

2. **错误日志**
   - API 错误记录
   - 崩溃报告
   - 按错误类型聚合

3. **系统监控**
   - CPU / 内存使用率
   - 磁盘空间
   - 数据库连接数
   - WebSocket 连接数

**API**：
```
GET /admin/v1/logs/activities?from=xxx&to=xxx&type=login
GET /admin/v1/logs/errors?level=error&page=1
GET /admin/v1/diagnostics
```

---

## 四、前端实现方案

### 4.1 技术栈选择

**推荐方案**：轻量级单页应用
- **框架**：Vue 3 (Composition API) 或原生 JS + Web Components
- **UI 库**：Tailwind CSS + Headless UI（保持与登录页风格一致）
- **图表**：Chart.js（Dashboard 图表）
- **打包**：Vite（快速开发）
- **部署**：静态文件嵌入 Go Binary（`embed.FS`）

### 4.2 页面结构

```
/admin
  /login          - 登录页（已完成）
  /dashboard      - 仪表板
  /users          - 用户管理
    /:id          - 用户详情
  /themes         - 主题商店
    /upload       - 上传主题
    /:id/review   - 审核主题
  /rooms          - 一起听房间
    /:id          - 房间详情
  /updates        - 版本更新
  /backups        - 备份管理
  /settings       - 系统设置
  /logs           - 日志查看
```

### 4.3 UI 风格指南

**延续登录页设计**：
- 渐变背景 + 毛玻璃卡片
- 深色主题为主
- 动画交互（悬浮、加载）
- 响应式设计（支持手机管理）

**组件规范**：
- 按钮：主要/次要/危险三种状态
- 表格：斑马纹、悬浮高亮、排序
- 表单：实时验证、错误提示
- 模态框：确认操作、详情展示

---

## 五、数据库 Schema 改造

### 5.1 主题表 (themes)

```sql
CREATE TABLE themes (
  id TEXT PRIMARY KEY,                    -- theme_xxx
  name TEXT NOT NULL,
  author TEXT NOT NULL,
  description TEXT,
  version TEXT NOT NULL,
  preview_colors TEXT,                    -- JSON array
  tags TEXT,                              -- JSON array
  is_pro BOOLEAN DEFAULT FALSE,
  status TEXT NOT NULL,                   -- pending|approved|rejected
  review_reason TEXT,                     -- 拒绝原因
  file_path TEXT NOT NULL,                -- 文件存储路径
  file_size INTEGER NOT NULL,
  file_hash TEXT NOT NULL,                -- SHA256
  downloads INTEGER DEFAULT 0,
  rating REAL DEFAULT 0.0,
  uploaded_by TEXT,                       -- 上传者 user_id
  uploaded_at INTEGER NOT NULL,
  reviewed_by TEXT,                       -- 审核者 admin_id
  reviewed_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE INDEX idx_themes_status ON themes(status);
CREATE INDEX idx_themes_downloads ON themes(downloads DESC);
CREATE INDEX idx_themes_rating ON themes(rating DESC);
```

### 5.2 主题评分表 (theme_ratings)

```sql
CREATE TABLE theme_ratings (
  id TEXT PRIMARY KEY,
  theme_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  rating INTEGER NOT NULL,                -- 1-5 星
  comment TEXT,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (theme_id) REFERENCES themes(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  UNIQUE(theme_id, user_id)
);
```

### 5.3 主题下载记录 (theme_downloads)

```sql
CREATE TABLE theme_downloads (
  id TEXT PRIMARY KEY,
  theme_id TEXT NOT NULL,
  user_id TEXT,                           -- 可选，匿名下载为 NULL
  downloaded_at INTEGER NOT NULL,
  FOREIGN KEY (theme_id) REFERENCES themes(id) ON DELETE CASCADE
);

CREATE INDEX idx_theme_downloads_theme ON theme_downloads(theme_id);
CREATE INDEX idx_theme_downloads_time ON theme_downloads(downloaded_at);
```

### 5.4 管理员表（已存在，需增强）

```sql
-- 现有 admins 表增加字段
ALTER TABLE admins ADD COLUMN last_login_at INTEGER;
ALTER TABLE admins ADD COLUMN last_login_ip TEXT;
ALTER TABLE admins ADD COLUMN permissions TEXT;  -- JSON: ["users", "themes", "settings"]
```

### 5.5 系统设置表 (system_settings)

```sql
CREATE TABLE system_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  description TEXT,
  updated_at INTEGER NOT NULL,
  updated_by TEXT                         -- admin_id
);

-- 预置配置
INSERT INTO system_settings (key, value, description, updated_at) VALUES
  ('deploy_mode', 'lan', '部署模式: public|lan', strftime('%s', 'now') * 1000),
  ('mfa_required', 'false', '是否强制 MFA', strftime('%s', 'now') * 1000),
  ('theme_auto_approve', 'false', '主题自动审核', strftime('%s', 'now') * 1000),
  ('theme_max_size_mb', '10', '主题文件大小上限(MB)', strftime('%s', 'now') * 1000),
  ('jwt_expiry_hours', '1', 'JWT 有效期(小时)', strftime('%s', 'now') * 1000),
  ('api_rate_limit', '1000', 'API 限流(次/小时/IP)', strftime('%s', 'now') * 1000);
```

---

## 六、安全加固方案

### 6.1 认证流程（公网模式）

```
1. 管理员输入用户名/密码
2. 后端验证凭证
3. 生成 6 位 TOTP 码（Google Authenticator）
4. 管理员输入 TOTP 码
5. 验证通过，签发 JWT Token（有效期 1h）
6. 前端存储 Token 到 localStorage
7. 每次请求携带 Authorization: Bearer <token>
8. Token 过期前 5 分钟自动刷新
```

### 6.2 RBAC 权限控制

**角色定义**：
- **Super Admin**：全部权限
- **Theme Manager**：主题审核、删除
- **User Manager**：用户管理、封禁
- **Viewer**：只读查看（仪表板、日志）

**权限矩阵**：
| 功能 | Super Admin | Theme Manager | User Manager | Viewer |
|------|-------------|---------------|--------------|--------|
| 仪表板 | ✅ | ✅ | ✅ | ✅ |
| 用户管理 | ✅ | ❌ | ✅ | 👁️ |
| 主题审核 | ✅ | ✅ | ❌ | 👁️ |
| 删除主题 | ✅ | ✅ | ❌ | ❌ |
| 系统设置 | ✅ | ❌ | ❌ | ❌ |
| 创建管理员 | ✅ | ❌ | ❌ | ❌ |

### 6.3 审计日志

所有敏感操作记录到 `activity_logs` 表：
- 管理员登录/登出
- 用户封禁/删除
- 主题审核通过/拒绝
- 系统设置修改
- 备份还原操作

---

## 七、实施计划

### Phase 1：后端 API 完善（3天）
- [x] 管理员认证已完成
- [ ] 主题 CRUD API 改造（移除内置逻辑）
- [ ] 用户管理 API
- [ ] 系统设置 API
- [ ] 日志查询 API
- [ ] Dashboard 统计 API

### Phase 2：前端开发（5天）
- [ ] 搭建 Vue3 项目结构
- [ ] 仪表板页面
- [ ] 用户管理页面
- [ ] 主题商店管理页面（重点）
- [ ] 系统设置页面
- [ ] 日志查看页面

### Phase 3：移动端适配（2天）
- [ ] 移动端 API 改造（移除内置主题）
- [ ] 主题下载逻辑（必须连接后端）
- [ ] 错误处理（后端不可用时的提示）
- [ ] 离线缓存（已下载主题可用）

### Phase 4：部署与测试（2天）
- [ ] Docker 镜像构建
- [ ] 公网部署测试（MFA）
- [ ] 局域网部署测试（简化认证）
- [ ] 性能测试（并发下载/上传）
- [ ] 安全测试（渗透测试）

### Phase 5：文档与交付（1天）
- [ ] 管理员使用手册
- [ ] 部署指南（公网/局域网）
- [ ] API 文档
- [ ] 故障排查手册

---

## 八、预期效果

### 8.1 APK 体积优化
- **当前**：内置 4 个主题，约 8.4MB
- **优化后**：0 内置主题，减少 8.4MB
- **额外收益**：后续新增主题无需重新打包 APK

### 8.2 运维效率提升
- 可视化管理，无需 SQL 操作
- 主题审核流程化，质量可控
- 实时监控系统状态，快速响应故障

### 8.3 安全性增强
- 公网部署强制 MFA，防暴力破解
- 审计日志完整，可追溯操作
- RBAC 权限控制，最小权限原则

### 8.4 扩展性
- 未来可扩展：插件商店、歌词库管理
- 多租户支持（企业版）
- 云端统计分析（用户行为、崩溃分析）

---

## 九、原型图设计

下一步我将绘制以下页面的原型图：
1. **仪表板**：概览卡片 + 图表 + 实时动态
2. **主题商店管理**：列表（多状态标签页）+ 上传表单 + 审核弹窗
3. **用户管理**：列表 + 搜索筛选 + 用户详情抽屉
4. **系统设置**：表单配置页

请确认设计方案是否符合您的需求，我将继续完善原型图和实现细节。
