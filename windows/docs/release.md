## Windows x64 1.8.0 预览版

适用于支持 AVX2 的 Windows 10 2004 及以上 x64 电脑。建议 Windows 11、32 GB 内存、模型盘留出 23 GB。

**[下载安装程序 EXE](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.8.0/Muse-Glimmer-1.8.0-Windows-x64-Setup.exe)**　·　[离线图文指南](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.8.0/Muse-Glimmer-1.8.0-Windows-Guide.html)　·　[校验文件](https://github.com/LiuyiLab/Muse-Glimmer/releases/download/v1.8.0/SHA256SUMS)

1. 双击 EXE，点击「安装」，勾选「查看离线图文指南」后点「完成」。安装包自带桌面运行环境，未做商业代码签名。
2. 进入「模型与环境」，建议保留 GGUF 4bit 和 CPU。选好目录，阅读并同意上游条款后点「开始下载」。标准组件约 17.4 GB，已有相同文件可校验复用。
3. 校验成功后点「连接模型」，看到绿色「本地就绪」即可对话。点「附件」阅读文档，或在「个人知识库」导入文件夹。

![模型与环境示例](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.8.0/windows/docs/setup.png)

## 直接在聊天里查资料

新对话默认「智能混合检索」。同步文件夹时建立本地索引。直接问「两份文件的集合时间相差多久？」，点击回答下的出处核对原文。想限定依据就选「仅查知识库」，不需要查库时选「普通对话」。逐题审阅时请写明年份、课程和卷别，一次最多四份。

从 1.6.2 升级前先退出并备份。原模型、对话和资料沿用，首次用已保存的文字建索引，不必重新导入。

## 暂停、续导与批量移除

**本地自动分类**　导入文件夹时默认勾选。先看标题，再按提取的开头文字匹配会议与活动、课表与教务、考试与题库、行政与事务、临床资料、指南与共识、综述与荟萃分析、量表与评估、科研项目、教学资料、书籍与教材、研究论文。未命中时使用输入的分类。取消勾选可将整个目录归入指定分类。旧目录保留原分类，点「更改分类」可切换模式，使用已存索引整理。可在批量移除页面按类别筛选，或在问答时选择范围。

**增量同步**　先检查目录和文件信息，只为本轮需处理的文件计数，剩余数包含当前文件。同名且内容一致的新副本会跳过。重启后仍会记住重复项、手动跳过项和失败项。文件变化或重复项对应的原件失效后会重新核对。未改动的文件不会因提问而重新计算全文校验值。

**查看进度**　资料按文件逐份保存。底部显示当前文件序号、名称和 PDF 页码。遇到耗时过长的扫描件，可以点「跳过此文件」。文档解析连续 90 秒没有进展时，程序会跳过这一份，继续处理后面的文件。同步结束后检查提示，文件修改后会自动重试。若只调整了权限或 OCR 组件，可点「重试失败项」。

![底部显示文件进度、PDF 页码和跳过按钮](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.8.0/windows/docs/import.png)

**暂停与继续**　点「停止并保留进度」。退出并重新打开客户端后，进入「个人知识库」点「继续导入」。暂停期间自动同步也停止，仍可使用已经保存且原文件未改动的资料。继续时会核对目录，已完成且未修改的资料会跳过，未完成的文件从头处理。

![暂停后，顶部显示继续导入，已完成的资料仍在列表中](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.8.0/windows/docs/resume.png)

**批量移除**　点「批量移除」，可按分类、路径或文件名筛选。逐项勾选或点「全选当前列表」，核对底部数量，再点「移除所选」并确认。更改筛选条件会清空勾选。

![勾选文档后核对数量，点击右下角的移除所选](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.8.0/windows/docs/bulk.png)

原文件和历史对话中的引用保留。已移除的路径在同步时会被跳过。要重新收录，先完成当前导入，再断开该文件夹并重新添加。这样会重建整个文件夹的索引，同时清除该目录的所有排除记录。

**多份文档一起问**　按文件夹归类，自动同步目录变化，跨文档检索和回答。点击回答下方的资料编号定位 PDF 页或文字段落。

![点击编号查看出处，使用演示资料](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer/v1.8.0/windows/docs/answer.png)

[完整使用步骤和常见问题](https://github.com/LiuyiLab/Muse-Glimmer/blob/v1.8.0/windows/docs/guide.md) · [模型与许可](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF)

**验证范围**　Windows 自动构建、安装和小型 GGUF 实际推理测试。完整 30B 在用户电脑上的速度、内存占用、视觉与视频推理尚待实机验证。Vulkan 和 DFlash 为实验选项。扫描页识别与视频解码依赖系统组件。图中对话为演示资料。请核对重要结论。
