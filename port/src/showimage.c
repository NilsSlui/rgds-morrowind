/*
 * showimage: show a BMP full screen on the RG DS+ top screen until a button,
 * key or touch, or until a timeout. The launcher uses it for messages such as
 * "game files not found" (port/app/missing-data.bmp), so starting the app
 * without data explains itself instead of dropping back to the menu.
 *
 * Usage: showimage FILE.bmp [timeout-seconds (default 60)]
 * Needs the same Wayland environment as the game (set by the launcher).
 */
#include <SDL.h>
#include <stdio.h>
#include <stdlib.h>

static int top_display(void)
{
    /* With swapped screens Weston's first output is the bottom panel. */
    FILE* f = fopen("/sys/class/anbernic_misc/lcdswap", "r");
    int swap = 0;
    if (f)
    {
        if (fscanf(f, "%d", &swap) != 1)
            swap = 0;
        fclose(f);
    }
    int n = SDL_GetNumVideoDisplays();
    int d = swap ? 1 : 0;
    return d < n ? d : 0;
}

int main(int argc, char** argv)
{
    if (argc < 2)
    {
        fprintf(stderr, "usage: %s FILE.bmp [timeout-seconds]\n", argv[0]);
        return 2;
    }
    int timeout_ms = (argc > 2 ? atoi(argv[2]) : 60) * 1000;

    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_JOYSTICK | SDL_INIT_EVENTS) != 0)
    {
        fprintf(stderr, "showimage: SDL_Init: %s\n", SDL_GetError());
        return 1;
    }
    SDL_Surface* img = SDL_LoadBMP(argv[1]);
    if (!img)
    {
        fprintf(stderr, "showimage: %s: %s\n", argv[1], SDL_GetError());
        SDL_Quit();
        return 1;
    }
    for (int i = 0; i < SDL_NumJoysticks(); ++i)
        SDL_JoystickOpen(i);

    int display = top_display();
    SDL_Window* win = SDL_CreateWindow("message", SDL_WINDOWPOS_CENTERED_DISPLAY(display),
        SDL_WINDOWPOS_CENTERED_DISPLAY(display), img->w, img->h, SDL_WINDOW_FULLSCREEN_DESKTOP);
    if (!win)
    {
        fprintf(stderr, "showimage: window: %s\n", SDL_GetError());
        SDL_FreeSurface(img);
        SDL_Quit();
        return 1;
    }

    Uint32 start = SDL_GetTicks();
    int running = 1;
    while (running && (int)(SDL_GetTicks() - start) < timeout_ms)
    {
        SDL_Event ev;
        while (SDL_PollEvent(&ev))
        {
            /* Ignore input during the first half second (the button that launched the app). */
            int armed = SDL_GetTicks() - start > 500;
            switch (ev.type)
            {
                case SDL_QUIT:
                    running = 0;
                    break;
                case SDL_JOYBUTTONDOWN:
                case SDL_KEYDOWN:
                case SDL_FINGERDOWN:
                case SDL_MOUSEBUTTONDOWN:
                    if (armed)
                        running = 0;
                    break;
                default:
                    break;
            }
        }
        /* Redraw every frame: the compositor may hand us a new buffer after a resize. */
        SDL_Surface* screen = SDL_GetWindowSurface(win);
        if (screen)
        {
            SDL_FillRect(screen, NULL, SDL_MapRGB(screen->format, 0, 0, 0));
            SDL_Rect dst = { 0, 0, screen->w, screen->h };
            /* Keep the aspect ratio. */
            if (screen->w * img->h > screen->h * img->w)
            {
                dst.w = screen->h * img->w / img->h;
                dst.x = (screen->w - dst.w) / 2;
            }
            else
            {
                dst.h = screen->w * img->h / img->w;
                dst.y = (screen->h - dst.h) / 2;
            }
            SDL_BlitScaled(img, NULL, screen, &dst);
            SDL_UpdateWindowSurface(win);
        }
        SDL_Delay(30);
    }

    SDL_DestroyWindow(win);
    SDL_FreeSurface(img);
    SDL_Quit();
    return 0;
}
