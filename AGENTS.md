# NoraMusic 仓库规则

本文件适用于开发、测试、审查、文档和设备调试任务。规则按仓库实际架构执行；用户在当前任务中明确给出的要求优先于默认工作流。

## 1. 工程边界

- `mobile/` 是正式 Flutter 客户端，使用 Riverpod、go_router、Drift、Dio、just_audio 和 audio_service。
- `backend/` 是 Go 服务端，负责账号、云歌单、云同步、分享、备份、一起听、远程更新和服务端诊断。
- 音乐目录、平台搜索、歌词、封面、音频解析和播放资源由客户端负责。
- `prototype/android-prototype/` 仅用于交互和行为参考，不是正式发布入口。
- UI 不得直接访问数据库、网络、播放器或 Android 原生 API；必须通过 provider、业务层或服务层访问。
- 遵守现有主题、组件和 token 体系，不为局部页面建立第二套主题系统。
- 未经明确要求，不修改无关代码，不覆盖用户已有改动。

## 2. UI/UX 统一规范

- 所有 UI、布局、适配、动效、交互和可用性审查任务统一使用 `skills/ui-ux-pro-max/SKILL.md`。
- 运行设计查询时使用 Flutter 栈，并从仓库根目录执行：

  ```bash
  python skills/ui-ux-pro-max/scripts/search.py "<query>" --stack flutter
  ```

- Pro Max 的网页、CSS、Tailwind、GSAP 或其他技术栈输出只能作为设计输入，必须转换为 Flutter 实现。
- 设计结果必须复用 `NoraTokens.of(context)`、现有共享组件、Riverpod 和业务/服务层边界；不得把原始颜色、字体或间距散落到页面代码中。
- 新页面或明显改版先生成设计系统，再实现状态、响应式布局和无障碍行为；视觉改动完成后执行可运行的渲染或测试验证。
- 不因 Skill 建议擅自新增 UI 包、图标包、字体或主题依赖。

## 3. 技能使用

- 开始开发、测试、审查或设备调试前，先阅读 `skills/README.md`，再按任务读取对应 `SKILL.md`。
- 仅按需读取技能目录中的 `references/`、`examples/` 和 `scripts/`。
- 当前项目技能分工以 `skills/README.md` 为准；UI 任务只使用 `ui-ux-pro-max`。
- Skill 是执行指南，不能覆盖本文件、详细设计文档或用户任务中的技术基线。
- 不得删除或忽略 `skills/`；只有在当前任务明确涉及技能维护时才修改技能内容。

## 4. 文档与产物

- 项目文档统一放在 `docs/`。
- Claude 专用文档放在 `docs/claude/`。
- 根目录只保留 `README.md`、`AGENTS.md` 和 `CLAUDE.md`，除非用户明确指定其他根目录文件。
- 过程性计划、进度和总结默认直接回复，不单独落盘。
- 不提交构建产物、缓存、日志、临时数据库、本地媒体或账号数据。

## 5. 验证要求

- Flutter 改动优先在 `mobile/` 执行静态分析：

  ```bash
  flutter analyze --no-fatal-warnings --no-fatal-infos
  ```

- UI 改动应验证相关状态、文字缩放、主题和代表性窗口尺寸；无法运行时说明未验证的部分，不把源代码检查称为视觉验证。
- 后端改动按 Go 模块现有测试和检查方式验证。
- 不为低风险、可逆的小改动添加与实现重复的测试。

## 6. Git 与提交安全

- 禁止使用可能覆盖用户改动的命令，例如 `git reset --hard`、`git checkout --` 或强制清理未跟踪文件。
- 修改前先检查 `git status --short`，只处理当前任务相关文件。
- 提交前至少执行：

  ```bash
  git status --short
  git diff --cached --check
  git diff --cached --stat
  git diff --cached
  ```

- 暂存内容不得包含 Token、Cookie、密码、API Key、签名密钥、本机绝对路径、未脱敏响应、构建产物、缓存、日志、临时数据库、账号数据或未经授权复制的代码。
- 发现异常时停止提交，不得通过强制 add、删除文件或修改忽略规则绕过检查。
