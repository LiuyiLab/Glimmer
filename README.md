<p align="center"><img src="windows/icon.png" width="84" alt="Muse Glimmer"></p>
<h1 align="center">Muse Glimmer</h1>
<p align="center">在电脑上读文档、看图片、对比多份资料，点击回答中的出处回到原文。</p>
<p align="center"><b>中文桌面客户端 1.6.2</b>　·　macOS 和 Windows　·　本地推理　·　MIT 开源</p>

| 选择你的电脑 | 下载安装包 | 第一次使用 |
| :--- | :--- | :--- |
| **Mac** · Apple 芯片，macOS 14 或以上 | **[下载 DMG ↓](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-arm64.dmg)** | [图文安装](macos/README.md) · [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Guide.html) |
| **Windows 预览版** · Windows 10 2004 或以上，x64、AVX2 | **[下载 EXE ↓](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Windows-x64-Setup.exe)** | [图文安装](windows/docs/guide.md) · [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Windows-Guide.html) |

[发布说明与校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/tag/v1.6.2)　·　[观看 2 分 54 秒演示](https://liuyilab.github.io/Muse-Glimmer-Mac/?demo=1.6)　·　[反馈问题](https://github.com/LiuyiLab/Muse-Glimmer/issues)

> **下载前确认**　安装包不含模型。建议至少 32 GB 内存，模型盘预留 23 GB。默认 GGUF 4bit 含视觉组件，首次下载约 17.4 GB。已有模型可直接沿用。

## 1.7.0　本地构建中的智能检索

上方公开下载仍是 1.6.2。新版同步文件夹时会更新本地索引，直接在对话里问「根据我的课表，周三上午上什么课？」。选择「仅查知识库」可要求有资料依据，「普通对话」则跳过查库。需要逐题核对试卷时，请写明学期、课程和卷别。

![Mac 智能检索与出处，使用演示资料](macos/docs/images/search.png)

## 1.6.2　增量同步和本地自动分类

- **减少重复读取**　先核对目录和文件信息，只处理变化项。已识别的同名重复副本、失败项和手动跳过项在重启后仍有记录。原件变化会重新核对，修复权限后也可点「重试失败项」。
- **看清本轮进度**　首次导入、断点续导和增量同步分别提示。序号只统计本轮需要处理的文件，剩余数包含正在处理的这一份。
- **按资料类型分类**　根据标题和已有正文开头的关键词分为指南与共识、综述与荟萃分析、量表与评估、科研项目、教学资料、书籍与教材、研究论文。全程本地运行，分类结果可复核。

| Mac | Windows |
| --- | --- |
| 在「全部资料」导入。可在「自动分类」里关闭，或单独整理原有的未分类资料。 | 导入文件夹时勾选「本地自动分类」。已有目录可点「更改分类」启用。 |

![Mac 自动分类示例，均为演示资料](macos/docs/images/classify.png)

**从 1.6.1 升级**　退出旧版，安装到原位置，保留已有模型、资料索引和对话。旧版没有保存的重复与失败路径，首次核对时可能需处理一次。

## 暂停、续导和批量移除

1. **遇到慢文件**　查看底部的文件序号和 PDF 页码，点「跳过此文件」先处理其余资料。
2. **下次接着导入**　点「停止并保留进度」，重启后在资料库点「继续导入」。完成且未修改的文件会跳过。断点按文件保存，未完成的文档从头读取。
3. **批量移除**　筛选后逐项勾选，或点「全选当前列表」。核对数量后点「移除所选」并确认。只清理库内副本，原文件和历史引用保留。关联期间不再自动导入已移除的路径。

| Mac · 继续导入 | Windows · 批量移除 |
| --- | --- |
| ![Mac 资料库暂停后继续](macos/docs/images/resume.png) | ![Windows 筛选并批量移除](windows/docs/bulk.png) |

**升级提示**　退出旧版后安装到原位置。已有模型和聊天记录可沿用。旧 Windows 版未逐份保存索引，升级后首次需要重建。新版将提取的正文保存在本机用户目录，未额外加密。请先备份，按需导入获授权的资料。

## 第一次使用

**Mac**　打开 DMG，把 Muse Glimmer 拖到「应用程序」，再从「应用程序」启动。**Windows**　双击 Setup.exe，点击「安装」，完成后从桌面打开。两端均可在应用内完成设置。

| macOS · 模型与下载 | Windows · 模型与环境 |
| :---: | :---: |
| <img src="macos/docs/images/first-run.png" width="360" alt="Mac 模型向导"> | <img src="windows/docs/setup.png" width="470" alt="Windows 模型向导"> |

1. 选择 **GGUF 4bit**，阅读并同意上游条款，再点「开始下载」。已有同版本权重时保留文件原名，按各平台指南选择或放到对应目录。
2. 等待校验完成，点「连接模型」。看到绿色就绪提示后，试着输入「请只回答数字，1 加 1 等于几？」
3. 选择附件分析单个文件，或在「个人知识库」导入资料文件夹，按项目归类。

## 比较多份资料，核对原文

例如把活动安排和志愿者指南放进同一个分类，问「两份文件要求分别几点到场？请列出时间差和原文出处。」点击回答下方的编号，核对 PDF 对应页或文字段落。文件夹里的资料修改、移动、改名或删除后，知识库会重新同步。

| Mac · 原文定位 | Windows · 跨文档回答 |
| :---: | :---: |
| ![Mac 原文查看](macos/docs/images/original.jpg) | ![Windows 资料出处](windows/docs/answer.png) |

两端支持 PDF、DOCX、文本、图片和视频抽帧。长文会分段处理，扫描件识别依赖系统组件。两端的检索和原文定位实现不同，重要数字与结论请回到原件核对。截图使用演示资料。

## 康复医学备课演示

[![点击播放康复医学备课演示](macos/docs/images/medical-demo.jpg)](https://liuyilab.github.io/Muse-Glimmer-Mac/?demo=1.6)

用两份虚构记录和一张扫描计时卡，演示怎样从初评、复评数据回查资料，再整理讲稿和分镜。视频在 Mac 上录制，共 10 个章节，仅用于展示软件操作。

[▶ 在线播放](https://liuyilab.github.io/Muse-Glimmer-Mac/?demo=1.6)　·　[高清 MP4](https://liuyilab.github.io/Muse-Glimmer-Mac/medical.mp4)　·　[中文字幕](https://liuyilab.github.io/Muse-Glimmer-Mac/medical.zh-Hans.srt)

## 两个平台的区别

| 功能 | Mac | Windows 预览版 |
| --- | --- | --- |
| 推理引擎 | Apple 芯片、Metal | 默认 CPU，Vulkan 为实验选项 |
| 知识库 | 关键词与系统语义向量 | 本机模型扩展检索词，每次最多选取 9 个片段 |
| 视频分析 | 6 帧画面 | 5 帧画面，依赖系统解码器 |
| 验证范围 | Apple 芯片 Mac 上测试过完整模型 | Windows 自动安装、卸载和小型 GGUF 推理通过，完整 30B 性能、视觉与显卡兼容性待实机验证 |

两端使用 Muse Glimmer 1.5 30B。GGUF 可直接加载，DFlash 需额外下载约 1.9 GB。INT4 和 BF16 Safetensors 仅提供下载，需另配推理环境。Mac 安装包未经 Apple 公证，Windows 安装包未经商业代码签名。请核对下载来源并遵守设备安全策略。

**个人数据**　初次下载访问模型与引擎提供方，问答在本机运行，无需云端 API 密钥。聊天记录和知识库分别保存在各自电脑上，不会因项目合并而跨设备同步。请先备份资料，勿在问题反馈中上传个人记录、私密文件或未遮挡的截图。

## 源码与维护

[macOS 源码与指南](macos/) · [Windows 源码与指南](windows/) · [双平台构建](docs/build.md) · [发布前隐私检查](PRIVACY.md) · [历史版本](docs/history.md)

非官方客户端，采用 [MIT 许可](LICENSE)。[模型](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF)、[llama.cpp](https://github.com/ggml-org/llama.cpp) 和[其他依赖](windows/NOTICE.md)各自遵循上游许可。
