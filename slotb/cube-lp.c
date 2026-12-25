// cube-lp DEVICE : what is where in Android's `super` ("name offset bytes", for those that are in one piece). Only reads.
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
static uint32_t u32(const unsigned char *p) { uint32_t v; memcpy(&v, p, 4); return v; }
static uint64_t u64(const unsigned char *p) { uint64_t v; memcpy(&v, p, 8); return v; }
int main(int n, char **a) {
    static unsigned char b[65536];
    int f = n == 2 ? open(a[1], O_RDONLY) : -1;
    if (f < 0 || pread(f, b, sizeof b, 3 * 4096) != sizeof b || u32(b) != 0x414C5030) { fprintf(stderr, "cube-lp: no table there\n"); return 1; }
    const uint64_t base = u32(b + 8); // the header's size; then the tables: offset, entries, bytes of an entry
    const uint64_t po = u32(b + 80), pn = u32(b + 84), ps = u32(b + 88), eo = u32(b + 92), en = u32(b + 96), es = u32(b + 100);
    if (ps < 52 || es < 24 || base + po + pn * ps > sizeof b || base + eo + en * es > sizeof b) return 1;
    for (uint64_t i = 0; i < pn; i++) {
        const unsigned char *p = b + base + po + i * ps;
        const uint32_t first = u32(p + 40), many = u32(p + 44);
        if (many != 1 || first >= en) continue;
        const unsigned char *e = b + base + eo + first * es;
        if (u32(e + 8) == 0) printf("%.36s %llu %llu\n", p, (unsigned long long)u64(e + 12) * 512, (unsigned long long)u64(e) * 512);
    }
    return 0;
}
