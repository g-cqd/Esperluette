#include "esperluette_kernels.h"

#if defined(__aarch64__) || defined(_M_ARM64)
#include <arm_neon.h>
#define ESP_HAS_NEON 1
#elif defined(__AVX2__)
#include <immintrin.h>
#define ESP_HAS_AVX2 1
#elif defined(__SSE2__)
#include <emmintrin.h>
#define ESP_HAS_SSE2 1
#endif

size_t esp_first_non_ascii_scalar(const uint8_t *src, size_t len) {
    for (size_t i = 0; i < len; ++i) {
        if (src[i] >= 0x80) {
            return i;
        }
    }
    return len;
}

size_t esp_first_non_ascii(const uint8_t *src, size_t len) {
    size_t i = 0;
#if defined(ESP_HAS_NEON)
    const uint8x16_t hi = vdupq_n_u8(0x80);
    while (i + 64 <= len) {
        uint8x16_t v0 = vld1q_u8(src + i);
        uint8x16_t v1 = vld1q_u8(src + i + 16);
        uint8x16_t v2 = vld1q_u8(src + i + 32);
        uint8x16_t v3 = vld1q_u8(src + i + 48);
        uint8x16_t any = vorrq_u8(vorrq_u8(v0, v1), vorrq_u8(v2, v3));
        if (vmaxvq_u8(vandq_u8(any, hi)) != 0) {
            break;
        }
        i += 64;
    }
    while (i + 16 <= len) {
        uint8x16_t v = vld1q_u8(src + i);
        if (vmaxvq_u8(vandq_u8(v, hi)) != 0) {
            break;
        }
        i += 16;
    }
#elif defined(ESP_HAS_AVX2)
    while (i + 32 <= len) {
        __m256i v = _mm256_loadu_si256((const __m256i *)(src + i));
        int mask = _mm256_movemask_epi8(v);
        if (mask != 0) {
            return i + (size_t)__builtin_ctz((unsigned int)mask);
        }
        i += 32;
    }
#elif defined(ESP_HAS_SSE2)
    while (i + 16 <= len) {
        __m128i v = _mm_loadu_si128((const __m128i *)(src + i));
        int mask = _mm_movemask_epi8(v);
        if (mask != 0) {
            return i + (size_t)__builtin_ctz((unsigned int)mask);
        }
        i += 16;
    }
#endif
    for (; i < len; ++i) {
        if (src[i] >= 0x80) {
            return i;
        }
    }
    return len;
}

bool esp_utf8_ascii_bitmap_scalar(
    const uint8_t *src,
    size_t len,
    uint64_t ascii_bitmap[2],
    size_t *first_non_ascii
) {
    uint64_t lo = ascii_bitmap[0];
    uint64_t hi = ascii_bitmap[1];
    size_t first = len;

    for (size_t i = 0; i < len; ++i) {
        uint8_t b = src[i];
        if (b < 0x80) {
            if (b < 64) {
                lo |= ((uint64_t)1 << b);
            } else {
                hi |= ((uint64_t)1 << (b - 64));
            }
        } else if (first == len) {
            first = i;
        }
    }
    ascii_bitmap[0] = lo;
    ascii_bitmap[1] = hi;
    if (first_non_ascii != NULL) {
        *first_non_ascii = first;
    }
    return first == len;
}

bool esp_utf8_ascii_bitmap(
    const uint8_t *src,
    size_t len,
    uint64_t ascii_bitmap[2],
    size_t *first_non_ascii
) {
    /*
     * Single-pass register-only bitmap accumulation paired with 16 B NEON/SSE2 / 32 B AVX2
     * non-ASCII detection. Keeping `lo`/`hi` in registers (no stack array `bits[2]`) eliminates
     * store-to-load forwarding stalls; branchless conditional select compiles to ARM64 `csel`.
     */
    uint64_t lo = ascii_bitmap[0];
    uint64_t hi = ascii_bitmap[1];
    size_t first = len;
    size_t i = 0;

#if defined(ESP_HAS_NEON)
    const uint8x16_t msb = vdupq_n_u8(0x80);
    while (i + 16 <= len) {
        uint8x16_t v = vld1q_u8(src + i);
        if (first == len && vmaxvq_u8(vandq_u8(v, msb)) != 0) {
            for (size_t k = 0; k < 16; ++k) {
                if (src[i + k] >= 0x80) {
                    first = i + k;
                    break;
                }
            }
        }
        /* Two independent accumulator pairs hide read-after-write latency on Apple Silicon. */
        uint64_t lo0 = 0, hi0 = 0, lo1 = 0, hi1 = 0;
        for (size_t k = 0; k < 16; k += 2) {
            uint8_t a = src[i + k];
            uint8_t b = src[i + k + 1];
            uint64_t ma = (uint64_t)((a >> 7) ^ 1) << (a & 63);
            uint64_t mb = (uint64_t)((b >> 7) ^ 1) << (b & 63);
            uint64_t a_hi = (uint64_t)0 - (uint64_t)((a >> 6) & 1);
            uint64_t b_hi = (uint64_t)0 - (uint64_t)((b >> 6) & 1);
            lo0 |= ma & ~a_hi;
            hi0 |= ma & a_hi;
            lo1 |= mb & ~b_hi;
            hi1 |= mb & b_hi;
        }
        lo |= lo0 | lo1;
        hi |= hi0 | hi1;
        i += 16;
    }
#elif defined(ESP_HAS_AVX2)
    while (i + 32 <= len) {
        __m256i v = _mm256_loadu_si256((const __m256i *)(src + i));
        int mask = _mm256_movemask_epi8(v);
        if (first == len && mask != 0) {
            first = i + (size_t)__builtin_ctz((unsigned int)mask);
        }
        uint64_t lo0 = 0, hi0 = 0, lo1 = 0, hi1 = 0;
        for (size_t k = 0; k < 32; k += 2) {
            uint8_t a = src[i + k];
            uint8_t b = src[i + k + 1];
            uint64_t ma = (uint64_t)((a >> 7) ^ 1) << (a & 63);
            uint64_t mb = (uint64_t)((b >> 7) ^ 1) << (b & 63);
            uint64_t a_hi = (uint64_t)0 - (uint64_t)((a >> 6) & 1);
            uint64_t b_hi = (uint64_t)0 - (uint64_t)((b >> 6) & 1);
            lo0 |= ma & ~a_hi;
            hi0 |= ma & a_hi;
            lo1 |= mb & ~b_hi;
            hi1 |= mb & b_hi;
        }
        lo |= lo0 | lo1;
        hi |= hi0 | hi1;
        i += 32;
    }
#endif
    for (; i < len; ++i) {
        uint8_t b = src[i];
        if (b < 0x80) {
            if (b < 64) {
                lo |= ((uint64_t)1 << b);
            } else {
                hi |= ((uint64_t)1 << (b - 64));
            }
        } else if (first == len) {
            first = i;
        }
    }

    ascii_bitmap[0] = lo;
    ascii_bitmap[1] = hi;
    if (first_non_ascii != NULL) {
        *first_non_ascii = first;
    }
    return first == len;
}

static inline bool esp_is_ws(uint8_t b) {
    return b == ' ' || b == '\t' || b == '\n' || b == '\r';
}

size_t esp_collapse_ws_scalar(uint8_t *dst, const uint8_t *src, size_t len) {
    size_t out = 0;
    bool pending = false;
    for (size_t i = 0; i < len; ++i) {
        uint8_t b = src[i];
        if (esp_is_ws(b)) {
            if (out > 0) {
                pending = true;
            }
        } else {
            if (pending) {
                dst[out++] = ' ';
                pending = false;
            }
            dst[out++] = b;
        }
    }
    return out;
}

size_t esp_collapse_ws(uint8_t *dst, const uint8_t *src, size_t len) {
    size_t out = 0;
    size_t i = 0;
    bool pending = false;

    /* Skip leading whitespace. */
    while (i < len && esp_is_ws(src[i])) {
        ++i;
    }

#if defined(ESP_HAS_NEON)
    const uint8x16_t v_sp = vdupq_n_u8(' ');
    const uint8x16_t v_tab = vdupq_n_u8('\t');
    const uint8x16_t v_lf = vdupq_n_u8('\n');
    const uint8x16_t v_cr = vdupq_n_u8('\r');
    while (i + 16 <= len) {
        uint8x16_t v = vld1q_u8(src + i);
        uint8x16_t ws = vorrq_u8(
            vorrq_u8(vceqq_u8(v, v_sp), vceqq_u8(v, v_tab)),
            vorrq_u8(vceqq_u8(v, v_lf), vceqq_u8(v, v_cr))
        );
        if (vmaxvq_u8(ws) == 0) {
            if (pending) {
                dst[out++] = ' ';
                pending = false;
            }
            vst1q_u8(dst + out, v);
            out += 16;
            i += 16;
            continue;
        }
        /* Handle chunk containing whitespace without losing vector speed on clean runs. */
        size_t chunk_end = i + 16;
        for (; i < chunk_end; ++i) {
            uint8_t b = src[i];
            if (esp_is_ws(b)) {
                if (out > 0) {
                    pending = true;
                }
            } else {
                if (pending) {
                    dst[out++] = ' ';
                    pending = false;
                }
                dst[out++] = b;
            }
        }
    }
#elif defined(ESP_HAS_AVX2)
    const __m256i v_sp = _mm256_set1_epi8(' ');
    const __m256i v_tab = _mm256_set1_epi8('\t');
    const __m256i v_lf = _mm256_set1_epi8('\n');
    const __m256i v_cr = _mm256_set1_epi8('\r');
    while (i + 32 <= len) {
        __m256i v = _mm256_loadu_si256((const __m256i *)(src + i));
        __m256i ws = _mm256_or_si256(
            _mm256_or_si256(_mm256_cmpeq_epi8(v, v_sp), _mm256_cmpeq_epi8(v, v_tab)),
            _mm256_or_si256(_mm256_cmpeq_epi8(v, v_lf), _mm256_cmpeq_epi8(v, v_cr))
        );
        if (_mm256_movemask_epi8(ws) == 0) {
            if (pending) {
                dst[out++] = ' ';
                pending = false;
            }
            _mm256_storeu_si256((__m256i *)(dst + out), v);
            out += 32;
            i += 32;
            continue;
        }
        size_t chunk_end = i + 32;
        for (; i < chunk_end; ++i) {
            uint8_t b = src[i];
            if (esp_is_ws(b)) {
                if (out > 0) {
                    pending = true;
                }
            } else {
                if (pending) {
                    dst[out++] = ' ';
                    pending = false;
                }
                dst[out++] = b;
            }
        }
    }
#endif
    for (; i < len; ++i) {
        uint8_t b = src[i];
        if (esp_is_ws(b)) {
            if (out > 0) {
                pending = true;
            }
        } else {
            if (pending) {
                dst[out++] = ' ';
                pending = false;
            }
            dst[out++] = b;
        }
    }
    return out;
}
