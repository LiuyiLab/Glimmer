## Windows x64 首个预览版

适用于支持 AVX2 的 Windows 10 2004 及以上 x64 电脑。建议 Windows 11、32 GB 内存、模型盘留出 23 GB。

**[下载安装程序 EXE](https://github.com/LiuyiLab/Muse-Glimmer-Windows/releases/download/v1.6/Muse-Glimmer-1.6-Windows-x64-Setup.exe)**　·　[离线图文指南](https://github.com/LiuyiLab/Muse-Glimmer-Windows/releases/download/v1.6/Muse-Glimmer-1.6-Windows-Guide.html)　·　[校验文件](https://github.com/LiuyiLab/Muse-Glimmer-Windows/releases/download/v1.6/SHA256SUMS)

1. 双击 EXE，点击「安装」，完成后打开客户端。安装包自带桌面运行环境，未做商业代码签名。
2. 进入「模型与环境」，建议保留 GGUF 4bit 和 CPU。选好目录，阅读并同意上游条款后点「开始下载」。标准组件约 17.4 GB，已有相同文件可校验复用。
3. 校验成功后点「连接模型」，看到绿色「本地就绪」即可对话。点「附件」阅读文档，或在「个人知识库」导入文件夹。

![模型与环境示例](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer-Windows/v1.6/docs/setup.png)

**多份文档一起问**　按文件夹归类，自动同步目录变化，跨文档检索和回答。点击回答下方的资料编号定位 PDF 页或文字段落。

![点击编号查看出处，使用演示资料](https://raw.githubusercontent.com/LiuyiLab/Muse-Glimmer-Windows/v1.6/docs/answer.png)

[完整使用步骤和常见问题](https://github.com/LiuyiLab/Muse-Glimmer-Windows/blob/v1.6/docs/guide.md) · [模型与许可](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF)

**验证范围**　Windows 自动构建、安装和小型 GGUF 实际推理测试。完整 30B 在用户电脑上的速度、内存占用、视觉与视频推理尚待实机验证。Vulkan 和 DFlash 为实验选项。扫描页识别与视频解码依赖系统组件。图中对话为演示资料。请核对重要结论。
