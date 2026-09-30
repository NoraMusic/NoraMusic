-- 管理后台数据库表结构
-- NoraMusic Backend Admin Tables

-- ==================== 管理员账号表 ====================
CREATE TABLE IF NOT EXISTS admins (
    id TEXT PRIMARY KEY,
    username TEXT NOT NULL UNIQUE,
    email TEXT,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL, -- super_admin, admin, moderator
    mfa_enabled INTEGER NOT NULL DEFAULT 0,
    mfa_secret TEXT, -- TOTP secret
    active INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL,
    updated_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_admins_username ON admins(username);
CREATE INDEX IF NOT EXISTS idx_admins_role ON admins(role);

-- ==================== 管理员会话表 ====================
CREATE TABLE IF NOT EXISTS admin_sessions (
    token TEXT PRIMARY KEY,
    refresh_token TEXT NOT NULL UNIQUE,
    admin_id TEXT NOT NULL,
    role TEXT NOT NULL,
    expires_at INTEGER NOT NULL,
    refresh_expires_at INTEGER NOT NULL,
    revoked INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    last_activity_at INTEGER,
    FOREIGN KEY (admin_id) REFERENCES admins(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_admin_sessions_admin_id ON admin_sessions(admin_id);
CREATE INDEX IF NOT EXISTS idx_admin_sessions_expires_at ON admin_sessions(expires_at);

-- ==================== MFA 临时验证表 ====================
CREATE TABLE IF NOT EXISTS admin_mfa_tokens (
    token TEXT PRIMARY KEY,
    admin_id TEXT NOT NULL,
    code TEXT,
    expires_at INTEGER NOT NULL,
    verified INTEGER NOT NULL DEFAULT 0,
    verified_at INTEGER,
    created_at INTEGER NOT NULL,
    FOREIGN KEY (admin_id) REFERENCES admins(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_admin_mfa_tokens_admin_id ON admin_mfa_tokens(admin_id);
CREATE INDEX IF NOT EXISTS idx_admin_mfa_tokens_expires_at ON admin_mfa_tokens(expires_at);

-- ==================== 主题表 ====================
CREATE TABLE IF NOT EXISTS themes (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    version TEXT NOT NULL,
    author TEXT NOT NULL,
    author_id TEXT NOT NULL,
    description TEXT,
    tags TEXT,
    colors TEXT,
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

CREATE INDEX IF NOT EXISTS idx_themes_author_id ON themes(author_id);
CREATE INDEX IF NOT EXISTS idx_themes_status ON themes(status);
CREATE INDEX IF NOT EXISTS idx_themes_hash ON themes(hash);
CREATE INDEX IF NOT EXISTS idx_themes_downloads ON themes(downloads DESC);
CREATE INDEX IF NOT EXISTS idx_themes_created_at ON themes(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_themes_deleted_at ON themes(deleted_at);

-- ==================== 主题下载记录表 ====================
CREATE TABLE IF NOT EXISTS theme_downloads (
    id TEXT PRIMARY KEY,
    theme_id TEXT NOT NULL,
    user_id TEXT,
    ip_address TEXT,
    created_at INTEGER NOT NULL,
    FOREIGN KEY (theme_id) REFERENCES themes(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_theme_downloads_theme_id ON theme_downloads(theme_id);
CREATE INDEX IF NOT EXISTS idx_theme_downloads_user_id ON theme_downloads(user_id);
CREATE INDEX IF NOT EXISTS idx_theme_downloads_created_at ON theme_downloads(created_at);

-- ==================== 主题评分表 ====================
CREATE TABLE IF NOT EXISTS theme_ratings (
    id TEXT PRIMARY KEY,
    theme_id TEXT NOT NULL,
    user_id TEXT NOT NULL,
    rating INTEGER NOT NULL,
    comment TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER,
    FOREIGN KEY (theme_id) REFERENCES themes(id) ON DELETE CASCADE,
    UNIQUE(theme_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_theme_ratings_theme_id ON theme_ratings(theme_id);
CREATE INDEX IF NOT EXISTS idx_theme_ratings_user_id ON theme_ratings(user_id);

-- ==================== 活动日志表 ====================
CREATE TABLE IF NOT EXISTS activity_logs (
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

CREATE INDEX IF NOT EXISTS idx_activity_logs_type ON activity_logs(type);
CREATE INDEX IF NOT EXISTS idx_activity_logs_user_id ON activity_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_created_at ON activity_logs(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_activity_logs_target ON activity_logs(target);

-- ==================== 系统设置表 ====================
CREATE TABLE IF NOT EXISTS system_settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL,
    description TEXT,
    updated_at INTEGER NOT NULL,
    updated_by TEXT
);

-- 插入默认设置
INSERT OR IGNORE INTO system_settings (key, value, description, updated_at) VALUES
('deploy_mode', 'public', '部署模式：public 或 lan', strftime('%s', 'now') * 1000),
('jwt_enabled', 'true', '启用 JWT 认证', strftime('%s', 'now') * 1000),
('https_enabled', 'true', '强制 HTTPS', strftime('%s', 'now') * 1000),
('theme_review', 'true', '主题审核机制', strftime('%s', 'now') * 1000);

-- ==================== 创建默认管理员账号 ====================
INSERT OR IGNORE INTO admins (id, username, email, password_hash, role, mfa_enabled, active, created_at)
VALUES (
    'adm_default_admin',
    'admin',
    'admin@noramusic.app',
    'admin123',
    'super_admin',
    0,
    1,
    strftime('%s', 'now') * 1000
);
