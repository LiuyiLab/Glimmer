# 两个平台的构建与发布

根目录提供共同的隐私检查、发布说明和 GitHub Actions 配置。两个客户端保留独立的界面、推理进程和本地数据格式。第一次克隆后按 [隐私检查](../PRIVACY.md) 启用本地钩子。

## macOS

在 Apple 芯片 Mac 上准备 Xcode 命令行工具和 Pandoc。进入 [macos](../macos/) 目录，按[编译与测试说明](../macos/docs/build.md)执行构建。DMG 和校验文件保存在 macos/dist，离线指南在镜像内。

## Windows

在 Windows x64 上准备 .NET 10 SDK、Python 3、PowerShell 7 和 Inno Setup 6。先在根目录完成隐私检查，再进入 windows 目录。所用测试素材为公开的小型 GGUF 和字体，均有固定摘要。

~~~powershell
python privacy_scan.py
python privacy_scan.py --history
Set-Location windows
./test-runtime.ps1
dotnet build -c Release -o out/build
./package.ps1
~~~

完整的自动测试和依赖版本见 [Windows 工作流](../.github/workflows/windows.yml)。安装测试使用临时目录，请在独立的测试机上运行。自动化检查会实际安装和卸载程序，并使用小型测试模型验证流式推理。

## 发布

普通提交只做构建和测试。维护者可手动运行 Windows 工作流并选择创建发布草稿。草稿包含 Windows 安装包和离线指南，需补齐同一提交对应的 Mac DMG、离线指南和统一 SHA256SUMS，核对附件摘要后再发布。后续版本须同步更新版本号、文件名和发布链接。

清理工作流按工作流、分支和触发方式区分运行记录。相同的失败任务通过后才会删除早先的失败记录。构建和发布包的隐私检查为两端共用。
