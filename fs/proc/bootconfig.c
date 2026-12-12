// SPDX-License-Identifier: GPL-2.0
/*
 * /proc/bootconfig - Extra boot configuration
 */
#include <linux/bootconfig.h>
#include <linux/fs.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/proc_fs.h>
#include <linux/seq_file.h>
#include <linux/slab.h>
#include <linux/string.h>

#ifdef CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG
extern struct static_key_false susfs_is_fake_cmdline_or_bootconfig_buffer_set;
extern void susfs_spoof_cmdline_or_bootconfig(struct seq_file *m);
#endif

static char *saved_boot_config;

static int boot_config_proc_show(struct seq_file *m, void *v)
{
#ifdef CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG
	if (static_branch_likely(&susfs_is_fake_cmdline_or_bootconfig_buffer_set)) {
		susfs_spoof_cmdline_or_bootconfig(m);
		return 0;
	}
#endif
	if (saved_boot_config)
		seq_puts(m, saved_boot_config);
	return 0;
}

static int boot_config_proc_open(struct inode *inode, struct file *file)
{
	return single_open(file, boot_config_proc_show, NULL);
}

static const struct file_operations boot_config_proc_fops = {
	.open = boot_config_proc_open,
	.read = seq_read,
	.llseek = seq_lseek,
	.release = single_release,
};

static int __init copy_xbc_key_value_list(char *dst, size_t size)
{
	struct xbc_node *leaf, *value_node;
	const char *value;
	char key[XBC_KEYLEN_MAX];
	size_t total = 0, remaining;
	char quote;
	char *out;
	int ret;

	xbc_for_each_key_value(leaf, value) {
		ret = xbc_node_compose_key(leaf, key, sizeof(key));
		if (ret < 0)
			return ret;
		remaining = total < size ? size - total : 0;
		out = dst && remaining ? dst + total : NULL;
		ret = snprintf(out, remaining, "%s = ", key);
		if (ret < 0)
			return ret;
		total += ret;
		value_node = xbc_node_get_child(leaf);
		if (!value_node) {
			remaining = total < size ? size - total : 0;
			out = dst && remaining ? dst + total : NULL;
			ret = snprintf(out, remaining, "\"\"\n");
			if (ret < 0)
				return ret;
			total += ret;
			continue;
		}
		xbc_array_for_each_value(value_node, value) {
			quote = strchr(value, '"') ? '\'' : '"';
			remaining = total < size ? size - total : 0;
			out = dst && remaining ? dst + total : NULL;
			ret = snprintf(out, remaining, "%c%s%c%s", quote, value,
				       quote, value_node->next ? ", " : "\n");
			if (ret < 0)
				return ret;
			total += ret;
		}
	}
	return total > INT_MAX ? -EOVERFLOW : total;
}

static int __init proc_boot_config_init(void)
{
	int len;

	len = copy_xbc_key_value_list(NULL, 0);
	if (len < 0)
		return len;
	if (len > 0) {
		saved_boot_config = kzalloc(len + 1, GFP_KERNEL);
		if (!saved_boot_config)
			return -ENOMEM;
		len = copy_xbc_key_value_list(saved_boot_config, len + 1);
		if (len < 0) {
			kfree(saved_boot_config);
			saved_boot_config = NULL;
			return len;
		}
	}
	if (!proc_create("bootconfig", 0444, NULL, &boot_config_proc_fops)) {
		kfree(saved_boot_config);
		saved_boot_config = NULL;
		return -ENOMEM;
	}
	return 0;
}
fs_initcall(proc_boot_config_init);
