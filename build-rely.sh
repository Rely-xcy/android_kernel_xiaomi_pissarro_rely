#!/bin/bash
# ============================================================================
# Rely-XcyLoveRely —— 本地构建脚本
#
#   用法:
#     ./build-rely.sh bakasu [--clean]
#     (当前门禁与默认 CI 目标均针对 BakaSU + SUSFS v2.4.0)
#
#   依赖:
#     - AOSP clang（默认从 android.googlesource.com 拉 clang-r563880c 到 ~/toolchains）
#     - aarch64-linux-gnu- 交叉工具链（汇编/链接用）
#     - arm-linux-gnueabi- 交叉工具链（compat vDSO 用）
#     - bc bison flex libssl-dev libelf-dev zip cpio
# ============================================================================
set -euo pipefail

KERNEL_NAME="Rely-XcyLoveRely"
DEVICE="pissarro"
CLANG_VERSION="clang-r563880c"
TC_DIR="${TC_DIR:-$HOME/toolchains}"

VARIANT="bakasu"
CLEAN=false
for a in "$@"; do
  case "$a" in
    --clean) CLEAN=true ;;
    -*) echo "未知参数: $a"; exit 1 ;;
    *) VARIANT="$a" ;;
  esac
done

case "$VARIANT" in
  bakasu) ;;
  *) echo "此仓库当前只支持已配置门禁的 bakasu 变体；收到: $VARIANT"; exit 1 ;;
esac

SRCTREE="$(cd "$(dirname "$0")" && pwd)"
DATE=$(date '+%Y%m%d-%H%M')
ZIPNAME="HydrogenKernel-${KERNEL_NAME}-${DEVICE}-${VARIANT}-${DATE}.zip"

cd "$SRCTREE"

# BakaSU 的 Kbuild 会检查 BakaSU/.git 并执行 git rev-list --count。
# 仓库内收录的是源码快照，因此本地构建时为它生成本地快照仓库。
if [ "$VARIANT" = "bakasu" ] && [ ! -e BakaSU/.git ]; then
  git -C BakaSU init -q
  git -C BakaSU config user.name "local-build"
  git -C BakaSU config user.email "local-build@localhost"
  git -C BakaSU add -A
  git -C BakaSU commit -q -m "vendored BakaSU snapshot"
fi

# ---------------------------------------------------------------- 工具链
if [ ! -d "$TC_DIR/$CLANG_VERSION" ]; then
  echo "==> 拉取 AOSP clang $CLANG_VERSION"
  mkdir -p "$TC_DIR"
  git clone --depth=1 --branch=android-16.0.0_r4 \
    https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86 \
    "$TC_DIR/.tmp"
  mv "$TC_DIR/.tmp/$CLANG_VERSION" "$TC_DIR"
  rm -rf "$TC_DIR/.tmp"
fi
export PATH="$TC_DIR/$CLANG_VERSION/bin:$PATH"

export ARCH=arm64
export SUBARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export CROSS_COMPILE_ARM32=arm-linux-gnueabi-

MAKE_ARGS=(
  O=out ARCH="$ARCH" SUBARCH="$SUBARCH" LLVM=1 LLVM_IAS=1
  CC="ccache clang" CROSS_COMPILE="$CROSS_COMPILE"
  CROSS_COMPILE_ARM32="$CROSS_COMPILE_ARM32"
)

if [ "$CLEAN" = true ]; then
  echo "==> 清理"
  rm -rf out
fi

# ---------------------------------------------------------------- 配置
echo "==> ${DEVICE}_defconfig"
make "${MAKE_ARGS[@]}" "${DEVICE}_defconfig"

echo "==> 合并变体配置 + zram 配置 + 性能配置"
# BusyBox 下 -m 模式不可靠（cp -T 到空 KCONFIG_CONFIG），走完整整合路径
./scripts/kconfig/merge_config.sh -O out \
    out/.config \
    "arch/arm64/configs/root/$VARIANT.config" \
    arch/arm64/configs/hydrogen_zram.config \
    arch/arm64/configs/hydrogen_perf.config

make "${MAKE_ARGS[@]}" olddefconfig

echo "==> 关键配置确认"
grep -E "^(CONFIG_ROOT|CONFIG_KSU|CONFIG_KSU_SUSFS|CONFIG_KSU_MANUAL_HOOK|CONFIG_KSU_TRACEPOINT_HOOK|CONFIG_CRYPTO_(ZSTD|LZ4HC|DEFLATE|842)|CONFIG_ZRAM)" out/.config || true
echo "    kernel.release = $(cat out/include/config/kernel.release)"

# ---------------------------------------------------------------- 编译
echo "==> 编译 Image.gz (-j$(nproc))"
make -j"$(nproc)" "${MAKE_ARGS[@]}" Image.gz

# 门禁未通过时退出，不进入打包步骤。
bash scripts/ci-gate.sh out

# ---------------------------------------------------------------- 打包
echo "==> 打包 AnyKernel3"
git clone --depth=1 --branch=hydrogen-4.14.y \
  https://github.com/pissarro-development/anykernel3.git anykernel3/
cp prebuilts/dtbo.img anykernel3/
cp prebuilts/dtb.img anykernel3/
cp out/arch/arm64/boot/Image.gz anykernel3/
(cd anykernel3 && zip -r9 "../$ZIPNAME" ./* -x '*.git*' README.md '*placeholder')
rm -rf anykernel3

echo
echo "完成：$ZIPNAME"
ls -l "$ZIPNAME" out/arch/arm64/boot/Image.gz
