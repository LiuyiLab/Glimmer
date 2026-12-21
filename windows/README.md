[← 返回双平台首页](../README.md)　·　[Mac 图文指南](../macos/README.md)

<p align="center"><img src="icon.png" width="82" alt="Muse Glimmer"></p>
<h1 align="center">Muse Glimmer for Windows</h1>
<p align="center">在自己的电脑上读文档、看图片、跨资料提问，再点开原文核对。</p>
<p align="center"><b>中文预览版 1.6.1</b>　·　Windows x64　·　图形化安装　·　本机推理</p>

<p align="center"><a href="https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.1/Muse-Glimmer-1.6.1-Windows-x64-Setup.exe"><b>下载 Windows 安装包 · EXE ↓</b></a></p>
<p align="center"><a href="docs/guide.md">图文指南</a>　·　<a href="https://github.com/LiuyiLab/Muse-Glimmer/releases/tag/v1.6.1">发布说明与校验文件</a>　·　<a href="../macos/README.md">Mac 版</a></p>

![Windows 对话工作区](docs/home.png)

非官方开源客户端，通过 llama.cpp 在本机运行 **Muse Glimmer 1.5 30B**。不需要云端 API 密钥。安装程序包含应用和离线图文说明，模型另行下载。页面截图由客户端以演示数据渲染。

## 这台电脑能运行吗？

| 检查项目 | 选择建议 |
| --- | --- |
| 系统与处理器 | Windows 10 2004 或更新版本，x64、AVX2。建议 Windows 11。暂不支持 ARM |
| 内存 | 建议 32 GB 或更多。低于 20 GB 不加载，20–31 GB 可能吃紧 |
| 磁盘 | 模型盘建议空出 23 GB，系统盘另留 2 GB |
| 显卡 | 默认 CPU。Vulkan 加速依赖驱动和显存，属于实验功能 |

## 三步开始使用

1. **安装客户端**　从[发布页](https://github.com/LiuyiLab/Muse-Glimmer/releases/tag/v1.6.1) 下载名称以 **Setup.exe** 结尾的安装包，双击后点「安装」。完成后从桌面打开。预览版未经商业代码签名，请核对来源并遵守设备安全策略。
2. **准备模型**　打开「模型与环境」，选择 GGUF 4bit。阅读许可、勾选同意并点「开始下载」。可暂停续传。已有同版本 GGUF 时直接选择权重所在文件夹，由客户端补齐 Windows 组件。
3. **开始对话**　校验完成后点「连接模型」。绿色提示出现后输入「请只回答数字，1 加 1 等于几？」并发送。模型加载和首次回答可能较慢。

![环境检测、模型选择与下载位置](docs/setup.png)

| 模型 | 下载量 | 支持范围 |
| --- | ---: | --- |
| GGUF 标准 | 约 17.4 GB | 推荐，包含视觉组件和 Windows 引擎 |
| GGUF + DFlash | 约 19.3 GB | 实验选项，额外加载草稿模型 |
| INT4 Safetensors | 约 16 GB | 仅下载，需另配引擎 |
| BF16 Safetensors | 约 59.6 GB | 仅下载，需另配引擎 |

## 阅读文档与图片

点「附件」选择 PDF、DOCX、TXT、Markdown、CSV、图片或视频。长文分段提取再汇总。视频选取五帧画面，不处理音轨。扫描 PDF 尝试使用 Windows OCR，准确性和可用性取决于语言组件与原件质量。

## 让回答可以回到原文

在「个人知识库」点「导入文件夹」，按项目命名分类。子文件夹一起导入，未暂停时空闲每分钟检查，提问前核对。目录内的新增、修改、移动、改名和删除会同步。断开目录只停止索引，保留原文件。

![知识库分类与文件夹](docs/library.png)

## 暂停、续导与批量移除

**查看进度**　资料按文件逐份保存。底部显示当前文件序号、名称和 PDF 页码。遇到耗时过长的扫描件，可以点「跳过此文件」。文档解析连续 90 秒没有进展时，程序会跳过这一份，继续处理后面的文件。同步结束后检查提示，修好原件再点「立即同步」重试。

![底部显示文件进度、PDF 页码和跳过按钮](docs/import.png)

**暂停与继续**　点「停止并保留进度」。退出并重新打开客户端后，进入「个人知识库」点「继续导入」。暂停期间自动同步也停止，仍可使用已经保存且原文件未改动的资料。继续时会核对目录，已完成且未修改的资料会跳过，未完成的文件从头处理。

![暂停后，顶部显示继续导入，已完成的资料仍在列表中](docs/resume.png)

**批量移除**　点「批量移除」，可按分类、路径或文件名筛选。逐项勾选或点「全选当前列表」，核对底部数量，再点「移除所选」并确认。更改筛选条件会清空勾选。

![勾选文档后核对数量，点击右下角的移除所选](docs/bulk.png)

原文件和历史对话中的引用保留。已移除的路径在同步时会被跳过。要重新收录，先完成当前导入，再断开该文件夹并重新添加。这样会重建整个文件夹的索引，同时清除该目录的所有排除记录。

选择「使用知识库提问」，试试「对比这两份活动安排的时间和地点」。本机模型扩展检索词，按词项匹配和文档分布选取最多九个片段。点击回答下方的资料编号，在内置窗口查看 PDF 对应页或文档段落。引用仅供核对，不保证覆盖所有资料。

![演示资料的回答和来源](docs/answer.png)

## 数据与验证范围

模型默认存入个人目录下的 Models。聊天、资料路径、提取的正文索引、引用片段及备份保存在本机用户应用数据目录中，未加密。客户端升级或卸载时保留。初装从 GitHub 和 Hugging Face 下载组件。请勿导入未经授权的敏感信息。

Windows 构建机使用小型 GGUF 验证引擎和流式对话，尚未在 Windows 实体电脑上完成 30B 全量推理、不同显卡及系统媒体组件的兼容性验证。

[详细指南](docs/guide.md) · [隐私扫描](../PRIVACY.md) · [模型条款](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF) · [第三方说明](NOTICE.md) · [问题反馈](https://github.com/LiuyiLab/Muse-Glimmer/issues)
