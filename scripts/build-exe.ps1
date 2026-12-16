$ErrorActionPreference = 'Stop'
$version = (Select-String '^version: ([0-9.]+)' pubspec.yaml).Matches[0].Groups[1].Value
$engine = if ($env:METROLIST_ENGINE) { $env:METROLIST_ENGINE } else { 'build/backend' }
flutter build windows --release
if ($LASTEXITCODE) { throw 'Flutter build failed' }
$bundle = 'build/windows/x64/runner/Release'
python scripts/smoke-ipc.py "$bundle/metrolist_flutter.exe"
if ($LASTEXITCODE) { throw 'Flutter IPC check failed' }
Push-Location $engine
try {
    & .\gradlew.bat :desktopApp:assembleWindowsRelease '-Pmetrolist.desktop.arch=x86_64' --no-daemon --no-configuration-cache
    if ($LASTEXITCODE) { throw 'Backend build failed' }
} finally { Pop-Location }
$app = "$engine/desktopApp/build/compose/binaries/main-release/app/Metrolist"
New-Item -ItemType Directory -Force "$bundle/backend" | Out-Null
Copy-Item "$app/*" "$bundle/backend" -Recurse -Force
Copy-Item "$engine/desktopApp/build/windows-portable/Release/install-manifest.json" "$bundle/backend" -Force
foreach ($required in 'backend/Metrolist.exe','metrolist_flutter.exe','flutter_windows.dll','data/app.so') {
    if (!(Test-Path "$bundle/$required")) { throw "Missing $required" }
}
$compiler = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (!(Test-Path $compiler)) {
    $compiler = (Get-Command ISCC.exe -ErrorAction Stop).Source
}
& $compiler "/DAppVersion=$version" scripts/installer.iss
if ($LASTEXITCODE) { throw 'Installer build failed' }
New-Item -ItemType Directory -Force _apk | Out-Null
$stamp = (Get-Date).ToString('dd-MMM_HH-mm', [cultureinfo]::InvariantCulture).ToLowerInvariant()
$target = "_apk/metrolist-flutter-${version}_$stamp.exe"
Copy-Item "build/metrolist-flutter-$version.exe" $target
if ($env:GITHUB_ACTIONS -eq 'true') {
    $destination = Join-Path $env:RUNNER_TEMP 'Metrolist Flutter test'
    $install = Start-Process -FilePath (Resolve-Path $target).Path -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=`"$destination`"" -Wait -PassThru
    if ($install.ExitCode -ne 0) { throw "Setup failed with code $($install.ExitCode)" }
    if (!(Test-Path "$destination/backend/Metrolist.exe")) { throw 'Installed engine missing' }
    python scripts/smoke-ipc.py "$destination/metrolist_flutter.exe"
    if ($LASTEXITCODE) { throw 'Installed Flutter IPC check failed' }
}
Write-Output (Resolve-Path $target).Path
