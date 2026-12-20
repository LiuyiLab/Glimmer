# 编译与测试

在 Apple 芯片 Mac 上安装 Xcode 或具备 SwiftUI 和 macOS 14 SDK 的命令行工具。在项目根目录运行以下命令。

```bash
./build.sh
# 已安装完整模型时，可用独立临时会话测试真实推理
dist/tests --smoke
# 合成一张中英文混排扫描件，连续识别三次
dist/tests --ocr
```

构建脚本先测试文件缺失、权重截断和历史记录恢复，再生成 `dist/Muse-Glimmer-1.3.1-arm64.dmg` 和校验文件。推理配置为 8192 令牌上下文、单并发、可选 DFlash 加速。

打包图文说明需要 Pandoc 3。构建时从项目首页和排障手册提取正文，将图片内嵌到「使用说明.html」。
