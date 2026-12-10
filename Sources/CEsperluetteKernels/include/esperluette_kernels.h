#ifndef ESPERLUETTE_KERNELS_H
#define ESPERLUETTE_KERNELS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "esperluette_svg_kernels.h"

#ifdef __cplusplus
extern "C" {
#endif

/*
 * Scans `len` UTF-8 bytes at `src`, setting bit `b` in `ascii_bitmap[b >> 6]` for every ASCII byte
 * (`b < 0x80`). Stops scanning non-ASCII tracking lazily: writes the index of the first byte with
 * `b >= 0x80` into `*first_non_ascii` (or `len` if the entire buffer is pure ASCII).
 *
 * Returns `true` if the buffer was pure ASCII (caller needs zero UTF-8 scalar decoding!).
 */
bool esp_utf8_ascii_bitmap_scalar(
    const uint8_t *src,
    size_t len,
    uint64_t ascii_bitmap[2],
    size_t *first_non_ascii
);

bool esp_utf8_ascii_bitmap(
    const uint8_t *src,
    size_t len,
    uint64_t ascii_bitmap[2],
    size_t *first_non_ascii
);

/*
 * Scans `src[0 ..< len]` for the first byte with high bit set (`>= 0x80`) using NEON/AVX2/SSE2.
 * Returns `len` if pure ASCII.
 */
size_t esp_first_non_ascii_scalar(const uint8_t *src, size_t len);
size_t esp_first_non_ascii(const uint8_t *src, size_t len);

/*
 * Single-pass ASCII whitespace collapse: copies `src[0 ..< len]` into `dst` (which must hold at
 * least `len` bytes and not overlap `src`), collapsing any run of `' '`, `'\t'`, `'\n'`, `'\r'`
 * into a single `' '` byte and trimming leading/trailing whitespace. Returns bytes written.
 */
size_t esp_collapse_ws_scalar(uint8_t *dst, const uint8_t *src, size_t len);
size_t esp_collapse_ws(uint8_t *dst, const uint8_t *src, size_t len);

#ifdef __cplusplus
}
#endif

#endif
