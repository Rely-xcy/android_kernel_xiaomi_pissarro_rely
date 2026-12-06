# Hydrogen · Rely-XcyLoveRely

**Redmi Note 11 Pro (pissarro / MT6877) 内核 · 4.14.357**

基于 [`pissarro-development/android_kernel_xiaomi_pissarro-hydrogen`](https://github.com/pissarro-development/android_kernel_xiaomi_pissarro-hydrogen)
分支 `android16-qpr2-root` 的定制内核，面向 Android 16 QPR2 平台。

| 项目 | 值 |
|---|---|
| 设备代号 | `pissarro`（Redmi Note 11 Pro） |
| SoC | MediaTek MT6877 (Dimensity 920) |
| 内核基线 | `4.14.357-Hydrogen` |
| 源码分支标识 | `android16-qpr2-root`（此树是 4.14 MTK vendor/non-GKI 内核，不是 GKI 1.0 镜像内核） |
| 架构 | `arm64` (aarch64) |
| 编译器 | AOSP clang `clang-r563880c` |

---

## 本仓库的定制内容

### 1. SUSFS v2.4.0 移植（进行中，尚未验收）

目标来源为上游 [simonpunk/susfs4ksu](https://gitlab.com/simonpunk/susfs4ksu) 的 **GKI 最新线**（`v2.4.0`，commit `45a05753`），
**不是** 上游已冻结的 `kernel-4.14` 分支（该分支停留在 `v1.5.5`）。

**状态说明：**三份核心文件和若干 4.14 适配已写入，但剩余 hook 尚未全部移植，
CI 仍在修复中；当前仓库内容不是可宣称“全量 SUSFS v2.4.0 已完成”的发布版本，
也尚无成功构建的 AnyKernel3 包。

选择理由（可核实的事实）：

- 上游 `kernel-4.14` / `4.19` / `5.4` 分支最后一次提交是 **2025-02-23**，版本 `v1.5.5`，此后不再维护；
- GKI 线（`gki-android12-5.10` ~ `gki-android16-6.12`）版本已到 `v2.4.0`，最近更新 **2026-12-05**；
- BakaSU 的 `kernel/tools/inline_hook_check.mk` 明确写明
  “*We keep tracking simonpunk's latest changes, and don't maintain ANY backward compatibility for old version of susfs*”，
  因此**使用 BakaSU 的 SUSFS 模式就必须跟上上游最新版**。

移植涉及：

- 核心实现文件 `fs/susfs.c`、`include/linux/susfs.h`、`include/linux/susfs_def.h` 已替换为 v2.4.0 源码，并对 fsnotify/SRCU 做了初步 4.14 适配；
- 上游 v2.4.0 patch 触及多个 VFS、SELinux 与内存管理文件。当前仅部分 hook 已移植，逐项状态以代码和最近 CI 日志为准；尚未完成的 hook 不应视为已支持。

#### 4.14 适配点

上游 v2.4.0 代码面向较新的 GKI 内核，移植到 4.14 需要 API 适配。以下适配点已有代码改动，但仍须通过 CI/测试验证：

| 上游写法 | 4.14 适配 | 原因 |
|---|---|---|
| `DEFINE_STATIC_SRCU()` | `DEFINE_SRCU()` | 4.14 无 `DEFINE_STATIC_SRCU` |
| fsnotify `handle_inode_event` / `fsnotify_add_inode_mark` / `FS_OPEN_PERM` / `struct qstr *` | `handle_event` / `fsnotify_add_mark` / `FS_OPEN` / `const unsigned char *` | 4.14 fsnotify ABI 不同 |
| `ida_alloc_range()`（`fs/super.c`） | `ida_pre_get()` + `ida_get_new_above()` | 4.14 需显式预分配 IDA slab，`ida_alloc_range` 不存在 |
| `__sys_setresuid()` 中挂钩 | `SYSCALL_DEFINE3(setresuid, ...)` 中挂钩 | 4.14 没有 `__sys_setresuid` |
| `fs/proc/bootconfig.c` | 未移植 | 4.14 无该文件，因此 SUSFS 的 bootconfig spoof 功能不支持；没有伪造一个 stub 文件 |

### 2. BakaSU 支持

通过现有 `ROOT_RSS` provider 使用 BakaSU（对应 `drivers/root/resukisu` 构建路径），可与 `ksu` / `ksunext` 变体配置共存；没有新建 `ROOT_BAKASU` Kconfig choice。

- 内核侧实现放在 `BakaSU/`，来源为官方 [Baka-SU/BakaSU](https://github.com/Baka-SU/BakaSU) `main` 分支（GitHub API 标记 `fork: false`）；
- 曾核对的 `z3rokwq/BakaSU` 是官方仓库的 fork，但不在当前源码树中；官方 Kconfig 中有 `CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER`，
  而 SUSFS v2.4.0 新增的 setpriority/getpriority/ioprio 隐藏功能正由这个开关控制；
- BakaSU 的 `kernel/Kbuild` **强制要求** `<ksu_dir>/../.git` 存在且能 `git rev-list --count HEAD`，
  否则直接 `$(error)` 中止编译 —— CI workflow 会在 vendored 目录内现场初始化最小 git 仓库；
- 4.14 属于 Non-GKI，不能用 `KSU_TRACEPOINT_HOOK`（上游对该配置在 Non-GKI 下 `$(error)`），
  只能走 `KSU_SUSFS`（SUSFS inline hook）或 `KSU_MANUAL_HOOK`；本仓库选 `KSU_SUSFS`；
- BakaSU 编译期会强制校验 9 处内核 hook 存在、5 处不兼容 hook 不存在。
  其中 `ksu_handle_setresuid` 在上游树中缺失（上游 SUSFS 补丁把它挂在 5.x 才有的
  `__sys_setresuid()` 上），本仓库已改为挂在 4.14 的 `SYSCALL_DEFINE3(setresuid, ...)` 上。

### 3. 多管理器兼容

同一内核可由 **KernelSU / KowSU / BakaSU** 三家管理器管理
（BakaSU `Kconfig` 的 `CONFIG_KSU_MULTI_MANAGER_SUPPORT`）。

### 4. zram 多压缩算法

目标配置：开启 `lz4`、`lz4hc`、`zstd`；保持 `deflate`、`842` 关闭。
内核 Zstd 源码已导入官方 Zstandard **v1.6.0** Linux kernel port；发布归档 SHA-256 已核验，4.14 调用方适配与构建验证仍在进行。
配置文件为 `arch/arm64/configs/hydrogen_zram.config`。
该配置尚待一次成功的完整 CI 构建及设备运行时 `/sys/block/zram0/comp_algorithm` 检查，
目前不能据此宣称设备端验证已通过。

相关配置见 `arch/arm64/configs/hydrogen_zram.config`。

### 5. 内核版本串

```
4.14.357-Rely-XcyLoveRely
```

由 `Makefile` 的 `EXTRAVERSION` 决定（替换上游的 `-Hydrogen`）。

---

## 构建

### CI（推荐）

`.github/workflows/build.yml` 提供 `workflow_dispatch`：

1. 拉取 AOSP clang `r563880c`；
2. 应用 `arch/arm64/configs/root/bakasu.config` + `hydrogen_zram.config`；
3. 编译 `Image.gz`；
4. 打包成 AnyKernel3 zip 并作为 artifact 上传。

当前 workflow_dispatch 仅开放经过本仓库配置与门禁验证的 `bakasu` 目标。

### 本地

```sh
export ARCH=arm64 SUBARCH=arm64
export CROSS_COMPILE=aarch64-linux-gnu-
export CROSS_COMPILE_ARM32=arm-linux-gnueabi-
export PATH=/path/to/clang-r563880c/bin:$PATH

make O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" pissarro_defconfig
./scripts/kconfig/merge_config.sh -m -O out \
    out/.config arch/arm64/configs/root/bakasu.config \
    arch/arm64/configs/hydrogen_zram.config
make O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" olddefconfig
make -j$(nproc) O=out LLVM=1 LLVM_IAS=1 CC="ccache clang" Image.gz
```

> **Alpine/musl 提示**：musl 没有 glibc 专属的 `__attribute_format_arg__` 宏，
> `scripts/kconfig/lkc.h` 已加 `#ifndef` 守卫，否则 kconfig 无法编译。

---

## 目录结构

```
arch/arm64/configs/root/        各 root 方案变体配置
arch/arm64/configs/hydrogen_zram.config   zram 压缩算法配置
fs/susfs.c                      SUSFS v2.4.0 内核侧实现
include/linux/susfs*.h          SUSFS 头文件
drivers/root/                   root 方案 provider（ksu/ksunext/resukisu；resukisu 路径承载 BakaSU）
BakaSU/                         官方 BakaSU 内核侧源码（vendored）
KernelSU/ KernelSU-Next/        其它 root 方案内核侧源码（vendored）
build-rely.sh                   本地构建脚本
.github/workflows/build.yml     CI 编译流程
```

---

## 免责声明

本项目与 Xiaomi / MediaTek / 上游内核维护者无关。
刷入非官方内核可能导致数据丢失或设备变砖，请自行确认具备回刷原版 boot 的能力。
