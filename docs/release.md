## Muse Glimmer 1.6.2 · macOS 和 Windows

本次更新修复后台反复解析资料的问题，新增本地自动分类。**只下载自己电脑对应的一个安装包。**

| 电脑 | 安装程序 | 图文说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 14+ | **[下载 Mac 版 DMG](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-arm64.dmg)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Guide.html) |
| Windows 10 2004+ · x64、AVX2 | **[下载 Windows 预览版 EXE](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Windows-x64-Setup.exe)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/Muse-Glimmer-1.6.2-Windows-Guide.html) |

建议 32 GB 以上内存，模型盘留出 23 GB。标准 GGUF 模型和组件约 17.4 GB，客户端安装后按需下载。[查看校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.6.2/SHA256SUMS)

## 1.6.2　增量同步和本地自动分类

- **减少重复读取**　先核对目录和文件信息，只处理变化项。已识别的同名重复副本、失败项和手动跳过项在重启后仍有记录。原件变化会重新核对，修复权限后也可点「重试失败项」。
- **看清本轮进度**　首次导入、断点续导和增量同步分别提示。序号只统计本轮需要处理的文件，剩余数包含正在处理的这一份。
- **按资料类型分类**　根据标题和已有正文开头的关键词分为指南与共识、综述与荟萃分析、量表与评估、科研项目、教学资料、书籍与教材、研究论文。全程本地运行，分类结果可复核。

| Mac | Windows |
| --- | --- |
| 在「全部资料」导入。可在「自动分类」里关闭，或单独整理原有的未分类资料。 | 导入文件夹时勾选「本地自动分类」。已有目录可点「更改分类」启用。 |

![Mac 自动分类示例，均为演示资料](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.2/macos/docs/images/classify.png)

**从 1.6.1 升级**　退出旧版，安装到原位置，保留已有模型、资料索引和对话。旧版没有保存的重复与失败路径，首次核对时可能需处理一次。

## 暂停、续导和批量移除

1. **遇到慢文件**　查看底部的文件序号和 PDF 页码，点「跳过此文件」先处理其余资料。
2. **下次接着导入**　点「停止并保留进度」，重启后在资料库点「继续导入」。完成且未修改的文件会跳过。断点按文件保存，未完成的文档从头读取。
3. **批量移除**　筛选后逐项勾选，或点「全选当前列表」。核对数量后点「移除所选」并确认。只清理库内副本，原文件和历史引用保留。关联期间不再自动导入已移除的路径。

| Mac · 继续导入 | Windows · 批量移除 |
| --- | --- |
| ![Mac 资料库暂停后继续](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.2/macos/docs/images/resume.png) | ![Windows 筛选并批量移除](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.2/windows/docs/bulk.png) |

**升级提示**　退出旧版后安装到原位置。已有模型和聊天记录可沿用。旧 Windows 版未逐份保存索引，升级后首次需要重建。新版将提取的正文保存在本机用户目录，未额外加密。请先备份，按需导入获授权的资料。

### 在 Mac 上安装

打开 DMG，将 Muse Glimmer 拖进「应用程序」。启动后打开「模型与下载」，选 GGUF 4bit，阅读并同意许可后开始下载。完成后点击「连接模型」。本版未经 Apple 公证。[Mac 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.6.2/macos/README.md)

<img src="https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.2/macos/docs/images/first-run.png" width="530" alt="Mac 模型下载向导">

### 在 Windows 上安装

双击 Setup.exe，点击「安装」，从桌面打开客户端。在「模型与环境」选 GGUF，建议首次使用 CPU。已有权重可选择原目录，下载补齐后连接模型。安装程序未经商业代码签名。[Windows 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.6.2/windows/docs/guide.md)

![Windows 模型下载向导](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.6.2/windows/docs/setup.png)

### 试试跨文档问答

导入资料文件夹，选取分类，提问「对比各份资料的结论并列出出处」。点击回答下方的编号打开 PDF 页或文字段落，回到原文核对。两端均支持本地对话、文档与图片、视频抽帧和知识库同步。[观看 Mac 上的完整演示](https://liuyilab.github.io/Muse-Glimmer-Mac/?demo=1.6)

Windows 自动测试使用小型 GGUF 验证推理。完整 30B 在 Windows 实体电脑上的性能、视觉和显卡兼容性仍待验证。两端的聊天记录和知识库各自保存在本地，未启用跨设备同步。
