/* cube-slot show | a | b : which slot the bootloader starts, in misc (Android's bootloader_control, at 2048).
   a: slot A from now on. b: slot B from now on, with seven tries. It is never called successful: init
   does this at every start that gets so far, so that an image which does not leads back to slot A in the end. Each reads back what it wrote. MISC= another file, for tests. */
#include <dirent.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static uint32_t crc(const uint8_t *p, int n)
{
    uint32_t c = ~0u;
    while (n--) {
        c ^= *p++;
        for (int i = 0; i < 8; i++) c = c >> 1 ^ (c & 1 ? 0xedb88320 : 0);
    }
    return ~c;
}
static int find(char *out, size_t cap)
{
    DIR *d = opendir("/sys/class/block");
    for (struct dirent *e; d && (e = readdir(d));) {
        char f[300], t[512] = "";
        snprintf(f, sizeof f, "/sys/class/block/%s/uevent", e->d_name);
        int h = open(f, O_RDONLY);
        if (h < 0) continue;
        ssize_t n = read(h, t, sizeof t - 1);
        close(h);
        if (n > 0 && strstr(t, "\nPARTNAME=misc\n")) return snprintf(out, cap, "/dev/%s", e->d_name), 1;
    }
    return 0;
}
static int is(const uint8_t *b) { return !memcmp(b + 4, "BCAB", 4) && b[8] == 1 && (b[9] & 7) == 2 && crc(b, 28) == *(const uint32_t *)(const void *)(b + 28); }
static void say(const uint8_t *b)
{
    printf("suffix %.4s\n", b);
    for (int i = 0; i < 2; i++) printf("slot %c: priority %d, tries %d, successful %d\n", 'a' + i, b[12 + 2 * i] & 15, b[12 + 2 * i] >> 4 & 7, b[12 + 2 * i] >> 7);
}
int main(int argc, char **argv)
{
    _Alignas(8) uint8_t b[32], now[32];
    char path[300];
    const char *m = getenv("MISC"), *w = argc == 2 ? argv[1] : "";
    if (strcmp(w, "show") && strcmp(w, "a") && strcmp(w, "b")) return fprintf(stderr, "cube-slot show | a | b\n"), 2;
    if (!m && !find(path, sizeof path)) return fprintf(stderr, "cube-slot: no misc\n"), 1;
    int f = open(m ? m : path, (*w == 's' ? O_RDONLY : O_RDWR | O_SYNC));
    if (f < 0 || pread(f, b, 32, 2048) != 32) return perror("cube-slot"), 1;
    if (!is(b)) return fprintf(stderr, "cube-slot: what is there is not as expected; left alone\n"), 1;
    if (*w == 's') return say(b), 0;
    const int to = *w - 'a';
    memcpy(b, to ? "_b\0" : "_a\0", 4);
    b[12 + 2 * to] = to ? 0x7f : 0xff; /* first, seven tries; works */
    b[12 + 2 * !to] = (uint8_t)((b[12 + 2 * !to] & 0xf0) | 14);
    if (!to) b[14] = 0x7e; /* slot A has what it takes for itself; B may be tried again, but is not what to fall back to */
    *(uint32_t *)(void *)(b + 28) = crc(b, 28);
    if (pwrite(f, b, 32, 2048) != 32 || fsync(f)) return perror("cube-slot: write"), 1;
    if (pread(f, now, 32, 2048) != 32 || memcmp(b, now, 32)) return fprintf(stderr, "cube-slot: it reads back otherwise\n"), 1;
    return say(now), 0;
}
