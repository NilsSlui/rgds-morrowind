/* Print the joystick driver's axis and button mappings. */
#include <fcntl.h>
#include <linux/joystick.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(int argc, char** argv)
{
    const char* path = argc > 1 ? argv[1] : "/dev/input/js0";
    int fd = open(path, O_RDONLY);
    if (fd < 0)
    {
        perror(path);
        return 1;
    }
    char name[128];
    char axes;
    char buttons;
    __u8 axmap[ABS_MAX + 1];
    __u16 btnmap[KEY_MAX - BTN_MISC + 1];
    ioctl(fd, JSIOCGNAME(sizeof(name)), name);
    ioctl(fd, JSIOCGAXES, &axes);
    ioctl(fd, JSIOCGBUTTONS, &buttons);
    ioctl(fd, JSIOCGAXMAP, axmap);
    ioctl(fd, JSIOCGBTNMAP, btnmap);
    printf("%s: %d axes, %d buttons\n", name, axes, buttons);
    for (int i = 0; i < axes; ++i)
        printf("axis %d = ABS code %d\n", i, axmap[i]);
    for (int i = 0; i < buttons; ++i)
        printf("button %d = KEY code %d\n", i, btnmap[i]);
    close(fd);
    return 0;
}
