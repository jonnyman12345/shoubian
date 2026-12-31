#!/bin/zsh
# 构建「手边」Intel (x86_64) .app 和 DMG（macOS 14+；需要 Rosetta 运行 x86_64 JDK 的 jlink）
set -eu
cd "${0:A:h}"

APP_NAME="手边"
VERSION="0.31.3"
ARCH="x86_64"
JDK_X64="${JDK_X64:-$HOME/.hermes/cache/scratch/jdkx64/jdk-21.0.13.1+2/Contents/Home}"

if [ -z "${JAVA_HOME:-}" ]; then
  JAVA_HOME="$(/usr/libexec/java_home -v 21 2>/dev/null || true)"
fi
if [ -z "${JAVA_HOME:-}" ] && [ -x /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home/bin/jlink ]; then
  JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
fi
export JAVA_HOME

if [ ! -x "$JDK_X64/bin/jlink" ] && [ ! -x build/ofd-jre-x64/bin/java ]; then
  echo "错误：未找到 x86_64 JDK 21（$JDK_X64）。请设置 JDK_X64。"
  exit 1
fi

echo "==> 1/5 Swift build (x86_64)"
if [ -z "${SDKROOT:-}" ] && [ ! -f /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib ] && [ -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ]; then
  export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
fi
swift build -c release --arch x86_64 --scratch-path .build-x86

echo "==> 2/5 OFD converter jars"
(cd ofdconverter && ./gradlew --no-daemon --console=plain -q copyDist)

echo "==> 3/5 jlink Intel runtime"
if [ -x build/ofd-jre-x64/bin/java ]; then
  echo "    复用已有 build/ofd-jre-x64"
else
  rm -rf build/ofd-jre-x64
  arch -x86_64 "$JDK_X64/bin/jlink" \
    --add-modules java.base,java.desktop,java.xml,java.logging,java.naming,java.sql,java.management,java.security.sasl,jdk.crypto.ec,jdk.unsupported,jdk.zipfs,jdk.charsets,jdk.localedata \
    --strip-debug --no-header-files --no-man-pages --compress=2 \
    --output build/ofd-jre-x64
fi

echo "==> 4/5 assemble app bundle"
APP="build/x64/${APP_NAME}.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/ofd-helper/lib" "$APP/Contents/Resources/bin"
cp .build-x86/release/Shoubian "$APP/Contents/MacOS/Shoubian"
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
cp vendor/smartctl/smartctl-x86_64 "$APP/Contents/Resources/bin/smartctl"
chmod +x "$APP/Contents/Resources/bin/smartctl"
cp vendor/smartctl/COPYING "$APP/Contents/Resources/smartctl-COPYING.txt"
cp vendor/zlib/zlib-x86_64 "$APP/Contents/Resources/bin/zlib"
chmod +x "$APP/Contents/Resources/bin/zlib"
cp vendor/zlib/LICENSE "$APP/Contents/Resources/zlib-LICENSE.txt"
cp ofdconverter/build/dist/lib/*.jar "$APP/Contents/Resources/ofd-helper/lib/"
cp -R build/ofd-jre-x64 "$APP/Contents/Resources/ofd-jre"
printf "APPL????" > "$APP/Contents/PkgInfo"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

echo "==> 5/5 DMG"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$HOME/Downloads/${APP_NAME}-${VERSION}-${ARCH}.dmg" >/dev/null
rm -rf "$STAGE"
echo "Built: $HOME/Downloads/${APP_NAME}-${VERSION}-${ARCH}.dmg"
