## Muse Glimmer 1.7.0 · macOS 和 Windows

同步文件夹后，新对话默认查找本机资料，不用每次手选全库。**只下载自己电脑对应的一个安装包。**

| 电脑 | 安装程序 | 图文说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 14+ | **[下载 Mac 版 DMG](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.7.0/Muse-Glimmer-1.7.0-arm64.dmg)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.7.0/Muse-Glimmer-1.7.0-Guide.html) |
| Windows 10 2004+ · x64、AVX2 | **[下载 Windows 预览版 EXE](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.7.0/Muse-Glimmer-1.7.0-Windows-x64-Setup.exe)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.7.0/Muse-Glimmer-1.7.0-Windows-Guide.html) |

建议 32 GB 以上内存，模型盘留出 23 GB。标准 GGUF 模型和组件约 17.4 GB，客户端安装后按需下载。[查看校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.7.0/SHA256SUMS)

## 第一次使用智能检索

1. 打开 Mac 的「个人专业知识库」或 Windows 的「个人知识库」，导入一个资料文件夹。以后文件新增、修改、改名、移动或删除时，索引会随同步更新。
2. 回到新对话，直接提问。默认的 **智能检索** 会查找有关资料。选 **仅查知识库** 可限定依据，选 **普通对话** 可跳过查库。
3. 继续追问时，可以沿用上一轮问题。点击回答下的出处，回到 PDF 页或文字段落核对。

### Mac · 查课表

输入「根据我的课表，周三上午上什么课？」。输入框右侧显示全文索引和语义向量的进度，全文索引就绪即可查找。

![Mac 智能检索从演示课表找到课程和出处](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.7.0/macos/docs/images/search.png)

### Windows · 比较两份资料

输入「对比活动安排和志愿者指南，大家分别几点到场？」。输入框下方可选模式和分类。Windows 使用本地关键词索引和常用同义词，最多选取 9 个片段。

![Windows 智能检索对比两份演示资料，点击编号查看出处](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.7.0/windows/docs/answer.png)

**审阅试卷和论文**　写明课程、年份、卷别或文件名，例如「逐题检查秋季天文学试卷 A 卷，和答案对照」。一次最多审阅四份匹配文档，长文会分段汇总，关键结论仍需核对原件。

## 升级与安装

**从 1.6.2 升级**　先退出旧版并备份本机记录，再安装到原位置。沿用模型、对话和资料库，首次启动用已保存的文字建索引，无需重新导入。之前暂停的文件夹可以点「继续导入」。索引和对话未额外加密，请妥善保管。

### 在 Mac 上安装

打开 DMG，将 Muse Glimmer 拖进「应用程序」。双击磁盘中的「使用说明.html」查看离线指南。启动后打开「模型与下载」，选 GGUF 4bit，阅读并同意许可后开始下载。完成后点击「连接模型」。本版未经 Apple 公证。[Mac 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.7.0/macos/README.md)

<img src="https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.7.0/macos/docs/images/first-run.png" width="530" alt="Mac 模型下载向导">

### 在 Windows 上安装

双击 Setup.exe，点击「安装」，在完成页勾选「查看离线图文指南」后点「完成」。在「模型与环境」选 GGUF，建议首次使用 CPU。已有权重可选择原目录，下载补齐后连接模型。安装程序未经商业代码签名。[Windows 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.7.0/windows/docs/guide.md)

![Windows 模型下载向导](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.7.0/windows/docs/setup.png)

## 测试范围

Mac 在 Apple 芯片上验证了本地模型问答和出处。Windows 在 GitHub 的 Windows 2025 环境验证了安装、界面、索引更新、断点续导、批量移除、小型 GGUF 推理和卸载。Windows 完整 30B 模型的性能、视觉与显卡兼容性仍待实机验证。截图均使用演示资料，两端的资料库与对话各自保存在本机。
