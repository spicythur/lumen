#!/bin/zsh
# Build Lumen.app dari Sources/.
#   ./build.sh           → build/Lumen.app (universal: Apple Silicon + Intel)
#   ./build.sh install   → build lalu pasang ke /Applications
#   ./build.sh dmg       → build lalu bungkus jadi build/Lumen.dmg
set -e
cd "$(dirname "$0")"

VERSION="1.1.0"
APP=build/Lumen.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

# 1) Kompilasi untuk dua arsitektur, lalu gabung jadi satu binary universal
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos14 \
    Sources/*.swift -o build/obj/Lumen-$ARCH
done
lipo -create build/obj/Lumen-arm64 build/obj/Lumen-x86_64 -output "$APP/Contents/MacOS/Lumen"

# 2) Ikon (.icns) dari Assets/icon-1024.png
if [[ ! -f Assets/icon-1024.png ]]; then swift tools/make-icon.swift Assets/icon-1024.png; fi
ICONSET=build/obj/Lumen.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for S in 16 32 128 256 512; do
  sips -z $S $S Assets/icon-1024.png --out "$ICONSET/icon_${S}x${S}.png" >/dev/null
  sips -z $((S*2)) $((S*2)) Assets/icon-1024.png --out "$ICONSET/icon_${S}x${S}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Lumen.icns"
cp Assets/fonts/*.ttf "$APP/Contents/Resources/"   # font piksel untuk tema Bitmap (OFL)

# 3) Info.plist
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Lumen</string>
  <key>CFBundleDisplayName</key><string>Lumen</string>
  <key>CFBundleIdentifier</key><string>io.github.spicythur.lumen</string>
  <key>CFBundleExecutable</key><string>Lumen</string>
  <key>CFBundleIconFile</key><string>Lumen</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Lumen · MIT License</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>Lumen membaca lagu yang sedang diputar di Spotify, Music, atau browser dan menyediakan tombol kontrolnya.</string>
  <key>NSCameraUsageDescription</key>
  <string>Lumen memakai kamera untuk fitur Cermin. Gambar tidak disimpan atau dikirim ke mana pun.</string>
  <key>NSCalendarsFullAccessUsageDescription</key>
  <string>Lumen menampilkan acara kalender hari ini di notch.</string>
  <key>NSCalendarsUsageDescription</key>
  <string>Lumen menampilkan acara kalender hari ini di notch.</string>
  <key>NSRemindersFullAccessUsageDescription</key>
  <string>Lumen menampilkan tugas hari ini dari app Pengingat dan bisa mencentangnya langsung dari notch.</string>
  <key>NSRemindersUsageDescription</key>
  <string>Lumen menampilkan tugas hari ini dari app Pengingat dan bisa mencentangnya langsung dari notch.</string>
  <key>NSLocationUsageDescription</key>
  <string>Lumen memakai perkiraan lokasi (sekitar 1 km) untuk menampilkan cuaca.</string>
  <key>NSLocationWhenInUseUsageDescription</key>
  <string>Lumen memakai perkiraan lokasi (sekitar 1 km) untuk menampilkan cuaca.</string>
  <key>NSBluetoothAlwaysUsageDescription</key>
  <string>Lumen menampilkan pemberitahuan dan baterai perangkat Bluetooth yang tersambung, seperti AirPods.</string>
  <key>NSDownloadsFolderUsageDescription</key>
  <string>Lumen memantau folder Downloads untuk menampilkan unduhan yang sedang berjalan.</string>
</dict>
</plist>
PLIST

# 4) Tanda tangan ad-hoc (belum Developer ID / notarisasi)
codesign --force --deep --sign - "$APP" >/dev/null
echo "✓ $APP ($(lipo -archs "$APP/Contents/MacOS/Lumen"))"

if [[ "$1" == "install" ]]; then
  pkill -x Lumen 2>/dev/null || true
  rm -rf /Applications/Lumen.app
  cp -R "$APP" /Applications/
  echo "✓ dipasang di /Applications/Lumen.app"
fi

if [[ "$1" == "dmg" ]]; then
  STAGE=build/obj/dmg
  rm -rf "$STAGE" build/Lumen.dmg
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "Lumen" -srcfolder "$STAGE" -ov -format UDZO -fs HFS+ build/Lumen.dmg >/dev/null
  rm -rf "$STAGE"  # jangan tinggalkan salinan app yang bisa ikut terbuka
  echo "✓ build/Lumen.dmg ($(du -h build/Lumen.dmg | cut -f1))"
fi
