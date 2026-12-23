# 手动检查上游更新

在 Fork 的本地 `main` 运行，需 Git 2.38 或更新版本。macOS 自带 Bash 可用。

```sh
bash scripts/check-upstream.sh
bash scripts/check-upstream.sh --offline
```

默认从 `ENEmyr/center-media.yazi` 获取 `main`，刷新本地 `upstream/main` 缓存。已有 `upstream` 时会核对获取地址。普通 Fork 克隆只配置了 `origin` 时，脚本直接使用上游的 GitHub 地址，无需添加远程仓库。离线模式使用现有缓存，可能落后于 GitHub。

报告会列出本地 `HEAD` 尚未包含的上游提交和上游从共同祖先开始的净改动。试合并通过 Git 计算，结果保存在 Git 对象库。工作区有改动时，试合并仅以已提交的版本为准。文本合并通过之后，仍需核对 Yazi、终端图像协议和媒体工具的实际行为。

退出码 0 表示报告生成成功，也适用于报告发现冲突的情况。退出码 2 表示参数、上游获取地址、取数或试合并出现错误。根据报告人工选择补丁，可参照 [兼容性检查说明](../ci/README.md) 验证。
