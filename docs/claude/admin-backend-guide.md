# NoraMusic 管理后台开发文档

## 概述

NoraMusic 管理后台提供了完整的系统管理功能，包括用户管理、主题审核、系统设置、日志监控等。

## 功能模块

### 1. 认证系统

#### 登录流程
- **部署模式选择**：公网模式 / 局域网模式
- **公网模式**：强制启用 MFA 二次验证
- **局域网模式**：可选 MFA，默认关闭

#### API 端点
```
POST /admin/v1/auth/login
POST /admin/v1/auth/verify-mfa
```

#### 示例请求
```json
// 登录
POST /admin/v1/auth/login
{
  "username": "admin",
  "password": "your_password",
  "mode": "public"  // 或 "lan"
}

// MFA 验证
POST /admin/v1/auth/verify-mfa
{
  "mfaToken": "mfa_xxxxx",
  "code": "123456"
}
```

### 2. 仪表板

#### 统计数据
```
GET /admin/v1/dashboard/stats
```

返回：
- 总用户数及增长趋势
- 在线用户数及趋势
- 主题总数及趋势
- 待审核主题数

#### 活动日志
```
GET /admin/v1/dashboard/activities?limit=20
```

#### 主题下载趋势
```
GET /admin/v1/dashboard/trends?days=7
```

#### 热门主题排行
```
GET /admin/v1/dashboard/popular-themes?limit=5
```

### 3. 主题管理

#### 主题列表
```
GET /admin/v1/themes?status=pending&limit=20&offset=0
```

参数：
- `status`: all, pending, published, rejected
- `tag`: 标签过滤
- `search`: 搜索关键词
- `limit`: 每页数量（默认 20，最大 100）
- `offset`: 偏移量

#### 主题详情
```
GET /admin/v1/themes/{id}
```

#### 获取主题源码
```
GET /admin/v1/themes/{id}/content
```

#### 审核主题
```
POST /admin/v1/themes/{id}/review
{
  "action": "approve",  // 或 "reject"
  "note": "审核意见"
}
```

#### 更新主题信息
```
PUT /admin/v1/themes/{id}
{
  "name": "新名称",
  "description": "新描述",
  "tags": ["标签1", "标签2"]
}
```

#### 删除主题
```
DELETE /admin/v1/themes/{id}
```

### 4. 用户管理

#### 用户列表
```
GET /admin/v1/users?role=all&status=active&limit=20
```

#### 用户详情
```
GET /admin/v1/users/{id}
```

#### 更新用户（仅超级管理员）
```
PUT /admin/v1/users/{id}
{
  "role": "moderator",
  "active": true
}
```

#### 删除用户（仅超级管理员）
```
DELETE /admin/v1/users/{id}
```

### 5. 系统设置

#### 获取设置
```
GET /admin/v1/settings
```

#### 更新设置（仅超级管理员）
```
PUT /admin/v1/settings
{
  "deployMode": "public",
  "jwtEnabled": true,
  "httpsEnabled": true,
  "themeReview": true,
  "jwtExpireHours": 24,
  "themeSizeLimit": 5,
  ...
}
```

### 6. 管理员管理

#### 管理员列表（仅超级管理员）
```
GET /admin/v1/admins
```

#### 创建管理员（仅超级管理员）
```
POST /admin/v1/admins
{
  "username": "new_admin",
  "email": "admin@example.com",
  "password": "secure_password",
  "role": "admin",  // admin, super_admin, moderator
  "mfaEnabled": true
}
```

### 7. 系统诊断

```
GET /admin/v1/diagnostics
```

返回：
- 服务器版本
- 运行时间
- 数据库大小
- 请求统计
- 活跃会话/房间
- 内存/CPU 使用率

## 数据库表结构

### 管理员表 (admins)
```sql
CREATE TABLE admins (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    email TEXT,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL,  -- super_admin, admin, moderator
    mfa_enabled INTEGER NOT NULL DEFAULT 0,
    mfa_secret TEXT,
    active INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL,
    updated_at INTEGER
);
```

### 主题表 (themes)
```sql
CREATE TABLE themes (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    version TEXT NOT NULL,
    author TEXT NOT NULL,
    author_id TEXT NOT NULL,
    description TEXT,
    tags TEXT,  -- JSON array
    colors TEXT,  -- JSON array
    status TEXT NOT NULL DEFAULT 'pending',
    downloads INTEGER NOT NULL DEFAULT 0,
    rating REAL NOT NULL DEFAULT 0,
    rating_count INTEGER NOT NULL DEFAULT 0,
    size INTEGER NOT NULL,
    hash TEXT NOT NULL,
    content_type TEXT,
    content BLOB,
    published_at INTEGER,
    reviewed_by TEXT,
    review_note TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
);
```

### 活动日志表 (activity_logs)
```sql
CREATE TABLE activity_logs (
    id TEXT PRIMARY KEY,
    type TEXT NOT NULL,
    user_id TEXT,
    action TEXT NOT NULL,
    target TEXT,
    metadata TEXT,
    ip_address TEXT,
    user_agent TEXT,
    created_at INTEGER NOT NULL
);
```

## 权限角色

### super_admin (超级管理员)
- 所有权限
- 管理其他管理员
- 修改系统设置
- 查看所有数据

### admin (管理员)
- 审核主题
- 管理用户（查看、修改）
- 查看统计数据
- 查看日志

### moderator (审核员)
- 审核主题
- 查看用户信息
- 查看统计数据

## 安全特性

### 1. MFA 二次验证
- 公网模式强制启用
- 支持 TOTP（Google Authenticator）
- 支持邮件验证码

### 2. 速率限制
- 登录失败限制：30 次/小时
- API 调用限制：1000 次/小时
- 上传限制：10 次/天

### 3. 会话管理
- JWT Token 有效期：24 小时
- Refresh Token 有效期：7 天
- 支持主动撤销会话

### 4. 密码策略
- 建议使用 bcrypt 加密
- 最小长度 8 位
- 首次登录强制修改密码

## 部署说明

### 1. 初始化数据库
```bash
cd backend/internal/storage/migrations
sqlite3 ../../data/noramusic.db < 001_admin_tables.sql
```

### 2. 修改默认管理员密码
```bash
# 登录后立即修改
# 默认账号: admin
# 默认密码: admin123
```

### 3. 配置环境变量
```bash
export NORA_DEPLOY_MODE=public  # 或 lan
export NORA_JWT_SECRET=your_secret_key
export NORA_MFA_ISSUER=NoraMusic
```

### 4. 启动服务
```bash
cd backend
go run cmd/api/main.go
```

### 5. 访问管理后台
```
浏览器访问: http://localhost:8080/admin/login
```

## 前端集成

### 1. 登录页面
位置：`docs/claude/admin-login.html`

特点：
- 三步登录流程
- 公网/局域网模式切换
- MFA 验证码输入
- 响应式设计

### 2. 管理界面
位置：`docs/claude/admin-prototype.html`

功能：
- 仪表板统计
- 主题列表和审核
- 用户管理
- 系统设置
- 日志监控

### 3. API 调用示例
```javascript
// 登录
const response = await fetch('/admin/v1/auth/login', {
  method: 'POST',
  headers: { 'Content-Type': 'application/json' },
  body: JSON.stringify({
    username: 'admin',
    password: 'password',
    mode: 'public'
  })
});

const data = await response.json();

if (data.data.requireMfa) {
  // 需要 MFA 验证
  const mfaResponse = await fetch('/admin/v1/auth/verify-mfa', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      mfaToken: data.data.mfaToken,
      code: '123456'
    })
  });
}

// 获取主题列表
const themesResponse = await fetch('/admin/v1/themes?status=pending', {
  headers: {
    'Authorization': `Bearer ${token}`
  }
});

const themes = await themesResponse.json();
```

## 开发计划

### 已完成
- [x] 管理员认证系统
- [x] MFA 二次验证
- [x] 仪表板统计
- [x] 主题管理 CRUD
- [x] 用户管理
- [x] 系统设置
- [x] 数据库表结构
- [x] 前端原型页面

### 待实现
- [ ] bcrypt 密码加密
- [ ] TOTP 二次验证
- [ ] 邮件通知系统
- [ ] 日志导出功能
- [ ] 备份自动化
- [ ] 更新包管理
- [ ] 公告系统
- [ ] 实时通知
- [ ] 数据统计图表
- [ ] 权限细粒度控制

## 注意事项

1. **安全**
   - 立即修改默认管理员密码
   - 公网部署必须启用 HTTPS
   - 定期更新 JWT 密钥
   - 启用速率限制

2. **性能**
   - 定期清理过期会话和日志
   - 为常用查询添加索引
   - 考虑使用 Redis 缓存统计数据
   - 大文件上传使用分片

3. **备份**
   - 定期备份数据库
   - 主题文件单独备份
   - 保留活动日志至少 90 天

4. **监控**
   - 监控 API 响应时间
   - 跟踪失败请求
   - 设置告警阈值
   - 定期查看错误日志

## 联系方式

如有问题，请参考：
- 项目文档：`docs/`
- AGENTS.md：工程规则
- CLAUDE.md：开发指南
