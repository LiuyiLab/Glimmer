## Muse Glimmer 2.1.1 · macOS 和 Windows

同步文件夹后，新对话默认查找本机资料，不用每次手选全库。**只下载自己电脑对应的一个安装包。**

| 电脑 | 安装程序 | 图文说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 14+ | **[下载 Mac 版 DMG](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v2.1.1/Muse-Glimmer-2.1.1-arm64.dmg)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v2.1.1/Muse-Glimmer-2.1.1-Guide.html) |
| Windows 10 2004+ · x64、AVX2 | **[下载 Windows 预览版 EXE](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v2.1.1/Muse-Glimmer-2.1.1-Windows-x64-Setup.exe)** | [离线指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v2.1.1/Muse-Glimmer-2.1.1-Windows-Guide.html) |

建议 32 GB 以上内存，模型盘留出 23 GB。标准 GGUF 模型和组件约 17.4 GB，客户端安装后按需下载。[查看校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v2.1.1/SHA256SUMS)

## 2.1.1　查看无法读取和重复的文件

在知识库选择「无法读取」查看文件名、路径和失败原因。单选可以指定分类、预览、打开原件或定位文件夹。多选后可批量重新识别。加密或损坏的文件可能无法显示正文。

在启用同步的文件夹里修复原件后，软件会自动重试。成功后按已指定的分类建立索引。「未分类」只统计有可用正文、尚未归类的资料。「重复文件」单列，副本不重复计入全部资料。

![Mac 无法读取列表，使用虚构资料](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/macos/docs/images/review.png)

## 2.1　让本机模型学习你的分类方式

1. **打开当前知识库，点「自动分类」。** 客户端从本库已分类资料学习，比较来源文件夹、文件名和正文摘要。使用已保存的文字，无需打开原件、重新导入或下载聊天模型。
2. **核对主题建议。** 右侧显示建议依据。优先看已勾选的项目，可逐条取消。已有分类的调整默认不选。
3. **可选「选中目录归组」。** 对主题把握不足的资料，按导入文件夹下的第一层子目录建组。例如「资料 / 教学 / 春季 / 笔记」归到「目录 · 教学」。直接位于导入根目录的文件使用根目录名。没有来源路径的资料可能仍需手动整理。
4. **确认应用。** 只更新当前库的分类标签，磁盘文件保留原位。目录组不参与学习。复查时可用「移动到」更正标签。

分类模型在本机内存中建立，按目录、标题和正文分别计算 TF-IDF 相似度，综合最相近的 7 份样本投票。正文摘要从开头、中段和结尾摘取。文种规则另行核对标题、目录和正文。已有标签可能有误，请在应用前复核。

![Mac 自动分类与目录归组，使用演示资料](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/macos/docs/images/organize.png)

## 边导入，边查资料

**升级现有资料库**　退出旧版后在原位置更新。已使用 1.8 或 2.0 的用户直接打开原知识库即可，无需重新导入文件夹或下载模型。点「新建知识库」可以把教学、科研和临床资料分开管理。

**导入大量资料**　先列文件名，后台分批提取正文、更新索引。先搜文件名，待正文处理后再查内容。扫描件识别需要更多时间。只同步当前库已关联的文件夹，监听变化并定期复查，未变化的已收录资料复用原有内容。

**Mac**　单击选中文件，按空格快速查看。双击文件或点右侧箭头打开原件，点文件夹图标在访达中选中它。

![Mac 知识库和文件操作](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/macos/docs/images/libraries.png)

**Windows**　选中文件后按空格预览已提取的文字，再按空格关闭。双击文件或点「打开原件」，点「所在文件夹」在资源管理器中选中原件。导入期间可搜索列表，完成后再进行模型问答。

![Windows 资料列表与预览](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/windows/docs/library.png)

### 从文件名查到正文

**只查你选过的范围**　新对话默认开启「智能混合检索」。先查已导入的资料，再用 Mac 的 Spotlight 或 Windows Search 补查已关联的本机文件夹。系统索引不可用时会尝试按文件名查找。未授权目录不参与补查。暂停同步或批量移除后，相关路径不再补查，已入库的内容仍按资料库范围检索。

**Excel 与 PowerPoint**　支持 XLS、XLSX、PPT、PPTX。按工作表与行、幻灯片顺序提取文字，点击出处核对。按需命中的文件不会整份加入资料库，引用片段会随对话保存在本机。新关联目录同步这些格式，旧目录默认按需查找，可点「同步表格与幻灯片」启用批量导入。

**自动分类**　先识别文件名和开头文种，新增会议与活动、课表与教务、考试与题库、行政与事务、临床资料。单独出现 DOI 不会被当作论文证据。请核对结果，尤其是跨学科资料。

**检索边界**　按需补查每次最多尝试 6 份候选文件，每份不超过 32 MB，有时间上限。指定分类、全文审阅与「仅查知识库」只使用入库资料。若未命中，可输入准确文件名或启用同步。读取表格中的已存值，不执行宏，不刷新公式。纯图片幻灯片、图表图形、加密文件和部分旧版格式可能没有可读文字。

## 第一次使用智能混合检索

1. 打开 Mac 的「个人专业知识库」或 Windows 的「个人知识库」，导入一个资料文件夹。以后文件新增、修改、改名、移动或删除时，索引会随同步更新。
2. 回到新对话，直接提问。默认的 **智能混合检索** 会查找有关资料。选 **仅查知识库** 可限定依据，选 **普通对话** 可跳过查库。
3. 继续追问时，可以沿用上一轮问题。点击回答下的出处，回到 PDF 页或文字段落核对。

### Mac · 查课表

输入「查找星云课表，第 3 行的教室编号和座位数分别是什么？」。输入框右侧显示全文索引和语义向量的进度，全文索引就绪即可查找。

![Mac 智能混合检索从 Excel 和课程说明找到教室、座位数和出处](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/macos/docs/images/search.png)

### Windows · 比较两份资料

输入「对比活动安排和志愿者指南，大家分别几点到场？」。输入框下方可选模式和分类。Windows 使用本地关键词索引和常用同义词，最多选取 9 个片段。

![Windows 智能混合检索对比两份演示资料，点击编号查看出处](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/windows/docs/answer.png)

**审阅试卷和论文**　写明课程、年份、卷别或文件名，例如「逐题检查秋季天文学试卷 A 卷，和答案对照」。一次最多审阅四份匹配文档，长文会分段汇总，关键结论仍需核对原件。

## 升级与安装

**从 1.6.2 升级**　先退出旧版并备份本机记录，再安装到原位置。沿用模型、对话和资料库，首次启动用已保存的文字建索引，无需重新导入。之前暂停的文件夹可以点「继续导入」。索引和对话未额外加密，请妥善保管。

### 在 Mac 上安装

打开 DMG，将 Muse Glimmer 拖进「应用程序」。双击磁盘中的「使用说明.html」查看离线指南。启动后打开「模型与下载」，选 GGUF 4bit，阅读并同意许可后开始下载。完成后点击「连接模型」。本版未经 Apple 公证。[Mac 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v2.1.1/macos/README.md)

<img src="https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/macos/docs/images/first-run.png" width="530" alt="Mac 模型下载向导">

### 在 Windows 上安装

双击 Setup.exe，点击「安装」，在完成页勾选「查看离线图文指南」后点「完成」。在「模型与环境」选 GGUF，建议首次使用 CPU。已有权重可选择原目录，下载补齐后连接模型。安装程序未经商业代码签名。[Windows 分步图解](https://github.com/LiuyiLab/Muse-Glimmer/blob/v2.1.1/windows/docs/guide.md)

![Windows 模型下载向导](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v2.1.1/windows/docs/setup.png)

## 测试范围

Mac 在 Apple 芯片上验证了本地模型问答和出处。Windows 在 GitHub 的 Windows 2025 环境验证了安装、界面、索引更新、断点续导、批量移除、小型 GGUF 推理和卸载。Windows 完整 30B 模型的性能、视觉与显卡兼容性仍待实机验证。截图均使用演示资料，两端的资料库与对话各自保存在本机。
