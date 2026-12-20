## 一次发布，按系统选择安装包

客户端版本为 1.6，本次统一发布的标签为 v1.6.0。已有 Mac 版或 Windows 预览版的用户可以继续使用，无需迁移模型。**只下载自己电脑对应的一个安装包。**

| 电脑 | 安装程序 | 图文说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 14+ | **[下载 Mac 版 DMG](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.0/Muse-Glimmer-1.6-arm64.dmg)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.0/Muse-Glimmer-1.6-Guide.html) |
| Windows 10 2004+ · x64、AVX2 | **[下载 Windows 预览版 EXE](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.0/Muse-Glimmer-1.6-Windows-x64-Setup.exe)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.0/Muse-Glimmer-1.6-Windows-Guide.html) |

建议 32 GB 以上内存，模型盘留出 23 GB。标准 GGUF 模型和组件约 17.4 GB，客户端安装后按需下载。[查看校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.0/SHA256SUMS)

### 在 Mac 上安装

打开 DMG，将 Muse Glimmer 拖进「应用程序」。启动后打开「模型与下载」，选 GGUF 4bit，阅读并同意许可后开始下载。完成后点击「连接模型」。本版未经 Apple 公证。[Mac 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.6.0/macos/README.md)

<img src="https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.0/macos/docs/images/first-run.png" width="530" alt="Mac 模型下载向导">

### 在 Windows 上安装

双击 Setup.exe，点击「安装」，从桌面打开客户端。在「模型与环境」选 GGUF，建议首次使用 CPU。已有权重可选择原目录，下载补齐后连接模型。安装程序未经商业代码签名。[Windows 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.6.0/windows/docs/guide.md)

![Windows 模型下载向导](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.0/windows/docs/setup.png)

### 试试跨文档问答

导入资料文件夹，选取分类，提问「对比各份资料的结论并列出出处」。点击回答下方的编号打开 PDF 页或文字段落，回到原文核对。两端均支持本地对话、文档与图片、视频抽帧和知识库同步。[观看 Mac 上的完整演示](https://liuyilab.github.io/Muse-Glimmer-Mac/?demo=1.6)

Windows 自动测试使用小型 GGUF 验证推理。完整 30B 在 Windows 实体电脑上的性能、视觉和显卡兼容性仍待验证。两端的聊天记录和知识库各自保存在本地，未启用跨设备同步。
