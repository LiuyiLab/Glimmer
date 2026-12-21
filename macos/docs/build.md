# 编译与测试

在 Apple 芯片 Mac 上安装 Xcode 或具备 SwiftUI 和 macOS 14 SDK 的命令行工具。在项目的 macos 目录运行以下命令。

构建需要 Rust 稳定版、Cargo 和 Python 3，客户端运行时无须安装这些工具。

```bash
./build.sh
# 已安装完整模型时，可用独立临时会话测试真实推理
dist/tests --smoke
# 合成一张中英文混排扫描件，连续识别三次
dist/tests --ocr
# 验证系统中英文向量资源、近义词及分类隔离
dist/tests --semantic
# 已安装模型时，实测分类问答与原文引用
dist/tests --knowledge
```

构建脚本先测试文件缺失、权重截断和历史记录恢复、中断续导、超时跳过、批量移除回滚、分类增删、文件夹导入、自动同步、删除、跨目录移动与改名、重启与离线恢复、PDF 原页与文本段落定位、动态检索、跨文档取样、引用校验和旧版数据兼容，再生成 `dist/Muse-Glimmer-1.8.0-arm64.dmg` 和校验文件。推理配置为 8192 令牌上下文、单并发、可选 DFlash 加速。

打包图文说明需要 Pandoc 3。构建时从项目首页和排障手册提取正文，将图片内嵌到「使用说明.html」。
