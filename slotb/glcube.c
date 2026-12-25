/* glcube [SECONDS] : a turning cube by OpenGL ES on the panel, with KMS page flips; the left stick turns it, Start ends it.
   The panel is mounted a quarter turn round: up is the framebuffer's right. */
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <errno.h>
#include <fcntl.h>
#include <gbm.h>
#include <linux/input.h>
#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>
#include <unistd.h>
#include <xf86drm.h>
#include <xf86drmMode.h>
#define NEED(x) do { if (!(x)) { printf("glcube: %s failed: errno %d, egl %x, gl %x\n", #x, errno, eglGetError(), glGetError()); return 1; } } while (0)
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static GLuint shader(GLenum k, const char *s) { GLuint o = glCreateShader(k); GLint ok; char why[400] = ""; glShaderSource(o, 1, &s, 0); glCompileShader(o); glGetShaderiv(o, GL_COMPILE_STATUS, &ok); if (!ok) glGetShaderInfoLog(o, 400, 0, why), printf("glcube: shader: %s\n", why); return o; }
static void gone(struct gbm_bo *bo, void *p) { drmModeRmFB(gbm_device_get_fd(gbm_bo_get_device(bo)), (uint32_t)(uintptr_t)p); }
static uint32_t fb(int fd, struct gbm_bo *bo)
{
    uint32_t id = (uint32_t)(uintptr_t)gbm_bo_get_user_data(bo); if (id) return id;
    uint32_t h[4] = {gbm_bo_get_handle(bo).u32}, s[4] = {gbm_bo_get_stride(bo)}, o[4] = {0};
    if (drmModeAddFB2(fd, gbm_bo_get_width(bo), gbm_bo_get_height(bo), GBM_FORMAT_XRGB8888, h, s, o, &id, 0)) { perror("glcube: AddFB2"); return 0; }
    gbm_bo_set_user_data(bo, (void *)(uintptr_t)id, gone); return id;
}
static void flipped(int fd, unsigned f, unsigned s, unsigned u, void *p) { *(int *)p = 0; }
int main(int c, char **v)
{
    double secs = c > 1 ? atof(v[1]) : 3600; int fd = -1; char p[40];
    for (int i = 0; i < 4 && fd < 0; i++) {
        snprintf(p, 40, "/dev/dri/card%d", i); int f = open(p, O_RDWR | O_CLOEXEC); if (f < 0) continue;
        drmModeRes *r = drmModeGetResources(f); if (r && r->count_connectors) fd = f; else close(f); if (r) drmModeFreeResources(r);
    }
    NEED(fd >= 0); drmSetMaster(fd); printf("glcube: panel on %s\n", p);
    drmModeRes *r = drmModeGetResources(fd); drmModeConnector *cn = 0;
    for (int i = 0; i < r->count_connectors; i++) { cn = drmModeGetConnector(fd, r->connectors[i]); if (cn && cn->connection == DRM_MODE_CONNECTED && cn->count_modes) break; cn = 0; }
    NEED(cn); drmModeModeInfo m = cn->modes[0]; drmModeEncoder *en = cn->encoder_id ? drmModeGetEncoder(fd, cn->encoder_id) : 0; uint32_t crtc = en && en->crtc_id ? en->crtc_id : r->crtcs[0];
    struct gbm_device *g = gbm_create_device(fd); NEED(g);
    struct gbm_surface *s = gbm_surface_create(g, m.hdisplay, m.vdisplay, GBM_FORMAT_XRGB8888, GBM_BO_USE_SCANOUT | GBM_BO_USE_RENDERING); NEED(s);
    EGLDisplay d = eglGetPlatformDisplay(EGL_PLATFORM_GBM_KHR, g, 0); NEED(d != EGL_NO_DISPLAY); NEED(eglInitialize(d, 0, 0)); eglBindAPI(EGL_OPENGL_ES_API);
    EGLint want[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_DEPTH_SIZE, 16, EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT, EGL_NONE}, n = 0, id;
    EGLConfig cf[64], use = 0; eglChooseConfig(d, want, cf, 64, &n);
    for (int i = 0; i < n && !use; i++) if (eglGetConfigAttrib(d, cf[i], EGL_NATIVE_VISUAL_ID, &id) && id == GBM_FORMAT_XRGB8888) use = cf[i];
    NEED(use); EGLint ca[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE}; EGLContext cx = eglCreateContext(d, use, EGL_NO_CONTEXT, ca); NEED(cx);
    EGLSurface w = eglCreateWindowSurface(d, use, (EGLNativeWindowType)s, 0); NEED(w != EGL_NO_SURFACE); NEED(eglMakeCurrent(d, w, w, cx));
    printf("glcube: %s, %s, %dx%d at %u Hz\n", glGetString(GL_RENDERER), glGetString(GL_VERSION), m.hdisplay, m.vdisplay, m.vrefresh);
    GLuint pr = glCreateProgram();
    glAttachShader(pr, shader(GL_VERTEX_SHADER, "attribute vec3 p; attribute vec3 n; attribute vec3 k; uniform vec2 a; varying vec3 c;\n"
        "vec3 r(vec3 v){ float x=cos(a.x),y=sin(a.x),z=cos(a.y),w=sin(a.y); v=vec3(x*v.x+y*v.z,v.y,-y*v.x+x*v.z); return vec3(v.x,z*v.y-w*v.z,w*v.y+z*v.z); }\n"
        "void main(){ vec3 q=r(p); float l=max(dot(r(n),normalize(vec3(0.4,0.6,1.0))),0.0); c=k*(0.35+0.75*l); float w=4.2-q.z;\n"
        " gl_Position=vec4(q.y*2.1,-q.x*2.1,1.2222*w-2.2222,w); }"));
    glAttachShader(pr, shader(GL_FRAGMENT_SHADER, "precision mediump float; varying vec3 c; void main(){ gl_FragColor=vec4(c,1.0); }"));
    glBindAttribLocation(pr, 0, "p"); glBindAttribLocation(pr, 1, "n"); glBindAttribLocation(pr, 2, "k"); glLinkProgram(pr); GLint ok; glGetProgramiv(pr, GL_LINK_STATUS, &ok); NEED(ok); glUseProgram(pr);
    static const float col[6][3] = {{1, .25, .2}, {1, .6, .1}, {.2, .85, .35}, {.95, .95, .3}, {.25, .5, 1}, {.8, .35, .95}}; float vb[36][9]; int k = 0;
    for (int f = 0; f < 6; f++) { static const int q[6][2] = {{-1, -1}, {1, -1}, {1, 1}, {-1, -1}, {1, 1}, {-1, 1}}; int ax = f / 2, sg = f % 2 ? -1 : 1;
        for (int i = 0; i < 6; i++, k++) { memset(vb[k], 0, 36); vb[k][ax] = sg; vb[k][(ax + 1) % 3] = q[i][0]; vb[k][(ax + 2) % 3] = q[i][1]; vb[k][3 + ax] = sg; memcpy(vb[k] + 6, col[f], 12); } }
    GLuint bo; glGenBuffers(1, &bo); glBindBuffer(GL_ARRAY_BUFFER, bo); glBufferData(GL_ARRAY_BUFFER, sizeof vb, vb, GL_STATIC_DRAW);
    for (int i = 0; i < 3; i++) glEnableVertexAttribArray(i), glVertexAttribPointer(i, 3, GL_FLOAT, 0, 36, (void *)(uintptr_t)(i * 12));
    glEnable(GL_DEPTH_TEST); glClearColor(.04, .05, .12, 1); GLint ua = glGetUniformLocation(pr, "a");
    int pad = -1; for (int i = 0; i < 12 && pad < 0; i++) { char nm[80] = ""; snprintf(p, 40, "/dev/input/event%d", i); int f = open(p, O_RDONLY | O_NONBLOCK); if (f < 0) continue; ioctl(f, EVIOCGNAME(80), nm); if (strstr(nm, "joypad")) pad = f; else close(f); }
    float ax = .6, ay = .5, sx = 0, sy = 0; struct gbm_bo *old = 0; drmModeCrtc *was = drmModeGetCrtc(fd, crtc);
    double t0 = now(), last = t0, worst = 0; int frames = 0, late = 0, end = 0;
    while (!end && now() - t0 < secs) {
        struct input_event e; while (pad >= 0 && read(pad, &e, sizeof e) == sizeof e) { if (e.type == EV_ABS && e.code == ABS_X) sx = e.value / 16384.f; if (e.type == EV_ABS && e.code == ABS_Y) sy = e.value / 16384.f; if (e.type == EV_KEY && e.code == BTN_START && e.value == 1) end = 1; }
        double t = now(), dt = t - last; last = t; if (frames > 2) { if (dt > worst) worst = dt; late += dt > .025; }
        if (fabsf(sx) < .08f && fabsf(sy) < .08f) ax += .7 * dt, ay += .35 * dt; else ax += 4 * sx * dt, ay += 4 * sy * dt;
        glViewport(0, 0, m.hdisplay, m.vdisplay); glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT); glUniform2f(ua, ax, ay); glDrawArrays(GL_TRIANGLES, 0, 36);
        NEED(eglSwapBuffers(d, w)); struct gbm_bo *b = gbm_surface_lock_front_buffer(s); NEED(b); uint32_t f = fb(fd, b); NEED(f);
        if (!old) NEED(!drmModeSetCrtc(fd, crtc, f, 0, 0, &cn->connector_id, 1, &m));
        else { int wait = 1; NEED(!drmModePageFlip(fd, crtc, f, DRM_MODE_PAGE_FLIP_EVENT, &wait));
            while (wait) { struct pollfd q = {fd, POLLIN, 0}; if (poll(&q, 1, 1000) <= 0) { printf("glcube: no page flip after 1 s (picture %d)\n", frames); return 1; } drmEventContext ev = {.version = 2, .page_flip_handler = flipped}; drmHandleEvent(fd, &ev); }
            gbm_surface_release_buffer(s, old); }
        old = b; frames++;
    }
    double t = now() - t0; printf("glcube: %d pictures in %.1f s, %.1f a second; longest gap %.0f ms, %d gaps over 25 ms; gl %x\n", frames, t, frames / t, worst * 1e3, late, glGetError());
    if (was) drmModeSetCrtc(fd, was->crtc_id, was->buffer_id, was->x, was->y, &cn->connector_id, 1, &was->mode);
    return 0;
}
