$ErrorActionPreference = 'Stop'
$benchmarkRoot117 = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $benchmarkRoot117
$adb117 = 'C:\Users\Arturo\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$aapt117 = 'C:\Users\Arturo\AppData\Local\Android\Sdk\build-tools\36.0.0\aapt.exe'
$flutter117 = 'C:\Users\Arturo\dev\flutter\bin\flutter.bat'
$device117 = 'emulator-5580'
$apk117 = (Resolve-Path -LiteralPath 'build\app\outputs\flutter-apk\app-profile.apk').Path

$gradle117 = [System.IO.File]::ReadAllText((Join-Path $benchmarkRoot117 'android\app\build.gradle.kts'))
if (-not $gradle117.Contains('applicationId = "com.lacaprichosa.benchmark"')) {
    throw 'Refusing: benchmark source applicationId not verified.'
}
$metadata117 = & $aapt117 dump badging $apk117
if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect APK.' }
$package117 = $metadata117 | Where-Object { $_.StartsWith('package:') } | Select-Object -First 1
if ($package117 -notmatch "^package: name='com\.lacaprichosa\.benchmark'") {
    throw 'Refusing: APK is not the isolated benchmark package.'
}
$metadata117 | Set-Content -LiteralPath 'benchmark-apk-metadata-117.txt' -Encoding UTF8
$devices117 = & $adb117 devices
if (-not ($devices117 -match '^emulator-5580\s+device$')) {
    throw 'Refusing: specified test emulator is not online.'
}
if ((& $adb117 -s $device117 shell getprop ro.kernel.qemu).Trim() -ne '1') {
    throw 'Refusing: device does not identify as an emulator.'
}
& $adb117 -s $device117 shell pm path com.lacaprichosa.app |
    Set-Content -LiteralPath 'product-package-before-117.txt' -Encoding UTF8

# Grant only this isolated package's runtime permissions, avoiding a system
# notification prompt over the test. Never uninstall or reset either package.
& $adb117 -s $device117 install -r -g -t $apk117
if ($LASTEXITCODE -ne 0) { throw 'Benchmark installation failed; no cleanup attempted.' }
Write-Output $package117
& $flutter117 drive --no-pub --no-dds --keep-app-running --profile `
    "--use-application-binary=$apk117" `
    --driver=test_driver/navigation_117_driver.dart `
    --target=integration_test/navigation_117_test.dart -d $device117
$driveResult117 = $LASTEXITCODE
& $adb117 -s $device117 shell pm path com.lacaprichosa.app |
    Set-Content -LiteralPath 'product-package-after-117.txt' -Encoding UTF8
exit $driveResult117
