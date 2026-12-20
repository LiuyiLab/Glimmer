#!/bin/bash
set -euo pipefail
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
dir="$HOME/Models/Muse-Glimmer-1.5-30B-GGUF"
base=https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF/resolve/916bf4e6737f6e99751310a7d4c569f21da516aa
echo "Muse Glimmer 1.1 • 本地组件安装"
echo "将从 GitHub 和 Hugging Face 下载缺少的文件（最多约 19.3 GB），校验已有权重可能需要几分钟。"
echo "$dir"
echo "模型条款与使用政策 https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF"
read -r -p "阅读并同意上游条款后输入 y 继续，其他键退出 > " answer
[[ "$answer" == y ]] || exit 0
mkdir -p "$dir"
cd "$dir"
mkdir .install-lock || { echo '安装正在运行。如已意外中断，请确认没有其他安装进程再移除 .install-lock 空目录。'; exit 1; }
trap 'rmdir .install-lock' EXIT
trap 'echo "安装中断，请检查网络和磁盘后重新运行。"' ERR
check(){
    echo "正在校验 $1"
    printf '%s  %s\n' "$2" "$1" | shasum -a 256 -c -
}
fetch(){
    local file="$1" hash="$2" url="$3"
    if [[ -e "$file" ]]; then
        check "$file" "$hash" || { echo "请先移走异常文件 $file 再重试"; exit 1; }
        return
    fi
    if [[ ! -f "$file.part" ]] || ! check "$file.part" "$hash"; then
        curl --proto '=https' -fL --retry 3 -C - -o "$file.part" "$url" || { echo "下载失败，重试仍失败可移走 $file.part 后重下"; exit 1; }
        check "$file.part" "$hash" || { echo "请移走 $file.part 后重新下载"; exit 1; }
    fi
    mv -n "$file.part" "$file"
}
if [[ ! -x llama-b13526/llama-server ]]; then
    [[ ! -e llama-b13526 ]] || { echo "请移走不完整的 llama-b13526 目录后重试"; exit 1; }
    fetch engine.tar.gz 4e5908c1dcbea76e7465485be630e2799a56dab5015f1fbed447546a7f7c40d5 https://github.com/ggml-org/llama.cpp/releases/download/b13526/llama-b13526-bin-macos-arm64.tar.gz
    tar xzf engine.tar.gz -C .install-lock || { echo "解压失败，请检查 .install-lock"; exit 1; }
    mv .install-lock/llama-b13526 .
fi
./llama-b13526/llama-server --version
weight(){
    fetch "$1" "$2" "$base/$1"
}
weight Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf ded20b3bb3e98b9872a53e6e4c59b4b2e4c77d793c9559ac5c534d415addeb91
weight mmproj-Muse-Glimmer-1.5-30B-INT4.gguf 7b7ccaf0d05732d42c6c41add16616086cffdf426c7c55b9460db82429da2827
weight dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf f60ab6dee1087d830cea161e8b9aa0190fe4e1dd857a78caa892aa2664f461d2
echo "安装完成。回到使用向导，点击「重新检测」→「连接模型」。"
