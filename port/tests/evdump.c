/* Dump evdev controller axes/buttons for a few seconds. */
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

static const char* abs_name(unsigned int code)
{
    switch (code)
    {
        case ABS_X: return "X";
        case ABS_Y: return "Y";
        case ABS_Z: return "Z";
        case ABS_RX: return "RX";
        case ABS_RY: return "RY";
        case ABS_RZ: return "RZ";
        case ABS_HAT0X: return "HAT0X";
        case ABS_HAT0Y: return "HAT0Y";
        default: return "?";
    }
}

int main(int argc, char** argv)
{
    const char* path = argc > 1 ? argv[1] : "/dev/input/event5";
    int seconds = argc > 2 ? atoi(argv[2]) : 12;
    int fd = open(path, O_RDONLY | O_NONBLOCK);
    if (fd < 0)
    {
        perror(path);
        return 1;
    }

    char name[256] = {0};
    ioctl(fd, EVIOCGNAME(sizeof(name)), name);
    printf("device %s: %s\n", path, name);

    unsigned long absbits[(ABS_MAX + 63) / 64] = {0};
    ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(absbits)), absbits);
    for (int i = 0; i <= ABS_MAX; ++i)
    {
        if (!(absbits[i / 64] & (1UL << (i % 64))))
            continue;
        struct input_absinfo info;
        if (ioctl(fd, EVIOCGABS(i), &info) == 0)
            printf("  %-6s value=%d min=%d max=%d flat=%d fuzz=%d\n", abs_name(i), info.value, info.minimum,
                info.maximum, info.flat, info.fuzz);
    }
    printf("--- events for %d seconds ---\n", seconds);
    fflush(stdout);

    time_t end = time(NULL) + seconds;
    while (time(NULL) < end)
    {
        struct input_event ev[32];
        ssize_t n = read(fd, ev, sizeof(ev));
        if (n < 0)
        {
            usleep(20000);
            continue;
        }
        for (size_t i = 0; i < n / sizeof(*ev); ++i)
        {
            if (ev[i].type == EV_ABS)
                printf("ABS %-6s %d\n", abs_name(ev[i].code), ev[i].value);
            else if (ev[i].type == EV_KEY)
                printf("KEY %d %d\n", ev[i].code, ev[i].value);
        }
        fflush(stdout);
    }
    close(fd);
    return 0;
}
