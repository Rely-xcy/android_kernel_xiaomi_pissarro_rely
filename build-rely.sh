#!/bin/bash
# ============================================================================
# Rely-XcyLoveRely —— 本地构建脚本
#
#   用法:
#     ./build-rely.sh <variant>          # bakasu|ksu|ksunext|resukisu|vanilla
#     ./build-rely.sh <variant> --clean
#
#   依赖:
#     - AOSP clang（默认从 android.googlesource.com 拉 clang-r563880c 到 ~/toolchains）
#     - aarch64-linux-gnu- 交叉工具链（汇编/链接用）
#     - arm-linux-gnueabi- 交叉工具链（compat vDSO 用）
#     - bc bison flex libssl-dev libelf-dev zip cpio
# ============================================================================
set -euo pipefail

KERNEL_NAME="Rely-XcyLoveRely"
KERNEL_VERSION="v1.0"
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
  vanilla|ksu|ksunext|resukisu|bakasu) ;;
  *) echo "不支持的变体: $VARIANT"; echo "可选: vanilla ksu ksunext resukisu bakasu"; exit 1 ;;
esac

SRCTREE="$(cd "$(dirname "$0")" && pwd)"
DATE=$(date '+%Y%m%d-%H%M')
ZIPNAME="${KERNEL_NAME}Kernel-${KERNEL_VERSION}-${DEVICE}-${VARIANT}-${DATE}.zip"

cd "$SRCTREE"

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

MAKE_ARGS="O=out ARCH=$ARCH SUBARCH=$SUBARCH LLVM=1 LLVM_IAS=1 \
          CC=\"ccache clang\" CROSS_COMPILE=$CROSS_COMPILE \
          CROSS_COMPILE_ARM32=$CROSS_COMPILE_ARM32"

if [ "$CLEAN" = true ]; then
  echo "==> 清理"
  rm -rf out
  make mrproper
fi

# ---------------------------------------------------------------- 配置
echo "==> ${DEVICE}_defconfig"
make $MAKE_ARGS "${DEVICE}_defconfig"

echo "==> 合并变体配置 + zram 配置"
# 用 merge_cfg.py 而不是上游 merge_config.sh：
# 上游脚本不处理 fragment 里的 '# CONFIG_X is not set' 行，
# 而 root/*.config 正是用这种写法关闭互斥选项的。
python3 scripts/kconfig/merge_cfg.py out/.config \
    "arch/arm64/configs/root/$VARIANT.config" \
    arch/arm64/configs/hydrogen_zram.config

make $MAKE_ARGS olddefconfig

echo "==> 关键配置确认"
grep -E "^(CONFIG_ROOT|CONFIG_KSU|CONFIG_KSU_SUSFS|CONFIG_KSU_MANUAL_HOOK|CONFIG_KSU_TRACEPOINT_HOOK|CONFIG_CRYPTO_(ZSTD|LZ4HC|DEFLATE|842)|CONFIG_ZRAM)" out/.config || true
echo "    kernel.release = $(cat out/include/config/kernel.release)"

# ---------------------------------------------------------------- 编译
echo "==> 编译 Image.gz (-j$(nproc))"
make -j"$(nproc)" $MAKE_ARGS Image.gz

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
