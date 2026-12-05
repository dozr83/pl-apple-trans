#!/bin/bash
# pl-apple-trans 一键构建：只构建 AppleTrans（纯 Apple 能力库：机器翻译 + 词性标注）
# Author: dozr83 (https://github.com/dozr83)
#   1) swift build 出 libAppleTrans.dylib
#   2) 校验 at_translate/at_tag 已导出、未依赖 plcore 符号
#   3) 输出到自身 dist/（不部署到任何播放器目录，由调用方拷贝）
# 用法：./build.sh   （默认 Release）
#
# SwiftPM 构建目录固定内置盘 ${HOME}/build/pl-apple-trans（--build-path），
# 不在源码目录（外接卷）留 .build，省代码盘空间。PL_APPLE_TRANS_BUILD_DIR 可覆盖。
set -eo pipefail

cd "$(dirname "$0")"
HERE="$(pwd)"

CONFIG="${1:-Release}"
CONFIG_LC="$(echo "${CONFIG}" | tr '[:upper:]' '[:lower:]')"
APPLE_DYLIB_NAME="libAppleTrans.dylib"
BUILD_DIR="${PL_APPLE_TRANS_BUILD_DIR:-${HOME}/build/pl-apple-trans}"
# 产物默认输出到自身 dist/（打包内聚：调用方自己拷贝）
DST_DIR="${PL_APPLE_TRANS_DST_DIR:-${HERE}/dist}"

# ============================================================
# 1. Swift 构建（仅 AppleTrans，无 plcore 依赖）
# ============================================================
echo "==> 构建 ${CONFIG}（build-path: ${BUILD_DIR}）"
mkdir -p "$(dirname "${BUILD_DIR}")"
swift build -c "${CONFIG_LC}" --build-path "${BUILD_DIR}"

# AppleTrans：窄能力库（翻译 + 词性），必须不依赖 plcore
SRC_APPLE="${BUILD_DIR}/${CONFIG_LC}/${APPLE_DYLIB_NAME}"
if [ ! -f "${SRC_APPLE}" ]; then
  echo "ERROR: 找不到构建产物 ${SRC_APPLE}" >&2
  exit 1
fi
if ! nm -gU "${SRC_APPLE}" | grep -q "_at_translate"; then
  echo "ERROR: ${APPLE_DYLIB_NAME} 缺少 at_translate 导出" >&2
  exit 1
fi
if ! nm -gU "${SRC_APPLE}" | grep -q "_at_tag"; then
  echo "ERROR: ${APPLE_DYLIB_NAME} 缺少 at_tag 导出" >&2
  exit 1
fi
if nm -u "${SRC_APPLE}" | grep -qE "_(fsm|hard|explain|srt|str|config|familiar|word_pick)_"; then
  echo "ERROR: ${APPLE_DYLIB_NAME} 仍依赖 plcore 符号（应已解耦）" >&2
  exit 1
fi
echo "==> 符号校验通过：at_* 已导出，未依赖 plcore"

# ============================================================
# 2. 输出产物到自身 dist/
# ============================================================
echo "==> 产物输出到 ${DST_DIR}"
mkdir -p "${DST_DIR}"
cp "${SRC_APPLE}" "${DST_DIR}/"

xattr -dr com.apple.quarantine "${DST_DIR}/${APPLE_DYLIB_NAME}" 2>/dev/null || true
echo "OK: ${DST_DIR}/${APPLE_DYLIB_NAME}"
