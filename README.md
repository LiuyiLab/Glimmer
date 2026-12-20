<p align="center"><img src="https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/icon.png" width="96" alt="Muse Glimmer 应用图标"></p>
<h1 align="center">Muse Glimmer for Mac</h1>
<p align="center">在 Mac 上读文档、查资料、分析视频画面和长文</p>
<p align="center"><b>中文版 1.3.1</b> · Apple 芯片 · macOS 14+</p>

<p align="center"><a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.3.1/Muse-Glimmer-1.3.1-arm64.dmg"><b>下载 Mac 安装包 · DMG ↓</b></a></p>
<p align="center"><a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/tag/v1.3.1">版本说明</a> · <a href="docs/setup.md">安装排障</a> · <a href="https://github.com/LiuyiLab/Muse-Glimmer-Mac/issues">反馈问题</a></p>

![Muse Glimmer 主窗口，左侧为历史对话，中间为润色文稿、拆分镜头、分析图片三个入口](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/home.jpg)

Muse Glimmer for Mac 是一款非官方桌面客户端。它用 llama.cpp 在本机运行 **Muse Glimmer 1.5 30B**，无需填写云端 API 密钥。1.3.1 改进了长文信息提取和中英文扫描件识别。已有 GGUF 模型可直接复用。

[下载带全部截图的离线图文指南](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.3.1/Muse-Glimmer-1.3.1-Guide.html) · 下载后用浏览器打开，图片已嵌入文件。

> **下载前请确认**　DMG 包含客户端、安装工具和图文说明。首次安装 GGUF 标准版约需 17.4 GB，加速版约需 19.3 GB。建议准备 32 GB 以上统一内存，并留出 23 GB 磁盘空间。当前版本未经 Apple 公证。

## 图形化安装指南

### 1　下载并拖入「应用程序」

点击 [下载 Mac 安装包](https://github.com/LiuyiLab/Muse-Glimmer-Mac/releases/download/v1.3.1/Muse-Glimmer-1.3.1-arm64.dmg)。在「下载」文件夹双击 **Muse-Glimmer-1.3.1-arm64.dmg**，把窗口中的 **Muse Glimmer.app** 拖到同一窗口的 **Applications（应用程序）** 文件夹。等复制完成，双击「使用说明.html」可查看离线图文指南。建议把说明拖到桌面保存，再推出安装磁盘。

![访达中的安装窗口。把蓝色星光图标拖到 Applications 文件夹](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/install.png)

从访达的「应用程序」打开 **Muse Glimmer**。升级前请先退出旧版并备份对话。已有模型可以复用。

> **如果 macOS 提示无法验证开发者**　本版采用临时签名，未经 Apple 公证。确认文件来自本项目且你信任此版本后，打开「系统设置 → 隐私与安全性」，找到 Muse Glimmer，点「仍要打开」并按系统提示确认。若提示文件已损坏，请停止安装并重新下载。

### 2　选 GGUF，开始下载

首次打开会出现「模型与下载」。想直接聊天，请保留 **GGUF 4bit** 和向导推荐的 DFlash 设置。INT4 和 BF16 只提供下载，需另配引擎。

<p align="center"><img src="https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/first-run.png" width="566" alt="首次使用时，模型与下载窗口显示待下载大小、条款勾选框和开始下载按钮"></p>

- 初次安装时，橙色的「缺少可执行的 llama.cpp b13526」表示引擎还未安装，客户端会一起下载。
- 点击「模型许可与使用政策」阅读条款。若同意，勾选「我已阅读并同意」，再点右侧的 **「开始下载」**。图中尚未勾选，所以按钮为灰色。
- 保持应用打开，等待下载和校验完成。需要中断时点「暂停」，之后选择相同配置，点「继续下载」。续传需要下载服务器支持。

### 3　看到绿色提示，连接模型

如果已经安装过模型，可直接点「重新检测」。看到绿色的「组件初检通过」后，点右下角的 **「连接模型」**。已有文件无需重复下载。如需完整检查，可阅读并同意条款后点「校验文件」。

<p align="center"><img src="https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/guide.png" width="566" alt="组件初检通过后，右下角显示蓝色的连接模型按钮"></p>

### 4　发送第一条消息

等聊天窗口顶部的圆点变绿，显示「本地就绪」或「已连接现有服务」。在底部输入 **请只回答数字，1 加 1 等于几？**，点击右下角的向上箭头。收到「2」，就完成了第一次本机对话。

![首次对话实测，顶部显示本地就绪，模型回答 2](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/first-chat.jpg)

以后要查看下载进度、重新检测或更改加速选项，可从主窗口左下角打开「环境检测与使用向导」。切换 DFlash 后，已运行的服务需要重启才能生效。

## 这台 Mac 能运行吗？

| 项目 | 1.3.1 的要求与限制 |
| --- | --- |
| 芯片和系统 | Apple 芯片、Metal、macOS 14 或更新版本。没有 Intel 版 |
| 统一内存 | 低于 20 GB 时向导阻止自动加载。20 至 31 GB 可能吃紧，建议 32 GB 以上 |
| 存储 | GGUF 建议预留 23 GB。其他格式按向导所示大小另加 2 GB |
| 测试范围 | 已在 Apple 芯片 Mac上完成文字与图片推理。其他机型的速度和可用内存会有差异 |

### 模型怎么选？

| 格式 | 完整下载量 | 适用场景 |
| --- | ---: | --- |
| GGUF 4bit 标准 | 约 17.4 GB | 20–31 GB 统一内存优先考虑，支持文字和图片 |
| GGUF 4bit 加速 | 约 19.3 GB | 32 GB 以上且空间充足时优先推荐，额外加载 DFlash |
| INT4 Safetensors | 约 16.0 GB | 供其他推理环境使用，仅下载 |
| BF16 Safetensors | 约 59.6 GB | 供其他推理环境使用，仅下载，需另留运行内存 |

## 用它做什么

### 导入视频，按时间看画面

点输入框下方的 **「视频」**，选择 Mac 能解码的本地视频，例如 MP4 或 MOV。应用会在六个等长时间段的中点各取一帧，拼成两行，按从左到右、从上到下的顺序标记实际秒数。预览出现后可以修改问题，再点发送。

> 试试「按时间顺序描述变化，列出每一处变化对应的采样时间。只写画面里能确认的内容。」

![视频抽帧实测，六帧画面依次呈红、绿、蓝三种颜色，模型给出相同顺序](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/video.jpg)

**适用范围**　这是画面抽样，可能漏掉短暂动作，不能据此确定准确的事件时间。应用不转写音轨，也不生成视频。建议先裁出关心的片段。历史记录保存抽帧拼图和提问，不复制整段视频。

### 读取 PDF 和 Word

从侧栏打开 **「本地知识库」**，或在输入框下方点 **「文档与长文」**。点「导入文档」，可一次选择多份 PDF、DOCX、DOC、UTF-8 TXT 或 Markdown 文件。点选文档可预览开头，查看提取的字数和段数。

<p align="center"><img src="https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/library.png" width="580" alt="导入扫描件后在知识库预览识别文字并核对活动编号 7391"></p>

PDF 优先读取文字层。整页没有可提取文字时，客户端会在本机用更高分辨率识别中英文，并对英文行再做比对。升级后请重新导入需要重新识别的扫描件，已入库的文字保持原样。请对照原件核实数字和专名。Word 提取正文，不保留原排版。复杂表格、插图和混合扫描页可能缺失信息。请使用允许复制、未加密的文档。

### 用本地知识库查资料

在搜索框输入关键词可直接查看匹配段落。清空搜索框，选中一份资料后点「仅查此文」，或点「全库问答」跨文件提问。回到对话后，尽量使用原文中的关键词。

> 例如「书店活动的场地在哪里？只写场地名。」

![从全库检索出活动方案第 1 段，回答为二楼阅览室](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/answer.jpg)

应用按关键词匹配最多三个段落，在问题下方标出送给模型的文件名、段号，PDF 还会标页码。这些标记便于核对原文，不能证明回答一定正确。没有匹配时请换用更短的关键词。点击「取消引用」恢复普通聊天。

### 处理全文或粘贴长文

选中文档点 **「处理全文」**，或在「粘贴长文」中粘贴材料，选「本次处理全文」。需要反复使用时可选「保存到知识库」。返回输入框，写下任务再发送，留空发送则默认总结。

> 例如「提取开篇与末尾两个登记代号。只写两个数字。」

![处理全文后提取出开篇和末尾的登记代号 5827 和 9614，下方可展开核对原文摘录](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/long.jpg)

- **提取编号**　试试「列出所有编号」或「提取开篇与末尾两个登记代号。只写两个数字。」明确匹配时会显示「原文提取」，并保留前导零。附带筛选、比较等复杂要求时交给模型处理。
- **总结长文**　能放进模型上下文的材料会整篇送入。更长的材料按组汇总，并把与问题相关的原句交给模型复核。生成时可查看进度或停止。
- **核对结果**　点回答下方的「核对原文摘录」，检查数字、日期和结论。摘录按规则选取并去重，随对话保存在本机。摘要和摘录都可能遗漏细节，重要信息请回查原件。

知识库和全文问答按当次问题独立处理，追问时请写清主题。长文只在当前对话临时引用，切换对话后需重新选择。直接发到普通输入框的纯文字超过 4800 个 UTF-8 字节时会自动按长文总结，指定任务请使用「粘贴长文」。

### 把一句情节拆成三个镜头

在新对话点「拆分镜头」，输入场景和时长。下面这次演示只给了模型一行故事。

> 用三个镜头拍出「书店打烊，最后一位客人留下了一封信」。每行写时长、景别和动作，共 12 秒，不加旁白。

![本机模型把书店打烊的场景拆为全景、中景和特写](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/story.jpg)

模型给出了三个各 4 秒的镜头，也写出了「最后一盏灯熄灭」和「灯还亮着」的矛盾。可以接着问「让收银台的灯始终亮着，客人离店后再落下卷帘门，重写这三个镜头」。拍摄前仍需检查动作和光线是否连贯。

### 带着图片提问

点「添加图片」，选一张图，再说明要关注什么。这里用客户端自己的图标，要求模型只描述配色和形状。未输入文字时直接发送图片，客户端会请模型描述它。

![图片问答实测，模型描述蓝色渐变背景与两枚四角星](https://cdn.jsdelivr.net/gh/LiuyiLab/Muse-Glimmer-Mac@771f14c46cc2f54ef351a095bd426293d6e5b197/docs/images/vision.jpg)

### 保留一份可以接着写的草稿

点「润色文稿」后粘贴原文，补充「保留人名、时间和数字，仅修改重复表达」。回复下方的「复制」可带走单条回答。右上角的导出按钮可保存整段对话的文本，图片位置会标为「[图片]」。

| 想做的事 | 操作 |
| --- | --- |
| 发送 / 换行 | 回车或 ⌘↩ 发送，⇧↩ 换行 |
| 开始另一个主题 | ⌘N 新建对话，已有草稿自动保存在本机 |
| 找回记录 | 左栏搜索标题，右键可重命名或移至废纸篓 |
| 检查模型 | 左下角打开「环境检测与使用向导」 |

### 为什么在 Mac 本地运行？

模型与引擎下载完成后，断网也可以读资料、做 OCR、查知识库和写作。使用客户端自带的本机运行方式，文稿和问题在这台 Mac 上处理，无需云端 API 密钥，也没有按次或按字数收取的推理费。适合反复整理长稿、会议记录或内部资料。

运行时会占用统一内存、磁盘和电量。处理速度取决于芯片、可用内存和材料长度。记录未额外加密，使用已有本机服务前请确认它可信。

## 数据存在哪里？

- **本地知识库**　导入的文字副本保存在本机记录文件夹内的 Knowledge 子目录，未额外加密。点文档旁的废纸篓可删除库中副本。原文件、对话中的提问和回答仍会保留。

- **对话、原文摘录、草稿、图片副本**　保存在 `~/Library/Application Support/Muse Glimmer/Chats`，未额外加密。侧栏「本机记录文件夹」可打开。卸载应用会保留这些文件。
- **模型和引擎**　默认位于 `~/Models/Muse-Glimmer-1.5-30B-GGUF`，其他格式保存在各自独立目录。下载器访问 GitHub 和 Hugging Face，核验下载文件的 SHA-256。
- **本机服务**　客户端连接 `127.0.0.1:18751`。若已有同名模型服务会复用它，请确认该服务可信。退出时只停止客户端自己启动的服务。

下载中断、校验失败、端口冲突或需要迁移记录，请查阅[安装与排障手册](docs/setup.md)。

## 开发与许可

[开发者编译与测试说明](docs/build.md)

客户端采用 [MIT 许可](LICENSE)。项目与模型和引擎提供方无官方关联。模型及 [llama.cpp b13526](https://github.com/ggml-org/llama.cpp/releases/tag/b13526) 分别适用各自的许可和使用条款。
