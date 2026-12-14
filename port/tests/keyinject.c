/*
 * Inject one key press/release through /dev/uinput.
 * Used to trigger in-game screenshots (F12) on the RG DS+ while testing
 * over SSH. Weston/libinput picks the virtual keyboard up and routes the
 * event to the focused Wayland client.
 *
 * Build: cc -O2 -o keyinject keyinject.c
 * Usage: keyinject [keycode]   (default 88 = KEY_F12)
 */
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static void emit(int fd, int type, int code, int value)
{
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = type;
    ev.code = code;
    ev.value = value;
    if (write(fd, &ev, sizeof(ev)) != (ssize_t)sizeof(ev))
        perror("write");
}

int main(int argc, char** argv)
{
    int key = KEY_F12;
    if (argc > 1)
        key = atoi(argv[1]);

    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0)
    {
        perror("open /dev/uinput");
        return 1;
    }

    if (ioctl(fd, UI_SET_EVBIT, EV_KEY) < 0 || ioctl(fd, UI_SET_KEYBIT, key) < 0)
    {
        perror("uinput ioctl");
        return 1;
    }

    struct uinput_setup setup;
    memset(&setup, 0, sizeof(setup));
    snprintf(setup.name, UINPUT_MAX_NAME_SIZE, "rgds-keyinject");
    setup.id.bustype = BUS_USB;
    setup.id.vendor = 0x1209;
    setup.id.product = 0x0001;
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0)
    {
        perror("uinput device setup");
        return 1;
    }

    /* Give the compositor a moment to see the new device. */
    sleep(1);

    emit(fd, EV_KEY, key, 1);
    emit(fd, EV_SYN, SYN_REPORT, 0);
    usleep(60000);
    emit(fd, EV_KEY, key, 0);
    emit(fd, EV_SYN, SYN_REPORT, 0);
    usleep(300000);

    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    printf("injected key %d\n", key);
    return 0;
}
