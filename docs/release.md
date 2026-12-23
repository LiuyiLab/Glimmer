## Glimmer 2.2.2 · macOS 和 Windows

桌面客户端从 Muse Glimmer 更名为 **Glimmer**，应用图标不变。已有模型、对话和知识库可继续使用，模型名称和本机记录目录保持不变。[上一版 2.2.1](https://github.com/LiuyiLab/Glimmer/releases/tag/v2.2.1) 仍可下载。

- **Mac 升级**　先退出旧版并备份记录，在应用程序中将旧应用改名为 Glimmer.app，再用新应用替换。已接入 Codex 或 WorkBuddy 时，请按 [接入说明](https://github.com/LiuyiLab/Glimmer/blob/main/docs/mcp.md) 核对连接器的程序路径。
- **Windows 升级**　退出旧版后运行安装程序，原安装目录可继续使用，桌面和开始菜单显示 Glimmer。

**只下载自己电脑对应的一个安装包。**

| 电脑 | 安装程序 | 图文说明 |
| --- | --- | --- |
| Apple 芯片 Mac · macOS 14+ | **[下载 Mac 版 DMG](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-arm64.dmg)** | [离线指南](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Guide.html) |
| Windows 10 2004+ · x64、AVX2 | **[下载 Windows 预览版 EXE](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Windows-x64-Setup.exe)** | [离线指南](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Windows-Guide.html) |

建议 32 GB 以上内存，只安装 Muse 时模型盘留出 23 GB。标准 GGUF 模型和组件约 17.4 GB，客户端安装后按需下载。[查看校验文件](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/SHA256SUMS)

## 手动安装与本机检索

| 选择一个模型 | 主文件 | 视觉组件（必需） | 可选 |
| --- | --- | --- | --- |
| Qwen3.5-27B · 文字问答 | [GGUF 16.74 GB](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/Qwen3.5-27B-Q4_K_M.gguf) | [mmproj 928 MB](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/mmproj-F16.gguf) | 无 |
| Muse Glimmer 1.5 30B · 图文 | [GGUF 15.69 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | [mmproj 1.66 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf) | [DFlash 1.88 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) |

**首次离线安装再选一个引擎**　[Mac Apple 芯片](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-macos-arm64.tar.gz) · [Windows CPU](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-cpu-x64.zip) · [Windows Vulkan（实验）](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-vulkan-x64.zip)。保留原名与压缩格式，两个模型可以共用同一平台的引擎。

**手动安装模型**　可在联网设备打开 [下载清单](https://github.com/LiuyiLab/Glimmer/blob/main/docs/models.md)，将一个模型的主文件、对应视觉组件和本平台引擎压缩包放入同一个文件夹，保持文件原名。打开模型向导，选择对应版本，阅读并同意许可。Mac 点「手动安装 → 从文件夹安装」，Windows 先选保存位置，再点「从文件夹安装」。选中下载文件夹，等待校验完成后连接。未下载 DFlash 请取消加速勾选。已有完整文件可复用，下载目录和安装目录不同时请预留复制空间。

**让 Codex 或 WorkBuddy 检索**　按 [MCP 接入说明](https://github.com/LiuyiLab/Glimmer/blob/main/docs/mcp.md) 添加本机连接器。先在 Glimmer 切换到所需知识库，等索引完成。对助手说「请用 glimmer_search 搜索，关键词为本机输入」，在 Glimmer 弹窗中填写真正的关键词。默认只在本机预览，不向助手返回命中、标题、路径或正文。如需分享，选中不超过 360 字，核对并删去敏感信息后再发送。助手可能把你的提问和发送的摘录上传云端。请勿直接在助手中填写敏感词，也不要授予它资料目录、应用数据或屏幕读取权限。

## 2.2　自动切换本地模型与程序计算

**自动选模型**　日常文字问答优先 Qwen3.5-27B。图片、视频画面、精读、文献和带扫描标记的资料优先 Muse Glimmer。只装一种时使用可用模型。切换前先退出上一个由客户端启动的模型，首次提问或切换会多等几秒。外部服务由用户管理。

**安装第二个模型**　在模型向导中选择 Qwen3.5-27B，阅读上游许可后下载并校验。权重和视觉组件约 17.7 GB。已有 Muse 可保留，两种一起安装建议预留 42 GB 磁盘空间和至少 32 GB 内存。安装包不含权重。Windows 请为两个模型选同一个根文件夹，Qwen 文件在 QWEN 子目录。Mac 默认使用个人目录下 Models 中的 Qwen3.5-27B-GGUF 文件夹。

**核对学时**　附上一张文字课表，输入「9月和10月一共多少学时」。程序按日期和节次列明细，跳过汇总行，同日同节只计一次。没有单独学时列时按连续节次折算。个人课表可用「我的课表（学年和学期）」命名，例如「我的课表（2026-2027学年第一学期）」，入库后问「本学期我的课表一共多少学时」。多份同名表请先选定一份。暂不支持按班级、教师、节假日或任意日期范围筛选。扫描图片需先核对文字识别结果，合并单元格或错行可能漏计。

**数字汇总**　直接输入「汇总：12、18、30」，或附上含表头的 Excel 后输入**汇总「人数」列**。程序返回合计、平均值、最大值与最小值。支持 2 至 1000 个同单位十进制数。列名须唯一，中间不要夹空值、单位或文字。只有标明「本机计算」的回答经过程序计算。

## 2.1.1　查看无法读取和重复的文件

在知识库选择「无法读取」查看文件名、路径和失败原因。单选可以指定分类、预览、打开原件或定位文件夹。多选后可批量重新识别。加密或损坏的文件可能无法显示正文。

在启用同步的文件夹里修复原件后，软件会自动重试。成功后按已指定的分类建立索引。「未分类」只统计有可用正文、尚未归类的资料。「重复文件」单列，副本不重复计入全部资料。

![Mac 无法读取列表，使用虚构资料](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/macos/docs/images/review.png)

## 2.1　让本机模型学习你的分类方式

1. **打开当前知识库，点「自动分类」。** 客户端从本库已分类资料学习，比较来源文件夹、文件名和正文摘要。使用已保存的文字，无需打开原件、重新导入或下载聊天模型。
2. **核对主题建议。** 右侧显示建议依据。优先看已勾选的项目，可逐条取消。已有分类的调整默认不选。
3. **可选「选中目录归组」。** 对主题把握不足的资料，按导入文件夹下的第一层子目录建组。例如「资料 / 教学 / 春季 / 笔记」归到「目录 · 教学」。直接位于导入根目录的文件使用根目录名。没有来源路径的资料可能仍需手动整理。
4. **确认应用。** 只更新当前库的分类标签，磁盘文件保留原位。目录组不参与学习。复查时可用「移动到」更正标签。

分类模型在本机内存中建立，按目录、标题和正文分别计算 TF-IDF 相似度，综合最相近的 7 份样本投票。正文摘要从开头、中段和结尾摘取。文种规则另行核对标题、目录和正文。已有标签可能有误，请在应用前复核。

![Mac 自动分类与目录归组，使用演示资料](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/macos/docs/images/organize.png)

## 边导入，边查资料

**升级现有资料库**　退出旧版后在原位置更新。已使用 1.8 或 2.0 的用户直接打开原知识库即可，无需重新导入文件夹或下载模型。点「新建知识库」可以把教学、科研和临床资料分开管理。

**导入大量资料**　先列文件名，后台分批提取正文、更新索引。先搜文件名，待正文处理后再查内容。扫描件识别需要更多时间。只同步当前库已关联的文件夹，监听变化并定期复查，未变化的已收录资料复用原有内容。

**Mac**　单击选中文件，按空格快速查看。双击文件或点右侧箭头打开原件，点文件夹图标在访达中选中它。

![Mac 知识库和文件操作](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/macos/docs/images/libraries.png)

**Windows**　选中文件后按空格预览已提取的文字，再按空格关闭。双击文件或点「打开原件」，点「所在文件夹」在资源管理器中选中原件。导入期间可搜索列表，完成后再进行模型问答。

![Windows 资料列表与预览](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/windows/docs/library.png)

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

![Mac 智能混合检索从 Excel 和课程说明找到教室、座位数和出处](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/macos/docs/images/search.png)

### Windows · 比较两份资料

输入「对比活动安排和志愿者指南，大家分别几点到场？」。输入框下方可选模式和分类。Windows 使用本地关键词索引和常用同义词，最多选取 9 个片段。

![Windows 智能混合检索对比两份演示资料，点击编号查看出处](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/windows/docs/answer.png)

**审阅试卷和论文**　写明课程、年份、卷别或文件名，例如「逐题检查秋季天文学试卷 A 卷，和答案对照」。一次最多审阅四份匹配文档，长文会分段汇总，关键结论仍需核对原件。

## 升级与安装

**从 1.6.2 升级**　先退出旧版并备份本机记录，再安装到原位置。沿用模型、对话和资料库，首次启动用已保存的文字建索引，无需重新导入。之前暂停的文件夹可以点「继续导入」。索引和对话未额外加密，请妥善保管。

### 在 Mac 上安装

打开 DMG，将 Glimmer 拖进「应用程序」。双击磁盘中的「使用说明.html」查看离线指南。启动后打开「模型与下载」，选 GGUF 4bit，阅读并同意许可后开始下载。完成后点击「连接模型」。本版未经 Apple 公证。[Mac 分步图解](https://github.com/LiuyiLab/Glimmer/blob/v2.2.2/macos/README.md)

<img src="https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/macos/docs/images/first-run.png" width="530" alt="Mac 模型下载向导">

### 在 Windows 上安装

双击 Setup.exe，点击「安装」，在完成页勾选「查看离线图文指南」后点「完成」。在「模型与环境」选 GGUF，建议首次使用 CPU。已有权重可选择原目录，下载补齐后连接模型。安装程序未经商业代码签名。[Windows 分步图解](https://github.com/LiuyiLab/Glimmer/blob/v2.2.2/windows/docs/guide.md)

![Windows 模型下载向导](https://raw.githubusercontent.com/LiuyiLab/Glimmer/v2.2.2/windows/docs/setup.png)

## 测试范围

MCP 测试覆盖标准输入输出、权限拒绝、参数限制和资料库隔离。离线安装测试使用小型样例验证校验和防覆盖。Windows 为预览版，未用完整双模型验证所有显卡。图示沿用部分旧版界面。

GitHub 主分支的 Mac 检查仅在未分配到运行机器且有对应容量诊断时最多自动重试 3 次。通过后按工作流和分支核对旧失败记录。同一次运行的尝试历史由 GitHub 保留。
