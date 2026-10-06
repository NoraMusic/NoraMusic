@AGENTS.md

## Claude 专用规则

### 文档落盘

- Claude 创建或修改的文档一律放在 `docs/claude/`，除非用户明确指定其他路径。
- 根目录只保留 `README.md`、`AGENTS.md` 和 `CLAUDE.md`。
- 计划、进度、阶段报告和完成总结默认直接在回复中说明，不生成过程性文档；用户明确要求留档时写入 `docs/claude/`。

### UI 任务

- Claude 执行 UI、布局、动效、交互或视觉审查时，使用仓库内的 `skills/ui-ux-pro-max/SKILL.md`。
- 查询和实现必须以 Flutter 为目标，并遵守 NoraMusic 现有 token、组件、Riverpod 和业务/服务层边界。
- 设计查询结果不能直接当作 CSS、Tailwind 或网页实现；完成 UI 改动后报告实际运行或测试验证情况。

### 工作方式

- 先检查相关文件和当前 Git 状态，再编辑；保留用户已有改动。
- 只读取完成当前任务所需的技能参考资料和源文件。
- 报告改动时说明修改内容、验证方式和仍未验证的限制，不夸大验证结果。
