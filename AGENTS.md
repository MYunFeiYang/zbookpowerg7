# 协作约定

## 分支工作流

- 日常工作、实验和提交一律在 `feat/power-next` 分支上进行，不要在 `main` 上直接提交。
- 用户要求「合到 main 并推送」时，固定执行以下步骤：
  1. `git fetch origin`，确认 `main` 可以快进（`git merge --ff-only feat/power-next`），不产生合并提交。
  2. 推送 `main`，同时推送 `feat/power-next`，保持两个远端分支一致。
  3. **合并完成后必须切回 `feat/power-next`**（`git checkout feat/power-next`），不要让工作目录停留在 `main` 上。
- 未经用户明确要求，不要主动合并或推送。

## 实验约束

- 不要在用户没有明确同意时发起睡眠、重启或 `pmset sleepnow` 测试；需要重启才能生效的改动，先做完静态核对再告知用户。
- 备份与临时实验文件放在 `EFI/` 之外；不要用 `git checkout -- EFI/` 恢复个别文件。
