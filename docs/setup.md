# Muse Glimmer 1.3 安装与排障手册

[返回项目首页](../README.md) · [下载 v1.3](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/tag/v1.3)

## 下载和校验

在向导中选择版本并阅读对应条款。默认并行传输最多 3 个文件，单个文件使用一条连接，实际速度取决于网络和上游限速。断线后每个文件最多重试 3 次。切换到串行前请先暂停。请勿同时启动多个安装任务。

INT4 和 BF16 分别下载至 `~/Models/Muse-Glimmer-1.5-30B-INT4` 和 `~/Models/Muse-Glimmer-1.5-30B`。这两种 Safetensors 权重不能由本客户端直接加载。下载器按[固定版本清单](../Catalog.swift)校验权重 SHA-256 和小文件的 Git 对象标识。异常下载会被隔离为 .invalid，校验不符的已有文件会保留。

## 手动准备模型

如果这台 Mac 已有模型，先打开侧栏的「环境检测与使用向导」，点击「模型目录」。也可以在 Finder 按 ⌘⇧G，粘贴下面的路径。

```text
~/Models/Muse-Glimmer-1.5-30B-GGUF/
```

目录结构如下。文件名、大小写和层级要一致，解压后请保留引擎目录中的动态库。

```text
Muse-Glimmer-1.5-30B-GGUF/
├── llama-b13526/
│   ├── llama-server
│   └── … 其余引擎文件
├── Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf
├── mmproj-Muse-Glimmer-1.5-30B-INT4.gguf
└── dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf
```

| 组件 | 下载 | 用途 |
| --- | --- | --- |
| llama.cpp b13526 | [macOS arm64 压缩包](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-macos-arm64.tar.gz) | 在本机运行模型 |
| 主模型 · 15.69 GB | [Q4_K](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | 理解输入并生成回答 |
| 视觉模块 · 1.66 GB | [mmproj](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf) | 将图片转换为模型输入 |
| 加速模型 · 1.88 GB | [DFlash](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | 辅助生成 |

标准版只需主模型和视觉模块，加速版另需 DFlash。变更加速选项后点「连接模型」保存设置，已有服务需重启才生效。向导检查大小与文件头。点击「校验文件」可以进一步核对权重的 SHA-256。已有可执行引擎会直接运行，请先确认来源可信。

## 按现象排查

| 看到的现象 | 下一步 |
| --- | --- |
| 找不到向导 | 在主窗口左下角点「环境检测与使用向导」。 |
| 系统阻止打开应用 | 先核对来源和 DMG 校验值。仅在确认信任后，到系统设置 → 隐私与安全性查看「仍要打开」。也可自行编译。 |
| 提示缺少文件 | 检查是否多套了一层同名目录，或浏览器在文件名末尾加了编号。点「重新检测」。 |
| 下载中断 | 保留 .part 文件并在向导中点「继续下载」。服务器支持时可续传。若反复失败，先移走对应的 .part 再重试。 |
| 显示安装正在运行 | 确认没有其他安装任务后，退出应用再重新打开。 |
| 校验失败 | 先移走报错文件，再点击下载按钮。安装器不会直接覆盖校验失败的权重。 |
| 文件通过但模型启动失败 | 关闭大型应用，重新连接。若仍失败，检查引擎目录是否完整，必要时移走整个 llama-b13526 再安装。 |
| 端口被占用 | 检查使用 18751 端口的程序。确认是自己启动且不再需要的服务后再退出它。 |
| 长对话没有返回正文 | 新建对话，缩短材料或分段提问。当前上下文为 8192 个令牌，普通文字回答最多生成 2048 个令牌，较早的上下文可能被省略。 |
| 视频无法打开 | 先在 QuickTime 中检查能否播放，必要时导出为可播放的 MP4 或 MOV 再导入。 |
| PDF 内容不完整 | 检查复制权限、文字层和扫描清晰度。OCR 仅在整页没有可读文字时启动。 |
| 没有匹配资料 | 尝试文中的人名或编号，或改选「处理全文」。 |
| 长文耗时较久 | 先查看分组进度。如只需定位某条信息，停止生成后改用关键词问答。 |

## 记录、备份与卸载

Knowledge 子目录保存知识库文字副本，视频只保留抽帧图及问题。移除库内文档不会删除原件、已有问答或备份。请勿将不应共享的资料交给不可信的本机服务。

侧栏「本机记录文件夹」打开的是 `~/Library/Application Support/Muse Glimmer/Chats`。对话、草稿和图片副本存入本机 JSON 文件，应用未额外加密。备份前先退出应用，复制整个 Chats 文件夹。「导出文字」只导出文本，图片位置显示为「[图片]」。

退出客户端会停止它启动的服务。若本机已有相同模型名的服务，客户端会复用它，退出后该服务仍会运行。只向可信的本机服务发送内容。

卸载时可将应用移至废纸篓。记录与模型目录会保留。若要回收空间，先确认已备份记录、没有其他工具共用模型，再单独清理。

## 提交问题

请在 [Issues](https://github.com/LiuyiLab/Muse-Glimmer-Mac/issues) 写明 macOS 版本、芯片、内存、具体操作和报错原文。截图前遮挡用户名、私人路径、对话内容及图片。
