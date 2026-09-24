# NoraMusic 双人协同开发计划

本目录是两名开发者和 AI 协同开发时的任务、依赖、认领、交接和验收入口。

## 阅读顺序

1. `两人协同开发计划.md`
2. `任务依赖关系.md`
3. `任务认领与释放流程.md`
4. `任务看板.json`
5. `任务交接模板.md`
6. `任务验收规则.md`

## 唯一事实源

任务状态和认领信息只以 `任务看板.json` 为准。其它 Markdown 文件解释规则，不复制任务状态。

## 常用检查

```bash
python tools/check_task_claim.py --validate-all
python tools/check_task_claim.py --show-ready
python tools/check_task_claim.py --task P0-01 --owner ai-agent-1
```

认领命令只做校验和输出，不自动覆盖已有 owner。实际写入认领记录时必须重新读取最新看板，并以原子提交方式更新。

## 当前分支策略

- 共享集成分支保存任务看板和可合并代码。
- 每个代码任务使用 `codex/task/<task-id>-<short-name>` 分支。
- 认领先登记到共享看板，再创建任务分支。
- 完成后提交测试、验收和交接信息，再进入人工评审。
