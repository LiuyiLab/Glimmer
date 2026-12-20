#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
{
cat <<'TEXT'
适用于 Apple 芯片 Mac，需 macOS 14 或更新版本。建议使用 32 GB 以上统一内存，预留 23 GB 磁盘空间。首次安装 GGUF 需下载约 17.4 至 19.3 GB。

**如果正在安装磁盘中阅读**，请先把这份使用说明拖到桌面保存。推出磁盘后，仍可双击查看全文和图片。

<span id="install"></span>
TEXT
sed -n '/^## 图形化安装指南/,/^## 这台 Mac/{ /^## 这台 Mac/d; p; }' README.md |
  sed -E 's/^点击 .*在「下载」文件夹双击/在「下载」文件夹双击/;s/下图右侧的/窗口中的/;s/等复制完成，.*/等复制完成后，保存本说明，再推出安装磁盘。/'
echo '<span id="models"></span>'
sed -n '/^## 这台 Mac/,/^## 用它做什么/{ /^## 用它做什么/d; p; }' README.md
cat <<'TEXT'
<span id="usage"></span>
## 可以用它做什么？

Muse Glimmer 1.5 30B 能理解文字、图片和视频，输出文字。**这版 Mac 客户端支持文字和图片输入**，可写作、翻译、总结材料、解释代码、分析截图和撰写分镜。目前不支持直接导入视频，也不生成图片或视频。

- **整理资料**　粘贴会议记录，输入「按已决定、待确认、下一步三类整理，没有写明负责人就留空」。
- **辅助编程**　粘贴一段代码，输入「解释每一步做什么，并给一个最小测试例子」。
- **分析画面**　从视频中选取关键帧，点「添加图片」，请模型描述构图或提出下一镜的衔接建议。

TEXT
sed -n '/^### 把一句情节/,/^## 数据存在哪里/{ /^## 数据存在哪里/d; p; }' README.md
echo '<span id="help"></span>'
sed -n '/^## 按现象排查/,/^## 记录、备份/{ /^## 记录、备份/d; p; }' docs/setup.md
echo '<span id="backup"></span>'
sed -n '/^## 记录、备份/,$p' docs/setup.md
} | pandoc -f gfm -t html5 --template=docs/manual.html --embed-resources --standalone --metadata title="Muse Glimmer 使用说明" -o "$1"
grep -q 'data:image/' "$1"
if grep -Eq '终端|shasum|<pre|<img[^>]+src="[^d]|<img[^>]+src="docs/' "$1"; then exit 1; fi
