# 构建 Windows 客户端（必须在 Windows 10/11 x64 上运行，或使用 GitHub Actions windows-latest）。
# 需要：Flutter SDK、Visual Studio 2022（Desktop development with C++）、Rust toolchain。
# RustDesk 引擎依赖通过 vcpkg 安装（VCPKG_ROOT 指向 vcpkg 目录，triplet x64-windows-static）。
$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$AppDir = Join-Path $Root "app"
$EngineDir = Join-Path $Root "rustdesk"

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw "未找到 flutter，请先安装 Flutter SDK 并加入 PATH。"
}

Set-Location $AppDir
flutter pub get
flutter build windows --release

$Exe = Join-Path $AppDir "build\windows\x64\runner\Release\whalelink_app.exe"
if (-not (Test-Path $Exe)) {
    throw "Flutter Windows 构建产物不存在：$Exe"
}
$BundleDir = Split-Path -Parent $Exe

# 1) 准备 RustDesk 独立引擎 DLL（librustdesk.dll）。
$Dll = Join-Path $EngineDir "target\release\librustdesk.dll"
if (-not (Test-Path $Dll)) {
    if (-not (Get-Command cargo -ErrorAction SilentlyContinue)) {
        throw "缺少 librustdesk.dll，且未找到 cargo。请先安装 Rust 与 vcpkg 依赖，或手动放置编译好的 librustdesk.dll。"
    }
    if (-not $env:VCPKG_ROOT) {
        throw "缺少 VCPKG_ROOT。请设置 VCPKG_ROOT 并安装 RustDesk 的 vcpkg 依赖（x64-windows-static）。"
    }
    $Vcpkg = Join-Path $env:VCPKG_ROOT "vcpkg.exe"
    if (Test-Path $Vcpkg) {
        $VcpkgInstalled = Join-Path $env:VCPKG_ROOT "installed\x64-windows-static\lib"
        if (-not (Test-Path $VcpkgInstalled)) {
            Write-Host "安装 RustDesk vcpkg 依赖（x64-windows-static）..."
            Set-Location $EngineDir
            & $Vcpkg install --triplet x64-windows-static --x-install-root="$env:VCPKG_ROOT\installed"
        }
    }
    Write-Host "librustdesk.dll 不存在，开始编译 RustDesk 引擎（cargo build --lib --release）..."
    Set-Location $EngineDir
    cargo build --locked --features "flutter,hwcodec" --release --lib
    Set-Location $AppDir
}
if (-not (Test-Path $Dll)) {
    throw "RustDesk 引擎编译完成但仍未找到 $Dll。"
}

# 2) 把引擎 DLL 放到 exe 同目录，Flutter 端用 DynamicLibrary.open('librustdesk.dll') 加载。
Copy-Item -Force $Dll (Join-Path $BundleDir "librustdesk.dll")

# 3) 打 zip 分发包。
$DistDir = Join-Path $Root "dist"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
$Zip = Join-Path $DistDir "WhaleLink-Windows-x64.zip"
if (Test-Path $Zip) { Remove-Item -Force $Zip }
Compress-Archive -Path (Join-Path $BundleDir "*") -DestinationPath $Zip -Force

Write-Host "EXE: $Exe"
Write-Host "DLL: $(Join-Path $BundleDir 'librustdesk.dll')"
Write-Host "ZIP: $Zip"
