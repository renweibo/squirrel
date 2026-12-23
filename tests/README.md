# 安装器回归测试

在 macOS 上运行：

```sh
bash tests/run-input-source-tests.sh
```

脚本编译实际 `sources/InputSource.swift`，仅将 `InputMethodKit` 导入替换为测试所需的 `CoreFoundation`，由内存中的 TIS API 替身提供安装源、启用列表、错误码与虚拟时钟。不会注册、启用、禁用或选择本机输入源，也不会等待真实的 60 秒超时。

覆盖缺失输入源、启用失败、延迟生效、等待超时、重复选择、选择失败、不可选源，以及保留用户仅启用繁体模式的行为。另在临时目录内运行替换系统命令后的实际 `scripts/postinstall`，确认启用失败时返回非零且不继续选择。

这套测试验证安装器的控制流程，不能替代干净 macOS 环境中的完整 pkg 安装与 TIS 持久化验证。
