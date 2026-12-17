# PowerShell 7. Run from a clean checkout on Windows 11 x64.
param([switch]$BundleOnly)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location (Split-Path $PSScriptRoot)
$helper = 'shell/src-tauri/helper'
if (!$BundleOnly) {
    & "$env:ProgramFiles/Git/bin/bash.exe" scripts/fetch-vendor.sh
    New-Item -ItemType Directory -Force "$helper/models" | Out-Null
    python -m pip install --target Vendor --no-deps openvino==2026.4.1 imageio-ffmpeg==0.8.2
    npm.cmd install --prefix Vendor --ignore-scripts @ffprobe-installer/win32-x64@5.1.0
    Copy-Item Vendor/imageio_ffmpeg/binaries/*.exe "$helper/ffmpeg.exe"
    Copy-Item Vendor/node_modules/@ffprobe-installer/win32-x64/ffprobe.exe $helper
    foreach ($item in (Get-Content scripts/models.json -Raw | ConvertFrom-Json)) {
        $file = "$helper/models/$($item[1])"
        if (!(Test-Path $file)) { curl.exe -fsSL --retry 4 $item[0] -o $file }
        if ((Get-FileHash $file).Hash -ne $item[2]) { throw "Invalid digest for $file" }
    }
    node scripts/tokenizer.cjs "$helper/models"
    Copy-Item Vendor/openvino/libs/openvino.dll,Vendor/openvino/libs/*npu*.dll,Vendor/openvino/libs/*cpu*.dll,Vendor/openvino/libs/*gpu*.dll,Vendor/openvino/libs/*onnx*.dll,Vendor/openvino/libs/*ir_frontend.dll,Vendor/openvino/libs/tbb*.dll,"$env:LOCALAPPDATA/Programs/Swift/Runtimes/6.4.4/usr/bin/*.dll",Vendor/pdfium/bin/pdfium.dll $helper
    .\scripts\bridge.cmd
    .\scripts\dev.cmd swift build -c release
    Copy-Item .build/out/Products/Release-windows-x86_64/digup.exe $helper
    python -X utf8 scripts/notices.py windows shell/src-tauri/THIRD-PARTY-NOTICES.txt
}
Set-Location shell/src-tauri
$config = '{"bundle":{"resources":{"helper/":"helper/","THIRD-PARTY-NOTICES.txt":"THIRD-PARTY-NOTICES.txt"}}}'
New-Item -ItemType Directory -Force gen | Out-Null
Set-Content -LiteralPath gen/bundle.json -Value $config -Encoding utf8
npx.cmd --yes @tauri-apps/cli@2.12.2 build --bundles nsis --config gen/bundle.json
