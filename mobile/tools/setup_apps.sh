#!/usr/bin/env bash
# One-time setup for the three apps on macOS or Linux. Run from the mobile folder:  bash tools/setup_apps.sh
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
declare -A names=([admin]="SEA Admin" [staff]="SEA Staff" [student]="SEA Student")

for app in admin staff student; do
  echo "== $app app"
  cd "$root/${app}_app"
  flutter create . --org in.stylishenglish --project-name "sea_$app" >/dev/null
  rm -f test/widget_test.dart  # the generated sample test refers to a MyApp that does not exist here
  label="${names[$app]}"

  m=android/app/src/main/AndroidManifest.xml
  sed -i.bak -E "s/android:label=\"[^\"]*\"/android:label=\"$label\"/" "$m"
  grep -q "permission.INTERNET" "$m" || sed -i.bak 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$m"
  for f in debug profile; do
    p="android/app/src/$f/AndroidManifest.xml"
    if [ -f "$p" ] && ! grep -q usesCleartextTraffic "$p"; then
      sed -i.bak 's|</manifest>|    <application android:usesCleartextTraffic="true"/>\n</manifest>|' "$p"
    fi
  done
  rm -f android/app/src/*/AndroidManifest.xml.bak

  plist=ios/Runner/Info.plist
  perl -0pi -e "s|(<key>CFBundleDisplayName</key>\s*<string>)[^<]*|\${1}$label|" "$plist"
  grep -q NSPhotoLibraryUsageDescription "$plist" || perl -0pi -e 's|</dict>(?!.*</dict>)|\t<key>NSPhotoLibraryUsageDescription</key>\n\t<string>Choose a profile photo or a lesson video to upload.</string>\n</dict>|s' "$plist"

  flutter pub get >/dev/null
  dart run flutter_launcher_icons >/dev/null
done
echo "Done. Run an app with:  cd admin_app && flutter run -d chrome --dart-define=API_URL=http://localhost:8000"
