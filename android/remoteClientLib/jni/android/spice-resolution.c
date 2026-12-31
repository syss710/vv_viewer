/**
 * Thin JNI shim that requests a new remote resolution over the SPICE main channel.
 *
 * The prebuilt libspiceglue.so shipped in this repository was compiled before
 * SpiceRequestResolution() existed, so the Java native method of the same name had no
 * implementation. Rebuilding the whole spice-gtk / gstreamer stack via cerbero just for
 * that single call is disproportionate, so instead this library resolves the handful of
 * symbols it needs at runtime from the already-loaded spice libraries and drives the
 * guest agent through spice_main_channel_send_monitor_config().
 *
 * Requires the guest to run the SPICE guest agent (spice-vdagent).
 */

#include <jni.h>
#include <dlfcn.h>
#include <android/log.h>
#include <stddef.h>

#define TAG "spice-resolution"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, TAG, __VA_ARGS__)

/* Minimal GList layout: { data, next, prev } */
typedef struct _GList {
    void *data;
    struct _GList *next;
    struct _GList *prev;
} GList;

typedef void *(*fn_global_display)(void);
typedef void (*fn_g_object_get)(void *object, const char *first_property, ...);
typedef void *(*fn_session_get_channels)(void *session);
typedef unsigned long (*fn_get_type)(void);
typedef int (*fn_is_a)(void *instance, unsigned long iface_type);
typedef void (*fn_update_display_enabled)(void *main_channel, int id, int enabled, int all);
typedef void (*fn_update_display)(void *main_channel, int id, int x, int y, int width, int height, int update);
typedef void (*fn_send_monitor_config)(void *main_channel);

static void *lookup(const char *name) {
    void *sym = dlsym(RTLD_DEFAULT, name);
    if (sym)
        return sym;

    /*
     * The spice/glib libraries are loaded with RTLD_LOCAL by the Android linker, so look the
     * symbol up inside the glue libraries (and their dependency chains) explicitly. libspice.so
     * statically links spice-client-glib and depends on libgstreamer_android.so, which carries
     * the glib/gobject symbols.
     */
    static const char *const candidates[] = {"libspice.so", "libspiceglue.so"};
    static void *handles[sizeof(candidates) / sizeof(candidates[0])];
    static int resolved;

    if (!resolved) {
        resolved = 1;
        for (size_t i = 0; i < sizeof(candidates) / sizeof(candidates[0]); i++) {
            handles[i] = dlopen(candidates[i], RTLD_NOW | RTLD_NOLOAD);
            if (!handles[i])
                handles[i] = dlopen(candidates[i], RTLD_NOW);
            if (!handles[i])
                LOGD("could not open %s: %s", candidates[i], dlerror());
        }
    }

    for (size_t i = 0; i < sizeof(candidates) / sizeof(candidates[0]); i++) {
        if (!handles[i])
            continue;
        sym = dlsym(handles[i], name);
        if (sym)
            return sym;
    }
    return NULL;
}

/* Finds the SpiceMainChannel of the active session. Returns NULL when not connected. */
static void *find_main_channel(void) {
    fn_global_display global_display = (fn_global_display) lookup("global_display");
    fn_g_object_get object_get = (fn_g_object_get) lookup("g_object_get");
    fn_session_get_channels get_channels = (fn_session_get_channels) lookup("spice_session_get_channels");
    fn_get_type main_channel_get_type = (fn_get_type) lookup("spice_main_channel_get_type");
    fn_is_a check_is_a = (fn_is_a) lookup("g_type_check_instance_is_a");

    if (!global_display || !object_get || !get_channels || !main_channel_get_type || !check_is_a) {
        LOGE("missing symbols (global_display=%p g_object_get=%p get_channels=%p get_type=%p is_a=%p)",
             (void *) global_display, (void *) object_get, (void *) get_channels,
             (void *) main_channel_get_type, (void *) check_is_a);
        return NULL;
    }

    void *display = global_display();
    if (!display) {
        LOGE("no display object yet");
        return NULL;
    }

    void *session = NULL;
    object_get(display, "session", &session, NULL);
    if (!session) {
        LOGE("display has no session");
        return NULL;
    }

    unsigned long main_type = main_channel_get_type();
    for (GList *item = (GList *) get_channels(session); item; item = item->next) {
        if (item->data && check_is_a(item->data, main_type)) {
            return item->data;
        }
    }
    LOGE("main channel not found in session");
    return NULL;
}

/* Returns 0 on success, negative on failure. */
static int request_resolution(int width, int height) {
    fn_update_display_enabled update_display_enabled =
            (fn_update_display_enabled) lookup("spice_main_channel_update_display_enabled");
    fn_update_display update_display = (fn_update_display) lookup("spice_main_channel_update_display");
    fn_send_monitor_config send_monitor_config =
            (fn_send_monitor_config) lookup("spice_main_channel_send_monitor_config");

    if (!update_display_enabled || !update_display || !send_monitor_config) {
        LOGE("missing main channel symbols");
        return -1;
    }

    void *main_channel = find_main_channel();
    if (!main_channel)
        return -2;

    /* Single display setup: display id 0, enabled, not "all displays". */
    update_display_enabled(main_channel, 0, 1, 0);
    update_display(main_channel, 0, 0, 0, width, height, 1);
    send_monitor_config(main_channel);
    LOGI("requested remote resolution %dx%d", width, height);
    return 0;
}

JNIEXPORT void JNICALL
Java_com_undatech_opaque_SpiceCommunicator_SpiceRequestResolution(JNIEnv *env, jobject thiz,
                                                                  jint x, jint y) {
    (void) env;
    (void) thiz;
    LOGD("SpiceRequestResolution: %dx%d", (int) x, (int) y);
    if (x < 2 || y < 2) {
        LOGE("ignoring invalid resolution %dx%d", (int) x, (int) y);
        return;
    }
    int result = request_resolution((int) x, (int) y);
    if (result != 0)
        LOGE("request_resolution failed: %d", result);
}
