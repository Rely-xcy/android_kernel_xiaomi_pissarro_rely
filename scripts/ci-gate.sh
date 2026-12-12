#!/bin/sh
# CI 门禁：检查 Rely 统一配置与构建产物。
# 任一硬性条件失败即非零退出，后续打包步骤不会执行。
set -eu
OUT=${1:-out}
CFG=$OUT/.config
REL=$OUT/include/config/kernel.release
IMG=$OUT/arch/arm64/boot/Image.gz
MAP=$OUT/System.map
FAIL=0

pass() { printf '[PASS] %s\n' "$1"; }
fail() { printf '[FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }
require_y() {
    if grep -qx "$1=y" "$CFG"; then pass "$1=y"; else fail "$1 应为 y"; fi
}
require_n() {
    if grep -qx "# $1 is not set" "$CFG"; then pass "$1=n"; else fail "$1 应关闭"; fi
}
require_file() {
    if [ -s "$1" ]; then pass "$1 ($(wc -c < "$1") bytes)"; else fail "缺失或为空：$1"; fi
}

printf '%s\n' '=== root ==='
for c in CONFIG_ROOT CONFIG_ROOT_RSS CONFIG_KSU CONFIG_KSU_SUSFS \
         CONFIG_KSU_SUSFS_SUS_PATH CONFIG_KSU_SUSFS_SUS_MOUNT \
         CONFIG_KSU_SUSFS_SUS_KSTAT CONFIG_KSU_SUSFS_OPEN_REDIRECT \
         CONFIG_KSU_SUSFS_SUS_MAP CONFIG_KSU_SUSFS_SPOOF_UNAME \
         CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER CONFIG_KSU_MULTI_MANAGER_SUPPORT; do
    require_y "$c"
done
require_y CONFIG_BOOT_CONFIG
require_n CONFIG_KSU_TRACEPOINT_HOOK
require_n CONFIG_KSU_MANUAL_HOOK

printf '%s\n' '=== BBG anti-brick ==='
require_y CONFIG_BBG
if grep -qx 'CONFIG_BBG=y' "$CFG" && \
   grep -qx 'CONFIG_LSM="lockdown,yama,loadpin,safesetid,integrity,baseband_guard,selinux,smack,tomoyo,apparmor,bpf"' "$CFG"; then
    pass 'CONFIG_LSM 含 baseband_guard（在 selinux 前）'
else
    fail 'CONFIG_LSM 未含 baseband_guard 或顺序不对'
fi

printf '%s\n' '=== networking (BBR) ==='
require_y CONFIG_TCP_CONG_ADVANCED
require_y CONFIG_TCP_CONG_BBR
require_y CONFIG_DEFAULT_BBR
require_y CONFIG_NET_SCH_FQ
if grep -qx 'CONFIG_DEFAULT_TCP_CONG="bbr"' "$CFG"; then
    pass 'DEFAULT_TCP_CONG=bbr'
else
    fail 'DEFAULT_TCP_CONG 不是 bbr'
fi

printf '%s\n' '=== memory enhancements ==='
require_y CONFIG_KSM
require_y CONFIG_FRONTSWAP
require_y CONFIG_ZSWAP
require_y CONFIG_ZPOOL
require_y CONFIG_ZSMALLOC_STAT
require_y CONFIG_DEBUG_FS
require_y CONFIG_SLAB_FREELIST_RANDOM
require_y CONFIG_SLAB_FREELIST_HARDENED
require_y CONFIG_IDLE_PAGE_TRACKING

printf '%s\n' '=== zram ==='
require_y CONFIG_ZRAM
require_y CONFIG_ZSMALLOC
require_y CONFIG_ZRAM_DEFAULT_ZSTD
require_y CONFIG_CRYPTO_ZSTD
require_y CONFIG_ZSTD_COMMON
require_y CONFIG_ZSTD_COMPRESS
require_y CONFIG_ZSTD_DECOMPRESS
require_y CONFIG_CRYPTO_LZ4
require_y CONFIG_CRYPTO_LZ4HC
require_n CONFIG_CRYPTO_842

# CONFIG_CRYPTO_DEFLATE 无法在本树关闭：CONFIG_ANDROID_DEFAULT_SETTING=y
# 会依次 select INET6_IPCOMP -> XFRM_IPCOMP -> CRYPTO_DEFLATE，而 select
# 优先于 fragment 的 "is not set"。它只影响 zram 候选算法列表，不影响
# lz4/lz4hc/zstd 可用性，故降为提示。
if grep -qx 'CONFIG_CRYPTO_DEFLATE=y' "$CFG"; then
    printf '[INFO] %s\n' 'CONFIG_CRYPTO_DEFLATE=y（由 ANDROID_DEFAULT_SETTING select 链强制开启，不影响 zram 目标算法）'
fi

printf '%s\n' '=== Zstandard source version ==='
ZSTD_HEADER="$(dirname "$0")/../include/linux/zstd_lib.h"
if grep -Eq '^#define ZSTD_VERSION_MAJOR[[:space:]]+1$' "$ZSTD_HEADER" && \
   grep -Eq '^#define ZSTD_VERSION_MINOR[[:space:]]+6$' "$ZSTD_HEADER" && \
   grep -Eq '^#define ZSTD_VERSION_RELEASE[[:space:]]+0$' "$ZSTD_HEADER"; then
    pass 'Zstandard v1.6.0'
else
    fail 'Zstandard source version is not v1.6.0'
fi

printf '%s\n' '=== SUSFS source version ==='
if grep -q '^#define SUSFS_VERSION "v2.4.0"$' "$(dirname "$0")/../include/linux/susfs.h"; then
    pass 'SUSFS_VERSION=v2.4.0'
else
    fail 'SUSFS 头文件版本不是 v2.4.0'
fi

printf '%s\n' '=== kernel release ==='
if [ -s "$REL" ]; then
    r=$(cat "$REL")
    printf '[INFO] kernel.release=%s\n' "$r"
    case "$r" in
        4.14.357-Rely*) pass '版本串与用户指定值一致' ;;
        *) fail "内核版本串不符：$r" ;;
    esac
else
    fail "缺少 $REL"
fi

printf '%s\n' '=== build outputs ==='
require_file "$IMG"
require_file "$OUT/vmlinux"
require_file "$MAP"
require_file prebuilts/dtb.img
require_file prebuilts/dtbo.img
if [ -s "$IMG" ]; then
    if gzip -t "$IMG"; then pass 'Image.gz gzip 完整性'; else fail 'Image.gz gzip 校验失败'; fi
fi

printf '%s\n' '=== required linked symbols ==='
if [ -s "$MAP" ]; then
    for s in susfs_init susfs_is_current_ksu_domain susfs_is_inode_sus_kstat \
             statfs_by_dentry_wrapper calculate_f_flags_wrapper \
             susfs_is_priority_uid_filtered \
             susfs_set_sus_path_uid_filter susfs_parse_sus_path_app_strings \
             susfs_is_uid_allowed_for_sus_path \
             ksu_handle_execveat ksu_handle_faccessat ksu_handle_stat \
             ksu_handle_sys_read ksu_handle_sys_reboot ksu_handle_setresuid \
             zstd_get_params zstd_compress_stream zstd_decompress_stream \
             zstd_init_dstream \
             tcp_register_congestion_control tcp_cong_list_lock \
             ksm_scan_thread frontswap_register_ops; do
        if grep -qw "$s" "$MAP"; then pass "symbol $s"; else fail "缺少 symbol $s"; fi
    done
fi

printf '门禁结果：%d 项失败\n' "$FAIL"
[ "$FAIL" -eq 0 ]
