'use strict';

/* ==========================================================================
   NoraMusic Server · 管理控制台前端
   Zero external dependencies · Strict CSP compliant (no inline styles/handlers)
   ========================================================================== */

let session = null;
let page = 'dashboard';
let challenge = null;

const pageCursors = {};
const listSearch = {};
const searchTimers = {};

const $ = (id) => document.getElementById(id);

const names = {
  dashboard: '概览',
  themes: '主题库',
  fonts: '字体库',
  updates: '应用更新',
  users: '用户与会话',
  rooms: '一起听',
  data: '云备份',
  settings: '安全与配置',
  diagnostics: '运行诊断',
  'audit-events': '操作记录',
};

const navGroups = [
  { label: '总览', items: ['dashboard'] },
  { label: '内容分发', items: ['themes', 'fonts', 'updates'] },
  { label: '社区与数据', items: ['users', 'rooms', 'data'] },
  { label: '系统与安全', items: ['settings', 'diagnostics', 'audit-events'] },
];

const icons = {
  dashboard: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect width="7" height="9" x="3" y="3" rx="1.5"/><rect width="7" height="5" x="14" y="3" rx="1.5"/><rect width="7" height="9" x="14" y="12" rx="1.5"/><rect width="7" height="5" x="3" y="16" rx="1.5"/></svg>',
  themes: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="13.5" cy="6.5" r=".5" fill="currentColor"/><circle cx="17.5" cy="10.5" r=".5" fill="currentColor"/><circle cx="8.5" cy="7.5" r=".5" fill="currentColor"/><circle cx="6.5" cy="12.5" r=".5" fill="currentColor"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.926 0 1.648-.746 1.648-1.688 0-.437-.18-.835-.437-1.125-.29-.289-.438-.652-.438-1.125a1.64 1.64 0 0 1 1.668-1.668h1.996c3.051 0 5.555-2.503 5.555-5.554C21.965 6.012 17.461 2 12 2Z"/></svg>',
  fonts: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="4 7 4 4 20 4 20 7"/><line x1="9" x2="15" y1="20" y2="20"/><line x1="12" x2="12" y1="4" y2="20"/></svg>',
  updates: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" x2="12" y1="15" y2="3"/></svg>',
  users: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>',
  rooms: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 14h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-7a9 9 0 0 1 18 0v7a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3"/></svg>',
  data: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M17.5 19H9a7 7 0 1 1 6.71-9h1.79a4.5 4.5 0 1 1 0 9Z"/></svg>',
  settings: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z"/><circle cx="12" cy="12" r="3"/></svg>',
  diagnostics: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M22 12h-2.48a2 2 0 0 0-1.93 1.46l-2.35 8.36a.25.25 0 0 1-.48 0L9.24 2.18a.25.25 0 0 0-.48 0l-2.35 8.36A2 2 0 0 1 4.49 12H2"/></svg>',
  'audit-events': '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10"/><path d="m9 12 2 2 4-4"/></svg>',
  sessions: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect width="14" height="20" x="5" y="2" rx="2" ry="2"/><path d="M12 18h.01"/></svg>',
  published: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2z"/></svg>',
  upload: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="17 8 12 3 7 8"/><line x1="12" x2="12" y1="3" y2="15"/></svg>',
  plus: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14"/><path d="M12 5v14"/></svg>',
  arrow: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14"/><path d="m12 5 7 7-7 7"/></svg>',
  search: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></svg>',
  inbox: '<svg class="icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="22 12 16 12 14 15 10 15 8 12 2 12"/><path d="M5.45 5.11 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z"/></svg>',
};

const errors = {
  INVALID_CREDENTIALS: '邮箱或密码错误',
  ADMIN_LOGIN_REQUIRED: '请重新登录',
  INVALID_MFA_CODE: '验证码错误或已使用',
  INVALID_MFA_CHALLENGE: '验证已过期，请重新登录',
  RATE_LIMITED: '操作过于频繁，请稍后重试',
  THEME_VERSION_EXISTS: '这个版本已存在，请使用新的版本号',
  CSRF_REQUIRED: '会话失效，请重新登录',
  POLICY_CONFLICT: '配置已被更新，请刷新后再保存',
  OBJECT_STORAGE_CONFLICT: '对象存储配置已被更新，请刷新后再保存',
  OBJECT_STORAGE_CREDENTIALS_REQUIRED: '请填写当前供应商的 AccessKey 和 SecretKey；已配置的凭证可留空',
  ALIYUN_ENDPOINT_REQUIRED: '阿里云 OSS 需要填写 Endpoint',
  TENCENT_REGION_REQUIRED: '腾讯云 COS 需要填写 Region',
  TENCENT_APP_ID_REQUIRED: '腾讯云 COS 需要填写 AppID',
  QINIU_REGION_REQUIRED: '七牛云 Kodo 需要填写 Region',
  QINIU_PUBLIC_DOMAIN_REQUIRED: '七牛云 Kodo 需要填写公开域名 / CDN',
  INVALID_OBJECT_STORAGE_PUBLIC_BASE: '公开域名 / CDN 必须是 HTTPS 地址',
  INVALID_OBJECT_STORAGE_PROVIDER: '不支持的对象存储供应商',
  INVALID_OBJECT_STORAGE_PREFIX: '对象前缀只能包含安全的路径片段，留空即可',
  OBJECT_STORAGE_CONNECTION_FAILED: '对象存储连接失败',
  OBJECT_STORAGE_DISABLED: '对象存储未启用',
  OBJECT_STORAGE_UNAVAILABLE: '对象存储暂时不可用',
  OBJECT_STORAGE_SYNC_BUSY: '对象存储同步正在进行，请稍后再试',
  OBJECT_STORAGE_TASK_NOT_FOUND: '同步任务不存在或已清理',
  OBJECT_STORAGE_RESOURCE_NOT_FOUND: '要同步的资源不存在',
  OBJECT_STORAGE_LOCAL_FILE_MISSING: '本地资源文件不存在',
  MFA_ENROLLMENT_REQUIRED: '请先为全部管理员绑定双因素认证',
  HTTPS_REQUIRED: '当前部署要求 HTTPS',
  ADMIN_NETWORK_DENIED: '当前网络不在管理入口白名单中',
  ADMIN_ALREADY_INITIALIZED: '此实例已经完成初始化，不能再次注册',
  INVALID_ADMIN_REGISTRATION: '邮箱或密码不符合要求',
  EMAIL_EXISTS: '这个邮箱已经存在',
  MFA_REQUIRED: '公网部署要求绑定双因素认证',
  INVALID_SEARCH: '搜索内容不能超过 120 个字符',
};

const syncStatusLabels = { pending: '待同步', running: '同步中', ok: '已同步', error: '同步失败' };
const ossStatusLabels = { ok: '已同步', running: '同步中', pending: '待同步', error: '同步失败', unverified: '未核验' };

const statusMeta = {
  active: { label: '正常', cls: 'active' },
  disabled: { label: '已禁用', cls: 'disabled' },
  published: { label: '已发布', cls: 'published' },
  draft: { label: '草稿', cls: 'draft' },
  withdrawn: { label: '已下架', cls: 'withdrawn' },
  closed: { label: '已关闭', cls: 'closed' },
  ready: { label: '就绪', cls: 'ok' },
  pending: { label: '处理中', cls: 'pending' },
  failed: { label: '失败', cls: 'error' },
};

const searchLabels = {
  themes: '主题名称、包标识、作者或描述',
  fonts: '字体名称、字体族或格式',
  users: '昵称、邮箱、状态或管理权限',
  rooms: '房间名称、房主或状态',
  data: '备份标识、所有者或状态',
  updates: '版本、架构或状态',
  'audit-events': '操作、操作者或对象',
};

const deployKeyLabels = {
  mode: '部署模式',
  allowLanHttp: '允许局域网 HTTP',
  httpsRequired: '强制 HTTPS',
  publicBaseUrl: '公开基础地址',
  adminCidrs: '管理入口白名单',
  adminAllowedCidrs: '管理入口白名单',
  trustedProxies: '可信代理网段',
  trustedProxyCidrs: '可信代理网段',
  instanceId: '实例标识',
  listenAddr: '监听地址',
  source: '配置来源',
};

const diagKeyLabels = {
  database: '数据库健康',
  goVersion: 'Go 运行时',
  goroutines: '活跃协程数',
  instanceId: '实例标识',
  requestFailures: '请求失败计数',
  objectStorage: '对象存储状态',
};

const esc = (s) =>
  String(s ?? '—').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;',
    '<': '&lt;',
    '>': '&gt;',
    '"': '&quot;',
    "'": '&#39;',
  }[c]));

function formatBytes(n) {
  const num = Number(n);
  if (!Number.isFinite(num) || num < 0) return esc(n);
  if (num >= 1024 * 1024 * 1024) return `${(num / (1024 * 1024 * 1024)).toFixed(2)} GB`;
  if (num >= 1024 * 1024) return `${(num / (1024 * 1024)).toFixed(2)} MB`;
  if (num >= 1024) return `${(num / 1024).toFixed(1)} KB`;
  return `${num} B`;
}

function formatTime(v) {
  if (!v) return '—';
  const d = new Date(v);
  if (Number.isNaN(d.getTime())) return esc(v);
  return esc(d.toLocaleString('zh-CN', { hour12: false }));
}

function allowedPages() {
  if (!session) return [];
  return Object.keys(names).filter((k) =>
    session.role === 'themes'
      ? ['dashboard', 'themes', 'fonts', 'diagnostics'].includes(k)
      : session.role === 'reader'
        ? !['users', 'rooms', 'data', 'fonts'].includes(k)
        : true
  );
}

const canWrite = () => ['owner', 'admin', 'themes'].includes(session?.role);

/* --------------------------------------------------------------------------
   Theme Toggle & Mobile Sidebar
   -------------------------------------------------------------------------- */

function applyTheme(theme) {
  const mode = theme === 'light' ? 'light' : 'dark';
  document.documentElement.dataset.theme = mode;
  try {
    localStorage.setItem('nora_admin_theme', mode);
  } catch (_) {}
  const label = $('theme-label');
  if (label) label.textContent = mode === 'dark' ? '浅色外观' : '深色外观';
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute('content', mode === 'dark' ? '#080B12' : '#F4F6FB');
}

(function initTheme() {
  let saved = 'dark';
  try {
    saved = localStorage.getItem('nora_admin_theme') || 'dark';
  } catch (_) {}
  applyTheme(saved);
})();

$('theme-toggle').addEventListener('click', () => {
  const current = document.documentElement.dataset.theme === 'light' ? 'light' : 'dark';
  applyTheme(current === 'dark' ? 'light' : 'dark');
});

function setSidebarOpen(open) {
  $('sidebar').classList.toggle('open', open);
  $('sidebar-backdrop').hidden = !open;
}

$('menu-toggle').addEventListener('click', () => setSidebarOpen(true));
$('sidebar-close').addEventListener('click', () => setSidebarOpen(false));
$('sidebar-backdrop').addEventListener('click', () => setSidebarOpen(false));

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && $('sidebar').classList.contains('open')) {
    setSidebarOpen(false);
  }
});

/* --------------------------------------------------------------------------
   API & Notices
   -------------------------------------------------------------------------- */

async function api(path, { method = 'GET', body } = {}) {
  const headers = {};
  if (session) headers['X-CSRF-Token'] = session.csrfToken;
  if (body && !(body instanceof FormData)) {
    headers['Content-Type'] = 'application/json';
    body = JSON.stringify(body);
  }
  const r = await fetch('v1/' + path, { method, headers, body, credentials: 'same-origin' });
  const data = await r.json();
  if (!r.ok) {
    const code = data.error?.code || 'REQUEST_FAILED';
    if (code === 'ADMIN_LOGIN_REQUIRED') showLogin();
    const reason = data.error?.details?.reason;
    throw Error(`${errors[code] || code}${reason ? `：${reason}` : ''}`);
  }
  return data.data;
}

function showNotice(message, kind = '') {
  const el = $('notice');
  $('notice-text').textContent = message;
  el.className = `notice ${kind}`.trim();
  el.hidden = false;
}

function hideNotice() {
  $('notice').hidden = true;
}

function notice(e) {
  showNotice(e.message || String(e), 'error');
}

$('notice-close').addEventListener('click', hideNotice);

function syncSummary(task, scope = '对象存储') {
  const counts = `上传 ${task.uploaded || 0}，跳过 ${task.skipped || 0}，失败 ${task.failed || 0}`;
  return `${scope}同步完成：${counts}。`;
}

async function watchObjectSyncTask(task, scope = '对象存储') {
  if (!task?.id) return null;
  let current = task;
  const deadline = Date.now() + 30 * 60 * 1000;
  while (Date.now() < deadline) {
    current = await api(`object-storage/sync/${encodeURIComponent(task.id)}`);
    if (current.status === 'pending' || current.status === 'running') {
      showNotice(
        `${scope}${current.status === 'pending' ? '已排队' : '同步中'}… ${
          current.currentKey ? `当前：${current.currentKey}；` : ''
        }已上传 ${current.uploaded || 0}，已跳过 ${current.skipped || 0}，失败 ${current.failed || 0}`,
        'pending'
      );
      await new Promise((resolve) => setTimeout(resolve, 700));
      continue;
    }
    if (current.status === 'ok') return current;
    throw Error(current.error || `${scope}同步失败`);
  }
  throw Error(`${scope}同步超时，请查看运行诊断`);
}

/* --------------------------------------------------------------------------
   Auth Views
   -------------------------------------------------------------------------- */

function showLogin() {
  $('login').hidden = false;
  $('console').hidden = true;
  session = null;
  challenge = null;
  $('auth-intro').hidden = false;
  $('mfa-form').hidden = true;
  $('register-form').hidden = true;
  $('login-form').hidden = false;
  $('login-error').textContent = '';
}

function showRegister() {
  $('login').hidden = false;
  $('console').hidden = true;
  session = null;
  challenge = null;
  $('auth-intro').hidden = true;
  $('mfa-form').hidden = true;
  $('login-form').hidden = true;
  $('register-form').hidden = false;
  $('login-error').textContent = '';
}

function showMFA(result) {
  challenge = result.challenge;
  $('auth-intro').hidden = true;
  $('login-form').hidden = true;
  $('register-form').hidden = true;
  $('mfa-form').hidden = false;
  $('enroll').innerHTML = result.enroll
    ? `<p>用验证器扫描二维码导入，或手动输入密钥，再填写验证码完成绑定。</p>
       ${result.qrCode ? `<img class="mfa-qr" src="${result.qrCode}" alt="MFA 二维码">` : ''}
       <div class="secret-box">
         <span class="secret">${esc(result.secret)}</span>
         <button type="button" class="btn btn-secondary btn-xs" data-copy="${esc(result.secret)}">复制</button>
       </div>
       <p class="note">也可以复制 <code>${esc(result.otpauthUri)}</code> 导入。密钥仅在本次绑定中显示。</p>`
    : '<p>请打开已绑定的验证器 App，输入当前 6 位动态验证码。</p>';
}

function renderSidebarNav() {
  const allowed = new Set(allowedPages());
  $('nav').innerHTML = navGroups
    .map((group) => {
      const items = group.items.filter((k) => allowed.has(k));
      if (!items.length) return '';
      return `<div class="nav-group">
        <div class="nav-group-label">${esc(group.label)}</div>
        ${items
          .map(
            (k) =>
              `<button type="button" class="nav-item" data-page="${k}">${icons[k] || ''}<span>${esc(names[k])}</span></button>`
          )
          .join('')}
      </div>`;
    })
    .join('');
}

async function enter() {
  session = await api('auth/session');
  $('login').hidden = true;
  $('console').hidden = false;
  $('login-error').textContent = '';
  $('identity-email').textContent = session.email;
  $('identity-role').textContent = session.role;
  $('identity-avatar').textContent = (session.email || 'A').trim().charAt(0).toUpperCase();
  renderSidebarNav();
  if (!allowedPages().includes(page)) page = 'dashboard';
  await load(page);
}

async function submitLogin(e) {
  e.preventDefault();
  const data = Object.fromEntries(new FormData(e.target));
  try {
    const result = await api('auth/login', { method: 'POST', body: data });
    e.target.password.value = '';
    if (result.challenge) showMFA(result);
    else await enter();
  } catch (err) {
    $('login-error').textContent = err.message;
  }
}

async function submitRegister(e) {
  e.preventDefault();
  const form = e.target;
  const data = {
    email: form.email.value,
    password: form.password.value,
    bindMfa: form.bindMfa.checked,
  };
  if (data.password !== form.confirmPassword.value) {
    $('login-error').textContent = '两次输入的密码不一致';
    return;
  }
  try {
    const result = await api('auth/register', { method: 'POST', body: data });
    form.password.value = '';
    form.confirmPassword.value = '';
    if (result.challenge) showMFA(result);
    else if (result.requiresMFA) {
      showLogin();
      $('login-error').textContent = '管理员已创建，请登录并完成验证器绑定';
    } else await enter();
  } catch (err) {
    $('login-error').textContent = err.message;
  }
}

$('login-form').addEventListener('submit', submitLogin);
$('register-form').addEventListener('submit', submitRegister);
$('mfa-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  try {
    await api('auth/verify-mfa', {
      method: 'POST',
      body: { challenge, code: e.target.code.value },
    });
    $('enroll').replaceChildren();
    e.target.code.value = '';
    await enter();
  } catch (err) {
    $('login-error').textContent = err.message;
  }
});

$('logout').addEventListener('click', async () => {
  try {
    await api('auth/logout', { method: 'POST', body: {} });
    setSidebarOpen(false);
    showLogin();
  } catch (e) {
    notice(e);
  }
});

$('refresh').addEventListener('click', () => load(page));

$('nav').addEventListener('click', (e) => {
  const btn = e.target.closest('[data-page]');
  if (!btn) return;
  setSidebarOpen(false);
  load(btn.dataset.page);
});

document.addEventListener('click', async (e) => {
  const copyBtn = e.target.closest('[data-copy]');
  if (!copyBtn) return;
  try {
    await navigator.clipboard.writeText(copyBtn.dataset.copy);
    const prev = copyBtn.textContent;
    copyBtn.textContent = '已复制';
    setTimeout(() => {
      copyBtn.textContent = prev;
    }, 1500);
  } catch (_) {}
});

/* --------------------------------------------------------------------------
   UI Building Blocks
   -------------------------------------------------------------------------- */

function pageHeader(name, desc, extra = '') {
  return `<div class="page-header">
    <div class="page-header-copy">
      <div class="eyebrow">NoraMusic Control Panel</div>
      <h1>${esc(name)}</h1>
      <p>${esc(desc)}</p>
    </div>
    ${extra ? `<div class="page-header-actions">${extra}</div>` : ''}
  </div>`;
}

function skeletonHTML(kind) {
  if (kind === 'dashboard') {
    return `<div class="skeleton-stack">
      <div class="skeleton skeleton-title"></div>
      <div class="skeleton-grid">
        <div class="skeleton skeleton-card"></div>
        <div class="skeleton skeleton-card"></div>
        <div class="skeleton skeleton-card"></div>
        <div class="skeleton skeleton-card"></div>
        <div class="skeleton skeleton-card"></div>
        <div class="skeleton skeleton-card"></div>
      </div>
      <div class="skeleton skeleton-panel"></div>
    </div>`;
  }
  return `<div class="skeleton-stack">
    <div class="skeleton skeleton-title"></div>
    <div class="skeleton skeleton-panel"></div>
  </div>`;
}

function emptyState(titleText, descText, extra = '') {
  return `<div class="empty-state">
    <div class="empty-icon">${icons.inbox}</div>
    <strong>${esc(titleText)}</strong>
    <p>${esc(descText)}</p>
    ${extra}
  </div>`;
}

function listSearchBox() {
  const value = listSearch[page] || '';
  return `<div class="list-toolbar" role="search">
    <label class="list-search">
      <span class="sr-only">搜索${esc(names[page])}</span>
      ${icons.search}
      <input id="list-search" type="search" value="${esc(value)}" placeholder="搜索${esc(searchLabels[page] || '当前列表')}…" autocomplete="off">
      <button type="button" id="clear-list-search" class="list-search-clear" aria-label="清空搜索" ${value ? '' : 'hidden'}>×</button>
    </label>
    <span id="list-search-count" class="list-search-count" aria-live="polite"></span>
  </div>`;
}

function renderStatusPill(value) {
  const key = String(value || '').toLowerCase();
  const meta = statusMeta[key];
  if (meta) {
    return `<span class="pill ${meta.cls}"><span class="pill-dot"></span>${esc(meta.label)}</span>`;
  }
  return `<span class="pill">${esc(value)}</span>`;
}

function renderUserIdentity(user) {
  const nickname = user.nickname?.trim();
  const name = nickname || user.email;
  const initial = Array.from(name || '?')[0];
  let avatarSrc = '';
  if (user.avatar_kind === 'custom') {
    avatarSrc = `v1/users/${encodeURIComponent(user.id)}/avatar`;
  } else if (user.avatar_kind === 'preset' && /^[a-z0-9_-]{1,64}$/.test(user.avatar_preset)) {
    avatarSrc = `avatar-presets/${user.avatar_preset}.png`;
  }
  return `<div class="user-profile">
    <span class="user-avatar" aria-hidden="true">
      ${esc(initial)}
      ${avatarSrc ? `<img src="${esc(avatarSrc)}" alt="" width="40" height="40" loading="lazy" decoding="async">` : ''}
    </span>
    <div class="user-profile-text">
      <span class="cell-strong" dir="auto">${esc(name)}</span>
      ${nickname ? `<span class="user-email" dir="ltr">${esc(user.email)}</span>` : ''}
    </div>
  </div>`;
}

function tableCell(key, value, row) {
  if (key === 'oss_status') {
    const state = ossStatusLabels[value] ? value : 'none';
    const detail = row?.oss_error ? ` title="${esc(row.oss_error)}"` : '';
    return `<span class="pill ${state}"${detail}><span class="pill-dot"></span>${ossStatusLabels[value] || '未同步'}</span>`;
  }
  if (key === 'status') {
    return renderStatusPill(value);
  }
  if (key === 'release_source') {
    return `<span class="cell-time">${value === 'bundle' ? '当前镜像' : '数据库'}</span>`;
  }
  if (key === 'admin_role') {
    if (!value) return '<span class="cell-time">普通用户</span>';
    const cls = value === 'owner' ? 'role-owner' : value === 'admin' ? 'role-admin' : 'info';
    return `<span class="pill ${cls}">${esc(value)}</span>`;
  }
  if (key === 'size_bytes') {
    return `<span class="cell-mono" title="${esc(value)} 字节">${formatBytes(value)}</span>`;
  }
  if (key === 'email') {
    return renderUserIdentity(row);
  }
  if (key === 'name') {
    return `<span class="cell-strong">${esc(value)}</span>`;
  }
  if (['package_id', 'published_version', 'latest_version', 'version', 'abi', 'format', 'id', 'action'].includes(key)) {
    return value ? `<span class="chip-mono">${esc(value)}</span>` : '<span class="cell-time">—</span>';
  }
  if (key === 'last_active_at') {
    const date = new Date(value || 0);
    return date.getTime() > 0
      ? `<time class="cell-time" datetime="${date.toISOString()}">${formatTime(value)}</time>`
      : '<span class="cell-time">暂无记录</span>';
  }
  if (key.endsWith('_at')) {
    return `<span class="cell-time">${formatTime(value)}</span>`;
  }
  return esc(value);
}

function renderTable(items, columns, action, paginationData = null) {
  const users = page === 'users';
  if (!items.length && !(users && listSearch.users?.trim())) {
    return emptyState('这里还没有数据', '当前实例产生的数据会自动显示在这里。');
  }
  const paginationHtml = paginationData
    ? `<div class="pagination-bar">
        <span class="note">每页最多展示 200 条记录</span>
        <div class="pagination-actions">
          <button type="button" class="btn btn-secondary btn-sm" data-cursor="${Math.max(0, (paginationData.cursor || 0) - 200)}" ${(paginationData.cursor || 0) === 0 ? 'disabled' : ''}>上一页</button>
          <button type="button" class="btn btn-secondary btn-sm" data-cursor="${esc(paginationData.nextCursor)}" ${!paginationData.nextCursor ? 'disabled' : ''}>下一页</button>
        </div>
      </div>`
    : '';

  return `<div class="table-card${users ? ' users-table' : ''}">
    ${listSearchBox()}
    <div class="table-scroll" data-search-table>
      <table role="table">
        <thead role="rowgroup">
          <tr role="row">
            ${columns.map(([, n]) => `<th scope="col">${esc(n)}</th>`).join('')}
            ${action ? '<th scope="col">操作</th>' : ''}
          </tr>
        </thead>
        <tbody role="rowgroup">
          ${items
            .map((x) => {
              const searchText = columns
                .map(([k]) => (k === 'oss_status' ? ossStatusLabels[x[k]] || '未同步' : x[k]))
                .concat(users ? x.nickname : [])
                .join(' ');
              const act = action ? action(x) : '';
              return `<tr role="row" data-search-text="${esc(searchText)}">
                ${columns.map(([k, label]) => {
                  const fieldLabel = users && k !== 'email'
                    ? `<span class="user-field-label" aria-hidden="true">${esc(label)}</span>` : '';
                  return `<td role="cell">${fieldLabel}${tableCell(k, x[k], x)}</td>`;
                }).join('')}
                ${action ? `<td role="cell" class="cell-actions"><div class="row-actions">${act}</div></td>` : ''}
              </tr>`;
            })
            .join('')}
        </tbody>
      </table>
    </div>
    <div class="empty-state" data-search-empty hidden>
      <div class="empty-icon">${icons.search}</div>
      <strong>没有找到匹配内容</strong>
      <p>尝试更换关键词，或按 Esc 键清空当前筛选条件。</p>
    </div>
    ${paginationHtml}
  </div>`;
}

function applyListSearch(value) {
  const tableWrap = document.querySelector('[data-search-table]');
  const empty = document.querySelector('[data-search-empty]');
  const count = $('list-search-count');
  if (!tableWrap || !empty || !count) return;
  const query = String(value || '').trim().toLocaleLowerCase();
  const rows = [...tableWrap.querySelectorAll('tbody tr')];
  let visible = 0;
  for (const row of rows) {
    const matches = !query || row.dataset.searchText.toLocaleLowerCase().includes(query);
    row.hidden = !matches;
    if (matches) visible++;
  }
  tableWrap.hidden = visible === 0;
  empty.hidden = visible !== 0;
  count.textContent = query ? `匹配 ${visible} / ${rows.length}` : `共 ${rows.length} 条`;
}

/* --------------------------------------------------------------------------
   Page Renderers
   -------------------------------------------------------------------------- */

function renderDashboard(data) {
  const allowed = new Set(allowedPages());
  const kpis = [
    { key: 'users', label: '注册用户', icon: icons.users, tone: 'tone-blue', target: 'users' },
    { key: 'activeSessions', label: '有效设备会话', icon: icons.sessions, tone: 'tone-cyan', target: 'users' },
    { key: 'themes', label: '上传主题', icon: icons.themes, tone: 'tone-violet', target: 'themes' },
    { key: 'publishedThemes', label: '已发布主题', icon: icons.published, tone: 'tone-green', target: 'themes' },
    { key: 'activeRooms', label: '活跃一起听房间', icon: icons.rooms, tone: 'tone-amber', target: 'rooms' },
    { key: 'backups', label: '云端备份数', icon: icons.data, tone: 'tone-blue', target: 'data' },
  ];

  const themeAccessLabel = data.policy.themeAccess === 'login' ? '登录后可用' : '匿名可用';
  const offlineLabel = data.policy.offlinePolicy === 'allow' ? '允许离线使用' : '5 分钟授权';

  return (
    pageHeader('服务器运行概览', '实时掌握当前私有实例的用户活跃度、主题分发与云端备份状态。') +
    `<div class="instance-strip">
      <div class="instance-item">
        <span class="pulse-dot" aria-hidden="true"></span>
        <span class="instance-label">实例 ID</span>
        <span class="chip-mono">${esc(data.instanceId)}</span>
      </div>
      <span class="instance-divider" aria-hidden="true"></span>
      <div class="instance-item">
        <span class="instance-label">主题访问</span>
        <span class="pill info">${themeAccessLabel}</span>
      </div>
      <span class="instance-divider" aria-hidden="true"></span>
      <div class="instance-item">
        <span class="instance-label">离线策略</span>
        <span class="pill ok">${offlineLabel}</span>
      </div>
    </div>` +
    `<div class="kpi-grid">
      ${kpis
        .map((item) => {
          const clickable = allowed.has(item.target);
          return `<div class="kpi-card ${clickable ? 'kpi-card-clickable' : ''}" ${clickable ? `data-go="${item.target}" role="button" tabindex="0"` : ''}>
            <div class="kpi-top">
              <span class="kpi-icon ${item.tone}">${item.icon}</span>
              ${clickable ? `<span class="kpi-arrow">${icons.arrow}</span>` : ''}
            </div>
            <div>
              <div class="kpi-value">${esc(data[item.key])}</div>
              <div class="kpi-label">${esc(item.label)}</div>
            </div>
          </div>`;
        })
        .join('')}
    </div>` +
    `<div class="bento-row">
      <div class="panel">
        <div class="panel-header">
          <div>
            <h2>内容分发工作台</h2>
            <p>安装包与服务端不预装任何主题或字体资源</p>
          </div>
        </div>
        <p class="panel-desc">上传经过校验的 <code>.noratheme</code> 主题包或 <code>.ttf/.otf</code> 字体文件，在草稿状态完成检查后即可一键发布到所有已连接的客户端。</p>
        <div class="quick-actions">
          ${allowed.has('themes') ? `<button type="button" class="btn btn-primary" data-go="themes">${icons.themes}<span>管理主题库</span></button>` : ''}
          ${allowed.has('fonts') ? `<button type="button" class="btn btn-secondary" data-go="fonts">${icons.fonts}<span>管理字体库</span></button>` : ''}
          ${allowed.has('updates') ? `<button type="button" class="btn btn-secondary" data-go="updates">${icons.updates}<span>查看应用更新</span></button>` : ''}
        </div>
      </div>
      <div class="panel">
        <div class="panel-header">
          <div>
            <h2>安全与实例维护</h2>
            <p>策略变更与运行状态一目了然</p>
          </div>
        </div>
        <p class="panel-desc">在安全与配置中调整访问策略、双因素认证与对象存储加速，或通过运行诊断查看进程与数据库状态。</p>
        <div class="quick-actions">
          ${allowed.has('settings') ? `<button type="button" class="btn btn-secondary" data-go="settings">${icons.settings}<span>安全与配置</span></button>` : ''}
          ${allowed.has('diagnostics') ? `<button type="button" class="btn btn-secondary" data-go="diagnostics">${icons.diagnostics}<span>运行诊断</span></button>` : ''}
        </div>
      </div>
    </div>`
  );
}

function renderSettings(data) {
  const p = data.policy;
  const o = data.objectStorage || {};
  const syncTask = o.syncTask;
  const deployEntries = Object.entries(data.deployment || {});

  const deployCards = deployEntries
    .map(([k, v]) => {
      const val = Array.isArray(v) ? (v.length ? v.join(', ') : '未配置') : typeof v === 'boolean' ? (v ? '是' : '否') : v || '—';
      return `<div class="kv-card">
        <span class="kv-label">${esc(deployKeyLabels[k] || k)}</span>
        <span class="kv-value mono">${esc(val)}</span>
      </div>`;
    })
    .join('');

  const taskBadges = syncTask
    ? `<span class="pill ${syncStatusLabels[syncTask.status] ? syncTask.status : ''}">最近任务：${esc(syncStatusLabels[syncTask.status] || syncTask.status)}</span>
       <span class="pill">上传 ${syncTask.uploaded || 0}</span>
       <span class="pill">跳过 ${syncTask.skipped || 0}</span>
       <span class="pill ${syncTask.failed ? 'error' : ''}">失败 ${syncTask.failed || 0}</span>`
    : '';

  return (
    pageHeader('安全与配置', '部署级网络参数与业务访问策略隔离管理，避免在网页端误操作导致管理入口锁定。') +
    `<div class="panel">
      <div class="panel-header">
        <div>
          <h2>部署环境配置</h2>
          <p>由服务端环境变量决定，修改后需重启实例生效</p>
        </div>
        <span class="pill info">只读</span>
      </div>
      <div class="kv-grid">${deployCards}</div>
      <details class="raw-json">
        <summary>查看原始 JSON 配置</summary>
        <pre>${esc(JSON.stringify(data.deployment, null, 2))}</pre>
      </details>
    </div>` +
    `<form id="policy-form" class="panel">
      <div class="panel-header">
        <div>
          <h2>业务与访问策略</h2>
          <p>控制主题访问权限、离线授权时长以及新用户注册策略</p>
        </div>
        <span class="pill">版本 #${esc(p.revision)}</span>
      </div>
      <div class="form-grid">
        <label>主题访问权限
          <select name="themeAccess">
            <option value="login">登录后可用</option>
            <option value="anonymous">匿名可用</option>
          </select>
        </label>
        <label>已下载主题离线策略
          <select name="offlinePolicy">
            <option value="allow">允许离线使用</option>
            <option value="strict">每 5 分钟验证授权</option>
          </select>
        </label>
        <label>最大主题包体积（MB）
          <input name="maxThemeMiB" type="number" min="1" max="128" value="${esc(p.maxThemeMiB)}">
        </label>
        <label>用户注册策略
          <select name="registration">
            <option value="closed">关闭公开注册</option>
            <option value="invite">仅邀请码注册</option>
          </select>
        </label>
      </div>
      <label class="switch-row">
        <input name="themesEnabled" type="checkbox" ${p.themesEnabled ? 'checked' : ''}>
        <span class="switch-track" aria-hidden="true"></span>
        <span class="switch-label">
          <strong>启用主题分发服务</strong>
          <small>关闭后客户端将无法拉取主题目录或下载主题包</small>
        </span>
      </label>
      <label class="switch-row">
        <input name="requireMfa" type="checkbox" ${p.requireMfa ? 'checked' : ''} ${data.deployment.mode !== 'lan' ? 'disabled' : ''}>
        <span class="switch-track" aria-hidden="true"></span>
        <span class="switch-label">
          <strong>管理登录强制双因素认证</strong>
          <small>${data.deployment.mode !== 'lan' ? '公网部署模式下始终强制开启' : '要求所有管理员登录时校验 TOTP 动态码'}</small>
        </span>
      </label>
      <div class="form-grid">
        <label>确认当前管理员密码
          <input name="password" type="password" minlength="12" maxlength="256" autocomplete="current-password" placeholder="输入密码以确认保存" required>
        </label>
      </div>
      <div class="form-footer">
        <button type="submit" class="btn btn-primary" ${session.role !== 'owner' ? 'disabled' : ''}>保存业务策略</button>
        <span class="note">保存时会校验配置版本，防止覆盖其他管理员的并发修改。</span>
      </div>
    </form>` +
    `<div class="panel">
      <div class="panel-header">
        <div>
          <h2>双因素认证（TOTP）</h2>
          <p>为当前管理员账号绑定或重置身份验证器</p>
        </div>
      </div>
      <button id="setup-mfa" type="button" class="btn btn-secondary">为当前管理员绑定验证器</button>
      <div id="setup-result" class="mfa-enroll"></div>
    </div>` +
    `<div class="panel">
      <div class="panel-header">
        <div>
          <h2>对象存储加速（OSS）</h2>
          <p>APK、主题和字体会先落盘本地，再异步同步至对象存储提供 CDN 加速</p>
        </div>
        <span class="pill ${o.enabled ? 'ok' : ''}">${o.enabled ? '已启用' : '未启用'}</span>
      </div>
      <div class="oss-meta-row">
        <span class="pill ${ossStatusLabels[o.lastSyncStatus] ? o.lastSyncStatus : ''}">同步状态：${esc(ossStatusLabels[o.lastSyncStatus] || o.lastSyncStatus || 'idle')}</span>
        ${taskBadges}
      </div>
      <form id="oss-form">
        <div class="form-grid">
          <label>对象存储供应商
            <select name="provider">
              <option value="none">不启用</option>
              <option value="aliyun">阿里云 OSS</option>
            </select>
          </label>
          <label data-providers="aliyun"><span data-field-label>Endpoint</span><input name="endpoint" value="${esc(o.endpoint || '')}" autocomplete="url"></label>
          <label data-providers="aliyun"><span data-field-label>Region</span><input name="region" value="${esc(o.region || '')}"></label>
          <label data-providers="aliyun"><span data-field-label>Bucket</span><input name="bucket" value="${esc(o.bucket || '')}"></label>
          <label data-providers=""><span data-field-label>AppID</span><input name="appId" value="${esc(o.appId || '')}"></label>
          <label data-providers="aliyun"><span data-field-label>AccessKey</span><input name="accessKey" placeholder="${o.accessKeyConfigured ? '已配置，留空保持不变' : ''}" autocomplete="off"></label>
          <label data-providers="aliyun"><span data-field-label>SecretKey</span><input name="secretKey" type="password" placeholder="${o.secretKeyConfigured ? '已配置，留空保持不变' : ''}" autocomplete="new-password"></label>
          <label data-providers="aliyun"><span data-field-label>公开域名 / CDN</span><input name="publicBase" value="${esc(o.publicBase || '')}" placeholder="可选，必须是 HTTPS"></label>
          <label data-providers="aliyun"><span data-field-label>对象前缀</span><input name="prefix" value="${esc(o.prefix || '')}" placeholder="可选"></label>
          <label>确认当前管理员密码<input name="password" type="password" minlength="12" required autocomplete="current-password" placeholder="保存配置时必填"></label>
        </div>
        <div class="form-footer">
          <button type="button" id="oss-test" class="btn btn-secondary">测试连接</button>
          <button type="submit" class="btn btn-primary" ${session.role !== 'owner' ? 'disabled' : ''}>保存并同步</button>
          <button type="button" id="oss-sync" class="btn btn-secondary">重新同步</button>
        </div>
        <p id="oss-test-result" class="oss-test-result" role="status" aria-live="polite"></p>
        <p class="note">${esc(o.lastSyncError || 'AccessKey 与 SecretKey 不会回显，留空将沿用已保存凭证；保存前会自动执行临时对象读写测试。')}</p>
      </form>
    </div>`
  );
}

function bindSettingsHandlers(data) {
  const p = data.policy;
  const of = $('oss-form');
  const testButton = $('oss-test');
  const testResult = $('oss-test-result');

  const updateObjectStorageFields = () => {
    const provider = of.elements.provider.value;
    of.querySelectorAll('[data-providers]').forEach((field) => {
      const visible = field.dataset.providers.split(',').includes(provider);
      field.hidden = !visible;
      const input = field.querySelector('input,select');
      if (input) input.disabled = !visible;
    });
    const labels = {
      endpoint: provider === 'aliyun' ? 'Endpoint（阿里云 OSS）' : provider === 'tencent' ? 'Endpoint（腾讯云 COS，可选）' : provider === 'qiniu' ? '上传 Endpoint（七牛云，可选）' : 'Endpoint',
      region: provider === 'aliyun' ? 'Region（可选）' : provider === 'tencent' ? 'Region（必填）' : provider === 'qiniu' ? 'Region（必填）' : 'Region',
      bucket: 'Bucket（必填）',
      appId: 'AppID（腾讯云 COS，必填）',
      accessKey: provider === 'aliyun' ? 'AccessKey ID（阿里云）' : provider === 'tencent' ? 'SecretId（腾讯云）' : 'AccessKey',
      secretKey: provider === 'aliyun' ? 'AccessKey Secret（阿里云）' : provider === 'tencent' ? 'SecretKey（腾讯云）' : 'SecretKey',
    };
    of.querySelectorAll('[data-field-label]').forEach((label) => {
      const input = label.parentElement.querySelector('input');
      if (input && labels[input.name]) label.textContent = labels[input.name];
    });
  };

  const showTestResult = (message, kind) => {
    testResult.textContent = message;
    testResult.className = `oss-test-result ${kind || ''}`.trim();
  };

  of.addEventListener(
    'invalid',
    (e) => {
      if (e.target.name === 'password') {
        showTestResult('请输入当前管理员密码后保存配置。', 'error');
        notice('保存并同步需要输入当前管理员密码');
      }
    },
    true
  );

  of.provider.value = data.objectStorage?.provider || 'none';
  updateObjectStorageFields();
  of.provider.onchange = updateObjectStorageFields;

  of.onsubmit = async (e) => {
    e.preventDefault();
    try {
      const x = Object.fromEntries(new FormData(of));
      const saved = await api('object-storage', {
        method: 'PUT',
        body: {
          config: {
            revision: data.objectStorage?.revision || 0,
            provider: x.provider,
            endpoint: x.endpoint,
            region: x.region,
            bucket: x.bucket,
            appId: x.appId,
            accessKey: x.accessKey,
            secretKey: x.secretKey,
            publicBase: x.publicBase,
            prefix: x.prefix,
          },
          password: x.password,
        },
      });
      await load(page);
      if (saved.syncTask) {
        const done = await watchObjectSyncTask(saved.syncTask, '对象存储');
        await load(page);
        showNotice(syncSummary(done), 'success');
      } else {
        showNotice('对象存储配置已保存。', 'success');
      }
    } catch (err) {
      notice(err);
    }
  };

  testButton.onclick = async () => {
    testButton.disabled = true;
    testButton.textContent = '测试中…';
    showTestResult('正在测试对象存储连接…', 'pending');
    try {
      const x = Object.fromEntries(new FormData(of));
      await api('object-storage/test', {
        method: 'POST',
        body: {
          provider: x.provider,
          endpoint: x.endpoint,
          region: x.region,
          bucket: x.bucket,
          appId: x.appId,
          accessKey: x.accessKey,
          secretKey: x.secretKey,
          publicBase: x.publicBase,
          prefix: x.prefix,
        },
      });
      showTestResult('连接测试成功，临时对象已完成读写验证。', 'success');
      showNotice('对象存储连接测试成功', 'success');
    } catch (err) {
      showTestResult(`连接测试失败：${err.message}`, 'error');
      notice(err);
    } finally {
      testButton.disabled = false;
      testButton.textContent = '测试连接';
    }
  };

  $('oss-sync').onclick = async () => {
    const button = $('oss-sync');
    button.disabled = true;
    button.textContent = '提交中…';
    try {
      const task = await api('object-storage/sync', { method: 'POST', body: {} });
      showNotice('对象存储同步任务已提交，正在等待结果…', 'pending');
      const done = await watchObjectSyncTask(task, '对象存储');
      await load(page);
      showNotice(syncSummary(done), 'success');
    } catch (err) {
      notice(err);
    } finally {
      const current = $('oss-sync');
      if (current) {
        current.disabled = false;
        current.textContent = '重新同步';
      }
    }
  };

  const f = $('policy-form');
  for (const k of ['themeAccess', 'offlinePolicy', 'registration']) {
    f.elements[k].value = p[k];
  }
  f.onsubmit = async (e) => {
    e.preventDefault();
    try {
      await api('settings', {
        method: 'PUT',
        body: {
          policy: {
            revision: p.revision,
            themeAccess: f.themeAccess.value,
            offlinePolicy: f.offlinePolicy.value,
            maxThemeMiB: Number(f.maxThemeMiB.value),
            registration: f.registration.value,
            themesEnabled: f.themesEnabled.checked,
            requireMfa: f.requireMfa.checked,
          },
          password: f.password.value,
        },
      });
      await load(page);
      showNotice('业务与访问策略已保存。', 'success');
    } catch (err) {
      notice(err);
    }
  };
}

/* --------------------------------------------------------------------------
   Main Route Loader
   -------------------------------------------------------------------------- */

async function load(key) {
  const searchWasFocused = document.activeElement?.id === 'list-search';
  const searchCaret = searchWasFocused ? document.activeElement.selectionStart : null;

  page = key;
  $('breadcrumb').textContent = names[key] || key;
  hideNotice();
  document.querySelectorAll('[data-page]').forEach((x) => x.classList.toggle('active', x.dataset.page === key));

  const refreshBtn = $('refresh');
  refreshBtn.classList.add('is-spinning');
  if (!searchWasFocused) {
    $('content').innerHTML = skeletonHTML(key);
  }

  try {
    const params = new URLSearchParams();
    if (pageCursors[key]) params.set('cursor', pageCursors[key]);
    if (listSearch[key]?.trim()) params.set('q', listSearch[key].trim());
    const query = params.toString();

    let data = await api(key + (query ? '?' + query : ''));
    if (key === 'settings') {
      data = { ...data, objectStorage: await api('object-storage') };
    }
    if (key !== page) return;

    let html = '';

    if (key === 'dashboard') {
      html = renderDashboard(data);
    } else if (key === 'themes') {
      const uploadAction = canWrite()
        ? `<button type="button" id="pick-upload" class="btn btn-primary">${icons.upload}<span>上传主题包</span></button><input type="file" id="upload" accept=".noratheme,.zip" hidden>`
        : '';
      html =
        pageHeader('主题库', '一个主题对应一条记录，版本在主题内持续迭代；发布、下架与删除会即时同步给在线客户端。', uploadAction) +
        (data.items.length
          ? renderTable(
              data.items,
              [
                ['name', '主题名称'],
                ['package_id', '包标识'],
                ['published_version', '线上版本'],
                ['oss_status', 'OSS 同步'],
                ['latest_version', '最新版本'],
                ['version_count', '版本数'],
                ['updated_at', '最近更新'],
              ],
              canWrite()
                ? (x) => {
                    const latest =
                      x.latest_status === 'draft' && x.latest_version
                        ? `<button type="button" class="btn btn-soft btn-xs" data-action="publish" data-id="${esc(x.id)}" data-version="${esc(x.latest_version)}">发布 ${esc(x.latest_version)}</button>`
                        : x.published_version
                          ? `<button type="button" class="btn btn-secondary btn-xs" data-action="withdraw" data-id="${esc(x.id)}" data-version="${esc(x.published_version)}">下架 ${esc(x.published_version)}</button>`
                          : '';
                    return `${latest}<button type="button" class="btn btn-secondary btn-xs" data-action="oss-sync" data-id="${esc(x.id)}" data-version="${esc(x.latest_version || '')}">同步 OSS</button><button type="button" class="btn btn-danger btn-xs" data-action="delete" data-id="${esc(x.id)}">删除</button>`;
                  }
                : null,
              data
            )
          : emptyState(
              '让第一款主题来到这里',
              '上传包含 manifest.json 和 theme.json 的静态主题包（.noratheme / .zip），支持本地图片与字体资源。',
              canWrite() ? `<button type="button" id="pick-upload" class="btn btn-primary">${icons.upload}<span>上传首个主题包</span></button>` : ''
            ));
    } else if (key === 'fonts') {
      const uploadAction = canWrite()
        ? `<button type="button" id="pick-font-upload" class="btn btn-primary">${icons.upload}<span>上传字体</span></button><input type="file" id="font-upload" accept=".ttf,.otf" hidden>`
        : '';
      html =
        pageHeader('字体库', '上传 TTF 或 OTF 字体文件，客户端即可下载并在外观设置中启用自定义字体。', uploadAction) +
        (data.items.length
          ? renderTable(
              data.items,
              [
                ['name', '字体名称'],
                ['family', '字体族名'],
                ['format', '格式'],
                ['size_bytes', '文件大小'],
                ['oss_status', 'OSS 同步'],
                ['created_at', '上传时间'],
              ],
              canWrite()
                ? (x) =>
                    `<button type="button" class="btn btn-secondary btn-xs" data-action="oss-sync" data-id="${esc(x.id)}">同步 OSS</button><button type="button" class="btn btn-danger btn-xs" data-action="delete-font" data-id="${esc(x.id)}">删除</button>`
                : null,
              data
            )
          : emptyState(
              '还没有上传字体',
              '上传 TTF 或 OTF 字体文件后，客户端可在外观设置中浏览与切换。',
              canWrite() ? `<button type="button" id="pick-font-upload" class="btn btn-primary">${icons.upload}<span>上传首个字体</span></button>` : ''
            ));
    } else if (key === 'settings') {
      $('content').innerHTML = renderSettings(data);
      bindSettingsHandlers(data);
      $('last-updated').textContent = `更新于 ${new Date().toLocaleTimeString('zh-CN', { hour12: false })}`;
      return;
    } else if (key === 'users') {
      const createAction =
        session.role === 'owner'
          ? `<button type="button" id="create-user" class="btn btn-primary">${icons.plus}<span>创建用户</span></button>`
          : '';
      html =
        pageHeader('用户与会话', '管理当前实例注册账号，禁用账号或撤销会话将立即终止对应客户端连接。', createAction) +
        renderTable(
          data.items,
          [
            ['email', '用户'],
            ['last_active_at', '最近活跃'],
            ['status', '状态'],
            ['admin_role', '管理权限'],
            ['sessions', '活跃会话'],
            ['created_at', '创建时间'],
          ],
          (x) =>
            `<button type="button" class="btn btn-secondary btn-xs" data-action="revoke-sessions" data-id="${esc(x.id)}">撤销会话</button>${
              session.role === 'owner'
                ? `<button type="button" class="btn ${x.status === 'active' ? 'btn-danger' : 'btn-soft'} btn-xs" data-action="status" data-id="${esc(x.id)}" data-status="${x.status === 'active' ? 'disabled' : 'active'}">${x.status === 'active' ? '禁用' : '启用'}</button>`
                : ''
            }`,
          data
        );
    } else if (key === 'rooms') {
      html =
        pageHeader('一起听房间', '查看当前实例中的在线同步听歌房间与成员数量，必要时可强制关闭。') +
        renderTable(
          data.items,
          [
            ['name', '房间名称'],
            ['status', '状态'],
            ['members', '在线成员'],
            ['created_at', '创建时间'],
          ],
          (x) =>
            x.status === 'active'
              ? `<button type="button" class="btn btn-danger btn-xs" data-action="close" data-id="${esc(x.id)}">关闭房间</button>`
              : '',
          data
        );
    } else if (key === 'data') {
      html =
        pageHeader('云端备份', '仅展示备份元数据，管理控制台不解密也不读取用户个人备份内容。') +
        renderTable(
          data.items,
          [
            ['id', '备份标识'],
            ['type', '类型'],
            ['owner_id', '所有者 ID'],
            ['status', '状态'],
            ['size_bytes', '文件大小'],
          ],
          null,
          data
        );
    } else if (key === 'updates') {
      html =
        pageHeader('应用更新', 'OSS 状态来自最近一次校验。点击「同步 OSS」会核对远端 APK，文件缺失时才上传。') +
        (data.items.length
          ? renderTable(
              data.items,
              [
                ['version', '版本号'],
                ['abi', 'CPU 架构'],
                ['status', '状态'],
                ['oss_status', 'OSS 同步'],
                ['release_source', '来源'],
                ['size_bytes', '安装包大小'],
                ['published_at', '发布时间'],
              ],
              (x) =>
                `${
                  ['owner', 'admin'].includes(session.role) && x.status === 'published'
                    ? `<button type="button" class="btn btn-secondary btn-xs" data-action="oss-sync" data-id="${esc(x.id)}" data-version="${esc(x.version || '')}" data-abi="${esc(x.abi || '')}">同步 OSS</button>`
                    : ''
                }${
                  session.role === 'owner' && x.status === 'published' && x.manifest_id
                    ? `<button type="button" class="btn btn-danger btn-xs" data-action="withdraw" data-id="${esc(x.manifest_id)}">下架版本</button>`
                    : ''
                }`,
              data
            )
          : emptyState(
              '还没有已发布的应用更新',
              '请确认发布镜像中包含签名 APK 和对应的 manifest.json。'
            ));
    } else if (key === 'audit-events') {
      html =
        pageHeader('操作记录', '最近 200 条敏感管理操作审计日志，不包含密码、令牌或用户私密数据。') +
        renderTable(
          data.items,
          [
            ['action', '操作动作'],
            ['actor', '操作者'],
            ['target', '目标对象'],
            ['created_at', '发生时间'],
          ],
          null,
          data
        );
    } else {
      html =
        pageHeader('运行诊断', '实时采集自当前 Go 服务端进程与本地 SQLite 数据库的健康指标。') +
        `<div class="diag-grid">
          ${Object.entries(data)
            .map(([k, v]) => {
              const label = diagKeyLabels[k] || k;
              if (typeof v === 'object' && v !== null && !Array.isArray(v)) {
                const pills = Object.entries(v)
                  .map(([sk, sv]) => {
                    const text = typeof sv === 'boolean' ? (sv ? '是' : '否') : sv === '' || sv === null ? '—' : String(sv);
                    return `<span class="pill">${esc(sk)}: ${esc(text)}</span>`;
                  })
                  .join('');
                return `<div class="diag-card diag-card-wide">
                  <span class="diag-key">${esc(label)}</span>
                  <div class="diag-sublist">${pills}</div>
                </div>`;
              }
              return `<div class="diag-card">
                <span class="diag-key">${esc(label)}</span>
                <span class="diag-val">${esc(v)}</span>
              </div>`;
            })
            .join('')}
        </div>`;
    }

    $('content').innerHTML = html;
    applyListSearch(listSearch[page] || '');
    $('last-updated').textContent = `更新于 ${new Date().toLocaleTimeString('zh-CN', { hour12: false })}`;

    if (searchWasFocused) {
      const input = $('list-search');
      if (input) {
        input.focus();
        if (searchCaret !== null) input.setSelectionRange(searchCaret, searchCaret);
      }
    }
  } catch (e) {
    $('content').innerHTML = pageHeader(names[key] || key, '暂时无法读取服务器数据，请稍后重试。');
    notice(e);
  } finally {
    refreshBtn.classList.remove('is-spinning');
  }
}

/* --------------------------------------------------------------------------
   Delegated Content Interactions
   -------------------------------------------------------------------------- */

$('content').addEventListener('keydown', (e) => {
  if (e.target.id === 'list-search' && e.key === 'Escape') {
    e.target.value = '';
    listSearch[page] = '';
    pageCursors[page] = 0;
    const clear = $('clear-list-search');
    if (clear) clear.hidden = true;
    applyListSearch('');
    clearTimeout(searchTimers[page]);
    load(page);
    return;
  }
  const goEl = e.target.closest('[data-go]');
  if (goEl && (e.key === 'Enter' || e.key === ' ')) {
    e.preventDefault();
    load(goEl.dataset.go);
  }
});

$('content').addEventListener('error', (e) => {
  if (e.target.matches('.user-avatar img')) e.target.hidden = true;
}, true);

$('content').addEventListener('input', (e) => {
  if (e.target.id !== 'list-search') return;
  const searchPage = page;
  listSearch[searchPage] = e.target.value;
  pageCursors[searchPage] = 0;
  const clear = $('clear-list-search');
  if (clear) clear.hidden = !e.target.value;
  applyListSearch(e.target.value);
  clearTimeout(searchTimers[searchPage]);
  searchTimers[searchPage] = setTimeout(() => {
    if (page === searchPage) load(searchPage);
  }, 280);
});

$('content').addEventListener('click', async (e) => {
  const b = e.target.closest('button, [data-go]');
  if (!b) return;

  if (b.dataset.cursor !== undefined) {
    pageCursors[page] = Number(b.dataset.cursor);
    return load(page);
  }
  if (b.dataset.go) return load(b.dataset.go);
  if (b.id === 'pick-upload') return $('upload')?.click();
  if (b.id === 'pick-font-upload') return $('font-upload')?.click();

  try {
    if (b.id === 'clear-list-search') {
      const input = $('list-search');
      if (input) {
        input.value = '';
        listSearch[page] = '';
        pageCursors[page] = 0;
        applyListSearch('');
        input.focus();
        clearTimeout(searchTimers[page]);
        load(page);
      }
      return;
    }

    if (b.id === 'create-user') {
      const formVal = await askCreateUser();
      if (!formVal) return;
      await api('users', {
        method: 'POST',
        body: {
          email: formVal.email,
          password: formVal.password,
          currentPassword: formVal.currentPassword,
          adminRole: '',
        },
      });
      await load(page);
      showNotice(`用户 ${formVal.email} 创建成功。`, 'success');
      return;
    }

    if (b.id === 'setup-mfa') {
      const password = await askPassword('验证管理员身份', '请输入当前管理员密码以生成新的 TOTP 绑定密钥。');
      if (!password) return;
      const result = await api('auth/mfa/setup', { method: 'POST', body: { password } });
      $('setup-result').innerHTML = `
        <p>使用验证器 App 扫描二维码，或手动复制密钥完成绑定：</p>
        ${result.qrCode ? `<img class="mfa-qr" src="${result.qrCode}" alt="MFA 二维码">` : ''}
        <div class="secret-box">
          <span class="secret">${esc(result.secret)}</span>
          <button type="button" class="btn btn-secondary btn-xs" data-copy="${esc(result.secret)}">复制</button>
        </div>
        <p class="note"><code>${esc(result.otpauthUri)}</code></p>
        <form id="setup-code" class="setup-code-row">
          <input name="code" required pattern="[0-9]{6}" maxlength="6" inputmode="numeric" placeholder="输入 6 位验证码">
          <button type="submit" class="btn btn-primary">完成绑定</button>
        </form>`;
      $('setup-code').onsubmit = async (ev) => {
        ev.preventDefault();
        try {
          await api('auth/verify-mfa', {
            method: 'POST',
            body: { challenge: result.challenge, code: ev.target.code.value },
          });
          await enter();
          showNotice('双因素认证绑定成功。', 'success');
        } catch (err) {
          notice(err);
        }
      };
      return;
    }

    if (!b.dataset.action) return;

    if (b.dataset.action === 'oss-sync') {
      const syncPage = page;
      const scope = page === 'updates' ? 'APK' : page === 'themes' ? '主题' : '字体';
      const resourcePath = page === 'updates' ? 'updates' : page === 'themes' ? 'themes' : 'fonts';
      b.disabled = true;
      b.textContent = '提交中…';
      try {
        const task = await api(`${resourcePath}/${encodeURIComponent(b.dataset.id)}/oss-sync`, {
          method: 'POST',
          body: { version: b.dataset.version, abi: b.dataset.abi },
        });
        showNotice(`${scope}同步任务已提交，正在等待结果…`, 'pending');
        let done;
        try {
          done = await watchObjectSyncTask(task, scope);
        } finally {
          if (page === syncPage) await load(syncPage);
        }
        if (page === syncPage) showNotice(syncSummary(done, scope), 'success');
      } catch (err) {
        if (page === syncPage) notice(err);
        b.disabled = false;
        b.textContent = '同步 OSS';
      }
      return;
    }

    const { action, id, version, status } = b.dataset;
    const isDestructive = ['delete', 'delete-font', 'close', 'withdraw'].includes(action) || (action === 'status' && status === 'disabled');
    const confirmMsg =
      action === 'delete'
        ? '确定删除该主题及其全部历史版本？'
        : action === 'delete-font'
          ? '确定删除这个字体文件？'
          : `确定执行「${b.textContent.trim()}」操作？`;

    if (!(await askConfirm(confirmMsg, { danger: isDestructive }))) return;

    let body = {};
    let path = '';
    let method = 'POST';

    if (page === 'themes') {
      if (action === 'delete') {
        path = `themes/${id}`;
        method = 'DELETE';
      } else {
        body = { version };
        path = `themes/${id}/${action}`;
      }
    } else if (page === 'fonts' && action === 'delete-font') {
      path = `fonts/${id}`;
      method = 'DELETE';
    } else if (page === 'users') {
      path = `users/${id}/${action}`;
      if (action === 'status') {
        const password = await askPassword('确认管理员密码', '变更用户账号状态需要复核当前管理员密码。');
        if (!password) return;
        body = { status, password };
      }
    } else if (page === 'rooms') {
      path = `rooms/${id}/close`;
    } else if (page === 'updates') {
      path = `updates/${id}/withdraw`;
      const password = await askPassword('确认管理员密码', '下架已发布的更新版本需要复核当前管理员密码。');
      if (!password) return;
      body = { password };
    }

    await api(path, { method, body });
    await load(page);
    showNotice('操作已完成。', 'success');
  } catch (err) {
    notice(err);
  }
});

$('content').addEventListener('change', async (e) => {
  if (e.target.id === 'upload' && e.target.files[0]) {
    const file = e.target.files[0];
    e.target.value = '';
    const form = new FormData();
    form.append('file', file);
    showNotice(`正在上传主题包 ${file.name}…`, 'pending');
    try {
      await api('themes/uploads', { method: 'POST', body: form });
      await load('themes');
      showNotice('主题包上传成功，新版本已保存为草稿。', 'success');
    } catch (err) {
      notice(err);
    }
    return;
  }

  if (e.target.id === 'font-upload' && e.target.files[0]) {
    const file = e.target.files[0];
    e.target.value = '';
    const defaultName = file.name.replace(/\.[^.]+$/, '');
    const meta = await askFontMeta(defaultName);
    if (!meta) return;
    const form = new FormData();
    form.append('file', file);
    form.append('name', meta.name);
    form.append('family', meta.family);
    showNotice(`正在上传字体 ${meta.name}…`, 'pending');
    try {
      await api('fonts/uploads', { method: 'POST', body: form });
      await load('fonts');
      showNotice('字体上传成功。', 'success');
    } catch (err) {
      notice(err);
    }
  }
});

/* --------------------------------------------------------------------------
   Native <dialog> Modals
   -------------------------------------------------------------------------- */

function askPassword(titleText, descText = '此敏感操作需要复核当前管理员密码。') {
  return new Promise((resolve) => {
    const dialog = document.createElement('dialog');
    dialog.className = 'modal';
    dialog.innerHTML = `<form>
      <div class="modal-body">
        <h2></h2>
        <p class="modal-desc"></p>
        <label>管理员密码
          <input name="password" type="password" required minlength="12" maxlength="256" autocomplete="current-password" placeholder="至少 12 位密码">
        </label>
      </div>
      <div class="modal-actions">
        <button type="button" class="btn btn-secondary">取消</button>
        <button type="submit" class="btn btn-primary">确认</button>
      </div>
    </form>`;
    dialog.querySelector('h2').textContent = titleText;
    dialog.querySelector('.modal-desc').textContent = descText;
    document.body.append(dialog);

    let value = null;
    dialog.querySelector('form').onsubmit = (e) => {
      e.preventDefault();
      value = e.target.password.value;
      dialog.close();
    };
    dialog.querySelector('button[type=button]').onclick = () => dialog.close();
    dialog.onclose = () => {
      dialog.remove();
      resolve(value);
    };
    dialog.showModal();
    dialog.querySelector('input').focus();
  });
}

function askConfirm(message, { danger = false } = {}) {
  return new Promise((resolve) => {
    const dialog = document.createElement('dialog');
    dialog.className = 'modal';
    dialog.innerHTML = `
      <div class="modal-body">
        <h2></h2>
        <p class="modal-desc">操作会立即生效，并自动写入服务端操作审计记录。</p>
      </div>
      <div class="modal-actions">
        <button type="button" class="btn btn-secondary cancel-btn">取消</button>
        <button type="button" class="btn ${danger ? 'btn-danger-solid' : 'btn-primary'} confirm-btn">确认执行</button>
      </div>`;
    dialog.querySelector('h2').textContent = message;
    document.body.append(dialog);

    let accepted = false;
    dialog.querySelector('.confirm-btn').onclick = () => {
      accepted = true;
      dialog.close();
    };
    dialog.querySelector('.cancel-btn').onclick = () => dialog.close();
    dialog.onclose = () => {
      dialog.remove();
      resolve(accepted);
    };
    dialog.showModal();
  });
}

function askCreateUser() {
  return new Promise((resolve) => {
    const dialog = document.createElement('dialog');
    dialog.className = 'modal';
    dialog.innerHTML = `<form>
      <div class="modal-body">
        <h2>创建新用户</h2>
        <p class="modal-desc">新账号将作为普通客户端用户创建，需要复核当前管理员密码。</p>
        <label>新用户邮箱<input name="email" type="email" required placeholder="user@example.com" autocomplete="off"></label>
        <label>新用户密码（至少 12 位）<input name="password" type="password" required minlength="12" maxlength="256" autocomplete="new-password"></label>
        <label>当前管理员密码<input name="currentPassword" type="password" required minlength="12" maxlength="256" autocomplete="current-password"></label>
      </div>
      <div class="modal-actions">
        <button type="button" class="btn btn-secondary">取消</button>
        <button type="submit" class="btn btn-primary">创建用户</button>
      </div>
    </form>`;
    document.body.append(dialog);

    let result = null;
    dialog.querySelector('form').onsubmit = (e) => {
      e.preventDefault();
      result = {
        email: e.target.email.value.trim(),
        password: e.target.password.value,
        currentPassword: e.target.currentPassword.value,
      };
      dialog.close();
    };
    dialog.querySelector('button[type=button]').onclick = () => dialog.close();
    dialog.onclose = () => {
      dialog.remove();
      resolve(result);
    };
    dialog.showModal();
    dialog.querySelector('input[name="email"]').focus();
  });
}

function askFontMeta(defaultName) {
  return new Promise((resolve) => {
    const dialog = document.createElement('dialog');
    dialog.className = 'modal';
    dialog.innerHTML = `<form>
      <div class="modal-body">
        <h2>填写字体信息</h2>
        <p class="modal-desc">设置该字体在客户端外观列表中的显示名称和注册字体族名。</p>
        <label>字体显示名称<input name="name" type="text" required></label>
        <label>字体族名（用于应用注册）<input name="family" type="text" required></label>
      </div>
      <div class="modal-actions">
        <button type="button" class="btn btn-secondary">取消</button>
        <button type="submit" class="btn btn-primary">开始上传</button>
      </div>
    </form>`;
    dialog.querySelector('input[name="name"]').value = defaultName;
    dialog.querySelector('input[name="family"]').value = defaultName;
    document.body.append(dialog);

    let result = null;
    dialog.querySelector('form').onsubmit = (e) => {
      e.preventDefault();
      result = {
        name: e.target.name.value.trim(),
        family: e.target.family.value.trim(),
      };
      dialog.close();
    };
    dialog.querySelector('button[type=button]').onclick = () => dialog.close();
    dialog.onclose = () => {
      dialog.remove();
      resolve(result);
    };
    dialog.showModal();
    dialog.querySelector('input[name="name"]').focus();
  });
}

/* --------------------------------------------------------------------------
   Bootstrap
   -------------------------------------------------------------------------- */

async function init() {
  try {
    const state = await api('auth/bootstrap');
    if (state.setupRequired) showRegister();
    else {
      try {
        await enter();
      } catch (_) {
        showLogin();
      }
    }
  } catch (_) {
    showLogin();
  }
}

init();
