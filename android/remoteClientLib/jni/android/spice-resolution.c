/**
 * Thin JNI shim that requests a new remote resolution over the SPICE main channel.
 *
 * The prebuilt libspice.so shipped in this repository was compiled before
 * SpiceRequestResolution() existed, so the Java native method of the same name had no
 * implementation. Rebuilding the whole spice-gtk / gstreamer stack via cerbero just for
 * that single call is disproportionate, so instead this library simply links against the
 * spice libraries that are already packaged in the APK and drives the guest agent through
 * spice_main_channel_send_monitor_config().
 *
 * Requires the guest to run the SPICE guest agent (spice-vdagent).
 */

#include <jni.h>
#include <android/log.h>
#include <stddef.h>

#define TAG "spice-resolution"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)
#define LOGD(...) __android_log_print(ANDROID_LOG_DEBUG, TAG, __VA_ARGS__)

/*
 * Symbols provided by libspice.so (the aSPICE glue library) and libgstreamer_android.so
 * (glib/gobject). Declared as opaque pointers: we deliberately avoid pulling in the
 * spice-gtk/glib headers, which are not available in this repository.
 */
/*
 * In libspice.so this is an 8-byte OBJECT (a SpiceDisplay*), while the cerbero-built
 * libspiceglue.so exported it as a function. Calling it here would jump into data and
 * SIGSEGV, so read the variable instead.
 */
extern void *global_display;
extern void *spice_session_get_channels(void *session);
extern unsigned long spice_main_channel_get_type(void);
extern void spice_main_channel_update_display_enabled(void *channel, int id, int enabled, int all);
extern void spice_main_channel_update_display(void *channel, int id, int x, int y,
                                             int width, int height, int update);
extern void spice_main_channel_send_monitor_config(void *channel);
extern void g_object_get(void *object, const char *first_property, ...);
extern int g_type_check_instance_is_a(void *instance, unsigned long iface_type);

/* Minimal GList layout: { data, next, prev } */
typedef struct _GList {
    void *data;
    struct _GList *next;
    struct _GList *prev;
} GList;

/* Finds the SpiceMainChannel of the active session. Returns NULL when not connected. */
static void *find_main_channel(void) {
    void *display = global_display;
    if (!display) {
        LOGE("no display object yet");
        return NULL;
    }

    void *session = NULL;
    /* The property is named "spice-session" on the SpiceChannel subclasses. */
    g_object_get(display, "spice-session", &session, NULL);
    if (!session)
        g_object_get(display, "session", &session, NULL);
    if (!session) {
        LOGE("display has no session yet");
        return NULL;
    }

    unsigned long main_type = spice_main_channel_get_type();
    for (GList *item = (GList *) spice_session_get_channels(session); item; item = item->next) {
        if (item->data && g_type_check_instance_is_a(item->data, main_type))
            return item->data;
    }
    LOGE("main channel not found in session");
    return NULL;
}

/* Returns 0 on success, negative on failure. */
static int request_resolution(int width, int height) {
    void *main_channel = find_main_channel();
    if (!main_channel)
        return -2;

    /* Single display setup: display id 0, enabled, not "all displays". */
    spice_main_channel_update_display_enabled(main_channel, 0, 1, 0);
    spice_main_channel_update_display(main_channel, 0, 0, 0, width, height, 1);
    spice_main_channel_send_monitor_config(main_channel);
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
