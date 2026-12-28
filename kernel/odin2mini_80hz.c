// SPDX-License-Identifier: GPL-2.0
/*
 * AYN Odin 2 Mini: 80 Hz panel mode, for evenly paced 40 fps. Unofficial.
 *
 * The DSI link cannot carry 80 Hz in RGB888 (1055 Mbps/lane; the limit is between 950 and 1003). So:
 *   80 Hz mode (pixel clock >= 170 MHz): packed RGB666 link, 6-bit dither, mini-LED local dimming off
 *   every other mode:                    RGB888 link, stock dither, local dimming on (stock)
 * Packed RGB666 needs 791 Mbps/lane, the same as stock 60 Hz. The panel datasheet does not list it, but it works.
 * The backlight FPGA misreads it (and RGB565), which is why local dimming has to be off in that mode.
 * The only backlight register written is 0x0500 (miniled_enable in AYN's driver), 0x0000 or 0x8000.
 */
#include <linux/module.h>
#include <linux/kprobes.h>
#include <linux/platform_device.h>
#include <linux/i2c.h>
#include <linux/workqueue.h>
#include <drm/drm_mipi_dsi.h>
#include <drm/drm_modes.h>

/* struct msm_dsi_host offsets, from the running kernel's BTF. load.sh re-checks them at every boot. */
#define OFF_PDEV	32
#define OFF_LANES	528
#define OFF_FORMAT	532
#define PANEL_HOST	"ae96000.dsi"
#define BL_DEVICE	"3-0046"
#define BL_NAME		"odin2miniled"
#define REG_ZONES	0x0500
#define ZONES_ON	0x8000
#define ZONES_OFF	0x0000
#define LIMIT_KHZ	170000
/* Used only when the picture starts. The backlight chip needs a moment before it answers, then this stops. */
#define RETRY_MS	20	/* try again this soon if there was no answer */
#define RETRY_MAX_MS	2000	/* give up after this long */
#define CONFIRM_MS	500	/* one last look, in case the chip changed it back while starting */

struct dither_cfg {	/* same layout as struct dpu_hw_dither_cfg */
	u64 flags;
	u32 temporal_en, c0, c1, c2, c3, matrix[16];
};
static struct dither_cfg cfg = {
	.c0 = 6, .c1 = 6, .c2 = 6, .c3 = 6,
	.matrix = { 15, 7, 13, 5, 3, 11, 1, 9, 12, 4, 14, 6, 0, 8, 2, 10 },
};

static int limited_colour;	/* 1 while the panel is in the 80 Hz mode */
module_param(limited_colour, int, 0444);
static bool logs;		/* say when the mode or local dimming changes. Errors are always logged. */
module_param(logs, bool, 0644);
static void *panel_host;
static unsigned long started;	/* jiffies */
static bool confirming;

static int bl_read(struct i2c_client *c, u16 *val)
{
	u8 reg[2] = { REG_ZONES >> 8, REG_ZONES & 0xff }, buf[2];
	struct i2c_msg m[2] = {
		{ .addr = c->addr, .len = 2, .buf = reg },
		{ .addr = c->addr, .flags = I2C_M_RD, .len = 2, .buf = buf },
	};
	int ret = i2c_transfer(c->adapter, m, 2);

	*val = buf[0] << 8 | buf[1];
	return ret == 2 ? 0 : -EIO;
}

static int bl_write(struct i2c_client *c, u16 val)
{
	u8 buf[4] = { REG_ZONES >> 8, REG_ZONES & 0xff, val >> 8, val & 0xff };
	struct i2c_msg m = { .addr = c->addr, .len = 4, .buf = buf };

	return i2c_transfer(c->adapter, &m, 1) == 1 ? 0 : -EIO;
}

/* Returns 0 once the register reads back as wanted. Refuses to touch an unexpected value. */
static int set_zones(u16 want)
{
	struct device *dev = bus_find_device_by_name(&i2c_bus_type, NULL, BL_DEVICE);
	struct i2c_client *c = dev ? i2c_verify_client(dev) : NULL;
	int ret = -ENODEV;
	u16 now;

	if (c && !strcmp(c->name, BL_NAME)) {
		ret = bl_read(c, &now);
		if (!ret && now != want) {
			if (now != ZONES_ON && now != ZONES_OFF) {
				pr_err_ratelimited("odin2mini_80hz: backlight register reads %04x, not touched\n", now);
				ret = -EINVAL;
			} else {
				ret = bl_write(c, want);
				if (!ret)
					ret = bl_read(c, &now);
				if (!ret && now != want)
					ret = -EIO;
				if (!ret && READ_ONCE(logs))
					pr_info("odin2mini_80hz: local dimming %s after %u ms\n", want ? "on" : "off",
						jiffies_to_msecs(jiffies - READ_ONCE(started)));
			}
		}
	}
	put_device(dev);
	return ret;
}

static void zones_fn(struct work_struct *work)
{
	int ret = set_zones(READ_ONCE(limited_colour) ? ZONES_OFF : ZONES_ON);
	unsigned int next;

	if (!ret) {
		if (READ_ONCE(confirming))
			return;
		WRITE_ONCE(confirming, true);
		next = CONFIRM_MS;
	} else if (time_before(jiffies, READ_ONCE(started) + msecs_to_jiffies(RETRY_MAX_MS))) {
		next = RETRY_MS;
	} else {
		pr_err("odin2mini_80hz: could not set local dimming (%d)\n", ret);
		return;
	}
	queue_delayed_work(system_freezable_wq, to_delayed_work(work), msecs_to_jiffies(next));
}
static DECLARE_DELAYED_WORK(zones_work, zones_fn);

static void set_zones_soon(void)	/* safe in a kprobe: only queues work */
{
	WRITE_ONCE(started, jiffies);
	WRITE_ONCE(confirming, false);
	mod_delayed_work(system_freezable_wq, &zones_work, 0);
}

static bool is_panel(void *host)
{
	struct platform_device *pdev = host ? *(struct platform_device **)(host + OFF_PDEV) : NULL;

	return pdev && !strcmp(dev_name(&pdev->dev), PANEL_HOST);
}

/* msm_dsi_host_set_display_mode(host, mode): runs before clocks and packets are worked out */
static int mode_pre(struct kprobe *p, struct pt_regs *regs)
{
	void *host = (void *)regs->regs[0];
	const struct drm_display_mode *m = (void *)regs->regs[1];
	u32 *format = host + OFF_FORMAT;
	bool on;

	if (!m || !is_panel(host))
		return 0;
	if (*(u32 *)(host + OFF_LANES) != 4 ||
	    (*format != MIPI_DSI_FMT_RGB888 && *format != MIPI_DSI_FMT_RGB666_PACKED)) {
		pr_err_ratelimited("odin2mini_80hz: unexpected host contents, not touched\n");
		return 0;
	}
	on = m->clock >= LIMIT_KHZ;
	*format = on ? MIPI_DSI_FMT_RGB666_PACKED : MIPI_DSI_FMT_RGB888;
	panel_host = host;
	WRITE_ONCE(limited_colour, on);
	if (READ_ONCE(logs))
		pr_info("odin2mini_80hz: %s, clock %d kHz\n", on ? "RGB666 packed" : "RGB888", m->clock);
	if (on)
		set_zones_soon();
	return 0;
}

/* msm_dsi_host_enable(host): picture starts, also after sleep. Set dimming as soon as the chip answers. */
static int enable_pre(struct kprobe *p, struct pt_regs *regs)
{
	if (is_panel((void *)regs->regs[0]))
		set_zones_soon();
	return 0;
}

static int dither_pre(struct kprobe *p, struct pt_regs *regs)
{
	if (READ_ONCE(limited_colour))
		regs->regs[1] = (unsigned long)&cfg;
	return 0;
}

static struct kprobe kp_mode = { .symbol_name = "msm_dsi_host_set_display_mode", .pre_handler = mode_pre };
static struct kprobe kp_enable = { .symbol_name = "msm_dsi_host_enable", .pre_handler = enable_pre };
static struct kprobe kp_dither = { .symbol_name = "dpu_hw_pp_setup_dither", .pre_handler = dither_pre };
static struct kprobe *kps[] = { &kp_mode, &kp_enable, &kp_dither };

static int __init o2m_init(void)
{
	BUILD_BUG_ON(sizeof(struct dither_cfg) != 96);
	limited_colour = 0;
	return register_kprobes(kps, ARRAY_SIZE(kps));
}

static void __exit o2m_exit(void)
{
	unregister_kprobes(kps, ARRAY_SIZE(kps));
	cancel_delayed_work_sync(&zones_work);
	set_zones(ZONES_ON);
	if (panel_host)
		*(u32 *)(panel_host + OFF_FORMAT) = MIPI_DSI_FMT_RGB888;
}
module_init(o2m_init);
module_exit(o2m_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("AYN Odin 2 Mini 80 Hz limited colour mode");
