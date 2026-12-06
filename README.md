# Hydrogen · Rely-XcyLoveRely

**Redmi Note 11 Pro (pissarro / MT6877) 内核 · 4.14.357**

基于 [`pissarro-development/android_kernel_xiaomi_pissarro-hydrogen`](https://github.com/pissarro-development/android_kernel_xiaomi_pissarro-hydrogen)
分支 `android16-qpr2-root` 的定制内核，面向 Android 16 QPR2 平台。

| 项目 | 值 |
|---|---|
| 设备代号 | `pissarro`（Redmi Note 11 Pro） |
| SoC | MediaTek MT6877 (Dimensity 920) |
| 内核基线 | `4.14.357-Hydrogen` |
| 目标平台 | Android 16 QPR2 / GKI 1.0 时代内核 |
| 架构 | `arm64` (aarch64) |
| 编译器 | AOSP clang `clang-r563880c` |

---

## 本仓库的定制内容

### 1. SUSFS v2.4.0（全量移植）

自上游 [simonpunk/susfs4ksu](https://gitlab.com/simonpunk/susfs4ksu) 的 **GKI 最新线**（`v2.4.0`，commit `45a05753`）移植而来，
**不是** 上游已冻结的 `kernel-4.14` 分支（该分支停留在 `v1.5.5`）。

选择理由（可核实的事实）：

- 上游 `kernel-4.14` / `4.19` / `5.4` 分支最后一次提交是 **2025-02-23**，版本 `v1.5.5`，此后不再维护；
- GKI 线（`gki-android12-5.10` ~ `gki-android16-6.12`）版本已到 `v2.4.0`，最近更新 **2026-12-05**；
- BakaSU 的 `kernel/tools/inline_hook_check.mk` 明确写明
  “*We keep tracking simonpunk's latest changes, and don't maintain ANY backward compatibility for old version of susfs*”，
  因此**使用 BakaSU 的 SUSFS 模式就必须跟上上游最新版**。

移植涉及：

- `fs/susfs.c`、`include/linux/susfs.h`、`include/linux/susfs_def.h` —— 整体升级到 v2.4.0；
- 20 个内核文件的 hook —— 4 个新增（`block/ioprio.c`、`fs/super.c`、
  `security/selinux/ss/services.c`、`security/selinux/status.c`），
  16 个变更（`fs/exec.c`、`fs/namei.c`、`fs/namespace.c`、`fs/notify/fdinfo.c`、
  `fs/open.c`、`fs/proc/base.c`、`fs/proc/fd.c`、`fs/proc/task_mmu.c`、`fs/proc_namespace.c`、
  `fs/stat.c`、`fs/statfs.c`、`kernel/sys.c`、`mm/memory.c`、
  `security/selinux/avc.c`、`security/selinux/hooks.c`、`security/selinux/selinuxfs.c`）。

#### 4.14 适配点

上游 v2.4.0 代码面向 5.10+，移植到 4.14 需要以下适配（均已在代码中以注释标注）：

| 上游写法 | 4.14 适配 | 原因 |
|---|---|---|
| `DEFINE_STATIC_SRCU()` | `DEFINE_SRCU()` | 4.14 无 `DEFINE_STATIC_SRCU` |
| fsnotify `handle_inode_event` / `fsnotify_add_inode_mark` / `FS_OPEN_PERM` / `struct qstr *` | `handle_event` / `fsnotify_add_mark` / `FS_OPEN` / `const unsigned char *` | 4.14 fsnotify ABI 不同 |
| `ida_alloc_range()`（`fs/super.c`） | `ida_get_new_above()` | `ida_alloc_range` 是 4.15+ API |
| `__sys_setresuid()` 中挂钩 | `SYSCALL_DEFINE3(setresuid, ...)` 中挂钩 | 4.14 没有 `__sys_setresuid` |
| `fs/proc/bootconfig.c` | stub | 4.14 无该文件，`SPOOF_BOOTCONFIG` 不可用 |

### 2. BakaSU 支持

新增 `drivers/root/bakasu` provider，可与原有的 `ksu` / `ksunext` / `resukisu` 并存。

- 内核侧实现放在 `BakaSU/`（官方上游 [Baka-SU/BakaSU](https://github.com/Baka-SU/BakaSU) 的 `main` 分支）。
  与 `ReSukiSU/`（`z3rokwq` 的 fork，上游 `.gitmodules` 里 `z3rokwq/ReSukiSU` 已重定向为 `z3rokwq/BakaSU`）的区别是：
  **官方 BakaSU 才有 `CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER`**，
  而 SUSFS v2.4.0 新增的 setpriority/getpriority/ioprio 隐藏功能正由这个开关控制；
- BakaSU 的 `kernel/Kbuild` **强制要求** `<ksu_dir>/../.git` 存在且能 `git rev-list --count HEAD`，
  否则直接 `$(error)` 中止编译 —— 仓库中已用本地 git 仓库兜底；
- 4.14 属于 Non-GKI，不能用 `KSU_TRACEPOINT_HOOK`（上游对该配置在 Non-GKI 下 `$(error)`），
  只能走 `KSU_SUSFS`（SUSFS inline hook）或 `KSU_MANUAL_HOOK`；本仓库选 `KSU_SUSFS`；
- BakaSU 编译期会强制校验 9 处内核 hook 存在、5 处不兼容 hook 不存在。
  其中 `ksu_handle_setresuid` 在上游树中缺失（上游 SUSFS 补丁把它挂在 5.x 才有的
  `__sys_setresuid()` 上），本仓库已改为挂在 4.14 的 `SYSCALL_DEFINE3(setresuid, ...)` 上。

### 3. 多管理器兼容

同一内核可由 **KernelSU / KowSU / BakaSU** 三家管理器管理
（BakaSU `Kconfig` 的 `CONFIG_KSU_MULTI_MANAGER_SUPPORT`）。

### 4. zram 多压缩算法

- 开启：`lz4`（默认）、**`lz4hc`**、**`zstd`**；
- 关闭：`deflate`（被 zstd 全面取代）、`842`（IBM POWER 专用，ARM 上无意义）；
- 运行时仍可通过 `/sys/block/zram0/comp_algorithm` 切换。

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
2. 应用 `arch/arm64/configs/root/<variant>.config` + `hydrogen_zram.config`；
3. 编译 `Image.gz`；
4. 打包成 AnyKernel3 zip 并作为 artifact 上传。

可选变体：`bakasu` / `ksu` / `ksunext` / `resukisu` / `vanilla`。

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
drivers/root/                   root 方案 provider（bakasu/ksu/ksunext/resukisu）
BakaSU/                         官方 BakaSU 内核侧实现（git submodule）
KernelSU/ KernelSU-Next/ ReSukiSU/   其它 root 方案内核侧实现（git submodule）
build-rely.sh                   本地构建脚本
.github/workflows/build.yml     CI 编译流程
```

---

## 免责声明

本项目与 Xiaomi / MediaTek / 上游内核维护者无关。
刷入非官方内核可能导致数据丢失或设备变砖，请自行确认具备回刷原版 boot 的能力。
