#!/bin/zsh
# 构建「手边」.app 和 DMG（macOS 14+，Apple 芯片；需要 Swift 工具链与 JDK 21）
set -eu
cd "${0:A:h}"

APP_NAME="手边"
VERSION="0.29.0"

if [ -z "${JAVA_HOME:-}" ]; then
  JAVA_HOME="$(/usr/libexec/java_home -v 21 2>/dev/null || true)"
fi
if [ -z "${JAVA_HOME:-}" ] && [ -x /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home/bin/jlink ]; then
  JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
fi
if [ -z "${JAVA_HOME:-}" ] || [ ! -x "$JAVA_HOME/bin/jlink" ]; then
  echo "错误：未找到 JDK 21。请安装 JDK 21 并设置 JAVA_HOME（例如：brew install openjdk@21）。"
  exit 1
fi
export JAVA_HOME

echo "==> 1/5 Swift build"
# 新版 Command Line Tools（27.3）缺少 libSwiftUIMacros.dylib，会报
# "plugin for module 'SwiftUIMacros' not found"；若探测到缺失则回退到仍可用的 26.5 SDK。
if [ -z "${SDKROOT:-}" ] && [ ! -f /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib ] && [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]; then
  export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
swift build -c release

echo "==> 2/5 OFD converter jars"
(cd ofdconverter && ./gradlew --no-daemon --console=plain -q copyDist)

echo "==> 3/5 jlink runtime"
rm -rf build/ofd-jre
"$JAVA_HOME/bin/jlink" \
  --add-modules java.base,java.desktop,java.xml,java.logging,java.naming,java.sql,java.management,java.security.sasl,jdk.crypto.ec,jdk.unsupported,jdk.zipfs,jdk.charsets,jdk.localedata \
  --strip-debug --no-header-files --no-man-pages --compress=2 \
  --output build/ofd-jre

echo "==> 4/5 assemble app bundle"
APP="build/${APP_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/ofd-helper/lib" "$APP/Contents/Resources/bin"
cp .build/release/Shoubian "$APP/Contents/MacOS/Shoubian"
cp Info.plist "$APP/Contents/Info.plist"
cp -R Resources/en.lproj "$APP/Contents/Resources/en.lproj"
cp -R Resources/zh-Hans.lproj "$APP/Contents/Resources/zh-Hans.lproj"
if [ -f Resources/health-defaults.json ]; then cp Resources/health-defaults.json "$APP/Contents/Resources/health-defaults.json"; fi
cp assets/Shoubian.icns "$APP/Contents/Resources/Shoubian.icns"
cp vendor/7zip/7zz "$APP/Contents/Resources/bin/7zz"
chmod +x "$APP/Contents/Resources/bin/7zz"
cp vendor/7zip/License.txt "$APP/Contents/Resources/7zip-License.txt"
cp vendor/ytdlp/yt-dlp "$APP/Contents/Resources/bin/yt-dlp"
chmod +x "$APP/Contents/Resources/bin/yt-dlp"
cp vendor/ytdlp/LICENSE "$APP/Contents/Resources/yt-dlp-LICENSE.txt"
cp vendor/smartctl/smartctl "$APP/Contents/Resources/bin/smartctl"
chmod +x "$APP/Contents/Resources/bin/smartctl"
cp vendor/smartctl/COPYING "$APP/Contents/Resources/smartctl-COPYING.txt"
cp vendor/macmon/macmon "$APP/Contents/Resources/bin/macmon"
chmod +x "$APP/Contents/Resources/bin/macmon"
cp vendor/zlib/zlib "$APP/Contents/Resources/bin/zlib"
chmod +x "$APP/Contents/Resources/bin/zlib"
cp vendor/zlib/LICENSE "$APP/Contents/Resources/zlib-LICENSE.txt"
cp vendor/macmon/LICENSE "$APP/Contents/Resources/macmon-LICENSE.txt"
cp ofdconverter/build/dist/lib/*.jar "$APP/Contents/Resources/ofd-helper/lib/"
rm -rf "$APP/Contents/Resources/ofd-jre"
cp -R build/ofd-jre "$APP/Contents/Resources/ofd-jre"
printf "APPL????" > "$APP/Contents/PkgInfo"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

echo "==> 5/5 DMG"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$HOME/Downloads/${APP_NAME}-${VERSION}-arm64.dmg" >/dev/null
rm -rf "$STAGE"
echo "Built: $HOME/Downloads/${APP_NAME}-${VERSION}-arm64.dmg"
