#ifndef LINELET_NATIVE_H
#define LINELET_NATIVE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Window frame exchanged with the native window host. When `has_frame` is nonzero,
 * x/y/width/height hold a saved outer window frame to restore; when `maximized` is
 * nonzero the window opens zoomed. The host writes the final normal frame and
 * maximized state back into the same struct before returning. */
typedef struct linelet_window_state {
    double x;
    double y;
    double width;
    double height;
    int32_t maximized;
    int32_t has_frame;
} linelet_window_state;

/* Opens a native window showing `url` and blocks until the window closes.
 * `state` may be NULL to use the default centered window. Returns 0 on success
 * and a nonzero code on failure. Must run on the main thread. */
int32_t linelet_webview_open(
    const uint8_t *url,
    size_t url_len,
    const uint8_t *title,
    size_t title_len,
    int32_t width,
    int32_t height,
    linelet_window_state *state
);

/* Copies the UTF-8 path of the bundled `dist` directory into `out`, NUL-terminated,
 * and returns its byte length (excluding the NUL). Returns 0 when unavailable or
 * when `out_len` is too small. */
uint64_t linelet_resource_copy(uint8_t *out, size_t out_len);

#ifdef __cplusplus
}
#endif

#endif
