# KSU / BakaSU 内核侧来源

本仓库把三个 root 方案的内核侧实现**以源码文件形式直接收录**（不是 git submodule），
原因有二：

1. CI 的 `actions/checkout` 拉 submodule 依赖第三方仓库可达，本项目的网络环境不稳定；
2. BakaSU 的 `kernel/Kbuild` 强制要求 `<ksu_dir>/../.git` 存在且能 `git rev-list --count HEAD`，
   收录为普通文件后由构建脚本现场建一个最小本地仓库即可满足。

| 目录 | 上游仓库 | 是否官方 | 说明 |
|---|---|---|---|
| `BakaSU/` | https://github.com/Baka-SU/BakaSU | **官方** | BakaSU 官方 `main` 分支（`fork: false`） |
| `KernelSU/` | https://github.com/z3rokwq/KernelSU | fork | backslashxx/KernelSU 的 fork |
| `KernelSU-Next/` | https://github.com/z3rokwq/KernelSU-Next | fork | KernelSU-Next 的 fork |

## 关于 `drivers/root/resukisu` 这个名字

上游树里 provider 的目录名是 `resukisu`，对应 `.gitmodules` 里的 `z3rokwq/ReSukiSU`。
但事实是：

- `ReSukiSU` 就是 `BakaSU` 的旧名 —— BakaSU 官方 README 原文 “Formerly known as: ReSukiSU”；
- `z3rokwq/ReSukiSU` 这个仓库地址已被 GitHub **重定向**到 `z3rokwq/BakaSU`；
- `z3rokwq/BakaSU` 是官方 `Baka-SU/BakaSU` 的 **fork**（parent = `Baka-SU/BakaSU`），
  最后推送 2026-11-02，比官方的 2026-12-06 旧。

本仓库**只收录官方 `Baka-SU/BakaSU`**，并让 `drivers/root/resukisu` 指向 `BakaSU/kernel`，
这样 provider 目录名保持与上游一致（不破坏 `drivers/root/Makefile` 的既有结构），
而实际编译进去的是官方代码。菜单里该选项的文案也已相应更正为
“BakaSU solution support (formerly ReSukiSU)”。

构建时由 `.github/workflows/build.yml` 与 `build-rely.sh` 为这些目录补建最小 `.git`。
