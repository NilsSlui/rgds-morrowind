/*
 * Scripted touch / mouse / key input through /dev/uinput, for testing the
 * Morrowind port's touch support over SSH. Creates a virtual touchscreen
 * (1024x768, like the RG DS+ panels), a virtual mouse and a virtual keyboard,
 * then reads commands from stdin, one per line:
 *
 *   tap X Y                 touch and release at X,Y (screen pixels)
 *   drag X1 Y1 X2 Y2 [MS]   touch at X1,Y1, move to X2,Y2 over MS ms (default 400), release
 *   rclick | lclick         mouse button click (pointer moved to the top screen's centre)
 *   key CODE                key press + release (linux/input-event-codes.h code)
 *   hold CODE MS            key held for MS ms (e.g. walking: hold 17 1500 = W)
 *   type TEXT               type the rest of the line (US layout, ASCII)
 *   look DX DY              relative mouse motion (turns the camera while playing)
 *   sleep SECONDS           wait (fractions allowed)
 *
 * Weston/libinput picks the devices up like real ones; like the real touch
 * panel, the virtual one is mapped to the first (top) output.
 *
 * Build: cc -O2 -o inputinject inputinject.c
 * Usage: printf 'sleep 1\nrclick\nsleep 2\ntap 500 300\n' | ./inputinject
 */
#include <fcntl.h>
#include <linux/input.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

#define W 1024
#define H 768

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

static void syn(int fd)
{
    emit(fd, EV_SYN, SYN_REPORT, 0);
}

static int create(const char* name, int product, void (*setup_bits)(int))
{
    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0)
    {
        perror("open /dev/uinput");
        exit(1);
    }
    setup_bits(fd);
    struct uinput_setup setup;
    memset(&setup, 0, sizeof(setup));
    snprintf(setup.name, UINPUT_MAX_NAME_SIZE, "%s", name);
    setup.id.bustype = BUS_USB;
    setup.id.vendor = 0x1209;
    setup.id.product = product;
    if (ioctl(fd, UI_DEV_SETUP, &setup) < 0 || ioctl(fd, UI_DEV_CREATE) < 0)
    {
        perror("uinput device setup");
        exit(1);
    }
    return fd;
}

static void abs_setup(int fd, int code, int max)
{
    struct uinput_abs_setup a;
    memset(&a, 0, sizeof(a));
    a.code = code;
    a.absinfo.minimum = 0;
    a.absinfo.maximum = max;
    if (code == ABS_MT_SLOT)
        a.absinfo.maximum = 1;
    if (code == ABS_MT_TRACKING_ID)
        a.absinfo.maximum = 65535;
    ioctl(fd, UI_ABS_SETUP, &a);
}

static void touch_bits(int fd)
{
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_TOUCH);
    ioctl(fd, UI_SET_EVBIT, EV_ABS);
    ioctl(fd, UI_SET_PROPBIT, INPUT_PROP_DIRECT);
    int codes[] = { ABS_X, ABS_Y, ABS_MT_SLOT, ABS_MT_TRACKING_ID, ABS_MT_POSITION_X, ABS_MT_POSITION_Y };
    for (unsigned i = 0; i < sizeof(codes) / sizeof(codes[0]); i++)
    {
        ioctl(fd, UI_SET_ABSBIT, codes[i]);
        abs_setup(fd, codes[i], (codes[i] == ABS_Y || codes[i] == ABS_MT_POSITION_Y) ? H - 1 : W - 1);
    }
}

static void mouse_bits(int fd)
{
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    ioctl(fd, UI_SET_KEYBIT, BTN_LEFT);
    ioctl(fd, UI_SET_KEYBIT, BTN_RIGHT);
    ioctl(fd, UI_SET_EVBIT, EV_REL);
    ioctl(fd, UI_SET_RELBIT, REL_X);
    ioctl(fd, UI_SET_RELBIT, REL_Y);
}

static void key_bits(int fd)
{
    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    for (int k = 1; k < 256; k++)
        ioctl(fd, UI_SET_KEYBIT, k);
}

static int tracking = 1;

/* ASCII -> keycode (+ shift) for a US layout */
static int ascii_key(char c, int* shift)
{
    static const char* lower = "1234567890-=qwertyuiop[]asdfghjkl;'`\\zxcvbnm,./";
    static const char* upper = "!@#$%^&*()_+QWERTYUIOP{}ASDFGHJKL:\"~|ZXCVBNM<>?";
    static const int codes[] = { KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS,
        KEY_EQUAL, KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_LEFTBRACE,
        KEY_RIGHTBRACE, KEY_A, KEY_S, KEY_D, KEY_F, KEY_G, KEY_H, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON,
        KEY_APOSTROPHE, KEY_GRAVE, KEY_BACKSLASH, KEY_Z, KEY_X, KEY_C, KEY_V, KEY_B, KEY_N, KEY_M, KEY_COMMA,
        KEY_DOT, KEY_SLASH };
    *shift = 0;
    if (c == ' ')
        return KEY_SPACE;
    for (int i = 0; lower[i]; i++)
    {
        if (lower[i] == c)
            return codes[i];
        if (upper[i] == c)
        {
            *shift = 1;
            return codes[i];
        }
    }
    return -1;
}

static void touch_down(int fd, int x, int y)
{
    emit(fd, EV_ABS, ABS_MT_SLOT, 0);
    emit(fd, EV_ABS, ABS_MT_TRACKING_ID, tracking++);
    emit(fd, EV_ABS, ABS_MT_POSITION_X, x);
    emit(fd, EV_ABS, ABS_MT_POSITION_Y, y);
    emit(fd, EV_KEY, BTN_TOUCH, 1);
    emit(fd, EV_ABS, ABS_X, x);
    emit(fd, EV_ABS, ABS_Y, y);
    syn(fd);
}

static void touch_move(int fd, int x, int y)
{
    emit(fd, EV_ABS, ABS_MT_SLOT, 0);
    emit(fd, EV_ABS, ABS_MT_POSITION_X, x);
    emit(fd, EV_ABS, ABS_MT_POSITION_Y, y);
    emit(fd, EV_ABS, ABS_X, x);
    emit(fd, EV_ABS, ABS_Y, y);
    syn(fd);
}

static void touch_up(int fd)
{
    emit(fd, EV_ABS, ABS_MT_SLOT, 0);
    emit(fd, EV_ABS, ABS_MT_TRACKING_ID, -1);
    emit(fd, EV_KEY, BTN_TOUCH, 0);
    syn(fd);
}

int main(void)
{
    int touch = create("rgds-touchinject", 0x0002, touch_bits);
    int mouse = create("rgds-mouseinject", 0x0003, mouse_bits);
    int keys = create("rgds-keysinject", 0x0004, key_bits);
    sleep(1); /* let the compositor pick the devices up */

    char line[256];
    while (fgets(line, sizeof(line), stdin))
    {
        int x1, y1, x2, y2, ms = 400, code;
        double secs;
        if (sscanf(line, "tap %d %d", &x1, &y1) == 2)
        {
            touch_down(touch, x1, y1);
            usleep(80000);
            touch_up(touch);
        }
        else if (sscanf(line, "drag %d %d %d %d %d", &x1, &y1, &x2, &y2, &ms) >= 4)
        {
            touch_down(touch, x1, y1);
            usleep(150000);
            int steps = ms / 20 > 1 ? ms / 20 : 1;
            for (int i = 1; i <= steps; i++)
            {
                touch_move(touch, x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps);
                usleep(20000);
            }
            usleep(150000);
            touch_up(touch);
        }
        else if (!strncmp(line, "rclick", 6) || !strncmp(line, "lclick", 6))
        {
            int b = line[0] == 'r' ? BTN_RIGHT : BTN_LEFT;
            /* put the pointer on the top screen (top-left corner, then its centre) */
            emit(mouse, EV_REL, REL_X, -4000);
            emit(mouse, EV_REL, REL_Y, -4000);
            syn(mouse);
            usleep(30000);
            emit(mouse, EV_REL, REL_X, W / 2);
            emit(mouse, EV_REL, REL_Y, H / 2);
            syn(mouse);
            usleep(50000);
            emit(mouse, EV_KEY, b, 1);
            syn(mouse);
            usleep(80000);
            emit(mouse, EV_KEY, b, 0);
            syn(mouse);
        }
        else if (sscanf(line, "hold %d %d", &code, &ms) == 2)
        {
            emit(keys, EV_KEY, code, 1);
            syn(keys);
            usleep((useconds_t)ms * 1000);
            emit(keys, EV_KEY, code, 0);
            syn(keys);
        }
        else if (!strncmp(line, "type ", 5))
        {
            for (char* c = line + 5; *c && *c != '\n'; c++)
            {
                int shift, k = ascii_key(*c, &shift);
                if (k < 0)
                    continue;
                if (shift)
                {
                    emit(keys, EV_KEY, KEY_LEFTSHIFT, 1);
                    syn(keys);
                }
                emit(keys, EV_KEY, k, 1);
                syn(keys);
                usleep(30000);
                emit(keys, EV_KEY, k, 0);
                syn(keys);
                if (shift)
                {
                    emit(keys, EV_KEY, KEY_LEFTSHIFT, 0);
                    syn(keys);
                }
                usleep(30000);
            }
        }
        else if (sscanf(line, "look %d %d", &x1, &y1) == 2)
        {
            int steps = 20;
            for (int i = 0; i < steps; i++)
            {
                emit(mouse, EV_REL, REL_X, x1 / steps);
                emit(mouse, EV_REL, REL_Y, y1 / steps);
                syn(mouse);
                usleep(15000);
            }
        }
        else if (sscanf(line, "key %d", &code) == 1)
        {
            emit(keys, EV_KEY, code, 1);
            syn(keys);
            usleep(80000);
            emit(keys, EV_KEY, code, 0);
            syn(keys);
        }
        else if (sscanf(line, "sleep %lf", &secs) == 1)
            usleep((useconds_t)(secs * 1e6));
        else
            continue;
        printf("done: %s", line);
        fflush(stdout);
    }
    usleep(300000);
    ioctl(touch, UI_DEV_DESTROY);
    ioctl(mouse, UI_DEV_DESTROY);
    ioctl(keys, UI_DEV_DESTROY);
    return 0;
}
