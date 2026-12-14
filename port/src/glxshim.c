/*
 * GLX compatibility shim for the GL4ES manual-init build.
 *
 * OpenMW renders through SDL's embedded window, so none of OSG's X11/GLX
 * window code is used. Debian's libosgViewer, however, has link-time
 * references to the GLX entry points. GL4ES built with -DNO_LOADER=ON does
 * not provide them. This library supplies:
 *   - glXGetProcAddress[ARB], which resolves GL entry points from the loaded
 *     GL4ES libGL (needed by OSG's GL extension loader);
 *   - inert stubs for the X11/GLX window functions, which are never called.
 *
 * It is preloaded on the device and linked into the executable with
 * -Wl,--allow-shlib-undefined.
 */
#include <dlfcn.h>

typedef void (*GLProc)(void);

static GLProc resolve_proc(const char* name)
{
    if (!name)
        return 0;
    return (GLProc)dlsym(RTLD_DEFAULT, name);
}

GLProc glXGetProcAddress(const unsigned char* name)
{
    return resolve_proc((const char*)name);
}

GLProc glXGetProcAddressARB(const unsigned char* name)
{
    return resolve_proc((const char*)name);
}

/* Inert X11/GLX window-management stubs. Signatures use opaque pointers and
 * unsigned long for XIDs; ABI compatibility does not matter because the code
 * paths that would call these are never entered under Wayland. */
void glXDestroyPbuffer(void* dpy, unsigned long pbuffer) { (void)dpy; (void)pbuffer; }
int glXQueryDrawable(void* dpy, unsigned long draw, int attribute, unsigned int* value)
{
    (void)dpy; (void)draw; (void)attribute;
    if (value) *value = 0;
    return 0;
}
const char* glXQueryExtensionsString(void* dpy, int screen) { (void)dpy; (void)screen; return ""; }
void* glXCreatePbuffer(void* dpy, void* config, const int* attribs)
{
    (void)dpy; (void)config; (void)attribs;
    return 0;
}
int glXMakeCurrent(void* dpy, unsigned long drawable, void* ctx)
{
    (void)dpy; (void)drawable; (void)ctx;
    return 0;
}
void* glXGetVisualFromFBConfig(void* dpy, void* config) { (void)dpy; (void)config; return 0; }
void glXSwapBuffers(void* dpy, unsigned long drawable) { (void)dpy; (void)drawable; }
int glXGetFBConfigAttrib(void* dpy, void* config, int attribute, int* value)
{
    (void)dpy; (void)config; (void)attribute;
    if (value) *value = 0;
    return 0;
}
void* glXChooseVisual(void* dpy, int screen, int* attribs)
{
    (void)dpy; (void)screen; (void)attribs;
    return 0;
}
void* glXCreateContext(void* dpy, void* visual, void* share, int direct)
{
    (void)dpy; (void)visual; (void)share; (void)direct;
    return 0;
}
void* glXGetFBConfigs(void* dpy, int screen, int* count)
{
    (void)dpy; (void)screen;
    if (count) *count = 0;
    return 0;
}
void* glXChooseFBConfig(void* dpy, int screen, const int* attribs, int* count)
{
    (void)dpy; (void)screen; (void)attribs;
    if (count) *count = 0;
    return 0;
}
int glXQueryVersion(void* dpy, int* major, int* minor)
{
    (void)dpy;
    if (major) *major = 1;
    if (minor) *minor = 4;
    return 0;
}
void glXDestroyContext(void* dpy, void* ctx) { (void)dpy; (void)ctx; }
int glXQueryExtension(void* dpy, int* error, int* event)
{
    (void)dpy;
    if (error) *error = 0;
    if (event) *event = 0;
    return 0;
}

/* Further entry points libosgViewer may reference. */
void* glXGetCurrentContext(void) { return 0; }
void* glXGetCurrentDisplay(void) { return 0; }
unsigned long glXGetCurrentDrawable(void) { return 0; }
int glXGetConfig(void* dpy, void* visual, int attribute, int* value)
{
    (void)dpy; (void)visual; (void)attribute;
    if (value) *value = 0;
    return 0;
}
void* glXCreateNewContext(void* dpy, void* config, int type, void* share, int direct)
{
    (void)dpy; (void)config; (void)type; (void)share; (void)direct;
    return 0;
}
int glXMakeContextCurrent(void* dpy, unsigned long draw, unsigned long read, void* ctx)
{
    (void)dpy; (void)draw; (void)read; (void)ctx;
    return 0;
}
int glXIsDirect(void* dpy, void* ctx) { (void)dpy; (void)ctx; return 0; }
void glXUseXFont(void* font, int first, int count, int base) { (void)font; (void)first; (void)count; (void)base; }
void glXWaitGL(void) {}
void glXWaitX(void) {}
void* glXCreateContextAttribsARB(void* dpy, void* config, void* share, int direct, const int* attribs)
{
    (void)dpy; (void)config; (void)share; (void)direct; (void)attribs;
    return 0;
}
void glXSwapIntervalEXT(void* dpy, unsigned long drawable, int interval)
{
    (void)dpy; (void)drawable; (void)interval;
}
void glXSwapIntervalMESA(int interval) { (void)interval; }
void glXSwapIntervalSGI(int interval) { (void)interval; }
int glXQueryContext(void* dpy, void* ctx, int attribute, int* value)
{
    (void)dpy; (void)ctx; (void)attribute;
    if (value) *value = 0;
    return 0;
}
void glXCopyContext(void* dpy, void* src, void* dst, unsigned long mask)
{
    (void)dpy; (void)src; (void)dst; (void)mask;
}
unsigned long glXCreateWindow(void* dpy, void* config, unsigned long win, int* attribs)
{
    (void)dpy; (void)config; (void)attribs;
    return win;
}
void glXDestroyWindow(void* dpy, unsigned long win) { (void)dpy; (void)win; }
unsigned long glXCreatePixmap(void* dpy, void* config, unsigned long pixmap, const int* attribs)
{
    (void)dpy; (void)config; (void)attribs;
    return pixmap;
}
void glXDestroyPixmap(void* dpy, unsigned long pixmap) { (void)dpy; (void)pixmap; }
unsigned long glXCreateGLXPixmap(void* dpy, void* visual, unsigned long pixmap)
{
    (void)dpy; (void)visual;
    return pixmap;
}
void glXDestroyGLXPixmap(void* dpy, unsigned long pixmap) { (void)dpy; (void)pixmap; }
