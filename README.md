<p align="center"><img src="windows/icon.png" width="84" alt="Glimmer"></p>
<h1 align="center">Glimmer</h1>
<p align="center">在电脑上读文档、看图片、对比多份资料，点击回答中的出处回到原文。</p>
<p align="center"><b>中文桌面客户端 2.2.2</b>　·　macOS 和 Windows　·　本地推理　·　MIT 开源</p>

| 选择你的电脑 | 下载安装包 | 第一次使用 |
| :--- | :--- | :--- |
| **Mac** · Apple 芯片，macOS 14 或以上 | **[下载 DMG ↓](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-arm64.dmg)** | [图文安装](macos/README.md) · [离线指南](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Guide.html) |
| **Windows 预览版** · Windows 10 2004 或以上，x64、AVX2 | **[下载 EXE ↓](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Windows-x64-Setup.exe)** | [图文安装](windows/docs/guide.md) · [离线指南](https://github.com/LiuyiLab/Glimmer/releases/download/v2.2.2/Glimmer-2.2.2-Windows-Guide.html) |

[发布说明与校验文件](https://github.com/LiuyiLab/Glimmer/releases/tag/v2.2.2)　·　[观看 2 分 54 秒演示](https://liuyilab.github.io/Glimmer/?demo=1.6)　·　[反馈问题](https://github.com/LiuyiLab/Glimmer/issues)

> **更名说明**　桌面客户端已从 Muse Glimmer 更名为 Glimmer，图标不变。[旧版安装包](https://github.com/LiuyiLab/Glimmer/releases/tag/v2.2.1)和演示仍使用旧名。已有模型、对话和知识库可以继续使用。Mac 用户升级后请核对 [MCP 程序路径](docs/mcp.md)。

> **下载前确认**　安装包不含模型。建议至少 32 GB 内存，模型盘预留 23 GB。默认 GGUF 4bit 含视觉组件，首次下载约 17.4 GB。已有模型可直接沿用。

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

## 2.1.1　管理无法读取和重复的文件

本次更新沿用 Muse Glimmer 1.5 30B 和 2.1 的本地分类器，无需重新下载模型或重新导入已有资料。

**管理同步文件夹中的异常文件**　「全部资料」包含已建立索引的资料和无法读取的文件。「未分类」只列出已有正文、尚未归类的资料。「重复文件」单独显示，不计入总数。未读到的正文不参与问答。

选择「无法读取」，按文件名、路径或失败原因筛选。选中一份后按空格预览，或点击「打开原件」「所在文件夹」。加密或损坏的文件可能无法预览。可先指定分类，修复原件后，启用同步的文件夹会自动重试。也可选中一份重新识别，或多选后批量重试。无需重新导入整个目录。

![示例文件状态与操作](macos/docs/images/review.png)

## 2.1　让本机模型学习你的分类方式

1. **打开当前知识库，点「自动分类」。** 客户端从本库已分类资料学习，比较来源文件夹、文件名和正文摘要。使用已保存的文字，无需打开原件、重新导入或下载聊天模型。
2. **核对主题建议。** 右侧显示建议依据。优先看已勾选的项目，可逐条取消。已有分类的调整默认不选。
3. **可选「选中目录归组」。** 对主题把握不足的资料，按导入文件夹下的第一层子目录建组。例如「资料 / 教学 / 春季 / 笔记」归到「目录 · 教学」。直接位于导入根目录的文件使用根目录名。没有来源路径的资料可能仍需手动整理。
4. **确认应用。** 只更新当前库的分类标签，磁盘文件保留原位。目录组不参与学习。复查时可用「移动到」更正标签。

分类模型在本机内存中建立，按目录、标题和正文分别计算 TF-IDF 相似度，综合最相近的 7 份样本投票。正文摘要从开头、中段和结尾摘取。文种规则另行核对标题、目录和正文。已有标签可能有误，请在应用前复核。

![Mac 自动分类与目录归组，使用演示资料](macos/docs/images/organize.png)

## 边导入，边查资料

**升级现有资料库**　退出旧版后在原位置更新。已使用 1.8 或 2.0 的用户直接打开原知识库即可，无需重新导入文件夹或下载模型。点「新建知识库」可以把教学、科研和临床资料分开管理。

**导入大量资料**　先列文件名，后台分批提取正文、更新索引。先搜文件名，待正文处理后再查内容。扫描件识别需要更多时间。只同步当前库已关联的文件夹，监听变化并定期复查，未变化的已收录资料复用原有内容。

**Mac**　单击选中文件，按空格快速查看。双击文件或点右侧箭头打开原件，点文件夹图标在访达中选中它。

![Mac 知识库和文件操作](macos/docs/images/libraries.png)

**Windows**　选中文件后按空格预览已提取的文字，再按空格关闭。双击文件或点「打开原件」，点「所在文件夹」在资源管理器中选中原件。导入期间可搜索列表，完成后再进行模型问答。

![Windows 资料列表与预览](windows/docs/library.png)

### 从文件名查到正文

**只查你选过的范围**　新对话默认开启「智能混合检索」。先查已导入的资料，再用 Mac 的 Spotlight 或 Windows Search 补查已关联的本机文件夹。系统索引不可用时会尝试按文件名查找。未授权目录不参与补查。暂停同步或批量移除后，相关路径不再补查，已入库的内容仍按资料库范围检索。

**Excel 与 PowerPoint**　支持 XLS、XLSX、PPT、PPTX。按工作表与行、幻灯片顺序提取文字，点击出处核对。按需命中的文件不会整份加入资料库，引用片段会随对话保存在本机。新关联目录同步这些格式，旧目录默认按需查找，可点「同步表格与幻灯片」启用批量导入。

**自动分类**　先识别文件名和开头文种，新增会议与活动、课表与教务、考试与题库、行政与事务、临床资料。单独出现 DOI 不会被当作论文证据。请核对结果，尤其是跨学科资料。

**检索边界**　按需补查每次最多尝试 6 份候选文件，每份不超过 32 MB，有时间上限。指定分类、全文审阅与「仅查知识库」只使用入库资料。若未命中，可输入准确文件名或启用同步。读取表格中的已存值，不执行宏，不刷新公式。纯图片幻灯片、图表图形、加密文件和部分旧版格式可能没有可读文字。

| 想做什么 | 选择哪种模式 |
| --- | --- |
| 直接提问，继续追问「那在哪里上课？」 | **智能混合检索**（默认）会查找相关资料，必要时结合上一轮问题。 |
| 核对论文、查原文或限定分类 | **仅查知识库**要求有资料依据，未命中时提示补充关键词。 |
| 写作、翻译，跳过查库 | **普通对话**。如果也想清空上文，请先新建对话。 |

### Mac　把表格与课程说明一起读

![Mac 智能混合检索从两份资料查到教室编号和座位数，点击出处可核对原文](macos/docs/images/search.png)

### Windows　对比两份文件

![Windows 智能混合检索对比集合时间，答案下方可点击两个出处](windows/docs/answer.png)

**审阅试卷或论文**　试试「逐题检查秋季天文学试卷 A 卷，和答案对照」。一次自动审阅最多四份匹配文档。长文会分段汇总，出处指向命中片段，请核对关键数字和原题。

**从 1.6.2 升级**　先备份本机记录，退出旧版后安装到原位置。沿用已有模型、对话和资料。首次打开会使用已保存的文字建立搜索索引，无需重新导入。之后按文件变化更新，未完成的导入仍可点「继续导入」。

## 文件夹同步和本地自动分类

- **减少重复读取**　先核对目录和文件信息，只处理变化项。已识别的同名重复副本、失败项和手动跳过项在重启后仍有记录。原件变化会重新核对，修复权限后也可点「重试失败项」。
- **看清本轮进度**　首次导入、断点续导和增量同步分别提示。序号只统计本轮需要处理的文件，剩余数包含正在处理的这一份。
- **按资料类型分类**　根据标题和已有正文开头的关键词分为会议与活动、课表与教务、考试与题库、行政与事务、临床资料、指南与共识、综述与荟萃分析、量表与评估、科研项目、教学资料、书籍与教材、研究论文。全程本地运行，分类结果可复核。

| Mac | Windows |
| --- | --- |
| 在「全部资料」导入。可关闭「导入时自动分类」，或单独整理原有的未分类资料。 | 导入文件夹时勾选「本地自动分类」。已有目录可点「更改分类」启用。 |

![Mac 自动分类示例，均为演示资料](macos/docs/images/classify.png)


## 暂停、续导和批量移除

1. **遇到慢文件**　查看底部的文件序号和 PDF 页码，点「跳过此文件」先处理其余资料。
2. **下次接着导入**　点「停止并保留进度」，重启后在资料库点「继续导入」。完成且未修改的文件会跳过。断点按文件保存，未完成的文档从头读取。
3. **批量移除**　筛选后逐项勾选，或点「全选当前列表」。核对数量后点「移除所选」并确认。只清理库内副本，原文件和历史引用保留。关联期间不再自动导入已移除的路径。

| Mac · 继续导入 | Windows · 批量移除 |
| --- | --- |
| ![Mac 资料库暂停后继续](macos/docs/images/resume.png) | ![Windows 筛选并批量移除](windows/docs/bulk.png) |


## 第一次使用

**Mac**　打开 DMG，把 Glimmer 拖到「应用程序」，再从「应用程序」启动。**Windows**　双击 Setup.exe，点击「安装」，勾选「查看离线图文指南」后点「完成」。两端均可在应用内完成设置。

| macOS · 模型与下载 | Windows · 模型与环境 |
| :---: | :---: |
| <img src="macos/docs/images/first-run.png" width="360" alt="Mac 模型向导"> | <img src="windows/docs/setup.png" width="470" alt="Windows 模型向导"> |

1. 选择 **GGUF 4bit**，阅读并同意上游条款，再点「开始下载」。已有同版本权重时保留文件原名，按各平台指南选择或放到对应目录。
2. 等待校验完成，点「连接模型」。看到绿色就绪提示后，试着输入「请只回答数字，1 加 1 等于几？」
3. 选择附件分析单个文件，或在「个人知识库」导入资料文件夹，按项目归类。

## 比较多份资料，核对原文

例如把活动安排和志愿者指南放进同一个分类，问「两份文件要求分别几点到场？请列出时间差和原文出处。」点击回答下方的编号，核对 PDF 对应页或文字段落。文件夹里的资料修改、移动、改名或删除后，知识库会重新同步。

| Mac · 原文定位 | Windows · 知识库分类 |
| :---: | :---: |
| ![Mac 原文查看](macos/docs/images/original.jpg) | ![Windows 资料分类](windows/docs/library.png) |

两端支持 PDF、DOCX、文本、图片和视频抽帧。长文会分段处理，扫描件识别依赖系统组件。两端的检索和原文定位实现不同，重要数字与结论请回到原件核对。截图使用演示资料。

## 康复医学备课演示

[![点击播放康复医学备课演示](macos/docs/images/medical-demo.jpg)](https://liuyilab.github.io/Glimmer/?demo=1.6)

用两份虚构记录和一张扫描计时卡，演示怎样从初评、复评数据回查资料，再整理讲稿和分镜。视频在 Mac 上录制，共 10 个章节，仅用于展示软件操作。

[▶ 在线播放](https://liuyilab.github.io/Glimmer/?demo=1.6)　·　[高清 MP4](https://liuyilab.github.io/Glimmer/medical.mp4)　·　[中文字幕](https://liuyilab.github.io/Glimmer/medical.zh-Hans.srt)

## 两个平台的区别

| 功能 | Mac | Windows 预览版 |
| --- | --- | --- |
| 推理引擎 | Apple 芯片、Metal | 默认 CPU，Vulkan 为实验选项 |
| 知识库 | 全文索引与系统语义向量 | 关键词索引与常用同义词，每次最多选取 9 个片段 |
| 视频分析 | 6 帧画面 | 5 帧画面，依赖系统解码器 |
| 验证范围 | Apple 芯片 Mac 上测试过完整模型 | Windows 自动安装、卸载和小型 GGUF 推理通过，完整 30B 性能、视觉与显卡兼容性待实机验证 |

两端使用 Muse Glimmer 1.5 30B。GGUF 可直接加载，DFlash 需额外下载约 1.9 GB。INT4 和 BF16 Safetensors 仅提供下载，需另配推理环境。Mac 安装包未经 Apple 公证，Windows 安装包未经商业代码签名。请核对下载来源并遵守设备安全策略。

**个人数据**　初次下载访问模型与引擎提供方，问答在本机运行，无需云端 API 密钥。聊天记录和知识库分别保存在各自电脑上，不会因项目合并而跨设备同步。正文索引和聊天未额外加密，请先备份资料，勿在问题反馈中上传个人记录、私密文件或未遮挡的截图。

## 源码与维护

[macOS 源码与指南](macos/) · [Windows 源码与指南](windows/) · [双平台构建](docs/build.md) · [发布前隐私检查](PRIVACY.md) · [历史版本与 Mac 历史安装包](docs/history.md)

非官方客户端，采用 [MIT 许可](LICENSE)。[模型](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF)、[llama.cpp](https://github.com/ggml-org/llama.cpp) 和[其他依赖](windows/NOTICE.md)各自遵循上游许可。
