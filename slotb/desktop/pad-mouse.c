/* pad-mouse : the Cube's sticks and buttons as a mouse and a few keys, for the desktop. Home gives the pad to a
   game, and takes it back; so does "game" or "mouse", written to /run/pad-mouse. After "game", Home is F1, which is
   RetroArch's menu, and only Home held for a second takes the pad back.
   Left stick: pointer; right stick: wheel; A or R2: left button; B: right button; L2: middle button; D-pad: arrows;
   Y: Enter; X: the keyboard on the screen (runs desktop-keys); Start: the menu; Select: Escape; L1, R1: previous, next window. */
#include <dirent.h>
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
static int ui;
static void put(int t, int c, int v) { struct input_event e = {.type = t, .code = c, .value = v}; if (write(ui, &e, sizeof e) < 0) perror("pad-mouse"); }
static void sync_(void) { put(EV_SYN, SYN_REPORT, 0); }
static const struct { int from, to[2]; } key[] = {
    {BTN_SOUTH, {BTN_LEFT}}, {BTN_EAST, {BTN_RIGHT}}, {BTN_WEST, {KEY_ENTER}}, {BTN_DPAD_UP, {KEY_UP}}, {BTN_DPAD_DOWN, {KEY_DOWN}},
    {BTN_DPAD_LEFT, {KEY_LEFT}}, {BTN_DPAD_RIGHT, {KEY_RIGHT}}, {BTN_SELECT, {KEY_ESC}}, {BTN_START, {KEY_LEFTMETA, KEY_SPACE}},
    {BTN_TL, {KEY_LEFTMETA, KEY_LEFT}}, {BTN_TR, {KEY_LEFTMETA, KEY_RIGHT}}};
#define KEYS (sizeof key / sizeof *key)
static int on = 1, pad = -1, told; /* told: a program asked for the pad, not Home */
static void take(int o)
{
    if (o == on) return;
    on = o; ioctl(pad, EVIOCGRAB, on);
    if (!on) { for (unsigned i = 0; i < KEYS; i++) for (int j = 0; j < 2; j++) if (key[i].to[j]) put(EV_KEY, key[i].to[j], 0); put(EV_KEY, BTN_MIDDLE, 0); sync_(); } /* what is held now, nobody would let go */
}
static float curve(int v, int max) { float f = (float)v / max, a = fabsf(f); if (a < .12f) return 0; a = (a - .12f) / .88f; return copysignf(a * a, f); }
int main(int argc, char **argv) /* (a device of another name: as the argument) */
{
    if (argc > 1) pad = open(argv[1], O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    char p[300], n[80];
    DIR *d = opendir("/dev/input"); struct dirent *e;
    while (d && pad < 0 && (e = readdir(d))) {
        if (strncmp(e->d_name, "event", 5)) continue;
        snprintf(p, sizeof p, "/dev/input/%s", e->d_name); int f = open(p, O_RDONLY | O_NONBLOCK | O_CLOEXEC); if (f < 0) continue;
        n[0] = 0; ioctl(f, EVIOCGNAME(sizeof n), n); if (!strcmp(n, "retrogame_joypad")) pad = f; else close(f);
    }
    if (pad < 0) return fprintf(stderr, "pad-mouse: no pad\n"), 1;
    ui = open("/dev/uinput", O_WRONLY | O_CLOEXEC); if (ui < 0) return perror("pad-mouse: /dev/uinput"), 1;
    signal(SIGCHLD, SIG_IGN);
    ioctl(ui, UI_SET_EVBIT, EV_KEY); ioctl(ui, UI_SET_EVBIT, EV_REL); ioctl(ui, UI_SET_KEYBIT, BTN_MIDDLE); ioctl(ui, UI_SET_KEYBIT, KEY_F1);
    for (unsigned i = 0; i < KEYS; i++) for (int j = 0; j < 2; j++) if (key[i].to[j]) ioctl(ui, UI_SET_KEYBIT, key[i].to[j]);
    int rel[] = {REL_X, REL_Y, REL_WHEEL, REL_HWHEEL, REL_WHEEL_HI_RES, REL_HWHEEL_HI_RES};
    for (int i = 0; i < 6; i++) ioctl(ui, UI_SET_RELBIT, rel[i]);
    struct uinput_setup s = {.id = {.bustype = BUS_VIRTUAL, .vendor = 1, .product = 1}, .name = "RG Cube pad mouse"};
    if (ioctl(ui, UI_DEV_SETUP, &s) || ioctl(ui, UI_DEV_CREATE)) return perror("pad-mouse: create"), 1;
    int say = open("/run/pad-mouse", O_RDWR | O_NONBLOCK | O_CLOEXEC); /* a fifo, if desktop.sh made it */
    struct timeval home = {0};
    int ax[6] = {0}, lt = 0, rt = 0; float x = 0, y = 0, w = 0, hw = 0;
    ioctl(pad, EVIOCGRAB, 1);
    for (;;) {
        int moving = on && (curve(ax[0], 16384) || curve(ax[1], 16384) || curve(ax[3], 16384) || curve(ax[4], 16384));
        struct pollfd q[2] = {{pad, POLLIN, 0}, {say, POLLIN, 0}}; poll(q, 2, moving ? 8 : -1); if (q[0].revents & (POLLERR | POLLHUP)) return 1;
        if (q[1].revents & POLLIN) { char c[64]; if (read(say, c, sizeof c) > 0) take(!(told = *c == 'g')); }
        struct input_event v; int any = 0;
        while (read(pad, &v, sizeof v) == sizeof v) {
            if (v.type == EV_ABS && v.code < 6) {
                ax[v.code] = v.value;
                if (v.code == ABS_Z && (v.value > 7000) != lt && on) put(EV_KEY, BTN_MIDDLE, lt = !lt), any = 1;
                if (v.code == ABS_RZ && (v.value > 7000) != rt && on) put(EV_KEY, BTN_LEFT, rt = !rt), any = 1;
            }
            if (v.type != EV_KEY || v.value > 1) continue;
            if (v.code == KEY_BACK && told) {
                if (v.value) { home = v.time; continue; }
                if (!home.tv_sec) continue;
                long ms = (v.time.tv_sec - home.tv_sec) * 1000 + (v.time.tv_usec - home.tv_usec) / 1000; home.tv_sec = 0;
                if (ms >= 1000) told = 0, take(1), lt = rt = 0;
                else put(EV_KEY, KEY_F1, 1), sync_(), usleep(50000), put(EV_KEY, KEY_F1, 0), sync_();
                continue;
            }
            if (v.code == KEY_BACK && v.value) { take(!on); lt = rt = 0; continue; }
            if (!on) continue;
            if (v.code == BTN_NORTH && v.value) { if (!fork()) { execl("/usr/local/bin/desktop-keys", "desktop-keys", (char *)0); _exit(1); } continue; }
            for (unsigned i = 0; i < KEYS; i++) if (v.code == key[i].from) {
                for (int j = 0; j < 2; j++) { int k = key[i].to[v.value ? j : 1 - j]; if (k) put(EV_KEY, k, v.value), any = 1; if (key[i].to[1]) sync_(); }
            }
        }
        if (moving) {
            x += curve(ax[0], 16384) * 9; y += curve(ax[1], 16384) * 9; w -= curve(ax[4], 16384) * 14; hw += curve(ax[3], 16384) * 14;
            int i = (int)x, j = (int)y, k = (int)w, l = (int)hw; x -= i; y -= j; w -= k; hw -= l;
            if (i) put(EV_REL, REL_X, i);
            if (j) put(EV_REL, REL_Y, j);
            if (k) put(EV_REL, REL_WHEEL_HI_RES, k);
            if (l) put(EV_REL, REL_HWHEEL_HI_RES, l);
            any |= i | j | k | l;
        }
        if (any) sync_();
        if (moving && q[0].revents & POLLIN) usleep(6000); /* the pad reports faster than a pointer needs */
    }
}
