/* cube-kexec KERNEL INITRD|- COMMANDLINE [-l]: starts another kernel in this one's place; -l only loads it. */
#include <fcntl.h>
#include <linux/kexec.h>
#include <linux/reboot.h>
#include <stdio.h>
#include <string.h>
#include <sys/syscall.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    if (argc < 4) return fprintf(stderr, "cube-kexec KERNEL INITRD|- COMMANDLINE [-l]\n"), 2;
    /* 8, KEXEC_FILE_DEBUG: the log says where it all goes. 0x10, KEXEC_FILE_NO_CMA: not into the memory for contiguous
       buffers, which is the device tree's cma_share here: the next kernel finds itself in reserved memory and hangs. */
    const int none = !strcmp(argv[2], "-"), k = open(argv[1], O_RDONLY | O_CLOEXEC), i = none ? -1 : open(argv[2], O_RDONLY | O_CLOEXEC);
    if (k < 0 || (!none && i < 0)) return perror("cube-kexec: open"), 1;
    if (syscall(SYS_kexec_file_load, k, i, strlen(argv[3]) + 1, argv[3], (none ? KEXEC_FILE_NO_INITRAMFS : 0) | 0x18)) return perror("cube-kexec: load"), 1;
    if (argc > 4) return puts("loaded"), 0;
    sync();
    syscall(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_KEXEC, NULL);
    return perror("cube-kexec: start"), 1;
}
