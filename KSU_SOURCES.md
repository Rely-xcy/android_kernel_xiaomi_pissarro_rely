# KSU / BakaSU 内核侧来源

本仓库把四个 root 方案的内核侧实现**以源码文件形式直接收录**（不是 git submodule），
原因有二：

1. CI 的 `actions/checkout` 拉 submodule 依赖第三方仓库可达，本项目的网络环境不稳定；
2. BakaSU 的 `kernel/Kbuild` 强制要求 `<ksu_dir>/../.git` 存在且能 `git rev-list --count HEAD`，
   收录为普通文件后由构建脚本现场建一个最小本地仓库即可满足。

| 目录 | 上游仓库 | 说明 |
|---|---|---|
| `KernelSU/` | https://github.com/z3rokwq/KernelSU | backslashxx/KernelSU 的 fork |
| `KernelSU-Next/` | https://github.com/z3rokwq/KernelSU-Next | KernelSU-Next 的 fork |
| `ReSukiSU/` | https://github.com/Baka-SU/BakaSU | 官方 BakaSU（原名 ReSukiSU） |
| `BakaSU/` | https://github.com/Baka-SU/BakaSU | 官方 BakaSU，与 `ReSukiSU/` 同源 |

> `ReSukiSU/` 与 `BakaSU/` 当前是同一份官方 BakaSU 源码：
> 上游 `.gitmodules` 里 `z3rokwq/ReSukiSU` 已被 GitHub 重定向到 `z3rokwq/BakaSU`，
> 而 BakaSU 官方 README 写明 “Formerly known as: ReSukiSU”，两者是同一项目的两个名字。
> 保留两个目录名是为了不破坏上游 `drivers/root/resukisu` 符号链接的既有结构。

构建时由 `.github/workflows/build.yml` 与 `build-rely.sh` 为这些目录补建最小 `.git`。
