#!/usr/bin/env python3
"""
替代 merge_config.sh（上游脚本在 busybox 环境 cp 失败）。
把若干 config fragment 合并进 .config：
  - 处理 CONFIG_X=y / CONFIG_X="str" / # CONFIG_X is not set
  - 后写的覆盖先写的
然后由调用方执行 make olddefconfig 处理依赖。
"""
import re, sys, os

if len(sys.argv) < 3:
    print('用法: merge_cfg.py <base.config> <frag1> [frag2 ...]')
    sys.exit(1)

base = sys.argv[1]
frags = sys.argv[2:]

# 解析 base
entries = {}   # key -> 整行
order = []     # 保持顺序
for line in open(base, encoding='utf-8', errors='replace'):
    line = line.rstrip('\n')
    m = re.match(r'^(CONFIG_[A-Za-z0-9_]+)=', line)
    if m:
        k = m.group(1)
        if k not in entries:
            order.append(k)
        entries[k] = line
        continue
    m = re.match(r'^# (CONFIG_[A-Za-z0-9_]+) is not set$', line)
    if m:
        k = m.group(1)
        if k not in entries:
            order.append(k)
        entries[k] = line
        continue
    order.append(None)  # 非配置行占位（注释/空行）
    entries.setdefault('__raw__', []).append(line)

# 为了简单：base 原样保留，fragment 的键覆盖值，新增键追加到末尾
raw_base = open(base, encoding='utf-8', errors='replace').read()

changed = []
added = []
for frag in frags:
    for line in open(frag, encoding='utf-8', errors='replace'):
        line = line.rstrip('\n')
        if not line.strip():
            continue
        m = re.match(r'^(CONFIG_[A-Za-z0-9_]+)=(.*)$', line)
        if m:
            k, v = m.group(1), m.group(2)
            newline = line
        else:
            m = re.match(r'^# (CONFIG_[A-Za-z0-9_]+) is not set$', line)
            if not m:
                continue
            k = m.group(1)
            newline = line

        if k in entries:
            if entries[k] != newline:
                raw_base = re.sub(r'^' + re.escape(k) + r'=.*$', newline, raw_base, flags=re.M)
                raw_base = re.sub(r'^# ' + re.escape(k) + r' is not set$', newline, raw_base, flags=re.M)
                entries[k] = newline
                changed.append(k)
        else:
            raw_base += '\n' + newline
            entries[k] = newline
            added.append(k)

open(base, 'w', encoding='utf-8').write(raw_base.rstrip('\n') + '\n')
print('覆盖 %d 项，新增 %d 项' % (len(changed), len(added)))
for k in changed:
    print('  ~', entries[k])
for k in added:
    print('  +', entries[k])
