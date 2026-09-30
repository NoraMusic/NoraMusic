# NoraMusic 后端管理系统设计方案

## 1. 需求概述

### 1.1 核心需求
- **主题商店后端化**：将主题从 APK 内置迁移到后端，用户通过后端上传和管理
- **安全性可配置**：支持公网和 NAS 局域网两种部署模式，安全策略可调整
- **图形化管理界面**：提供 Web 管理后台，管理所有后端功能
- **用户隔离**：只有连接后端的用户才能访问主题商店

### 1.2 现有后端功能
根据代码分析，当前后端已实现：
- ✅ 账号系统（注册/登录/刷新/登出）
- ✅ 云歌单（创建/更新/删除/列表）
- ✅ 云同步（同步/快照）
- ✅ 分享功能（创建/撤销分享）
- ✅ 备份管理（上传/下载/删除备份）
- ✅ 一起听（房间管理/WebSocket）
- ✅ 更新检查（APK 更新）
- ✅ 诊断接口

## 2. 系统架构设计

### 2.1 整体架构

```
┌─────────────────────────────────────────────────────────────┐
│                     NoraMusic 后端系统                        │
├─────────────────────────────────────────────────────────────┤
│                                                               │
│  ┌─────────────┐      ┌─────────────┐      ┌─────────────┐ │
│  │  Web 管理端  │      │  移动客户端  │      │  公开 API   │ │
│  │  (Admin UI)  │      │  (Flutter)  │      │  (分享页)   │ │
│  └──────┬──────┘      └──────┬──────┘      └──────┬──────┘ │
│         │                    │                    │         │
│         └────────────────────┼────────────────────┘         │
│                              │                              │
│                    ┌─────────▼─────────┐                    │
│                    │   API Gateway      │                    │
│                    │  (Chi Router)      │                    │
│                    └─────────┬─────────┘                    │
│                              │                              │
│         ┌────────────────────┼────────────────────┐         │
│         │                    │                    │         │
│    ┌────▼────┐        ┌─────▼─────┐       ┌─────▼─────┐   │
│    │ 认证中间件│        │业务层服务 │       │静态文件服务│   │
│    │  (JWT)   │        │           │       │  (主题)    │   │
│    └────┬────┘        └─────┬─────┘       └─────┬─────┘   │
│         │                    │                    │         │
│         └────────────────────┼────────────────────┘         │
│                              │                              │
│                    ┌─────────▼─────────┐                    │
│                    │   数据访问层        │                    │
│                    │  (Repository)      │                    │
│                    └─────────┬─────────┘                    │
│                              │                              │
│                    ┌─────────▼─────────┐                    │
│                    │   PostgreSQL       │                    │
│                    │   (数据库)         │                    │
│                    └───────────────────┘                    │
│                                                               │
│                    ┌───────────────────┐                    │
│                    │   文件存储         │                    │
│                    │  (主题包/备份)     │                    │
│                    └───────────────────┘                    │
└─────────────────────────────────────────────────────────────┘
```

### 2.2 安全模型

#### 公网模式（生产环境）
```
- 强制 HTTPS
- JWT 认证必需
- 严格的速率限制（每小时 30 次失败尝试）
- CORS 白名单
- 管理员角色权限控制
- 主题上传需要审核
- 文件大小限制：5MB
```

#### 局域网模式（NAS/家庭网络）
```
- HTTP 可选
- JWT 认证可选（配置禁用）
- 宽松的速率限制
- CORS 放宽
- 所有用户可上传主题
- 自动批准主题
- 文件大小限制：20MB
```

## 3. 数据库设计

### 3.1 主题相关表

```sql
-- 主题包表
CREATE TABLE themes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) NOT NULL,
    description TEXT,
    author VARCHAR(100) NOT NULL,
    version VARCHAR(20) NOT NULL,
    preview_colors JSONB NOT NULL,  -- [0xFF..., 0xFF..., ...]
    tags TEXT[],

    -- 文件信息
    package_path TEXT NOT NULL,  -- 存储路径
    package_size BIGINT NOT NULL,
    package_hash VARCHAR(64) NOT NULL,  -- SHA256

    -- 类型
    is_scripted BOOLEAN DEFAULT false,
    script_entry TEXT,  -- main.lua

    -- 状态
    status VARCHAR(20) DEFAULT 'pending',  -- pending/approved/rejected
    is_public BOOLEAN DEFAULT true,

    -- 统计
    downloads INT DEFAULT 0,
    rating DECIMAL(2,1),
    rating_count INT DEFAULT 0,

    -- 上传者
    uploader_id UUID REFERENCES users(id),

    -- 审核
    reviewed_by UUID REFERENCES users(id),
    reviewed_at TIMESTAMP,
    reject_reason TEXT,

    -- 时间戳
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT unique_theme_version UNIQUE(name, version)
);

-- 主题下载记录
CREATE TABLE theme_downloads (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    theme_id UUID NOT NULL REFERENCES themes(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    downloaded_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    INDEX idx_theme_downloads_theme_id (theme_id),
    INDEX idx_theme_downloads_user_id (user_id)
);

-- 主题评分
CREATE TABLE theme_ratings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    theme_id UUID NOT NULL REFERENCES themes(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    rating INT CHECK (rating >= 1 AND rating <= 5),
    comment TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT unique_user_theme_rating UNIQUE(theme_id, user_id)
);

-- 用户角色扩展
ALTER TABLE users ADD COLUMN role VARCHAR(20) DEFAULT 'user';
-- 角色: user, moderator, admin
```

## 4. API 设计

### 4.1 主题管理 API

#### 移动端 API
```
GET    /api/v1/themes                 # 获取主题列表（需认证）
GET    /api/v1/themes/:id             # 获取主题详情
GET    /api/v1/themes/:id/download    # 下载主题包（需认证，增加下载计数）
POST   /api/v1/themes/:id/rate        # 评分主题（需认证）
POST   /api/v1/themes/upload          # 上传主题（需认证）
DELETE /api/v1/themes/:id             # 删除自己上传的主题
```

#### 管理后台 API
```
GET    /api/v1/admin/themes                   # 获取所有主题（含待审核）
PUT    /api/v1/admin/themes/:id/approve       # 审核通过
PUT    /api/v1/admin/themes/:id/reject        # 审核拒绝
DELETE /api/v1/admin/themes/:id               # 删除主题
GET    /api/v1/admin/stats                    # 统计信息
GET    /api/v1/admin/users                    # 用户列表
PUT    /api/v1/admin/users/:id/role           # 修改用户角色
GET    /api/v1/admin/config                   # 系统配置
PUT    /api/v1/admin/config                   # 更新配置
```

### 4.2 请求/响应示例

#### 上传主题
```http
POST /api/v1/themes/upload
Authorization: Bearer <jwt_token>
Content-Type: multipart/form-data

------boundary
Content-Disposition: form-data; name="package"; filename="theme.noratheme"
Content-Type: application/zip

<binary data>
------boundary
Content-Disposition: form-data; name="metadata"
Content-Type: application/json

{
  "name": "Neon Pulse",
  "description": "赛博朋克风格音乐主题",
  "author": "NoraMusic Team",
  "version": "1.0.0",
  "tags": ["赛博朋克", "动态", "音频可视化"]
}
------boundary--
```

响应：
```json
{
  "id": "uuid",
  "status": "pending",
  "message": "主题已上传，等待审核"
}
```

#### 获取主题列表
```http
GET /api/v1/themes?page=1&limit=20&tag=动态&sort=downloads
Authorization: Bearer <jwt_token>
```

响应：
```json
{
  "total": 42,
  "page": 1,
  "limit": 20,
  "themes": [
    {
      "id": "uuid",
      "name": "Neon Pulse",
      "description": "赛博朋克风格音乐主题",
      "author": "NoraMusic Team",
      "version": "1.0.0",
      "preview_colors": [4264487, 4294901870, 4278255615, 4289396735],
      "tags": ["赛博朋克", "动态", "音频可视化"],
      "is_scripted": true,
      "downloads": 1523,
      "rating": 4.8,
      "rating_count": 87,
      "package_size": 5632,
      "created_at": "2026-09-30T10:00:00Z",
      "uploader": {
        "id": "uuid",
        "username": "admin"
      }
    }
  ]
}
```

## 5. Web 管理界面设计

### 5.1 界面结构

```
┌─────────────────────────────────────────────────────────┐
│ ┌─────┐  NoraMusic 管理后台              用户: admin ▼  │
│ │ Logo│                                                  │
│ └─────┘                                                  │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  ┌───────────┐  ┌─────────────────────────────────────┐ │
│  │ 侧边栏     │  │         主内容区                     │ │
│  │           │  │                                       │ │
│  │ 📊 仪表板  │  │  当前页面内容                          │ │
│  │ 🎨 主题管理│  │                                       │ │
│  │ 👥 用户管理│  │                                       │ │
│  │ 📦 备份管理│  │                                       │ │
│  │ 🏠 房间管理│  │                                       │ │
│  │ 🔄 更新管理│  │                                       │ │
│  │ ⚙️  系统设置│  │                                       │ │
│  │ 📈 日志监控│  │                                       │ │
│  └───────────┘  └─────────────────────────────────────┘ │
│                                                           │
└─────────────────────────────────────────────────────────┘
```

### 5.2 页面原型

#### 5.2.1 仪表板（Dashboard）
```
┌─────────────────────────────────────────────────────────┐
│  仪表板                                    刷新  导出报告  │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌─────────┐ │
│  │ 总用户数  │  │ 在线用户  │  │ 主题总数  │  │ 待审核  │ │
│  │  1,234   │  │    56    │  │    89    │  │    3    │ │
│  │  ↑ 12%   │  │  ↓ 8%    │  │  ↑ 23%   │  │  ↑ 1    │ │
│  └──────────┘  └──────────┘  └──────────┘  └─────────┘ │
│                                                           │
│  ┌───────────────────────────┐  ┌──────────────────────┐│
│  │ 主题下载趋势（7天）        │  │ 热门主题排行          ││
│  │                           │  │                      ││
│  │    /\  /\                 │  │ 1. Neon Pulse  1523  ││
│  │   /  \/  \    /\          │  │ 2. Dark Mode   987   ││
│  │  /        \  /  \         │  │ 3. Minimalist  756   ││
│  │ /          \/    \        │  │ 4. Colorful    634   ││
│  │─────────────────────      │  │ 5. Retro Wave  521   ││
│  │                           │  │                      ││
│  └───────────────────────────┘  └──────────────────────┘│
│                                                           │
│  ┌───────────────────────────────────────────────────┐  │
│  │ 最近活动                                           │  │
│  │ • 用户 zhangsan 上传了主题 "Aurora"    2分钟前     │  │
│  │ • 用户 lisi 下载了主题 "Neon Pulse"    5分钟前     │  │
│  │ • 管理员审核通过主题 "Minimalist"     10分钟前     │  │
│  └───────────────────────────────────────────────────┘  │
│                                                           │
└─────────────────────────────────────────────────────────┘
```

#### 5.2.2 主题管理
```
┌─────────────────────────────────────────────────────────┐
│  主题管理                        [搜索框]  筛选▼  +上传   │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  标签筛选: [全部] [赛博朋克] [动态] [简约] [音频可视化]   │
│  状态筛选: [全部] [已发布] [待审核] [已拒绝]              │
│                                                           │
│  ┌─────────────────────────────────────────────────────┐│
│  │ ☑ │ 预览  │ 名称         │ 作者  │ 下载  │ 评分 │ 状态  │ 操作      ││
│  ├───┼──────┼─────────────┼──────┼──────┼─────┼──────┼────────────┤│
│  │ ☐ │ [🎨] │ Neon Pulse   │ admin│ 1523 │ 4.8 │ 已发布│ 查看 编辑 删除││
│  │ ☐ │ [🎨] │ Dark Mode    │ user1│  987 │ 4.6 │ 已发布│ 查看 编辑 删除││
│  │ ☐ │ [🎨] │ Aurora       │ user2│    0 │  -  │ 待审核│ 审核 拒绝     ││
│  │ ☐ │ [🎨] │ Minimalist   │ user3│  756 │ 4.9 │ 已发布│ 查看 编辑 删除││
│  │ ☐ │ [🎨] │ Colorful     │ admin│  634 │ 4.5 │ 已发布│ 查看 编辑 删除││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│  批量操作: [删除选中] [导出选中]        第1页 / 共5页  < >│
│                                                           │
└─────────────────────────────────────────────────────────┘
```

#### 5.2.3 主题详情/审核页面
```
┌─────────────────────────────────────────────────────────┐
│  < 返回列表                           主题详情 - Neon Pulse│
├─────────────────────────────────────────────────────────┤
│                                                           │
│  ┌─────────────┐   基本信息                              │
│  │             │   名称: Neon Pulse                      │
│  │   [预览图]   │   版本: 1.0.0                          │
│  │             │   作者: NoraMusic Team                 │
│  │  [🎨 色块]  │   类型: 脚本化主题                      │
│  │  [🎨 色块]  │   大小: 5.5 KB                         │
│  │  [🎨 色块]  │   SHA256: 3a5f...                      │
│  │  [🎨 色块]  │                                        │
│  └─────────────┘   描述:                                │
│                    赛博朋克风格音乐主题，带有动态音频可视  │
│                    化和霓虹灯效果                         │
│                                                           │
│  标签: [赛博朋克] [动态] [音频可视化] [霓虹]              │
│                                                           │
│  统计数据:                                               │
│  • 下载次数: 1,523                                       │
│  • 评分: 4.8 ⭐ (87 人评分)                             │
│  • 上传时间: 2026-09-30 10:00:00                        │
│  • 更新时间: 2026-09-30 10:00:00                        │
│                                                           │
│  ┌─────────────────────────────────────────────────────┐│
│  │ 脚本内容 (main.lua)                   [下载源文件]    ││
│  │ -- ========================================           ││
│  │ -- Neon Pulse Theme                                  ││
│  │ -- ========================================           ││
│  │ local theme = {                                      ││
│  │   colors = {                                         ││
│  │     background = 4264487,                            ││
│  │     ...                                              ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│  ┌──────────── 审核操作 (待审核状态) ─────────────────┐  │
│  │ 审核意见: [                                         ]│ │
│  │           [                                         ]│ │
│  │           [                                         ]│ │
│  │                                                      │ │
│  │    [✓ 通过审核]  [✗ 拒绝]         [🗑️ 删除主题]    │ │
│  └──────────────────────────────────────────────────────┘│
│                                                           │
└─────────────────────────────────────────────────────────┘
```

#### 5.2.4 用户管理
```
┌─────────────────────────────────────────────────────────┐
│  用户管理                            [搜索框]  筛选▼      │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  角色筛选: [全部] [管理员] [审核员] [普通用户]            │
│  状态筛选: [全部] [活跃] [禁用]                           │
│                                                           │
│  ┌─────────────────────────────────────────────────────┐│
│  │用户名    │ 邮箱              │ 角色   │ 主题数│ 注册时间│ 操作  ││
│  ├─────────┼──────────────────┼───────┼──────┼────────┼──────┤│
│  │admin    │admin@noramusic.app│ 管理员 │   5  │2026-01 │ 查看 ││
│  │zhangsan │zhang@example.com  │ 用户   │   2  │2026-03 │ 查看 ││
│  │lisi     │li@example.com     │ 审核员 │   0  │2026-05 │ 查看 ││
│  │wangwu   │wang@example.com   │ 用户   │   1  │2026-07 │ 查看 ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│                                      第1页 / 共10页  < > │
│                                                           │
└─────────────────────────────────────────────────────────┘
```

#### 5.2.5 系统设置
```
┌─────────────────────────────────────────────────────────┐
│  系统设置                                      [保存设置] │
├─────────────────────────────────────────────────────────┤
│                                                           │
│  ▼ 安全设置                                              │
│  ┌─────────────────────────────────────────────────────┐│
│  │ 部署模式:  ◉ 公网模式   ○ 局域网模式                 ││
│  │                                                      ││
│  │ 认证配置:                                            ││
│  │   ☑ 启用 JWT 认证                                    ││
│  │   ☑ 强制 HTTPS                                       ││
│  │   JWT 过期时间: [24] 小时                            ││
│  │   刷新令牌过期: [7] 天                               ││
│  │                                                      ││
│  │ 速率限制:                                            ││
│  │   登录失败限制: [30] 次/小时                         ││
│  │   API 调用限制: [1000] 次/小时                       ││
│  │   上传限制: [10] 次/天                               ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│  ▼ 主题设置                                              │
│  ┌─────────────────────────────────────────────────────┐│
│  │ ☑ 启用主题审核机制                                    ││
│  │ ☐ 允许所有用户上传                                    ││
│  │ 主题包大小限制: [5] MB (公网) / [20] MB (局域网)     ││
│  │ 默认评分: [5.0] ⭐                                    ││
│  │ 主题自动下架: [90] 天无下载                           ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│  ▼ 存储设置                                              │
│  ┌─────────────────────────────────────────────────────┐│
│  │ 主题存储路径: [/var/noramusic/themes]               ││
│  │ 备份存储路径: [/var/noramusic/backups]              ││
│  │ 最大存储容量: [100] GB                               ││
│  │ 当前使用: 15.3 GB (15%)  [████░░░░░░░░░░░░░░░░░]    ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│  ▼ 邮件通知                                              │
│  ┌─────────────────────────────────────────────────────┐│
│  │ ☑ 启用邮件通知                                        ││
│  │ SMTP 服务器: [smtp.gmail.com]                       ││
│  │ SMTP 端口: [587]                                     ││
│  │ 发件人: [noreply@noramusic.app]                     ││
│  │ 通知事件:                                            ││
│  │   ☑ 主题上传成功   ☑ 审核结果   ☑ 系统公告          ││
│  └─────────────────────────────────────────────────────┘│
│                                                           │
│                            [重置] [保存设置]              │
└─────────────────────────────────────────────────────────┘
```

## 6. 技术实施方案

### 6.1 后端实现

#### 6.1.1 技术栈
- **语言**: Go 1.21+
- **Web 框架**: Chi Router (已使用)
- **数据库**: PostgreSQL 14+
- **存储**: 本地文件系统 (可扩展 S3/MinIO)
- **认证**: JWT (已实现)
- **配置**: Viper / 环境变量

#### 6.1.2 目录结构
```
backend/
├── cmd/
│   ├── server/          # API 服务器
│   └── admin/           # 管理后台 CLI 工具
├── internal/
│   ├── server/          # 现有服务器代码
│   ├── theme/           # 主题管理模块
│   │   ├── handler.go   # HTTP 处理器
│   │   ├── service.go   # 业务逻辑
│   │   ├── repository.go# 数据访问
│   │   └── validator.go # 主题包验证
│   ├── admin/           # 管理后台模块
│   │   ├── handler.go
│   │   ├── middleware.go# 管理员权限中间件
│   │   └── service.go
│   ├── config/          # 配置管理
│   │   └── config.go    # 扩展配置结构
│   └── storage/         # 文件存储抽象
│       ├── local.go
│       └── interface.go
├── web/                 # Web 管理界面
│   ├── static/          # 前端静态资源
│   ├── templates/       # HTML 模板
│   └── admin/           # React/Vue 管理界面源码
├── migrations/          # 数据库迁移
│   └── 006_themes.sql
└── docs/
    └── api/             # API 文档
```

#### 6.1.3 核心代码示例

**配置扩展** (`internal/config/config.go`)
```go
type Config struct {
    // 现有配置...

    // 新增配置
    Security SecurityConfig
    Theme    ThemeConfig
    Storage  StorageConfig
}

type SecurityConfig struct {
    Mode            string // "public" or "private"
    RequireAuth     bool
    ForceHTTPS      bool
    RateLimit       RateLimitConfig
}

type ThemeConfig struct {
    RequireApproval bool
    MaxUploadSize   int64 // bytes
    AllowedFormats  []string
    StoragePath     string
}

type StorageConfig struct {
    Type      string // "local" or "s3"
    LocalPath string
    MaxSize   int64
}
```

**主题服务** (`internal/theme/service.go`)
```go
type Service struct {
    repo    Repository
    storage storage.Storage
    config  config.ThemeConfig
}

func (s *Service) Upload(ctx context.Context, userID string,
    pkg io.Reader, metadata ThemeMetadata) (*Theme, error) {

    // 1. 验证用户权限
    // 2. 解压并验证主题包
    // 3. 提取 theme.json
    // 4. 验证 Lua 脚本语法
    // 5. 计算 SHA256
    // 6. 存储文件
    // 7. 创建数据库记录
    // 8. 返回主题信息
}

func (s *Service) Download(ctx context.Context, themeID, userID string)
    (io.ReadCloser, error) {

    // 1. 验证用户权限
    // 2. 检查主题状态
    // 3. 增加下载计数
    // 4. 记录下载日志
    // 5. 返回文件流
}

func (s *Service) Approve(ctx context.Context, themeID, reviewerID string) error {
    // 审核通过逻辑
}
```

**主题验证器** (`internal/theme/validator.go`)
```go
func ValidateThemePackage(r io.Reader) (*ThemeManifest, error) {
    // 1. 验证 ZIP 格式
    // 2. 检查必需文件: theme.json, README.md
    // 3. 解析 theme.json
    // 4. 如果是脚本主题，验证 main.lua 存在
    // 5. 检查文件大小
    // 6. 返回清单
}

func ValidateLuaSyntax(script string) error {
    // 使用 lua_dardo 或外部 Lua 检查语法
}
```

### 6.2 前端实现

#### 6.2.1 技术选型
**推荐方案**: React + TypeScript + Ant Design
- 成熟的组件库
- TypeScript 类型安全
- 丰富的表格、表单组件
- 响应式设计

**备选方案**: Vue 3 + TypeScript + Element Plus
- 更轻量
- 学习曲线平缓

#### 6.2.2 核心页面组件
```
web/admin/src/
├── pages/
│   ├── Dashboard/       # 仪表板
│   ├── Themes/          # 主题管理
│   │   ├── List.tsx
│   │   ├── Detail.tsx
│   │   ├── Upload.tsx
│   │   └── Review.tsx
│   ├── Users/           # 用户管理
│   ├── Settings/        # 系统设置
│   └── Login/           # 登录页
├── components/
│   ├── Layout/          # 布局组件
│   ├── ThemeCard/       # 主题卡片
│   └── StatsCard/       # 统计卡片
├── services/
│   └── api.ts           # API 封装
├── store/               # 状态管理 (Zustand/Redux)
└── types/               # TypeScript 类型定义
```

### 6.3 移动端改造

#### 6.3.1 主题商店 UI 调整
```dart
// lib/features/theme_store/data/theme_store_repository.dart
class ThemeStoreRepository {
  final Dio _dio;
  final String _baseUrl;

  // 移除 _mockThemes，从后端获取
  Future<List<ThemeStoreItem>> getThemes({
    int page = 1,
    int limit = 20,
    String? tag,
    String? sort,
  }) async {
    final response = await _dio.get(
      '$_baseUrl/api/v1/themes',
      queryParameters: {
        'page': page,
        'limit': limit,
        if (tag != null) 'tag': tag,
        if (sort != null) 'sort': sort,
      },
    );
    // 解析并返回
  }

  Future<File> downloadTheme(String themeId) async {
    // 从后端下载，保存到本地
    final response = await _dio.get(
      '$_baseUrl/api/v1/themes/$themeId/download',
      options: Options(responseType: ResponseType.bytes),
    );
    // 保存到临时文件
  }
}
```

#### 6.3.2 后端配置
```dart
// lib/core/config/server_config.dart
class ServerConfig {
  final String baseUrl;
  final bool requireAuth;

  static ServerConfig fromPrefs() {
    // 从本地存储读取用户配置的后端地址
    final url = prefs.getString('server_url') ?? 'https://api.noramusic.app';
    return ServerConfig(baseUrl: url, requireAuth: true);
  }
}
```

## 7. 实施计划

### Phase 1: 后端基础 (Week 1-2)
- [ ] 数据库迁移脚本
- [ ] 主题存储模块
- [ ] 主题 API 实现
- [ ] 管理员中间件
- [ ] 单元测试

### Phase 2: 管理界面 (Week 2-3)
- [ ] 前端项目初始化
- [ ] 登录/认证页面
- [ ] 仪表板页面
- [ ] 主题管理页面
- [ ] 系统设置页面

### Phase 3: 移动端集成 (Week 3-4)
- [ ] 移除内置主题
- [ ] 后端 API 集成
- [ ] 服务器配置界面
- [ ] 主题下载/安装流程
- [ ] 测试与优化

### Phase 4: 部署与文档 (Week 4)
- [ ] Docker 镜像
- [ ] 部署文档
- [ ] API 文档
- [ ] 用户手册
- [ ] 性能优化

## 8. 安全考虑

### 8.1 认证与授权
- JWT 令牌签名验证
- 刷新令牌轮换
- 角色基础访问控制 (RBAC)
- 管理员操作审计日志

### 8.2 文件安全
- 主题包签名验证
- SHA256 校验和
- 文件类型白名单
- 大小限制
- 病毒扫描集成 (可选)

### 8.3 网络安全
- HTTPS 强制 (公网模式)
- CORS 配置
- SQL 注入防护 (参数化查询)
- XSS 防护 (输出转义)
- CSRF 令牌

### 8.4 速率限制
- IP 基础限流
- 用户基础限流
- 分级限流策略

## 9. 监控与日志

### 9.1 指标收集
- API 响应时间
- 错误率
- 主题下载量
- 存储使用率
- 并发用户数

### 9.2 日志记录
- 结构化日志 (JSON)
- 请求追踪 (Request ID)
- 审计日志 (管理员操作)
- 错误堆栈

## 10. 部署方案

### 10.1 Docker Compose 部署
```yaml
version: '3.8'
services:
  postgres:
    image: postgres:14
    environment:
      POSTGRES_DB: noramusic
      POSTGRES_USER: nora
      POSTGRES_PASSWORD: ${DB_PASSWORD}
    volumes:
      - pgdata:/var/lib/postgresql/data

  backend:
    build: ./backend
    ports:
      - "8080:8080"
    environment:
      DATABASE_URL: postgres://nora:${DB_PASSWORD}@postgres:5432/noramusic
      SECURITY_MODE: ${SECURITY_MODE:-public}
      JWT_SECRET: ${JWT_SECRET}
    volumes:
      - themes:/var/noramusic/themes
      - backups:/var/noramusic/backups
    depends_on:
      - postgres

  admin:
    build: ./web/admin
    ports:
      - "3000:80"
    environment:
      API_URL: http://backend:8080

volumes:
  pgdata:
  themes:
  backups:
```

### 10.2 NAS 部署注意事项
- 确保持久化卷映射到 NAS 存储
- 配置定时备份
- 设置局域网模式
- 禁用不必要的安全限制

## 11. 成本估算

### 11.1 开发成本
- 后端开发: 2 周
- 前端开发: 1-2 周
- 移动端集成: 1 周
- 测试与优化: 1 周
- **总计: 约 5-6 周**

### 11.2 运行成本
**公网部署**:
- VPS (2核4G): $20/月
- PostgreSQL 托管: $15/月
- 域名: $12/年
- SSL 证书: 免费 (Let's Encrypt)
- **总计: ~$35/月**

**NAS 部署**:
- 一次性成本: 已有 NAS
- 电费: 可忽略
- **总计: $0**

## 12. 风险与应对

| 风险 | 影响 | 应对措施 |
|------|------|----------|
| 主题包安全漏洞 | 高 | 沙盒执行、代码审查、签名验证 |
| 存储空间不足 | 中 | 设置配额、定期清理、CDN 扩展 |
| 并发性能瓶颈 | 中 | 缓存、数据库优化、负载均衡 |
| 用户迁移阻力 | 低 | 提供迁移工具、向后兼容 |

## 13. 后续扩展

- **CDN 集成**: 加速主题下载
- **主题市场化**: 付费主题、打赏功能
- **社区功能**: 评论、点赞、收藏
- **主题编辑器**: 在线可视化编辑
- **A/B 测试**: 主题效果分析
- **国际化**: 多语言支持
