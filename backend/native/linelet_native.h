#ifndef LINELET_NATIVE_H
#define LINELET_NATIVE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Opens a native window showing `url` and blocks until the window closes.
 * Returns 0 on success and a nonzero code on failure. Must run on the main thread. */
int32_t linelet_webview_open(
    const uint8_t *url,
    size_t url_len,
    const uint8_t *title,
    size_t title_len,
    int32_t width,
    int32_t height
);

/* Copies the UTF-8 path of the bundled `dist` directory into `out`, NUL-terminated,
 * and returns its byte length (excluding the NUL). Returns 0 when unavailable or
 * when `out_len` is too small. */
uint64_t linelet_resource_copy(uint8_t *out, size_t out_len);

#ifdef __cplusplus
}
#endif

#endif
