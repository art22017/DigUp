#include "CHalf.h"
#include <immintrin.h>
#include <stdint.h>

// The Windows Intel Core Ultra target supports F16C. Avoid one software
// half-to-float conversion call per component of every indexed segment.
void du_expand_half(const void *src, size_t count, float *dst) {
    const uint16_t *p = src;
    size_t i = 0;
    for (; i + 8 <= count; i += 8) {
        __m128i half = _mm_loadu_si128((const __m128i *)(p + i));
        _mm256_storeu_ps(dst + i, _mm256_cvtph_ps(half));
    }
    for (; i < count; ++i) dst[i] = _cvtsh_ss(p[i]);
}
