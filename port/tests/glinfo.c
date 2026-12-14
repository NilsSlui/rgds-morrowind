/*
 * Smoke test for the RG DS+ rendering stack:
 *   SDL2 (Wayland) -> GLES2 context -> GL4ES manual init -> desktop GL calls.
 *
 * Build against gl4es' libGL. Run on the device under Weston.
 */
#include <execinfo.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include <SDL2/SDL.h>
#include <gl4es/gl4esinit.h>

/* Provided by gl4es' GL headers normally; declare what we use. */
extern const unsigned char* glGetString(unsigned int name);
extern void glClearColor(float, float, float, float);
extern void glClear(unsigned int);
extern void glViewport(int, int, int, int);

#define GL_VENDOR 0x1F00
#define GL_RENDERER 0x1F01
#define GL_VERSION 0x1F02
#define GL_SHADING_LANGUAGE_VERSION 0x8B8C
#define GL_COLOR_BUFFER_BIT 0x00004000

static void* get_proc(const char* name)
{
    return SDL_GL_GetProcAddress(name);
}

static void crash_handler(int sig)
{
    void* frames[32];
    int n = backtrace(frames, 32);
    fprintf(stderr, "signal %d, backtrace:\n", sig);
    backtrace_symbols_fd(frames, n, 2);
    _exit(128 + sig);
}

static void print_gl(const char* label)
{
    const unsigned char* s;
    s = glGetString(GL_VENDOR);
    printf("%s vendor   : %s\n", label, s ? (const char*)s : "(null)");
    s = glGetString(GL_RENDERER);
    printf("%s renderer : %s\n", label, s ? (const char*)s : "(null)");
    s = glGetString(GL_VERSION);
    printf("%s version  : %s\n", label, s ? (const char*)s : "(null)");
    s = glGetString(GL_SHADING_LANGUAGE_VERSION);
    printf("%s glsl     : %s\n", label, s ? (const char*)s : "(null)");
    fflush(stdout);
}

int main(int argc, char** argv)
{
    (void)argc;
    (void)argv;
    if (SDL_Init(SDL_INIT_VIDEO) != 0)
    {
        fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
        return 1;
    }

    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 2);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 0);
    SDL_GL_SetAttribute(SDL_GL_RED_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_GREEN_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_BLUE_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_ALPHA_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 24);
    SDL_GL_SetAttribute(SDL_GL_STENCIL_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);

    SDL_Window* window = SDL_CreateWindow("gl4es test", SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
        640, 480, SDL_WINDOW_OPENGL | SDL_WINDOW_SHOWN);
    if (!window)
    {
        fprintf(stderr, "SDL_CreateWindow failed: %s\n", SDL_GetError());
        return 1;
    }

    SDL_GLContext ctx = SDL_GL_CreateContext(window);
    if (!ctx)
    {
        fprintf(stderr, "SDL_GL_CreateContext failed: %s\n", SDL_GetError());
        return 1;
    }

    signal(SIGSEGV, crash_handler);
    signal(SIGBUS, crash_handler);
    signal(SIGABRT, crash_handler);

    printf("SDL video driver: %s\n", SDL_GetCurrentVideoDriver());
    fflush(stdout);

    /* Initialize gl4es now that a GLES context is current. With
       NO_INIT_CONSTRUCTOR, no GL call may be made before this. */
    set_getprocaddress(get_proc);
    initialize_gl4es();

    print_gl("gl4es");

    glViewport(0, 0, 640, 480);
    for (int i = 0; i < 120; ++i)
    {
        glClearColor((i % 30) / 30.0f, 0.2f, 0.4f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
        SDL_GL_SwapWindow(window);
        SDL_Delay(16);
    }

    printf("swap ok, exiting\n");
    SDL_GL_DeleteContext(ctx);
    SDL_DestroyWindow(window);
    SDL_Quit();
    return 0;
}
