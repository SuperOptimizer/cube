/* cube-menu TITLE ENTRY... : a menu on the Cube's screen, for the pad, the volume keys or a finger. Prints the number of the entry chosen (from 0).
   -t SECONDS: takes the first entry if nobody touches anything for so long. -m: a message only; stays until it is killed.
   -k: a message only, until any button or a finger.
   -g: before it gives up the screen on its way out, waits for its standard input to end (so that what was drawn stays). */
#include <dirent.h>
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>
#include "font.h" /* 16x32, made by pack.sh from the kernel's lib/fonts */

static uint32_t *px, W, H, pitch;
static int drm;

static int bad(const char *what) { return fprintf(stderr, "cube-menu: %s: %s\n", what, strerror(errno)), 1; }
static int screen(void)
{
    static uint32_t conns[8], crtcs[8], encs[8], fbs[8];
    static struct drm_mode_modeinfo modes[32];
    for (int i = 0; i < 50 && (drm = open("/dev/dri/card0", O_RDWR | O_CLOEXEC)) < 0; i++) usleep(100000);
    if (drm < 0) return bad("card0");
    struct drm_mode_card_res r = {.connector_id_ptr = (uintptr_t)conns, .crtc_id_ptr = (uintptr_t)crtcs, .encoder_id_ptr = (uintptr_t)encs, .fb_id_ptr = (uintptr_t)fbs,
                                  .count_connectors = 8, .count_crtcs = 8, .count_encoders = 8, .count_fbs = 8};
    if (ioctl(drm, DRM_IOCTL_MODE_GETRESOURCES, &r) || !r.count_connectors || !r.count_crtcs) return bad("resources");
    struct drm_mode_get_connector c = {.connector_id = conns[0]};
    if (ioctl(drm, DRM_IOCTL_MODE_GETCONNECTOR, &c)) return bad("connector");
    if (!c.count_modes) return errno = ENODEV, bad("no mode");
    c = (struct drm_mode_get_connector){.connector_id = conns[0], .modes_ptr = (uintptr_t)modes, .count_modes = c.count_modes < 32 ? c.count_modes : 32};
    if (ioctl(drm, DRM_IOCTL_MODE_GETCONNECTOR, &c)) return bad("modes");
    struct drm_mode_create_dumb d = {.width = W = modes[0].hdisplay, .height = H = modes[0].vdisplay, .bpp = 32};
    if (ioctl(drm, DRM_IOCTL_MODE_CREATE_DUMB, &d)) return bad("buffer");
    pitch = d.pitch / 4;
    struct drm_mode_fb_cmd2 f = {.width = W, .height = H, .pixel_format = 0x34325258 /* XR24 */, .handles = {d.handle}, .pitches = {d.pitch}};
    if (ioctl(drm, DRM_IOCTL_MODE_ADDFB2, &f)) return bad("framebuffer");
    struct drm_mode_map_dumb m = {.handle = d.handle};
    if (ioctl(drm, DRM_IOCTL_MODE_MAP_DUMB, &m)) return bad("map");
    px = mmap(0, d.size, PROT_READ | PROT_WRITE, MAP_SHARED, drm, (off_t)m.offset);
    if (px == MAP_FAILED) return bad("mmap");
    memset(px, 0, d.size);
    struct drm_mode_crtc s = {.crtc_id = crtcs[0], .fb_id = f.fb_id, .set_connectors_ptr = (uintptr_t)conns, .count_connectors = 1, .mode_valid = 1, .mode = modes[0]};
    if (ioctl(drm, DRM_IOCTL_MODE_SETCRTC, &s)) return bad("setcrtc");
    fprintf(stderr, "cube-menu: %ux%u, %d Hz\n", W, H, modes[0].vrefresh);
    return 0;
}
static void box(int x, int y, int w, int h, uint32_t c)
{
    for (int j = y; j < y + h; j++)
        for (int i = x; i < x + w; i++)
            if ((unsigned)i < W && (unsigned)j < H) px[(unsigned)i * pitch + W - 1 - (unsigned)j] = c; /* the panel sits a quarter turn to the left */
}
static void text(int x, int y, const char *s, uint32_t c)
{
    for (; *s; s++, x += 16)
        for (int j = 0; j < 32; j++)
            for (int i = 0; i < 16; i++)
                if (font[(unsigned char)*s * 64 + j * 2 + i / 8] >> (7 - i % 8) & 1) box(x + i, y + j, 1, 1, c);
}
enum { BACK = 0x101418, INK = 0xe8e8e8, DIM = 0x8a949e, BAR = 0x2f6fdb, TOP = 120, ROW = 64 };
static const char *title;
static char **items;
static int n, at, hints = 1;
static void draw(int left)
{
    char t[46];
    box(0, 0, (int)W, (int)H, BACK);
    text(32, 32, title, INK);
    box(32, 80, (int)W - 64, 2, BAR);
    for (int i = 0; i < n; i++) {
        if (i == at) box(16, TOP + i * ROW, (int)W - 32, ROW - 8, BAR);
        snprintf(t, sizeof t, "%.40s", items[i]), text(40, TOP + i * ROW + 12, t, INK);
    }
    if (!n || !hints) return;
    if (left > 0) snprintf(t, sizeof t, "Starting the first in %d", left), text(32, (int)H - 88, t, DIM);
    text(32, (int)H - 48, "D-pad or volume: move   A: start", DIM);
}
static double now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec + (double)t.tv_nsec / 1e9;
}
int main(int argc, char **argv)
{
    int o, wait = 0, message = 0, any = 0, hold = 0, chosen = -1;
    while ((o = getopt(argc, argv, "+t:mkg")) != -1) o == 't' ? (void)(wait = atoi(optarg)) : o == 'm' ? (void)(message = 1) : o == 'k' ? (void)(any = 1) : (void)(hold = 1);
    if (optind >= argc) return fprintf(stderr, "cube-menu [-t SECONDS] [-m] [-k] [-g] TITLE ENTRY...\n"), 2;
    title = argv[optind], items = argv + optind + 1, n = argc - optind - 1;
    if (message || any) at = -1, hints = 0;
    if (screen()) return 1;
    draw(wait);
    if (message)
        for (;;) pause();

    struct pollfd p[16];
    int np = 0, ty = -1, was = 0, last = wait;
    struct input_absinfo tx[16] = {0};
    DIR *d = opendir("/dev/input");
    for (struct dirent *e; d && (e = readdir(d)) && np < 16;) {
        char f[300];
        if (strncmp(e->d_name, "event", 5)) continue;
        snprintf(f, sizeof f, "/dev/input/%s", e->d_name);
        if ((p[np].fd = open(f, O_RDONLY | O_NONBLOCK)) < 0) continue;
        if (ioctl(p[np].fd, EVIOCGABS(ABS_MT_POSITION_X), &tx[np]) || tx[np].maximum <= 0) tx[np].maximum = 0;
        p[np++].events = POLLIN;
    }
    double end = now() + wait;
    while (chosen < 0) {
        if (wait) {
            int left = (int)(end - now()) + 1;
            if (now() >= end) { chosen = 0; break; }
            if (left != last) draw(last = left);
        }
        poll(p, (nfds_t)np, 200);
        for (int i = 0; i < np; i++) {
            struct input_event e;
            while (read(p[i].fd, &e, sizeof e) == sizeof e) {
                int go = 0;
                if (any) { if (e.type == EV_KEY && e.value == 1 && e.code != KEY_POWER) chosen = 0; continue; }
                if (getenv("CUBE_MENU_DEBUG") && e.type != EV_SYN) fprintf(stderr, "input %d: type %d code %d value %d\n", i, e.type, e.code, e.value);
                if (e.type == EV_KEY && e.value) { /* (the pad says up and down as ABS_HAT0Y as well: once is enough) */
                    if (e.code == BTN_DPAD_UP || e.code == KEY_UP || e.code == KEY_VOLUMEUP) go = -1;
                    if (e.code == BTN_DPAD_DOWN || e.code == KEY_DOWN || e.code == KEY_VOLUMEDOWN) go = 1;
                    if (e.value == 1 && (e.code == BTN_SOUTH || e.code == BTN_START || e.code == KEY_ENTER)) chosen = at;
                }
                if (e.type == EV_ABS && e.code == ABS_Y && !tx[i].maximum) { /* the left stick: once for every push */
                    struct input_absinfo a;
                    if (!ioctl(p[i].fd, EVIOCGABS(ABS_Y), &a) && a.maximum > a.minimum) {
                        int mid = (a.maximum + a.minimum) / 2, far = (a.maximum - a.minimum) / 4, s = e.value > mid + far ? 1 : e.value < mid - far ? -1 : 0;
                        if (s != was) go = was = s;
                    }
                }
                if (tx[i].maximum && e.type == EV_ABS && e.code == ABS_MT_POSITION_X) ty = (int)H - 1 - (int)((long)e.value * (long)H / (tx[i].maximum + 1));
                if (tx[i].maximum && e.type == EV_KEY && e.code == BTN_TOUCH && !e.value && ty >= TOP && (ty - TOP) / ROW < n) chosen = at = (ty - TOP) / ROW, draw(0);
                if (go) at = (at + go + n) % n;
                if (go || ty >= 0) wait = 0;
                if (go) draw(0);
            }
        }
    }
    printf("%d\n", chosen), fflush(stdout);
    if (hold) {
        char c;
        fclose(stdout);
        while (read(0, &c, 1) > 0) {}
    }
    return 0;
}
