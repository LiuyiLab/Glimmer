<p align="center"><img src="docs/images/icon.png" width="96" alt="Muse Glimmer 应用图标"></p>
<h1 align="center">Muse Glimmer for Mac</h1>
<p align="center">在自己的 Mac 上润色文稿、拆分镜头、看图提问。组件备齐后，断网也能对话。</p>
<p align="center"><b>中文 SwiftUI 客户端 1.1</b>　·　Apple 芯片　·　macOS 14+　·　MIT</p>

<p align="center"><a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.1/Muse-Glimmer-1.1-arm64.dmg"><b>下载 Mac 安装包 ↓</b></a>　 ·　<a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/tag/v1.1">版本说明</a>　 ·　<a href="docs/setup.md">手动安装与排障</a>　 ·　<a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/issues">反馈问题</a></p>

![Muse Glimmer 主窗口，左侧为历史对话，中间为润色文稿、拆分镜头、分析图片三个入口](docs/images/home.jpg)

Muse Glimmer for Mac 是一款非官方桌面客户端。它用 llama.cpp 在本机运行 **Muse Glimmer 1.5 30B**，无需填写云端 API 密钥。你可以在同一个窗口里提问、追加图片、停止生成，或从上次的草稿接着写。

> **下载前请确认**　DMG 约 445 KB，只含客户端和安装工具。首次完整安装需联网下载约 19.2 GB 模型。建议准备 32 GB 以上统一内存，并留出 23 GB 磁盘空间。当前版本未经 Apple 公证。

## 用它做什么

### 把一句情节拆成三个镜头

在新对话点「拆分镜头」，输入场景和时长。下面这次演示只给了模型一行故事。

> 用三个镜头拍出「书店打烊，最后一位客人留下了一封信」。每行写时长、景别和动作，共 12 秒，不加旁白。

![本机模型把书店打烊的场景拆为全景、中景和特写](docs/images/story.jpg)

模型给出了三个各 4 秒的镜头，也写出了「最后一盏灯熄灭」和「灯还亮着」的矛盾。可以接着问「让收银台的灯始终亮着，客人离店后再落下卷帘门，重写这三个镜头」。拍摄前仍需检查动作和光线是否连贯。

### 带着图片提问

点「添加图片」，选一张图，再说明要关注什么。这里用客户端自己的图标，要求模型只描述配色和形状。未输入文字时直接发送图片，客户端会请模型描述它。

![图片问答实测，模型描述蓝色渐变背景与两枚四角星](docs/images/vision.jpg)

### 保留一份可以接着写的草稿

点「润色文稿」后粘贴原文，补充「保留人名、时间和数字，仅修改重复表达」。回复下方的「复制」可带走单条回答。右上角的导出按钮可保存整段对话的文本，图片位置会标为「[图片]」。

| 想做的事 | 操作 |
| --- | --- |
| 发送 / 换行 | 回车或 ⌘↩ 发送，⇧↩ 换行 |
| 开始另一个主题 | ⌘N 新建对话，已有草稿自动保存在本机 |
| 找回记录 | 左栏搜索标题，右键可重命名或移至废纸篓 |
| 检查模型 | 左下角打开「环境检测与使用向导」 |

## 这台 Mac 能运行吗？

| 项目 | 1.1 的要求与限制 |
| --- | --- |
| 芯片和系统 | Apple 芯片、Metal、macOS 14 或更新版本。没有 Intel 版 |
| 统一内存 | 低于 20 GB 时向导阻止自动加载。20 至 31 GB 可能吃紧，建议 32 GB 以上 |
| 存储 | 三个模型共约 19.2 GB，另需引擎、下载和临时空间 |
| 测试范围 | 已在 Apple 芯片 Mac上完成文字与图片推理。其他机型的速度和可用内存会有差异 |

## 从下载到第一次对话

**1．安装客户端。** 下载 [DMG](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.1/Muse-Glimmer-1.1-arm64.dmg) 和 [SHA256SUMS](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.1/SHA256SUMS) 到「下载」文件夹，在终端运行以下命令。

```bash
cd ~/Downloads && shasum -a 256 -c SHA256SUMS
```

看到文件名后显示 OK，再打开 DMG，将应用拖入 Applications。升级前请退出旧版并备份记录。本版使用临时签名，若系统拦截，仅在确认来源可信后到「系统设置 → 隐私与安全性」查看「仍要打开」。

**2．根据向导结果准备组件。** 首次启动会显示下图。截图来自已装好模型的测试机，新电脑会列出缺少的文件。

<p align="center"><img src="docs/images/guide.png" width="566" alt="初次使用向导，显示硬件、文件检测、安装终端和连接按钮"></p>

- **首次安装**　点击「打开安装终端」，阅读[模型许可与使用政策](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/tree/main)。同意后输入 `y` 并回车。保持终端打开，等下载和校验完成，再回向导点「重新检测」。
- **已有模型**　点击「模型目录」，按[文件清单](docs/setup.md)核对名称和位置。若已通过初检，可直接连接。

**3．验证运行。** 点「连接模型」，等待顶部状态变绿。输入「请只回答数字，1 加 1 等于几？」并发送。看到回答说明本次文字推理完成。初检只检查硬件、引擎文件及模型大小和文件头，无法保证加载成功。

## 数据存在哪里？

- **对话、草稿、图片副本**　保存在 `~/Library/Application Support/Muse Glimmer/Chats`，未额外加密。侧栏「本机记录文件夹」可打开。卸载应用会保留这些文件。
- **模型和引擎**　位于 `~/Models/Muse-Glimmer-1.5-30B-GGUF`。安装脚本访问 GitHub 和 Hugging Face，核验下载文件的 SHA-256。
- **本机服务**　客户端连接 `127.0.0.1:18751`。若已有同名模型服务会复用它，请确认该服务可信。退出时只停止客户端自己启动的服务。

下载中断、校验失败、端口冲突或需要迁移记录，请查阅[安装与排障手册](docs/setup.md)。

## 编译与测试

在 Apple 芯片 Mac 上安装 Xcode 或具备 SwiftUI 和 macOS 14 SDK 的命令行工具。在项目根目录运行以下命令。

```bash
./build.sh
# 已安装完整模型时，可用独立临时会话测试真实推理
dist/tests --smoke
```

构建脚本先测试文件缺失、权重截断和历史记录恢复，再生成 `dist/Muse-Glimmer-1.1-arm64.dmg` 和校验文件。推理配置为 8192 令牌上下文、单并发、DFlash 加速。

客户端采用 [MIT 许可](LICENSE)。项目与模型和引擎提供方无官方关联。模型及 [llama.cpp b13526](https://github.com/ggml-org/llama.cpp/releases/tag/b13526) 分别适用各自的许可和使用条款。
