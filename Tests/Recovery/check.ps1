# Run from repo root after building the helper. The mock DLL never enters the installer.
$ErrorActionPreference = 'Stop'
$env:DIGUP_MODELS = (Resolve-Path 'shell/src-tauri/helper/models').Path
$env:PATH = (Resolve-Path 'shell/src-tauri/helper').Path + ';' + $env:PATH
$base = "Vendor/recovery-" + [guid]::NewGuid()
New-Item -ItemType Directory "$base/fixtures" | Out-Null
'Index this test document' | Set-Content "$base/fixtures/test.txt"
Copy-Item shell/src-tauri/helper/digup.exe $base
.\scripts\dev.cmd cl /nologo /MD /LD /I Sources\COpenVINO Tests\Recovery\queue.cpp "/Fo$base/mock.obj" /link "/IMPLIB:$base/mock.lib" "/OUT:$base/digov.dll"
if ($LASTEXITCODE) {throw 'Mock build failed'}
python -X utf8 Tests/Recovery/check.py $base
if ($LASTEXITCODE) {throw 'Retry check failed'}
