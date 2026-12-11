# One-time setup for the three apps on Windows. Run from the mobile folder:  powershell -ExecutionPolicy Bypass -File tools\setup_apps.ps1
# Needs Flutter on the PATH. Creates the android/ios/web folders, app names, permissions and icons.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$names = @{ admin = 'SEA Admin'; staff = 'SEA Staff'; student = 'SEA Student' }

function Write-Text($path, $text) { [IO.File]::WriteAllText((Resolve-Path $path), $text, (New-Object Text.UTF8Encoding $false)) }

foreach ($app in 'admin', 'staff', 'student') {
  Write-Host "== $app app"
  Push-Location (Join-Path $root "${app}_app")
  flutter create . --org in.stylishenglish --project-name "sea_$app" | Out-Null
  Remove-Item -Force -ErrorAction SilentlyContinue test/widget_test.dart  # the generated sample test refers to a MyApp that does not exist here
  $label = $names[$app]

  $m = 'android\app\src\main\AndroidManifest.xml'
  $t = [IO.File]::ReadAllText((Resolve-Path $m))
  $t = $t -replace 'android:label="[^"]*"', "android:label=`"$label`""
  if ($t -notmatch 'permission.INTERNET') { $t = $t -replace '<application', "<uses-permission android:name=`"android.permission.INTERNET`"/>`n    <application" }
  Write-Text $m $t

  # Plain http is allowed only in debug and profile builds, never in the release build.
  foreach ($f in 'debug', 'profile') {
    $p = "android\app\src\$f\AndroidManifest.xml"
    if (Test-Path $p) {
      $t = [IO.File]::ReadAllText((Resolve-Path $p))
      if ($t -notmatch 'usesCleartextTraffic') { Write-Text $p ($t -replace '</manifest>', "    <application android:usesCleartextTraffic=`"true`"/>`n</manifest>") }
    }
  }

  $plist = 'ios\Runner\Info.plist'
  $t = [IO.File]::ReadAllText((Resolve-Path $plist))
  $t = $t -replace '(<key>CFBundleDisplayName</key>\s*<string>)[^<]*', "`${1}$label"
  if ($t -notmatch 'NSPhotoLibraryUsageDescription') {
    $add = "`t<key>NSPhotoLibraryUsageDescription</key>`n`t<string>Choose a profile photo or a lesson video to upload.</string>`n</dict>"
    $i = $t.LastIndexOf('</dict>'); $t = $t.Substring(0, $i) + $add + $t.Substring($i + 7)
  }
  Write-Text $plist $t

  flutter pub get | Out-Null
  dart run flutter_launcher_icons | Out-Null
  Pop-Location
}
Write-Host "Done. Run an app with:  cd admin_app ; flutter run -d edge --dart-define=API_URL=http://localhost:8000"
