# NoraMusic 全局开发规则

本文件为仓库级开发规则。执行开发、测试、审核或文档任务时必须遵守。

## 1. 工程边界

- 客户端技术栈：Flutter、Riverpod、go_router、Drift、Dio、just_audio、audio_service。
- Go 后端负责：账号、云歌单、云同步、分享、备份、一起听、远程更新、服务端诊断。
- 音乐目录、平台搜索、歌词、封面、音频解析及播放资源获取由客户端负责。
- UI 不得直接访问数据库、网络、播放器或 Android 原生 API，应通过业务层或服务层调用。
- 未经用户明确要求，不修改与当前任务无关的代码，不覆盖用户已有改动。

## 2. 文档规则

所有项目文档统一存放在：

```text
docs/
```

Claude Code 产生的文档统一存放在：

```text
docs/claude/
```

仓库根目录仅允许以下文档：

```text
README.md
AGENTS.md
CLAUDE.md
```

用户明确指定文档路径时，以用户要求为准。

## 3. Git 与提交安全

不得使用可能覆盖用户已有修改的命令，例如：

```bash
git reset --hard
git checkout --
```

提交前至少执行：

```bash
git status --short
git diff --cached --check
git diff --cached --stat
git diff --cached
```

提交前检查暂存内容，不得包含：

- `.env`、Token、Cookie、密码、API Key、签名密钥等敏感信息。
- 用户本地音频、图片、视频、下载文件或临时数据库。
- `build/`、`.dart_tool/`、缓存、日志、core dump。
- 未脱敏的真实接口响应、账号数据或本机绝对路径。
- 与当前任务无关的修改。
- 未经授权复制的参考项目源代码。

发现异常时停止提交，不得通过强制 add、删除文件、修改忽略规则等方式绕过检查。

## 4. 项目 Skills

项目技能目录：

```text
skills/
```

执行开发、测试、审核或设备调试任务前：

1. 读取 `skills/README.md`。
2. 根据任务读取相关 Skill 的 `SKILL.md`。
3. `references/`、`examples/`、`scripts/` 按需读取，不加载无关内容。

仓库存在适用 Skill 时优先使用项目版本。

Skill 不得覆盖本文件、详细设计或任务定义中的技术基线和工程边界。

不得删除或忽略 `skills/`；仅在当前任务确有需要时修改 Skill。