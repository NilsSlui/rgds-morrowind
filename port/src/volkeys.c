/*
 * volkeys: hardware volume buttons for ports on the Anbernic RG DS+.
 *
 * The stock firmware has no system-wide volume handler: the menu app changes
 * the PulseAudio sink volume itself. While a port runs, nothing listens to
 * the volume buttons, so the launcher starts this helper next to the game.
 *
 * It reads (without grabbing) the button device "ANBERNIC-rk3568-keys",
 * KEY_VOLUMEUP (115) / KEY_VOLUMEDOWN (114), and sets the default sink in
 * 5% steps between 0 and 100% with pactl, as the firmware's setPulseaudio.sh
 * does. Volume up also unmutes. The device has no key auto-repeat, so a held
 * button repeats here: first repeat after 400 ms, then every 120 ms.
 *
 * Usage: volkeys [device] [step-percent]
 * Exits when the device goes away or on SIGTERM (the launcher kills it).
 */
#include <dirent.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>

#define DEVICE_NAME "ANBERNIC-rk3568-keys"
#define REPEAT_DELAY_MS 400
#define REPEAT_RATE_MS 120

static int find_device(char* path, size_t len)
{
    DIR* d = opendir("/dev/input");
    if (!d)
        return -1;
    struct dirent* e;
    int fd = -1;
    while ((e = readdir(d)) != NULL)
    {
        if (strncmp(e->d_name, "event", 5) != 0)
            continue;
        snprintf(path, len, "/dev/input/%s", e->d_name);
        int f = open(path, O_RDONLY | O_NONBLOCK);
        if (f < 0)
            continue;
        char name[256] = { 0 };
        ioctl(f, EVIOCGNAME(sizeof(name)), name);
        if (strcmp(name, DEVICE_NAME) == 0)
        {
            fd = f;
            break;
        }
        close(f);
    }
    closedir(d);
    return fd;
}

static long now_ms(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec * 1000L + ts.tv_nsec / 1000000L;
}

/* Current volume of the default sink in percent (first channel), or -1. */
static int get_volume(void)
{
    FILE* p = popen("pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null", "r");
    if (!p)
        return -1;
    char line[512];
    int vol = -1;
    if (fgets(line, sizeof(line), p))
    {
        char* pct = strchr(line, '%');
        if (pct)
        {
            char* s = pct;
            while (s > line && s[-1] >= '0' && s[-1] <= '9')
                --s;
            vol = atoi(s);
        }
    }
    pclose(p);
    return vol;
}

static void run(const char* cmd)
{
    if (system(cmd) != 0)
        fprintf(stderr, "volkeys: failed: %s\n", cmd);
}

static void change_volume(int dir, int step)
{
    int vol = get_volume();
    if (vol < 0)
        return;
    int target = vol + dir * step;
    /* Snap to the step grid so 100% and 0% are always reachable. */
    target = (target + (dir < 0 ? step - 1 : 0)) / step * step;
    if (target > 100)
        target = 100;
    if (target < 0)
        target = 0;
    char cmd[160];
    if (dir > 0)
        run("pactl set-sink-mute @DEFAULT_SINK@ 0 2>/dev/null");
    if (target != vol)
    {
        snprintf(cmd, sizeof(cmd), "pactl set-sink-volume @DEFAULT_SINK@ %d%% 2>/dev/null", target);
        run(cmd);
    }
    printf("volkeys: volume %d%% -> %d%%\n", vol, target);
    fflush(stdout);
}

int main(int argc, char** argv)
{
    char path[300];
    int fd;
    if (argc > 1 && argv[1][0] != '\0')
    {
        snprintf(path, sizeof(path), "%s", argv[1]);
        fd = open(path, O_RDONLY | O_NONBLOCK);
    }
    else
        fd = find_device(path, sizeof(path));
    int step = argc > 2 ? atoi(argv[2]) : 5;
    if (step < 1 || step > 50)
        step = 5;
    if (fd < 0)
    {
        fprintf(stderr, "volkeys: no %s device\n", DEVICE_NAME);
        return 1;
    }
    printf("volkeys: listening on %s, step %d%%\n", path, step);
    fflush(stdout);

    int held = 0; /* +1 up, -1 down, 0 none */
    long next_repeat = 0;
    for (;;)
    {
        int timeout = -1;
        if (held != 0)
        {
            long wait = next_repeat - now_ms();
            timeout = wait > 0 ? (int)wait : 0;
        }
        struct pollfd pfd = { fd, POLLIN, 0 };
        int r = poll(&pfd, 1, timeout);
        if (r < 0)
            continue;
        if (r == 0)
        {
            if (held != 0)
            {
                change_volume(held, step);
                next_repeat = now_ms() + REPEAT_RATE_MS;
            }
            continue;
        }
        if (pfd.revents & (POLLERR | POLLHUP | POLLNVAL))
            return 0;
        struct input_event ev[16];
        ssize_t n = read(fd, ev, sizeof(ev));
        if (n <= 0)
            continue;
        for (size_t i = 0; i < (size_t)n / sizeof(ev[0]); ++i)
        {
            if (ev[i].type != EV_KEY)
                continue;
            int dir = ev[i].code == KEY_VOLUMEUP ? 1 : ev[i].code == KEY_VOLUMEDOWN ? -1 : 0;
            if (dir == 0)
                continue;
            if (ev[i].value == 1)
            {
                held = dir;
                change_volume(dir, step);
                next_repeat = now_ms() + REPEAT_DELAY_MS;
            }
            else if (ev[i].value == 0 && held == dir)
                held = 0;
        }
    }
}
