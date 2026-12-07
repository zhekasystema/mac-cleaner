#!/bin/zsh
# Сборка Mac Cleaner.app (SwiftUI) без Xcode-проекта: swiftc (arm64+x86_64) → .app → подпись Apple Development или ad-hoc.
set -e
cd "${0:A:h}"
APP="build.noindex/Mac Cleaner.app"  # .noindex: Spotlight и Launchpad не видят сборку
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Универсальная сборка: Apple Silicon + Intel (чтобы работала и на старых маках)
TMP=build.noindex/obj; mkdir -p $TMP
for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -swift-version 5 -target $arch-apple-macos14 \
    -o "$TMP/mc-$arch" Sources/*.swift
done
lipo -create "$TMP/mc-arm64" "$TMP/mc-x86_64" -output "$APP/Contents/MacOS/Mac Cleaner"
cp Info.plist "$APP/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Подпись сертификатом разработчика, если он есть: тогда «Полный доступ к диску»
# сохраняется между сборками (у ad-hoc подписи macOS сбрасывает разрешение).
ID=$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
echo "Собрано: $PWD/$APP"
