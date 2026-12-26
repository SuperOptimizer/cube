/* quick N PROGRAM ARGUMENTS... : runs it, and whatever it starts, as if it always needed at least N of 1024 parts of the
   fastest core. A game that works hard in every third picture only looks half idle, and gets half the clock.
   It counts only while the program computes, so the cores still rest between two pictures. */
#include <linux/sched.h>
#include <linux/sched/types.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/syscall.h>
#include <unistd.h>
int main(int argc, char **argv)
{
    if (argc < 3) return fprintf(stderr, "quick N PROGRAM ARGUMENTS...\n"), 2;
    struct sched_attr a = {.size = sizeof a, .sched_flags = SCHED_FLAG_KEEP_ALL | SCHED_FLAG_UTIL_CLAMP_MIN, .sched_util_min = atoi(argv[1])};
    if (syscall(SYS_sched_setattr, 0, &a, 0)) perror("quick"); /* (then without) */
    execvp(argv[2], argv + 2); return perror(argv[2]), 127;
}
