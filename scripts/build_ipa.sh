#!/bin/bash
# 本地 macOS 构建脚本：生成未签名 IPA，供「全能签」重签使用。
#
#   ./scripts/build_ipa.sh
#
# 前置条件：macOS + Xcode 命令行工具 + Homebrew（brew install xcodegen）
set -euo pipefail

cd "$(dirname "$0")/.."

echo "==> 检查工具链"
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen，请先执行： brew install xcodegen"
  exit 1
fi
xcodebuild -version

echo "==> 生成 Xcode 工程"
xcodegen generate --spec project.yml

echo "==> 运行单元测试"
xcodebuild test \
  -project BYDCar.xcodeproj \
  -scheme BYDCar \
  -destination 'platform=iOS Simulator,name=iPhone 15,OS=latest' \
  -quiet \
  CODE_SIGNING_ALLOWED=NO

echo "==> 编译 Release"
xcodebuild build \
  -project BYDCar.xcodeproj \
  -scheme BYDCar \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""

echo "==> 打包 IPA"
APP_PATH="build/Build/Products/Release-iphoneos/BYDCar.app"
if [ ! -d "$APP_PATH" ]; then
  echo "未找到 App 包：$APP_PATH"
  exit 1
fi

rm -rf Payload
mkdir -p Payload
cp -R "$APP_PATH" Payload/
rm -rf Payload/BYDCar.app/_CodeSignature Payload/BYDCar.app/embedded.mobileprovision
zip -qry BYDCar-unsigned.ipa Payload

echo "==> 完成：$(pwd)/BYDCar-unsigned.ipa"
echo "把该文件导入「全能签」，选择你的证书重新签名即可安装。"
