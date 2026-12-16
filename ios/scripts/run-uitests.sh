#!/usr/bin/env bash
# 在本地跑 iOS 端全部 E2E UI 测试。
# CI（macos-15-intel）上模拟器执行会卡住，故 CI 只做编译验证，真正执行放在本地。
# 需要本机装 Xcode 15+ 与至少一个 iPhone 模拟器。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/MyResume"

DEST="${DEST:-platform=iOS Simulator,name=iPhone 16}"
echo "==> 目标模拟器: $DEST"
xcodebuild -version | head -2

echo "==> 运行 UI 测试（内存 Mock API，无需后端）"
set +e
xcodebuild test \
  -project MyResume.xcodeproj \
  -scheme MyResume \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination "$DEST" \
  -derivedDataPath build/DerivedDataUITest \
  -resultBundlePath build/MyResumeUI.xcresult \
  CODE_SIGNING_ALLOWED=NO \
  IPHONEOS_DEPLOYMENT_TARGET=16.0 \
  2>&1 | tee build/uitest-console.log
RC=${PIPESTATUS[0]}
set -e

echo "==> 测试结果"
tail -n 40 build/uitest-console.log
echo "==> 详细报告: open build/MyResumeUI.xcresult"
exit $RC
