# Muse Glimmer for Mac · 1.1

非官方中文 macOS 客户端，使用 llama.cpp 在本机运行 Muse Glimmer 1.5 30B。支持流式回复、图片提问、历史搜索、草稿恢复和文字导出。客户端版本为 1.1，模型版本为 1.5。

[下载 Apple 芯片版 DMG](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.1/Muse-Glimmer-1.1-arm64.dmg) · [校验文件](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.1/SHA256SUMS)

## 安装与首次对话

1. 需要 Apple 芯片、macOS 14 或更新版本及 Metal。按本配置估算，内存低于 20 GB 时客户端停止自动加载，建议 32 GB 以上。首次安装建议预留 23 GB 磁盘。已在 Apple 芯片 Mac 上测试推理。
2. 把 DMG 和 SHA256SUMS 放在下载文件夹，在终端运行 `cd ~/Downloads && shasum -a 256 -c SHA256SUMS`。确认显示 OK，再打开 DMG，把应用拖到 Applications。升级前先退出旧版并备份记录。
3. 本版采用临时签名，未经 Apple 公证。若系统阻止启动，请先确认下载来源和校验值。仅在信任此版本时使用系统设置 → 隐私与安全性中的「仍要打开」，或自行编译。
4. 首次打开查看向导。文件齐全可直接连接。缺少组件时点「打开安装终端」，阅读上游条款，输入 y 并回车。终端会从 GitHub 和 Hugging Face 下载组件并校验 SHA-256。网络中断后可重试，续传需要服务器支持。安装时保持终端打开。
5. 看到安装完成后，回到向导点「重新检测」和「连接模型」。状态变绿后输入「请用一句话解释彩虹」，回车发送。Shift + 回车换行。点「添加图片」可附图提问。侧栏可随时重新打开向导。

## 文件和故障排查

- 组件目录为 `~/Models/Muse-Glimmer-1.5-30B-GGUF`。手动安装时按 Setup.command 中的文件名放入三个 GGUF，并解压引擎至同目录的 `llama-b13526/llama-server`。向导检查大小和文件头，安装脚本对权重做完整校验。已有可执行引擎会直接复用，请确保来源可信。
- 模型启动失败时关闭其他占用内存的程序，再运行安装终端检查权重。若引擎损坏，先移走 llama-b13526 目录再安装。初检通过仍可能因可用内存或动态库问题启动失败。
- 客户端使用本机 127.0.0.1 的 18751 端口。已有同名服务会被复用，仅在信任该服务时发送信息。端口冲突请先退出占用程序。自动启动的服务随客户端退出，外部服务保持运行。
- 对话、草稿及图片副本保存在 `~/Library/Application Support/Muse Glimmer/Chats`，未额外加密。删除应用会保留记录和模型。清理前请检查备份和其他程序是否共用模型目录。

## 开发

安装 Xcode 或支持 SwiftUI 与 macOS 14 SDK 的命令行工具。运行 `./build.sh` 执行离线测试并生成 dist 中的 DMG。已安装完整模型时可执行 `dist/tests --smoke`，用独立临时会话验证推理。

客户端采用 MIT 许可。安装包不含模型与引擎，项目与上游无官方关联。请分别阅读[模型许可与使用政策](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/tree/main)和 [llama.cpp b13526](https://github.com/ggml-org/llama.cpp/releases/tag/b13526) 的条款。
