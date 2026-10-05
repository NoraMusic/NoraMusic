# NoraMusic 开发规则

仓库级规则，适用于开发、测试、审核和文档任务。

## 工程边界

- 客户端使用 Flutter、Riverpod、go_router、Drift、Dio、just_audio、audio_service。
- Go 后端负责账号、云歌单、云同步、分享、备份、一起听、远程更新和服务端诊断。
- 音乐目录、平台搜索、歌词、封面、音频解析及播放资源由客户端负责。
- UI 不得直接访问数据库、网络、播放器或 Android 原生 API，必须通过业务层或服务层。
- 未经明确要求，不修改无关代码，不覆盖用户已有改动。

## 文档

- 项目文档统一放在 `docs/`。
- Claude Code 文档放在 `docs/claude/`。
- 根目录仅保留 `README.md`、`AGENTS.md`、`CLAUDE.md`；用户明确指定路径时除外。

## Git 与提交安全

- 禁止使用可能覆盖用户改动的命令，例如 `git reset --hard`、`git checkout --`。
- 提交前至少执行：

  ```bash
  git status --short
  git diff --cached --check
  git diff --cached --stat
  git diff --cached
  ```

- 暂存内容不得包含敏感信息（Token、Cookie、密码、API Key、签名密钥等）、本地媒体、临时数据库或账号数据、构建产物和缓存、日志或 core dump、未脱敏响应或本机绝对路径、无关修改，以及未经授权复制的代码。
- 发现异常时停止提交，不得通过强制 add、删除文件或修改忽略规则绕过检查。

## 项目 Skills

- 执行开发、测试、审核或设备调试前，先读 `skills/README.md`，再按任务读取对应 `SKILL.md`；仅按需读取其 `references/`、`examples/`、`scripts/`。
- 仓库存在适用 Skill 时优先使用项目版本。
- Skill 不得覆盖本文件、详细设计或任务定义中的技术基线和工程边界。
- 不得删除或忽略 `skills/`；仅在当前任务需要时修改其中内容。
