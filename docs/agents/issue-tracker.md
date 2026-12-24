# GitHub Issues

用 `gh` 在 `ATRI-KWAII/FLCash-Gai` 管理需求、问题、子任务和阻塞关系。
首次创建前运行 `gh repo view --json nameWithOwner` 核对目标。禁止向上游提交。
如默认目标有误，使用 `-R ATRI-KWAII/FLCash-Gai` 指定仓库。

- 发布需求或问题用 `gh issue create --title "..." --body "..."`。
- 获取任务用 `gh issue view <number> --json number,title,body,labels,comments`。
- 使用 GitHub 子任务和依赖关系，无法使用时在正文注明 `Part of #<parent>` 或 `Blocked by #<blocker>`。

**PRs as a request surface: no.**
