# Rely-XcyLoveRely · 4.14.357 内核

面向 Redmi Note 11 Pro（pissarro / MT6877）的 4.14 non-GKI 定制内核。

## 来源与许可

| 组件 | 来源 | 说明 |
|---|---|---|
| 内核基线 | [`pissarro-development/android_kernel_xiaomi_pissarro-hydrogen`](https://github.com/pissarro-development/android_kernel_xiaomi_pissarro-hydrogen) `android16-qpr2-root` | MTK vendor 4.14 内核 |
| Root 内核 | [`Baka-SU/BakaSU`](https://github.com/Baka-SU/BakaSU) `main` | 内核侧源码快照，仅保留 `BakaSU/kernel` 源码与公共头文件 |
| 隐藏方案 | [`simonpunk/susfs4ksu`](https://gitlab.com/simonpunk/susfs4ksu) `v2.4.0` | 已向 4.14 API 适配 |
| 防写入 | [`vc-teahouse/Baseband-guard`](https://github.com/vc-teahouse/Baseband-guard) | `CONFIG_BBG` LSM |
| 压缩 | [`Zstandard`](https://github.com/facebook/zstd) v1.6.0 | Linux kernel port |
| AnyKernel3 | [`AnyKernel3`](https://github.com/pissarro-development/anykernel3) | 由 CI 现场拉取；本仓库仅生成 zip |

上游版权与许可证保留在各自源码头文件中。本仓库的整合、适配与构建入口统一使用 Rely 命名。

## 功能

- Root：BakaSU 内核侧；管理器兼容开关来自其 Kconfig。
- SUSFS：v2.4.0 内核侧实现及 4.14 hook 适配。
- Bootconfig：支持 initramfs 尾部 bootconfig 区块，提供 `/proc/bootconfig` 及 SUSFS 伪装；需要 bootloader 传入带尾部区块的 initramfs，并在 kernel command line 启用 `bootconfig`。
- 防格机：BBG LSM；`baseband_guard` 排在 `selinux` 前。
- zram：默认 zstd，可选 lz4 / lz4hc；保留 `deflate` 仅因 IPComp 依赖链强制开启。
- 网络：BBR 默认拥塞控制 + fq pacing。
- 内存：KSM（默认不激活）、zswap/frontswap/zpool、zsmalloc 统计、slab freelist 加固、idle page tracking。

版本串：`4.14.357-Rely-<git sha>`。

## 配置与构建

唯一功能配置：`arch/arm64/configs/rely.config`。

`BakaSU/kernel/Kbuild` 会检查 `BakaSU/.git` 是否存在，缺失时直接中断构建。git 不会提交嵌套的 `.git` 目录，所以克隆仓库后先初始化 vendor 源码的本地仓库（幂等，可重复执行）：

```sh
sh scripts/init-vendor-git.sh
```

之后手动构建：

```sh
export ARCH=arm64 SUBARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export CROSS_COMPILE_ARM32=arm-linux-gnueabi-
export PATH=/path/to/clang-r563880c/bin:$PATH

make O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" pissarro_defconfig
./scripts/kconfig/merge_config.sh -O out out/.config arch/arm64/configs/rely.config
make O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" olddefconfig
make -j"$(nproc)" O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" Image.gz
bash scripts/ci-gate.sh out
```

本地一键构建：`./build-rely.sh`。CI：`.github/workflows/build.yml`。产物名：`RelyKernel-Rely-XcyLoveRely-pissarro-<日期>.zip`。

Bootconfig 工具构建和使用：

```sh
make -C tools/bootconfig
# 将配置附加到 initramfs；开机参数还需包含 bootconfig
tools/bootconfig/bootconfig -a bootconfig.conf initramfs.img
```

`bootconfig.conf` 支持的语法、尾部格式和启动要求见 `Documentation/admin-guide/bootconfig.rst`。

## 目录

```text
arch/arm64/configs/rely.config   唯一功能配置
drivers/root/                    root provider；resukisu 路径承载 BakaSU
BakaSU/                          BakaSU 内核侧源码快照
fs/susfs.c include/linux/susfs*  SUSFS v2.4.0 实现与头文件
security/baseband-guard/         BBG LSM 源码
build-rely.sh                    本地构建入口
scripts/ci-gate.sh               产物与配置门禁
tools/bootconfig/                 initramfs bootconfig 工具
.github/workflows/build.yml      CI 构建与打包
```

## 免责声明

刷入非官方内核有变砖风险；刷机前备份 boot，并确认可回刷原版镜像。
