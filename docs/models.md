# 手动下载与离线安装

下面是客户端 2.5.0 校验过文件名与摘要的固定版本。请先阅读 [Qwen 模型卡和许可](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF)、[Muse 模型卡和许可](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF) 和 [llama.cpp 引擎说明](https://github.com/ggml-org/llama.cpp/releases/tag/b13526)。按使用的版本遵守上游条款。直接下载会连接上游网站，可在另一台电脑完成。

## 轻量文字版

在「轻量与隐私」选择小模型。离线安装时将主文件与下方的对应引擎压缩包放进同一文件夹，点击「从文件夹安装」。先查阅 [4B 模型卡](https://huggingface.co/unsloth/Qwen3.5-4B-GGUF) 或 [9B 模型卡](https://huggingface.co/unsloth/Qwen3.5-9B-GGUF)。

- [Qwen3.5-4B Q4_K_M · 2.74 GB](https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/Qwen3.5-4B-Q4_K_M.gguf)　SHA-256 `00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4`
- [Qwen3.5-9B Q4_K_M · 5.68 GB](https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/resolve/3885219b6810b007914f3a7950a8d1b469d598a5/Qwen3.5-9B-Q4_K_M.gguf)　SHA-256 `03b74727a860a56338e042c4420bb3f04b2fec5734175f4cb9fa853daf52b7e8`

## 大模型

| 选择一个模型 | 主文件 | 视觉组件（必需） | 可选 |
| --- | --- | --- | --- |
| Qwen3.5-27B · 文字问答 | [GGUF 16.74 GB](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/Qwen3.5-27B-Q4_K_M.gguf) | [mmproj 928 MB](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/mmproj-F16.gguf) | 无 |
| Muse Glimmer 1.5 30B · 图文 | [GGUF 15.69 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | [mmproj 1.66 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf) | [DFlash 1.88 GB](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) |

**首次离线安装再选一个引擎**　[Mac Apple 芯片](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-macos-arm64.tar.gz) · [Windows CPU](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-cpu-x64.zip) · [Windows Vulkan（实验）](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-vulkan-x64.zip)。保留原名与压缩格式，两个模型可以共用同一平台的引擎。

**手动安装模型**　可在联网设备打开 [下载清单](https://github.com/LiuyiLab/Glimmer/blob/main/docs/models.md)，将一个模型的主文件、对应视觉组件和本平台引擎压缩包放入同一个文件夹，保持文件原名。打开模型向导，选择对应版本，阅读并同意许可。Mac 点「手动安装 → 从文件夹安装」，Windows 先选保存位置，再点「从文件夹安装」。选中下载文件夹，等待校验完成后连接。未下载 DFlash 请取消加速勾选。已有完整文件可复用，下载目录和安装目录不同时请预留复制空间。

## 安装位置

- Mac 的 Muse 使用个人文件夹下的 Models/Muse-Glimmer-1.5-30B-GGUF，Qwen 使用 Models/Qwen3.5-27B-GGUF。点击「模型目录」可查看。系统自动解压已校验的引擎。
- Windows 的 Muse 在选择的保存文件夹，Qwen 在其 QWEN 子目录。引擎位于本地应用数据的 MuseGlimmer/engine。保持两个模型的保存位置相同。
- 源文件夹应直接包含以下文件。下载源仅提供数据文件和原始压缩包，不要手工替换引擎程序。已有文件校验失败时保留原件，核对后再处理。离线安装缺文件会提示，不会自动联网补齐。

## 文件核对

| 下载原文件 | SHA-256 |
| --- | --- |
| [Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | `ded20b3bb3e98b9872a53e6e4c59b4b2e4c77d793c9559ac5c534d415addeb91` |
| [mmproj-Muse-Glimmer-1.5-30B-INT4.gguf](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf) | `7b7ccaf0d05732d42c6c41add16616086cffdf426c7c55b9460db82429da2827` |
| [dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf) | `f60ab6dee1087d830cea161e8b9aa0190fe4e1dd857a78caa892aa2664f461d2` |
| [llama-b13526-bin-win-cpu-x64.zip](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-cpu-x64.zip) | `143ba3c139075cff930f65b2a8a042e4fdfbb1494df7d594e785d2d8a5477be2` |
| [llama-b13526-bin-win-vulkan-x64.zip](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-win-vulkan-x64.zip) | `c33bd0cfc352f926aed876feee6648c48e95ca96c06e4bf4a2d8024ff1ceeb61` |
| [Qwen3.5-27B-Q4_K_M.gguf](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/Qwen3.5-27B-Q4_K_M.gguf) | `84b5f7f112156d63836a01a69dc3f11a6ba63b10a23b8ca7a7efaf52d5a2d806` |
| [mmproj-F16.gguf](https://huggingface.co/unsloth/Qwen3.5-27B-GGUF/resolve/3221f178a6b842d04f1fb42f1c413534adcc0a6a/mmproj-F16.gguf) | `458bc46d8f275866fde5d88c9c554d9d462a6e8e3a028090d9850e17ab6a1217` |
| [llama-b13526-bin-macos-arm64.tar.gz](https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-macos-arm64.tar.gz) | `4e5908c1dcbea76e7465485be630e2799a56dab5015f1fbed447546a7f7c40d5` |
