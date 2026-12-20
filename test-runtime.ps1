$ErrorActionPreference = 'Stop'
New-Item out -ItemType Directory -Force | Out-Null
function Get-VerifiedFile($url,$file,$expected) {
    curl.exe -fsSL --retry 3 --max-time 150 $url -o $file
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash $file).Hash -ne $expected) { throw "Failed integrity check for $file" }
}
if (!(Test-Path 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe')) {choco install innosetup --yes --no-progress}
Get-VerifiedFile 'https://raw.githubusercontent.com/notofonts/noto-cjk/main/Sans/OTF/SimplifiedChinese/NotoSansCJKsc-Regular.otf' out/Noto.otf '2c76254f6fc379fddfce0a7e84fb5385bb135d3e399294f6eeb6680d0365b74b'
$cpu = ((Get-Content models.tsv | Where-Object { $_.StartsWith("cpu") }) -split "\s+")
Get-VerifiedFile $cpu[4] out/runtime.zip $cpu[3]
Expand-Archive out/runtime.zip out/runtime -Force
$server = (Get-ChildItem out/runtime -Recurse -Filter llama-server.exe | Select-Object -First 1).FullName
& $server --version
if ($LASTEXITCODE) { throw 'Engine failed to start' }
& $server --help | Select-String 'api-key|cors-origins|--offline|--image-max-tokens|--no-webui|--chat-template-kwargs'
Get-VerifiedFile 'https://huggingface.co/ggml-org/models/resolve/main/tinyllamas/stories260K.gguf' out/sample.gguf '270cba1bd5109f42d03350f60406024560464db173c0e387d91f0426d3bd256d'
