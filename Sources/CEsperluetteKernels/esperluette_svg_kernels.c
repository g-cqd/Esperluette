#include "esperluette_svg_kernels.h"

#include <math.h>
#include <stdint.h>

#if defined(__aarch64__) || defined(_M_ARM64)
#include <arm_neon.h>
#define ESP_SVG_NEON 1
#elif defined(__AVX2__)
#include <immintrin.h>
#define ESP_SVG_AVX2 1
#elif defined(__SSE2__)
#include <emmintrin.h>
#define ESP_SVG_SSE2 1
#endif

static const double kFarinConst = 0.048112522432468816; /* sqrt(3) / 36 */

/* -------------------------------------------------------------------------- */
/* 1. Polyline max chord-segment deviation + monotonicity reversal            */
/* -------------------------------------------------------------------------- */

esp_svg_polyline_dev_t esp_svg_polyline_max_dev_scalar(
    const double *xs,
    const double *ys,
    size_t start,
    size_t end,
    double ax,
    double ay,
    double bx,
    double by,
    double tolerance
) {
    esp_svg_polyline_dev_t out = { -1.0, start, -1 };
    if (start >= end) {
        out.max_dist_sq = 0.0;
        return out;
    }

    const double dx = bx - ax;
    const double dy = by - ay;
    const double len2 = dx * dx + dy * dy;
    const double inv_len2 = len2 > 0.0 ? 1.0 / len2 : 0.0;
    const double len = sqrt(len2);

    double max_d2 = -1.0;
    size_t split = start;
    ptrdiff_t turn = -1;
    double prev_along = -INFINITY;

    for (size_t k = start; k < end; ++k) {
        const double px = xs[k] - ax;
        const double py = ys[k] - ay;
        const double t = len2 > 0.0 ? (px * dx + py * dy) * inv_len2 : 0.0;
        const double c = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
        const double ex = px - c * dx;
        const double ey = py - c * dy;
        const double d2 = ex * ex + ey * ey;
        if (d2 > max_d2) {
            max_d2 = d2;
            split = k;
        }
        const double along = t * len;
        if (turn < 0 && along < prev_along - tolerance) {
            turn = (ptrdiff_t)(k - 1);
        }
        if (along > prev_along) {
            prev_along = along;
        }
    }

    out.max_dist_sq = max_d2 < 0.0 ? 0.0 : max_d2;
    out.split_index = split;
    out.first_turn_index = turn;
    return out;
}

esp_svg_polyline_dev_t esp_svg_polyline_max_dev(
    const double *xs,
    const double *ys,
    size_t start,
    size_t end,
    double ax,
    double ay,
    double bx,
    double by,
    double tolerance
) {
    esp_svg_polyline_dev_t out = { 0.0, start, -1 };
    if (start >= end) {
        return out;
    }

    const double dx = bx - ax;
    const double dy = by - ay;
    const double len2 = dx * dx + dy * dy;
    const double inv_len2 = len2 > 0.0 ? 1.0 / len2 : 0.0;
    const double len = sqrt(len2);

    double max_d2 = -1.0;
    size_t split = start;
    ptrdiff_t turn = -1;
    double prev_along = -INFINITY;
    size_t k = start;

#if defined(ESP_SVG_NEON)
    const float64x2_t vax = vdupq_n_f64(ax);
    const float64x2_t vay = vdupq_n_f64(ay);
    const float64x2_t vdx = vdupq_n_f64(dx);
    const float64x2_t vdy = vdupq_n_f64(dy);
    const float64x2_t vinv = vdupq_n_f64(inv_len2);
    const float64x2_t vlen = vdupq_n_f64(len);
    const float64x2_t vzero = vdupq_n_f64(0.0);
    const float64x2_t vone = vdupq_n_f64(1.0);

    for (; k + 2 <= end; k += 2) {
        const float64x2_t px = vsubq_f64(vld1q_f64(xs + k), vax);
        const float64x2_t py = vsubq_f64(vld1q_f64(ys + k), vay);
        const float64x2_t dot = vfmaq_f64(vmulq_f64(px, vdx), py, vdy);
        const float64x2_t t = vmulq_f64(dot, vinv);
        const float64x2_t c = vminq_f64(vone, vmaxq_f64(vzero, t));
        const float64x2_t ex = vfmsq_f64(px, c, vdx);
        const float64x2_t ey = vfmsq_f64(py, c, vdy);
        const float64x2_t d2 = vfmaq_f64(vmulq_f64(ex, ex), ey, ey);
        const float64x2_t along = vmulq_f64(t, vlen);

        const double d2_0 = vgetq_lane_f64(d2, 0);
        const double d2_1 = vgetq_lane_f64(d2, 1);
        if (d2_0 > max_d2) { max_d2 = d2_0; split = k; }
        if (d2_1 > max_d2) { max_d2 = d2_1; split = k + 1; }

        const double a0 = vgetq_lane_f64(along, 0);
        if (turn < 0 && a0 < prev_along - tolerance) { turn = (ptrdiff_t)(k - 1); }
        if (a0 > prev_along) { prev_along = a0; }

        const double a1 = vgetq_lane_f64(along, 1);
        if (turn < 0 && a1 < prev_along - tolerance) { turn = (ptrdiff_t)k; }
        if (a1 > prev_along) { prev_along = a1; }
    }
#elif defined(ESP_SVG_AVX2)
    const __m256d vax = _mm256_set1_pd(ax);
    const __m256d vay = _mm256_set1_pd(ay);
    const __m256d vdx = _mm256_set1_pd(dx);
    const __m256d vdy = _mm256_set1_pd(dy);
    const __m256d vinv = _mm256_set1_pd(inv_len2);
    const __m256d vlen = _mm256_set1_pd(len);
    const __m256d vzero = _mm256_setzero_pd();
    const __m256d vone = _mm256_set1_pd(1.0);

    double d2_buf[4];
    double along_buf[4];
    for (; k + 4 <= end; k += 4) {
        const __m256d px = _mm256_sub_pd(_mm256_loadu_pd(xs + k), vax);
        const __m256d py = _mm256_sub_pd(_mm256_loadu_pd(ys + k), vay);
        const __m256d dot = _mm256_add_pd(_mm256_mul_pd(px, vdx), _mm256_mul_pd(py, vdy));
        const __m256d t = _mm256_mul_pd(dot, vinv);
        const __m256d c = _mm256_min_pd(vone, _mm256_max_pd(vzero, t));
        const __m256d ex = _mm256_sub_pd(px, _mm256_mul_pd(c, vdx));
        const __m256d ey = _mm256_sub_pd(py, _mm256_mul_pd(c, vdy));
        const __m256d d2 = _mm256_add_pd(_mm256_mul_pd(ex, ex), _mm256_mul_pd(ey, ey));
        const __m256d along = _mm256_mul_pd(t, vlen);

        _mm256_storeu_pd(d2_buf, d2);
        _mm256_storeu_pd(along_buf, along);
        for (size_t j = 0; j < 4; ++j) {
            if (d2_buf[j] > max_d2) { max_d2 = d2_buf[j]; split = k + j; }
            if (turn < 0 && along_buf[j] < prev_along - tolerance) { turn = (ptrdiff_t)(k + j - 1); }
            if (along_buf[j] > prev_along) { prev_along = along_buf[j]; }
        }
    }
#elif defined(ESP_SVG_SSE2)
    const __m128d vax = _mm_set1_pd(ax);
    const __m128d vay = _mm_set1_pd(ay);
    const __m128d vdx = _mm_set1_pd(dx);
    const __m128d vdy = _mm_set1_pd(dy);
    const __m128d vinv = _mm_set1_pd(inv_len2);
    const __m128d vlen = _mm_set1_pd(len);
    const __m128d vzero = _mm_setzero_pd();
    const __m128d vone = _mm_set1_pd(1.0);

    double d2_buf[2];
    double along_buf[2];
    for (; k + 2 <= end; k += 2) {
        const __m128d px = _mm_sub_pd(_mm_loadu_pd(xs + k), vax);
        const __m128d py = _mm_sub_pd(_mm_loadu_pd(ys + k), vay);
        const __m128d dot = _mm_add_pd(_mm_mul_pd(px, vdx), _mm_mul_pd(py, vdy));
        const __m128d t = _mm_mul_pd(dot, vinv);
        const __m128d c = _mm_min_pd(vone, _mm_max_pd(vzero, t));
        const __m128d ex = _mm_sub_pd(px, _mm_mul_pd(c, vdx));
        const __m128d ey = _mm_sub_pd(py, _mm_mul_pd(c, vdy));
        const __m128d d2 = _mm_add_pd(_mm_mul_pd(ex, ex), _mm_mul_pd(ey, ey));
        const __m128d along = _mm_mul_pd(t, vlen);

        _mm_storeu_pd(d2_buf, d2);
        _mm_storeu_pd(along_buf, along);
        for (size_t j = 0; j < 2; ++j) {
            if (d2_buf[j] > max_d2) { max_d2 = d2_buf[j]; split = k + j; }
            if (turn < 0 && along_buf[j] < prev_along - tolerance) { turn = (ptrdiff_t)(k + j - 1); }
            if (along_buf[j] > prev_along) { prev_along = along_buf[j]; }
        }
    }
#endif

    for (; k < end; ++k) {
        const double px = xs[k] - ax;
        const double py = ys[k] - ay;
        const double t = len2 > 0.0 ? (px * dx + py * dy) * inv_len2 : 0.0;
        const double c = t < 0.0 ? 0.0 : (t > 1.0 ? 1.0 : t);
        const double ex = px - c * dx;
        const double ey = py - c * dy;
        const double d2 = ex * ex + ey * ey;
        if (d2 > max_d2) { max_d2 = d2; split = k; }
        const double along = t * len;
        if (turn < 0 && along < prev_along - tolerance) { turn = (ptrdiff_t)(k - 1); }
        if (along > prev_along) { prev_along = along; }
    }

    out.max_dist_sq = max_d2 < 0.0 ? 0.0 : max_d2;
    out.split_index = split;
    out.first_turn_index = turn;
    return out;
}

/* -------------------------------------------------------------------------- */
/* 2. Analytic Green's theorem cubic moments batch + prefix sums (Levien)     */
/* -------------------------------------------------------------------------- */

static inline void esp_cubic_moment_one(
    double x0, double y0,
    double ax1, double ay1,
    double ax2, double ay2,
    double ax3, double ay3,
    double *out_a, double *out_mx, double *out_my
) {
    const double x1 = ax1 - x0, y1 = ay1 - y0;
    const double x2 = ax2 - x0, y2 = ay2 - y0;
    const double x3 = ax3 - x0, y3 = ay3 - y0;

    const double r0 = 3.0 * x1;
    const double r1 = 3.0 * y1;
    const double r2 = x2 * y3;
    const double r3 = x3 * y2;
    const double r4 = x3 * y3;
    const double r5 = 27.0 * y1;
    const double r6 = x1 * x2;
    const double r7 = 27.0 * y2;
    const double r8 = 45.0 * r2;
    const double r9 = 18.0 * x3;
    const double r10 = x1 * y1;
    const double r11 = 30.0 * x1;
    const double r12 = 45.0 * x3;
    const double r13 = x2 * y1;
    const double r14 = 45.0 * r3;
    const double r15 = x1 * x1;
    const double r16 = 18.0 * y3;
    const double r17 = x2 * x2;
    const double r18 = 45.0 * y3;
    const double r19 = x3 * x3;
    const double r20 = 30.0 * y1;
    const double r21 = y2 * y2;
    const double r22 = y3 * y3;
    const double r23 = y1 * y1;

    const double a = -r0 * y2 - r0 * y3 + r1 * x2 + r1 * x3 - 6.0 * r2 + 6.0 * r3 + 10.0 * r4;
    const double lift = x3 * y0;
    const double area = a * 0.05 + lift;

    const double x =
        r10 * r9 - r11 * r4 + r12 * r13 + r14 * x2 - r15 * r16 - r15 * r7 - r17 * r18
        + r17 * r5 + r19 * r20 + 105.0 * r19 * y2 + 280.0 * r19 * y3 - 105.0 * r2 * x3
        + r5 * r6 - r6 * r7 - r8 * x1;
    const double y =
        -r10 * r16 - r10 * r7 - r11 * r22 + r12 * r21 + r13 * r7 + r14 * y1 - r18 * x1 * y2
        + r20 * r4 - 27.0 * r21 * x1 - 105.0 * r22 * x2 + 140.0 * r22 * x3 + r23 * r9
        + 27.0 * r23 * x2 + 105.0 * r3 * y3 - r8 * y2;

    *out_a = area;
    *out_mx = x * (1.0 / 840.0) + x0 * area + 0.5 * x3 * lift;
    *out_my = y * (1.0 / 420.0) + y0 * a * 0.1 + y0 * lift;
}

void esp_svg_cubic_moments_batch_scalar(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *prefix_area,
    double *prefix_mx,
    double *prefix_my
) {
    double acc_a = 0.0, acc_mx = 0.0, acc_my = 0.0;
    for (size_t i = 0; i < count; ++i) {
        double a = 0.0, mx = 0.0, my = 0.0;
        esp_cubic_moment_one(x0[i], y0[i], x1[i], y1[i], x2[i], y2[i], x3[i], y3[i], &a, &mx, &my);
        acc_a += a;
        acc_mx += mx;
        acc_my += my;
        prefix_area[i] = acc_a;
        prefix_mx[i] = acc_mx;
        prefix_my[i] = acc_my;
    }
}

void esp_svg_cubic_moments_batch(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *prefix_area,
    double *prefix_mx,
    double *prefix_my
) {
    double acc_a = 0.0, acc_mx = 0.0, acc_my = 0.0;
    size_t i = 0;

#if defined(ESP_SVG_NEON)
    const float64x2_t c3 = vdupq_n_f64(3.0);
    const float64x2_t c6 = vdupq_n_f64(6.0);
    const float64x2_t c10 = vdupq_n_f64(10.0);
    const float64x2_t c18 = vdupq_n_f64(18.0);
    const float64x2_t c27 = vdupq_n_f64(27.0);
    const float64x2_t c30 = vdupq_n_f64(30.0);
    const float64x2_t c45 = vdupq_n_f64(45.0);
    const float64x2_t c105 = vdupq_n_f64(105.0);
    const float64x2_t c140 = vdupq_n_f64(140.0);
    const float64x2_t c280 = vdupq_n_f64(280.0);
    const float64x2_t c005 = vdupq_n_f64(0.05);
    const float64x2_t c01 = vdupq_n_f64(0.1);
    const float64x2_t c05 = vdupq_n_f64(0.5);
    const float64x2_t inv840 = vdupq_n_f64(1.0 / 840.0);
    const float64x2_t inv420 = vdupq_n_f64(1.0 / 420.0);

    for (; i + 2 <= count; i += 2) {
        const float64x2_t vx0 = vld1q_f64(x0 + i);
        const float64x2_t vy0 = vld1q_f64(y0 + i);
        const float64x2_t vx1 = vsubq_f64(vld1q_f64(x1 + i), vx0);
        const float64x2_t vy1 = vsubq_f64(vld1q_f64(y1 + i), vy0);
        const float64x2_t vx2 = vsubq_f64(vld1q_f64(x2 + i), vx0);
        const float64x2_t vy2 = vsubq_f64(vld1q_f64(y2 + i), vy0);
        const float64x2_t vx3 = vsubq_f64(vld1q_f64(x3 + i), vx0);
        const float64x2_t vy3 = vsubq_f64(vld1q_f64(y3 + i), vy0);

        const float64x2_t r0 = vmulq_f64(c3, vx1);
        const float64x2_t r1 = vmulq_f64(c3, vy1);
        const float64x2_t r2 = vmulq_f64(vx2, vy3);
        const float64x2_t r3 = vmulq_f64(vx3, vy2);
        const float64x2_t r4 = vmulq_f64(vx3, vy3);
        const float64x2_t r5 = vmulq_f64(c27, vy1);
        const float64x2_t r6 = vmulq_f64(vx1, vx2);
        const float64x2_t r7 = vmulq_f64(c27, vy2);
        const float64x2_t r8 = vmulq_f64(c45, r2);
        const float64x2_t r9 = vmulq_f64(c18, vx3);
        const float64x2_t r10 = vmulq_f64(vx1, vy1);
        const float64x2_t r11 = vmulq_f64(c30, vx1);
        const float64x2_t r12 = vmulq_f64(c45, vx3);
        const float64x2_t r13 = vmulq_f64(vx2, vy1);
        const float64x2_t r14 = vmulq_f64(c45, r3);
        const float64x2_t r15 = vmulq_f64(vx1, vx1);
        const float64x2_t r16 = vmulq_f64(c18, vy3);
        const float64x2_t r17 = vmulq_f64(vx2, vx2);
        const float64x2_t r18 = vmulq_f64(c45, vy3);
        const float64x2_t r19 = vmulq_f64(vx3, vx3);
        const float64x2_t r20 = vmulq_f64(c30, vy1);
        const float64x2_t r21 = vmulq_f64(vy2, vy2);
        const float64x2_t r22 = vmulq_f64(vy3, vy3);
        const float64x2_t r23 = vmulq_f64(vy1, vy1);

        float64x2_t a = vmulq_f64(c10, r4);
        a = vfmaq_f64(a, c6, vsubq_f64(r3, r2));
        a = vfmaq_f64(a, r1, vaddq_f64(vx2, vx3));
        a = vfmsq_f64(a, r0, vaddq_f64(vy2, vy3));

        const float64x2_t lift = vmulq_f64(vx3, vy0);
        const float64x2_t area = vfmaq_f64(lift, a, c005);

        float64x2_t x = vmulq_f64(r10, r9);
        x = vfmsq_f64(x, r11, r4);
        x = vfmaq_f64(x, r12, r13);
        x = vfmaq_f64(x, r14, vx2);
        x = vfmsq_f64(x, r15, vaddq_f64(r16, r7));
        x = vfmaq_f64(x, r17, vsubq_f64(r5, r18));
        x = vfmaq_f64(x, r19, vfmaq_f64(vfmaq_f64(r20, c105, vy2), c280, vy3));
        x = vfmsq_f64(x, vmulq_f64(c105, r2), vx3);
        x = vfmaq_f64(x, r6, vsubq_f64(r5, r7));
        x = vfmsq_f64(x, r8, vx1);

        float64x2_t y = vnegq_f64(vmulq_f64(r10, vaddq_f64(r16, r7)));
        y = vfmsq_f64(y, r11, r22);
        y = vfmaq_f64(y, r12, r21);
        y = vfmaq_f64(y, r13, r7);
        y = vfmaq_f64(y, r14, vy1);
        y = vfmsq_f64(y, r18, vmulq_f64(vx1, vy2));
        y = vfmaq_f64(y, r20, r4);
        y = vfmsq_f64(y, vmulq_f64(c27, r21), vx1);
        y = vfmsq_f64(y, vmulq_f64(c105, r22), vx2);
        y = vfmaq_f64(y, vmulq_f64(c140, r22), vx3);
        y = vfmaq_f64(y, r23, vfmaq_f64(r9, c27, vx2));
        y = vfmaq_f64(y, vmulq_f64(c105, r3), vy3);
        y = vfmsq_f64(y, r8, vy2);

        const float64x2_t mx = vfmaq_f64(vfmaq_f64(vmulq_f64(x, inv840), vx0, area), vmulq_f64(c05, vx3), lift);
        const float64x2_t my = vfmaq_f64(vfmaq_f64(vmulq_f64(y, inv420), vmulq_f64(vy0, a), c01), vy0, lift);

        acc_a += vgetq_lane_f64(area, 0);
        acc_mx += vgetq_lane_f64(mx, 0);
        acc_my += vgetq_lane_f64(my, 0);
        prefix_area[i] = acc_a;
        prefix_mx[i] = acc_mx;
        prefix_my[i] = acc_my;

        acc_a += vgetq_lane_f64(area, 1);
        acc_mx += vgetq_lane_f64(mx, 1);
        acc_my += vgetq_lane_f64(my, 1);
        prefix_area[i + 1] = acc_a;
        prefix_mx[i + 1] = acc_mx;
        prefix_my[i + 1] = acc_my;
    }
#elif defined(ESP_SVG_AVX2)
    const __m256d c3 = _mm256_set1_pd(3.0);
    const __m256d c6 = _mm256_set1_pd(6.0);
    const __m256d c10 = _mm256_set1_pd(10.0);
    const __m256d c18 = _mm256_set1_pd(18.0);
    const __m256d c27 = _mm256_set1_pd(27.0);
    const __m256d c30 = _mm256_set1_pd(30.0);
    const __m256d c45 = _mm256_set1_pd(45.0);
    const __m256d c105 = _mm256_set1_pd(105.0);
    const __m256d c140 = _mm256_set1_pd(140.0);
    const __m256d c280 = _mm256_set1_pd(280.0);
    const __m256d c005 = _mm256_set1_pd(0.05);
    const __m256d c01 = _mm256_set1_pd(0.1);
    const __m256d c05 = _mm256_set1_pd(0.5);
    const __m256d inv840 = _mm256_set1_pd(1.0 / 840.0);
    const __m256d inv420 = _mm256_set1_pd(1.0 / 420.0);

    double a_buf[4], mx_buf[4], my_buf[4];
    for (; i + 4 <= count; i += 4) {
        const __m256d vx0 = _mm256_loadu_pd(x0 + i);
        const __m256d vy0 = _mm256_loadu_pd(y0 + i);
        const __m256d vx1 = _mm256_sub_pd(_mm256_loadu_pd(x1 + i), vx0);
        const __m256d vy1 = _mm256_sub_pd(_mm256_loadu_pd(y1 + i), vy0);
        const __m256d vx2 = _mm256_sub_pd(_mm256_loadu_pd(x2 + i), vx0);
        const __m256d vy2 = _mm256_sub_pd(_mm256_loadu_pd(y2 + i), vy0);
        const __m256d vx3 = _mm256_sub_pd(_mm256_loadu_pd(x3 + i), vx0);
        const __m256d vy3 = _mm256_sub_pd(_mm256_loadu_pd(y3 + i), vy0);

        const __m256d r0 = _mm256_mul_pd(c3, vx1);
        const __m256d r1 = _mm256_mul_pd(c3, vy1);
        const __m256d r2 = _mm256_mul_pd(vx2, vy3);
        const __m256d r3 = _mm256_mul_pd(vx3, vy2);
        const __m256d r4 = _mm256_mul_pd(vx3, vy3);
        const __m256d r5 = _mm256_mul_pd(c27, vy1);
        const __m256d r6 = _mm256_mul_pd(vx1, vx2);
        const __m256d r7 = _mm256_mul_pd(c27, vy2);
        const __m256d r8 = _mm256_mul_pd(c45, r2);
        const __m256d r9 = _mm256_mul_pd(c18, vx3);
        const __m256d r10 = _mm256_mul_pd(vx1, vy1);
        const __m256d r11 = _mm256_mul_pd(c30, vx1);
        const __m256d r12 = _mm256_mul_pd(c45, vx3);
        const __m256d r13 = _mm256_mul_pd(vx2, vy1);
        const __m256d r14 = _mm256_mul_pd(c45, r3);
        const __m256d r15 = _mm256_mul_pd(vx1, vx1);
        const __m256d r16 = _mm256_mul_pd(c18, vy3);
        const __m256d r17 = _mm256_mul_pd(vx2, vx2);
        const __m256d r18 = _mm256_mul_pd(c45, vy3);
        const __m256d r19 = _mm256_mul_pd(vx3, vx3);
        const __m256d r20 = _mm256_mul_pd(c30, vy1);
        const __m256d r21 = _mm256_mul_pd(vy2, vy2);
        const __m256d r22 = _mm256_mul_pd(vy3, vy3);
        const __m256d r23 = _mm256_mul_pd(vy1, vy1);

        const __m256d a = _mm256_sub_pd(
            _mm256_add_pd(
                _mm256_add_pd(_mm256_mul_pd(c10, r4), _mm256_mul_pd(c6, _mm256_sub_pd(r3, r2))),
                _mm256_mul_pd(r1, _mm256_add_pd(vx2, vx3))
            ),
            _mm256_mul_pd(r0, _mm256_add_pd(vy2, vy3))
        );
        const __m256d lift = _mm256_mul_pd(vx3, vy0);
        const __m256d area = _mm256_add_pd(_mm256_mul_pd(a, c005), lift);

        __m256d x = _mm256_sub_pd(_mm256_mul_pd(r10, r9), _mm256_mul_pd(r11, r4));
        x = _mm256_add_pd(x, _mm256_mul_pd(r12, r13));
        x = _mm256_add_pd(x, _mm256_mul_pd(r14, vx2));
        x = _mm256_sub_pd(x, _mm256_mul_pd(r15, _mm256_add_pd(r16, r7)));
        x = _mm256_add_pd(x, _mm256_mul_pd(r17, _mm256_sub_pd(r5, r18)));
        x = _mm256_add_pd(x, _mm256_mul_pd(r19, _mm256_add_pd(r20, _mm256_add_pd(_mm256_mul_pd(c105, vy2), _mm256_mul_pd(c280, vy3)))));
        x = _mm256_sub_pd(x, _mm256_mul_pd(_mm256_mul_pd(c105, r2), vx3));
        x = _mm256_add_pd(x, _mm256_mul_pd(r6, _mm256_sub_pd(r5, r7)));
        x = _mm256_sub_pd(x, _mm256_mul_pd(r8, vx1));

        __m256d y = _mm256_sub_pd(_mm256_setzero_pd(), _mm256_mul_pd(r10, _mm256_add_pd(r16, r7)));
        y = _mm256_sub_pd(y, _mm256_mul_pd(r11, r22));
        y = _mm256_add_pd(y, _mm256_mul_pd(r12, r21));
        y = _mm256_add_pd(y, _mm256_mul_pd(r13, r7));
        y = _mm256_add_pd(y, _mm256_mul_pd(r14, vy1));
        y = _mm256_sub_pd(y, _mm256_mul_pd(r18, _mm256_mul_pd(vx1, vy2)));
        y = _mm256_add_pd(y, _mm256_mul_pd(r20, r4));
        y = _mm256_sub_pd(y, _mm256_mul_pd(_mm256_mul_pd(c27, r21), vx1));
        y = _mm256_sub_pd(y, _mm256_mul_pd(_mm256_mul_pd(c105, r22), vx2));
        y = _mm256_add_pd(y, _mm256_mul_pd(_mm256_mul_pd(c140, r22), vx3));
        y = _mm256_add_pd(y, _mm256_mul_pd(r23, _mm256_add_pd(r9, _mm256_mul_pd(c27, vx2))));
        y = _mm256_add_pd(y, _mm256_mul_pd(_mm256_mul_pd(c105, r3), vy3));
        y = _mm256_sub_pd(y, _mm256_mul_pd(r8, vy2));

        const __m256d mx = _mm256_add_pd(_mm256_add_pd(_mm256_mul_pd(x, inv840), _mm256_mul_pd(vx0, area)), _mm256_mul_pd(_mm256_mul_pd(c05, vx3), lift));
        const __m256d my = _mm256_add_pd(_mm256_add_pd(_mm256_mul_pd(y, inv420), _mm256_mul_pd(_mm256_mul_pd(vy0, a), c01)), _mm256_mul_pd(vy0, lift));

        _mm256_storeu_pd(a_buf, area);
        _mm256_storeu_pd(mx_buf, mx);
        _mm256_storeu_pd(my_buf, my);
        for (size_t j = 0; j < 4; ++j) {
            acc_a += a_buf[j];
            acc_mx += mx_buf[j];
            acc_my += my_buf[j];
            prefix_area[i + j] = acc_a;
            prefix_mx[i + j] = acc_mx;
            prefix_my[i + j] = acc_my;
        }
    }
#endif

    for (; i < count; ++i) {
        double a = 0.0, mx = 0.0, my = 0.0;
        esp_cubic_moment_one(x0[i], y0[i], x1[i], y1[i], x2[i], y2[i], x3[i], y3[i], &a, &mx, &my);
        acc_a += a;
        acc_mx += mx;
        acc_my += my;
        prefix_area[i] = acc_a;
        prefix_mx[i] = acc_mx;
        prefix_my[i] = acc_my;
    }
}

/* -------------------------------------------------------------------------- */
/* 3. Batch cubic Bézier position + derivative evaluation (Horner FMA)        */
/* -------------------------------------------------------------------------- */

void esp_svg_cubic_eval_batch_scalar(
    double x0, double y0,
    double x1, double y1,
    double x2, double y2,
    double x3, double y3,
    const double *ts,
    size_t count,
    double *out_x,
    double *out_y,
    double *out_dx,
    double *out_dy
) {
    const double cx3 = (x3 - x0) + 3.0 * (x1 - x2);
    const double cy3 = (y3 - y0) + 3.0 * (y1 - y2);
    const double cx2 = 3.0 * (x0 - 2.0 * x1 + x2);
    const double cy2 = 3.0 * (y0 - 2.0 * y1 + y2);
    const double cx1 = 3.0 * (x1 - x0);
    const double cy1 = 3.0 * (y1 - y0);

    const double dx2 = 3.0 * cx3;
    const double dy2 = 3.0 * cy3;
    const double dx1 = 2.0 * cx2;
    const double dy1 = 2.0 * cy2;

    const int want_d = (out_dx != NULL && out_dy != NULL);
    for (size_t i = 0; i < count; ++i) {
        const double t = ts[i];
        out_x[i] = ((cx3 * t + cx2) * t + cx1) * t + x0;
        out_y[i] = ((cy3 * t + cy2) * t + cy1) * t + y0;
        if (want_d) {
            out_dx[i] = (dx2 * t + dx1) * t + cx1;
            out_dy[i] = (dy2 * t + dy1) * t + cy1;
        }
    }
}

void esp_svg_cubic_eval_batch(
    double x0, double y0,
    double x1, double y1,
    double x2, double y2,
    double x3, double y3,
    const double *ts,
    size_t count,
    double *out_x,
    double *out_y,
    double *out_dx,
    double *out_dy
) {
    const double cx3 = (x3 - x0) + 3.0 * (x1 - x2);
    const double cy3 = (y3 - y0) + 3.0 * (y1 - y2);
    const double cx2 = 3.0 * (x0 - 2.0 * x1 + x2);
    const double cy2 = 3.0 * (y0 - 2.0 * y1 + y2);
    const double cx1 = 3.0 * (x1 - x0);
    const double cy1 = 3.0 * (y1 - y0);

    const double dx2 = 3.0 * cx3;
    const double dy2 = 3.0 * cy3;
    const double dx1 = 2.0 * cx2;
    const double dy1 = 2.0 * cy2;

    const int want_d = (out_dx != NULL && out_dy != NULL);
    size_t i = 0;

#if defined(ESP_SVG_NEON)
    const float64x2_t vx3 = vdupq_n_f64(cx3), vy3 = vdupq_n_f64(cy3);
    const float64x2_t vx2 = vdupq_n_f64(cx2), vy2 = vdupq_n_f64(cy2);
    const float64x2_t vx1 = vdupq_n_f64(cx1), vy1 = vdupq_n_f64(cy1);
    const float64x2_t vx0 = vdupq_n_f64(x0),  vy0 = vdupq_n_f64(y0);

    if (want_d) {
        const float64x2_t vdx2 = vdupq_n_f64(dx2), vdy2 = vdupq_n_f64(dy2);
        const float64x2_t vdx1 = vdupq_n_f64(dx1), vdy1 = vdupq_n_f64(dy1);
        for (; i + 2 <= count; i += 2) {
            const float64x2_t vt = vld1q_f64(ts + i);
            vst1q_f64(out_x + i, vfmaq_f64(vx0, vfmaq_f64(vx1, vfmaq_f64(vx2, vx3, vt), vt), vt));
            vst1q_f64(out_y + i, vfmaq_f64(vy0, vfmaq_f64(vy1, vfmaq_f64(vy2, vy3, vt), vt), vt));
            vst1q_f64(out_dx + i, vfmaq_f64(vx1, vfmaq_f64(vdx1, vdx2, vt), vt));
            vst1q_f64(out_dy + i, vfmaq_f64(vy1, vfmaq_f64(vdy1, vdy2, vt), vt));
        }
    } else {
        double * __restrict rx = out_x;
        double * __restrict ry = out_y;
        const double * __restrict rt = ts;
        for (; i + 4 <= count; i += 4) {
            const float64x2_t t0 = vld1q_f64(rt + i);
            const float64x2_t t1 = vld1q_f64(rt + i + 2);
            const float64x2_t t0_2 = vmulq_f64(t0, t0);
            const float64x2_t t1_2 = vmulq_f64(t1, t1);
            const float64x2_t hx0 = vfmaq_f64(vx2, vx3, t0);
            const float64x2_t lx0 = vfmaq_f64(vx0, vx1, t0);
            const float64x2_t hy0 = vfmaq_f64(vy2, vy3, t0);
            const float64x2_t ly0 = vfmaq_f64(vy0, vy1, t0);
            const float64x2_t hx1 = vfmaq_f64(vx2, vx3, t1);
            const float64x2_t lx1 = vfmaq_f64(vx0, vx1, t1);
            const float64x2_t hy1 = vfmaq_f64(vy2, vy3, t1);
            const float64x2_t ly1 = vfmaq_f64(vy0, vy1, t1);
            vst1q_f64(rx + i, vfmaq_f64(lx0, hx0, t0_2));
            vst1q_f64(ry + i, vfmaq_f64(ly0, hy0, t0_2));
            vst1q_f64(rx + i + 2, vfmaq_f64(lx1, hx1, t1_2));
            vst1q_f64(ry + i + 2, vfmaq_f64(ly1, hy1, t1_2));
        }
        for (; i + 2 <= count; i += 2) {
            const float64x2_t vt = vld1q_f64(rt + i);
            vst1q_f64(rx + i, vfmaq_f64(vx0, vfmaq_f64(vx1, vfmaq_f64(vx2, vx3, vt), vt), vt));
            vst1q_f64(ry + i, vfmaq_f64(vy0, vfmaq_f64(vy1, vfmaq_f64(vy2, vy3, vt), vt), vt));
        }
    }
#elif defined(ESP_SVG_AVX2)
    const __m256d vx3 = _mm256_set1_pd(cx3), vy3 = _mm256_set1_pd(cy3);
    const __m256d vx2 = _mm256_set1_pd(cx2), vy2 = _mm256_set1_pd(cy2);
    const __m256d vx1 = _mm256_set1_pd(cx1), vy1 = _mm256_set1_pd(cy1);
    const __m256d vx0 = _mm256_set1_pd(x0),  vy0 = _mm256_set1_pd(y0);
    const __m256d vdx2 = _mm256_set1_pd(dx2), vdy2 = _mm256_set1_pd(dy2);
    const __m256d vdx1 = _mm256_set1_pd(dx1), vdy1 = _mm256_set1_pd(dy1);

    for (; i + 4 <= count; i += 4) {
        const __m256d vt = _mm256_loadu_pd(ts + i);
        const __m256d px = _mm256_add_pd(vx0, _mm256_mul_pd(_mm256_add_pd(vx1, _mm256_mul_pd(_mm256_add_pd(vx2, _mm256_mul_pd(vx3, vt)), vt)), vt));
        const __m256d py = _mm256_add_pd(vy0, _mm256_mul_pd(_mm256_add_pd(vy1, _mm256_mul_pd(_mm256_add_pd(vy2, _mm256_mul_pd(vy3, vt)), vt)), vt));
        _mm256_storeu_pd(out_x + i, px);
        _mm256_storeu_pd(out_y + i, py);
        if (want_d) {
            _mm256_storeu_pd(out_dx + i, _mm256_add_pd(vx1, _mm256_mul_pd(_mm256_add_pd(vdx1, _mm256_mul_pd(vdx2, vt)), vt)));
            _mm256_storeu_pd(out_dy + i, _mm256_add_pd(vy1, _mm256_mul_pd(_mm256_add_pd(vdy1, _mm256_mul_pd(vdy2, vt)), vt)));
        }
    }
#elif defined(ESP_SVG_SSE2)
    const __m128d vx3 = _mm_set1_pd(cx3), vy3 = _mm_set1_pd(cy3);
    const __m128d vx2 = _mm_set1_pd(cx2), vy2 = _mm_set1_pd(cy2);
    const __m128d vx1 = _mm_set1_pd(cx1), vy1 = _mm_set1_pd(cy1);
    const __m128d vx0 = _mm_set1_pd(x0),  vy0 = _mm_set1_pd(y0);
    const __m128d vdx2 = _mm_set1_pd(dx2), vdy2 = _mm_set1_pd(dy2);
    const __m128d vdx1 = _mm_set1_pd(dx1), vdy1 = _mm_set1_pd(dy1);

    for (; i + 2 <= count; i += 2) {
        const __m128d vt = _mm_loadu_pd(ts + i);
        const __m128d px = _mm_add_pd(vx0, _mm_mul_pd(_mm_add_pd(vx1, _mm_mul_pd(_mm_add_pd(vx2, _mm_mul_pd(vx3, vt)), vt)), vt));
        const __m128d py = _mm_add_pd(vy0, _mm_mul_pd(_mm_add_pd(vy1, _mm_mul_pd(_mm_add_pd(vy2, _mm_mul_pd(vy3, vt)), vt)), vt));
        _mm_storeu_pd(out_x + i, px);
        _mm_storeu_pd(out_y + i, py);
        if (want_d) {
            _mm_storeu_pd(out_dx + i, _mm_add_pd(vx1, _mm_mul_pd(_mm_add_pd(vdx1, _mm_mul_pd(vdx2, vt)), vt)));
            _mm_storeu_pd(out_dy + i, _mm_add_pd(vy1, _mm_mul_pd(_mm_add_pd(vdy1, _mm_mul_pd(vdy2, vt)), vt)));
        }
    }
#endif

    for (; i < count; ++i) {
        const double t = ts[i];
        out_x[i] = ((cx3 * t + cx2) * t + cx1) * t + x0;
        out_y[i] = ((cy3 * t + cy2) * t + cy1) * t + y0;
        if (want_d) {
            out_dx[i] = (dx2 * t + dx1) * t + cx1;
            out_dy[i] = (dy2 * t + dy1) * t + cy1;
        }
    }
}

/* -------------------------------------------------------------------------- */
/* 4. Circle max radial deviation                                             */
/* -------------------------------------------------------------------------- */

double esp_svg_circle_max_err_scalar(
    const double *px,
    const double *py,
    size_t count,
    double cx,
    double cy,
    double radius
) {
    double max_err = 0.0;
    for (size_t i = 0; i < count; ++i) {
        const double dx = px[i] - cx;
        const double dy = py[i] - cy;
        const double err = fabs(sqrt(dx * dx + dy * dy) - radius);
        if (err > max_err) { max_err = err; }
    }
    return max_err;
}

double esp_svg_circle_max_err(
    const double *px,
    const double *py,
    size_t count,
    double cx,
    double cy,
    double radius
) {
    double max_err = 0.0;
    size_t i = 0;

#if defined(ESP_SVG_NEON)
    const float64x2_t vcx = vdupq_n_f64(cx);
    const float64x2_t vcy = vdupq_n_f64(cy);
    const float64x2_t vr = vdupq_n_f64(radius);
    float64x2_t vmax = vdupq_n_f64(0.0);

    for (; i + 2 <= count; i += 2) {
        const float64x2_t dx = vsubq_f64(vld1q_f64(px + i), vcx);
        const float64x2_t dy = vsubq_f64(vld1q_f64(py + i), vcy);
        const float64x2_t dist = vsqrtq_f64(vfmaq_f64(vmulq_f64(dx, dx), dy, dy));
        const float64x2_t err = vabsq_f64(vsubq_f64(dist, vr));
        vmax = vmaxq_f64(vmax, err);
    }
    max_err = fmax(vgetq_lane_f64(vmax, 0), vgetq_lane_f64(vmax, 1));
#elif defined(ESP_SVG_AVX2)
    const __m256d vcx = _mm256_set1_pd(cx);
    const __m256d vcy = _mm256_set1_pd(cy);
    const __m256d vr = _mm256_set1_pd(radius);
    const __m256d sign_mask = _mm256_set1_pd(-0.0);
    __m256d vmax = _mm256_setzero_pd();

    for (; i + 4 <= count; i += 4) {
        const __m256d dx = _mm256_sub_pd(_mm256_loadu_pd(px + i), vcx);
        const __m256d dy = _mm256_sub_pd(_mm256_loadu_pd(py + i), vcy);
        const __m256d dist = _mm256_sqrt_pd(_mm256_add_pd(_mm256_mul_pd(dx, dx), _mm256_mul_pd(dy, dy)));
        const __m256d err = _mm256_andnot_pd(sign_mask, _mm256_sub_pd(dist, vr));
        vmax = _mm256_max_pd(vmax, err);
    }
    double buf[4];
    _mm256_storeu_pd(buf, vmax);
    max_err = fmax(fmax(buf[0], buf[1]), fmax(buf[2], buf[3]));
#elif defined(ESP_SVG_SSE2)
    const __m128d vcx = _mm_set1_pd(cx);
    const __m128d vcy = _mm_set1_pd(cy);
    const __m128d vr = _mm_set1_pd(radius);
    const __m128d sign_mask = _mm_set1_pd(-0.0);
    __m128d vmax = _mm_setzero_pd();

    for (; i + 2 <= count; i += 2) {
        const __m128d dx = _mm_sub_pd(_mm_loadu_pd(px + i), vcx);
        const __m128d dy = _mm_sub_pd(_mm_loadu_pd(py + i), vcy);
        const __m128d dist = _mm_sqrt_pd(_mm_add_pd(_mm_mul_pd(dx, dx), _mm_mul_pd(dy, dy)));
        const __m128d err = _mm_andnot_pd(sign_mask, _mm_sub_pd(dist, vr));
        vmax = _mm_max_pd(vmax, err);
    }
    double buf[2];
    _mm_storeu_pd(buf, vmax);
    max_err = fmax(buf[0], buf[1]);
#endif

    for (; i < count; ++i) {
        const double dx = px[i] - cx;
        const double dy = py[i] - cy;
        const double err = fabs(sqrt(dx * dx + dy * dy) - radius);
        if (err > max_err) { max_err = err; }
    }
    return max_err;
}

/* -------------------------------------------------------------------------- */
/* 5. Exact Farin / Lachance cubic -> quadratic batch error + control point   */
/* -------------------------------------------------------------------------- */

void esp_svg_cubic_degree_reduce_batch_scalar(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *out_qx,
    double *out_qy,
    double *out_err
) {
    for (size_t i = 0; i < count; ++i) {
        out_qx[i] = 0.75 * (x1[i] + x2[i]) - 0.25 * (x0[i] + x3[i]);
        out_qy[i] = 0.75 * (y1[i] + y2[i]) - 0.25 * (y0[i] + y3[i]);
        const double dx = (x3[i] - x0[i]) + 3.0 * (x1[i] - x2[i]);
        const double dy = (y3[i] - y0[i]) + 3.0 * (y1[i] - y2[i]);
        out_err[i] = kFarinConst * sqrt(dx * dx + dy * dy);
    }
}

void esp_svg_cubic_degree_reduce_batch(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *out_qx,
    double *out_qy,
    double *out_err
) {
    size_t i = 0;

#if defined(ESP_SVG_NEON)
    const float64x2_t c075 = vdupq_n_f64(0.75);
    const float64x2_t c025 = vdupq_n_f64(0.25);
    const float64x2_t c3 = vdupq_n_f64(3.0);
    const float64x2_t ck = vdupq_n_f64(kFarinConst);

    for (; i + 2 <= count; i += 2) {
        const float64x2_t vx0 = vld1q_f64(x0 + i), vy0 = vld1q_f64(y0 + i);
        const float64x2_t vx1 = vld1q_f64(x1 + i), vy1 = vld1q_f64(y1 + i);
        const float64x2_t vx2 = vld1q_f64(x2 + i), vy2 = vld1q_f64(y2 + i);
        const float64x2_t vx3 = vld1q_f64(x3 + i), vy3 = vld1q_f64(y3 + i);

        const float64x2_t qx = vfmsq_f64(vmulq_f64(c075, vaddq_f64(vx1, vx2)), c025, vaddq_f64(vx0, vx3));
        const float64x2_t qy = vfmsq_f64(vmulq_f64(c075, vaddq_f64(vy1, vy2)), c025, vaddq_f64(vy0, vy3));
        const float64x2_t dx = vfmaq_f64(vsubq_f64(vx3, vx0), c3, vsubq_f64(vx1, vx2));
        const float64x2_t dy = vfmaq_f64(vsubq_f64(vy3, vy0), c3, vsubq_f64(vy1, vy2));
        const float64x2_t err = vmulq_f64(ck, vsqrtq_f64(vfmaq_f64(vmulq_f64(dx, dx), dy, dy)));

        vst1q_f64(out_qx + i, qx);
        vst1q_f64(out_qy + i, qy);
        vst1q_f64(out_err + i, err);
    }
#elif defined(ESP_SVG_AVX2)
    const __m256d c075 = _mm256_set1_pd(0.75);
    const __m256d c025 = _mm256_set1_pd(0.25);
    const __m256d c3 = _mm256_set1_pd(3.0);
    const __m256d ck = _mm256_set1_pd(kFarinConst);

    for (; i + 4 <= count; i += 4) {
        const __m256d vx0 = _mm256_loadu_pd(x0 + i), vy0 = _mm256_loadu_pd(y0 + i);
        const __m256d vx1 = _mm256_loadu_pd(x1 + i), vy1 = _mm256_loadu_pd(y1 + i);
        const __m256d vx2 = _mm256_loadu_pd(x2 + i), vy2 = _mm256_loadu_pd(y2 + i);
        const __m256d vx3 = _mm256_loadu_pd(x3 + i), vy3 = _mm256_loadu_pd(y3 + i);

        const __m256d qx = _mm256_sub_pd(_mm256_mul_pd(c075, _mm256_add_pd(vx1, vx2)), _mm256_mul_pd(c025, _mm256_add_pd(vx0, vx3)));
        const __m256d qy = _mm256_sub_pd(_mm256_mul_pd(c075, _mm256_add_pd(vy1, vy2)), _mm256_mul_pd(c025, _mm256_add_pd(vy0, vy3)));
        const __m256d dx = _mm256_add_pd(_mm256_sub_pd(vx3, vx0), _mm256_mul_pd(c3, _mm256_sub_pd(vx1, vx2)));
        const __m256d dy = _mm256_add_pd(_mm256_sub_pd(vy3, vy0), _mm256_mul_pd(c3, _mm256_sub_pd(vy1, vy2)));
        const __m256d err = _mm256_mul_pd(ck, _mm256_sqrt_pd(_mm256_add_pd(_mm256_mul_pd(dx, dx), _mm256_mul_pd(dy, dy))));

        _mm256_storeu_pd(out_qx + i, qx);
        _mm256_storeu_pd(out_qy + i, qy);
        _mm256_storeu_pd(out_err + i, err);
    }
#elif defined(ESP_SVG_SSE2)
    const __m128d c075 = _mm_set1_pd(0.75);
    const __m128d c025 = _mm_set1_pd(0.25);
    const __m128d c3 = _mm_set1_pd(3.0);
    const __m128d ck = _mm_set1_pd(kFarinConst);

    for (; i + 2 <= count; i += 2) {
        const __m128d vx0 = _mm_loadu_pd(x0 + i), vy0 = _mm_loadu_pd(y0 + i);
        const __m128d vx1 = _mm_loadu_pd(x1 + i), vy1 = _mm_loadu_pd(y1 + i);
        const __m128d vx2 = _mm_loadu_pd(x2 + i), vy2 = _mm_loadu_pd(y2 + i);
        const __m128d vx3 = _mm_loadu_pd(x3 + i), vy3 = _mm_loadu_pd(y3 + i);

        const __m128d qx = _mm_sub_pd(_mm_mul_pd(c075, _mm_add_pd(vx1, vx2)), _mm_mul_pd(c025, _mm_add_pd(vx0, vx3)));
        const __m128d qy = _mm_sub_pd(_mm_mul_pd(c075, _mm_add_pd(vy1, vy2)), _mm_mul_pd(c025, _mm_add_pd(vy0, vy3)));
        const __m128d dx = _mm_add_pd(_mm_sub_pd(vx3, vx0), _mm_mul_pd(c3, _mm_sub_pd(vx1, vx2)));
        const __m128d dy = _mm_add_pd(_mm_sub_pd(vy3, vy0), _mm_mul_pd(c3, _mm_sub_pd(vy1, vy2)));
        const __m128d err = _mm_mul_pd(ck, _mm_sqrt_pd(_mm_add_pd(_mm_mul_pd(dx, dx), _mm_mul_pd(dy, dy))));

        _mm_storeu_pd(out_qx + i, qx);
        _mm_storeu_pd(out_qy + i, qy);
        _mm_storeu_pd(out_err + i, err);
    }
#endif

    for (; i < count; ++i) {
        out_qx[i] = 0.75 * (x1[i] + x2[i]) - 0.25 * (x0[i] + x3[i]);
        out_qy[i] = 0.75 * (y1[i] + y2[i]) - 0.25 * (y0[i] + y3[i]);
        const double dx = (x3[i] - x0[i]) + 3.0 * (x1[i] - x2[i]);
        const double dy = (y3[i] - y0[i]) + 3.0 * (y1[i] - y2[i]);
        out_err[i] = kFarinConst * sqrt(dx * dx + dy * dy);
    }
}

void esp_svg_cubic_triple_op(
    int op,
    int use_scalar,
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *out0,
    double *out1,
    double *out2
) {
    if (op == 0) {
        if (use_scalar) {
            esp_svg_cubic_moments_batch_scalar(x0, y0, x1, y1, x2, y2, x3, y3, count, out0, out1, out2);
        } else {
            esp_svg_cubic_moments_batch(x0, y0, x1, y1, x2, y2, x3, y3, count, out0, out1, out2);
        }
    } else {
        if (use_scalar) {
            esp_svg_cubic_degree_reduce_batch_scalar(x0, y0, x1, y1, x2, y2, x3, y3, count, out0, out1, out2);
        } else {
            esp_svg_cubic_degree_reduce_batch(x0, y0, x1, y1, x2, y2, x3, y3, count, out0, out1, out2);
        }
    }
}

void esp_svg_cubic_eval_batch_mode(
    int use_scalar,
    double x0, double y0,
    double x1, double y1,
    double x2, double y2,
    double x3, double y3,
    const double *ts,
    size_t count,
    double *out_x,
    double *out_y,
    double *out_dx,
    double *out_dy
) {
    if (use_scalar) {
        esp_svg_cubic_eval_batch_scalar(x0, y0, x1, y1, x2, y2, x3, y3, ts, count, out_x, out_y, out_dx, out_dy);
    } else {
        esp_svg_cubic_eval_batch(x0, y0, x1, y1, x2, y2, x3, y3, ts, count, out_x, out_y, out_dx, out_dy);
    }
}

/* -------------------------------------------------------------------------- */
/* 6. Vectorized one-sided point-to-polyline Hausdorff max-min squared dist   */
/* -------------------------------------------------------------------------- */

static inline double esp_pt_seg_dist_sq(
    double px, double py,
    double x0, double y0,
    double x1, double y1
) {
    const double dx = x1 - x0;
    const double dy = y1 - y0;
    const double len2 = dx * dx + dy * dy;
    const double vx = px - x0;
    const double vy = py - y0;
    if (len2 <= 1e-24) {
        return vx * vx + vy * vy;
    }
    double t = (vx * dx + vy * dy) / len2;
    if (t < 0.0) { t = 0.0; }
    else if (t > 1.0) { t = 1.0; }
    const double ex = vx - t * dx;
    const double ey = vy - t * dy;
    return ex * ex + ey * ey;
}

double esp_svg_hausdorff_max_sq_scalar(
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
) {
    if (na == 0 || nb == 0) { return 0.0; }
    if (nb == 1) {
        double worst = 0.0;
        for (size_t i = 0; i < na; ++i) {
            const double dx = bx[0] - ax[i], dy = by[0] - ay[i];
            const double d2 = dx * dx + dy * dy;
            if (d2 > worst) { worst = d2; }
        }
        return worst;
    }
    double worst = 0.0;
    for (size_t i = 0; i < na; ++i) {
        const double px = ax[i], py = ay[i];
        double best = INFINITY;
        for (size_t j = 0; j + 1 < nb; ++j) {
            const double d2 = esp_pt_seg_dist_sq(px, py, bx[j], by[j], bx[j + 1], by[j + 1]);
            if (d2 < best) { best = d2; }
        }
        if (best > worst) { worst = best; }
    }
    return worst;
}

double esp_svg_hausdorff_max_sq(
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
) {
    if (na == 0 || nb == 0) { return 0.0; }
    if (nb == 1) {
        return esp_svg_hausdorff_max_sq_scalar(ax, ay, na, bx, by, nb);
    }
    const size_t segs = nb - 1;
    double worst = 0.0;
    for (size_t i = 0; i < na; ++i) {
        const double px = ax[i], py = ay[i];
        double best = INFINITY;
        size_t j = 0;
#if defined(ESP_SVG_NEON)
        const float64x2_t vpx = vdupq_n_f64(px);
        const float64x2_t vpy = vdupq_n_f64(py);
        const float64x2_t vzero = vdupq_n_f64(0.0);
        const float64x2_t vone = vdupq_n_f64(1.0);
        const float64x2_t veps = vdupq_n_f64(1e-24);
        float64x2_t vbest = vdupq_n_f64(INFINITY);
        for (; j + 2 <= segs; j += 2) {
            const float64x2_t x0 = vld1q_f64(bx + j);
            const float64x2_t y0 = vld1q_f64(by + j);
            const float64x2_t x1 = vld1q_f64(bx + j + 1);
            const float64x2_t y1 = vld1q_f64(by + j + 1);
            const float64x2_t dx = vsubq_f64(x1, x0);
            const float64x2_t dy = vsubq_f64(y1, y0);
            const float64x2_t vx = vsubq_f64(vpx, x0);
            const float64x2_t vy = vsubq_f64(vpy, y0);
            const float64x2_t len2 = vmaxq_f64(veps, vfmaq_f64(vmulq_f64(dx, dx), dy, dy));
            const float64x2_t dot = vfmaq_f64(vmulq_f64(vx, dx), vy, dy);
            const float64x2_t t = vminq_f64(vone, vmaxq_f64(vzero, vdivq_f64(dot, len2)));
            const float64x2_t ex = vfmsq_f64(vx, t, dx);
            const float64x2_t ey = vfmsq_f64(vy, t, dy);
            const float64x2_t d2 = vfmaq_f64(vmulq_f64(ex, ex), ey, ey);
            vbest = vminq_f64(vbest, d2);
        }
        best = fmin(vgetq_lane_f64(vbest, 0), vgetq_lane_f64(vbest, 1));
#elif defined(ESP_SVG_AVX2)
        const __m256d vpx = _mm256_set1_pd(px);
        const __m256d vpy = _mm256_set1_pd(py);
        const __m256d vzero = _mm256_setzero_pd();
        const __m256d vone = _mm256_set1_pd(1.0);
        const __m256d veps = _mm256_set1_pd(1e-24);
        __m256d vbest = _mm256_set1_pd(INFINITY);
        for (; j + 4 <= segs; j += 4) {
            const __m256d x0 = _mm256_loadu_pd(bx + j);
            const __m256d y0 = _mm256_loadu_pd(by + j);
            const __m256d x1 = _mm256_loadu_pd(bx + j + 1);
            const __m256d y1 = _mm256_loadu_pd(by + j + 1);
            const __m256d dx = _mm256_sub_pd(x1, x0);
            const __m256d dy = _mm256_sub_pd(y1, y0);
            const __m256d vx = _mm256_sub_pd(vpx, x0);
            const __m256d vy = _mm256_sub_pd(vpy, y0);
            const __m256d len2 = _mm256_max_pd(veps, _mm256_add_pd(_mm256_mul_pd(dx, dx), _mm256_mul_pd(dy, dy)));
            const __m256d dot = _mm256_add_pd(_mm256_mul_pd(vx, dx), _mm256_mul_pd(vy, dy));
            const __m256d t = _mm256_min_pd(vone, _mm256_max_pd(vzero, _mm256_div_pd(dot, len2)));
            const __m256d ex = _mm256_sub_pd(vx, _mm256_mul_pd(t, dx));
            const __m256d ey = _mm256_sub_pd(vy, _mm256_mul_pd(t, dy));
            const __m256d d2 = _mm256_add_pd(_mm256_mul_pd(ex, ex), _mm256_mul_pd(ey, ey));
            vbest = _mm256_min_pd(vbest, d2);
        }
        double buf[4];
        _mm256_storeu_pd(buf, vbest);
        best = fmin(fmin(buf[0], buf[1]), fmin(buf[2], buf[3]));
#elif defined(ESP_SVG_SSE2)
        const __m128d vpx = _mm_set1_pd(px);
        const __m128d vpy = _mm_set1_pd(py);
        const __m128d vzero = _mm_setzero_pd();
        const __m128d vone = _mm_set1_pd(1.0);
        const __m128d veps = _mm_set1_pd(1e-24);
        __m128d vbest = _mm_set1_pd(INFINITY);
        for (; j + 2 <= segs; j += 2) {
            const __m128d x0 = _mm_loadu_pd(bx + j);
            const __m128d y0 = _mm_loadu_pd(by + j);
            const __m128d x1 = _mm_loadu_pd(bx + j + 1);
            const __m128d y1 = _mm_loadu_pd(by + j + 1);
            const __m128d dx = _mm_sub_pd(x1, x0);
            const __m128d dy = _mm_sub_pd(y1, y0);
            const __m128d vx = _mm_sub_pd(vpx, x0);
            const __m128d vy = _mm_sub_pd(vpy, y0);
            const __m128d len2 = _mm_max_pd(veps, _mm_add_pd(_mm_mul_pd(dx, dx), _mm_mul_pd(dy, dy)));
            const __m128d dot = _mm_add_pd(_mm_mul_pd(vx, dx), _mm_mul_pd(vy, dy));
            const __m128d t = _mm_min_pd(vone, _mm_max_pd(vzero, _mm_div_pd(dot, len2)));
            const __m128d ex = _mm_sub_pd(vx, _mm_mul_pd(t, dx));
            const __m128d ey = _mm_sub_pd(vy, _mm_mul_pd(t, dy));
            const __m128d d2 = _mm_add_pd(_mm_mul_pd(ex, ex), _mm_mul_pd(ey, ey));
            vbest = _mm_min_pd(vbest, d2);
        }
        double buf[2];
        _mm_storeu_pd(buf, vbest);
        best = fmin(buf[0], buf[1]);
#endif
        for (; j < segs; ++j) {
            const double d2 = esp_pt_seg_dist_sq(px, py, bx[j], by[j], bx[j + 1], by[j + 1]);
            if (d2 < best) { best = d2; }
        }
        if (best > worst) { worst = best; }
    }
    return worst;
}

double esp_svg_hausdorff_sym_mode(
    int use_scalar,
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
) {
    double h1, h2;
    if (use_scalar) {
        h1 = esp_svg_hausdorff_max_sq_scalar(ax, ay, na, bx, by, nb);
        h2 = esp_svg_hausdorff_max_sq_scalar(bx, by, nb, ax, ay, na);
    } else {
        h1 = esp_svg_hausdorff_max_sq(ax, ay, na, bx, by, nb);
        h2 = esp_svg_hausdorff_max_sq(bx, by, nb, ax, ay, na);
    }
    return sqrt(fmax(0.0, fmax(h1, h2)));
}

/* -------------------------------------------------------------------------- */
/* 7. Precomputed-segment division-free SIMD continuous point-to-segment      */
/*    Hausdorff with early branch-and-bound exit                              */
/* -------------------------------------------------------------------------- */

double esp_svg_directed_p2s_sq_scalar(
    const double *qx, const double *qy, size_t nq,
    const double *sx, const double *sy,
    const double *dx, const double *dy, const double *inv_len_sq,
    size_t ns,
    double early_exit_sq
) {
    if (nq == 0 || ns == 0) { return 0.0; }
    double worst = 0.0;
    for (size_t i = 0; i < nq; ++i) {
        const double px = qx[i];
        const double py = qy[i];
        double best = INFINITY;
        for (size_t j = 0; j < ns; ++j) {
            const double vx = px - sx[j];
            const double vy = py - sy[j];
            double t = (vx * dx[j] + vy * dy[j]) * inv_len_sq[j];
            if (t < 0.0) { t = 0.0; }
            else if (t > 1.0) { t = 1.0; }
            const double ex = vx - t * dx[j];
            const double ey = vy - t * dy[j];
            const double d2 = ex * ex + ey * ey;
            if (d2 < best) { best = d2; }
        }
        if (best > worst) {
            worst = best;
            if (worst > early_exit_sq) { return worst; }
        }
    }
    return worst;
}

double esp_svg_directed_p2s_sq(
    const double *qx, const double *qy, size_t nq,
    const double *sx, const double *sy,
    const double *dx, const double *dy, const double *inv_len_sq,
    size_t ns,
    double early_exit_sq
) {
    if (nq == 0 || ns == 0) { return 0.0; }
    double worst = 0.0;

    for (size_t i = 0; i < nq; ++i) {
        const double px = qx[i];
        const double py = qy[i];
        double best = INFINITY;
        size_t j = 0;

#if defined(ESP_HAS_NEON)
        const float64x2_t vpx = vdupq_n_f64(px);
        const float64x2_t vpy = vdupq_n_f64(py);
        const float64x2_t vzero = vdupq_n_f64(0.0);
        const float64x2_t vone = vdupq_n_f64(1.0);
        float64x2_t vbest0 = vdupq_n_f64(INFINITY);
        float64x2_t vbest1 = vdupq_n_f64(INFINITY);
        for (; j + 4 <= ns; j += 4) {
            const float64x2_t vx0 = vsubq_f64(vpx, vld1q_f64(sx + j));
            const float64x2_t vy0 = vsubq_f64(vpy, vld1q_f64(sy + j));
            const float64x2_t ddx0 = vld1q_f64(dx + j);
            const float64x2_t ddy0 = vld1q_f64(dy + j);
            const float64x2_t inv0 = vld1q_f64(inv_len_sq + j);
            const float64x2_t dot0 = vfmaq_f64(vmulq_f64(vx0, ddx0), vy0, ddy0);
            const float64x2_t t0 = vminq_f64(vone, vmaxq_f64(vzero, vmulq_f64(dot0, inv0)));
            const float64x2_t ex0 = vfmsq_f64(vx0, t0, ddx0);
            const float64x2_t ey0 = vfmsq_f64(vy0, t0, ddy0);
            vbest0 = vminq_f64(vbest0, vfmaq_f64(vmulq_f64(ex0, ex0), ey0, ey0));

            const float64x2_t vx1 = vsubq_f64(vpx, vld1q_f64(sx + j + 2));
            const float64x2_t vy1 = vsubq_f64(vpy, vld1q_f64(sy + j + 2));
            const float64x2_t ddx1 = vld1q_f64(dx + j + 2);
            const float64x2_t ddy1 = vld1q_f64(dy + j + 2);
            const float64x2_t inv1 = vld1q_f64(inv_len_sq + j + 2);
            const float64x2_t dot1 = vfmaq_f64(vmulq_f64(vx1, ddx1), vy1, ddy1);
            const float64x2_t t1 = vminq_f64(vone, vmaxq_f64(vzero, vmulq_f64(dot1, inv1)));
            const float64x2_t ex1 = vfmsq_f64(vx1, t1, ddx1);
            const float64x2_t ey1 = vfmsq_f64(vy1, t1, ddy1);
            vbest1 = vminq_f64(vbest1, vfmaq_f64(vmulq_f64(ex1, ex1), ey1, ey1));
        }
        float64x2_t vbest = vminq_f64(vbest0, vbest1);
        for (; j + 2 <= ns; j += 2) {
            const float64x2_t vx = vsubq_f64(vpx, vld1q_f64(sx + j));
            const float64x2_t vy = vsubq_f64(vpy, vld1q_f64(sy + j));
            const float64x2_t ddx = vld1q_f64(dx + j);
            const float64x2_t ddy = vld1q_f64(dy + j);
            const float64x2_t inv = vld1q_f64(inv_len_sq + j);
            const float64x2_t dot = vfmaq_f64(vmulq_f64(vx, ddx), vy, ddy);
            const float64x2_t t = vminq_f64(vone, vmaxq_f64(vzero, vmulq_f64(dot, inv)));
            const float64x2_t ex = vfmsq_f64(vx, t, ddx);
            const float64x2_t ey = vfmsq_f64(vy, t, ddy);
            vbest = vminq_f64(vbest, vfmaq_f64(vmulq_f64(ex, ex), ey, ey));
        }
        best = fmin(vgetq_lane_f64(vbest, 0), vgetq_lane_f64(vbest, 1));
#elif defined(ESP_HAS_AVX2)
        const __m256d vpx = _mm256_set1_pd(px);
        const __m256d vpy = _mm256_set1_pd(py);
        const __m256d vzero = _mm256_setzero_pd();
        const __m256d vone = _mm256_set1_pd(1.0);
        __m256d vbest = _mm256_set1_pd(INFINITY);
        for (; j + 4 <= ns; j += 4) {
            const __m256d vx = _mm256_sub_pd(vpx, _mm256_loadu_pd(sx + j));
            const __m256d vy = _mm256_sub_pd(vpy, _mm256_loadu_pd(sy + j));
            const __m256d ddx = _mm256_loadu_pd(dx + j);
            const __m256d ddy = _mm256_loadu_pd(dy + j);
            const __m256d inv = _mm256_loadu_pd(inv_len_sq + j);
            const __m256d dot = _mm256_add_pd(_mm256_mul_pd(vx, ddx), _mm256_mul_pd(vy, ddy));
            const __m256d t = _mm256_min_pd(vone, _mm256_max_pd(vzero, _mm256_mul_pd(dot, inv)));
            const __m256d ex = _mm256_sub_pd(vx, _mm256_mul_pd(t, ddx));
            const __m256d ey = _mm256_sub_pd(vy, _mm256_mul_pd(t, ddy));
            const __m256d d2 = _mm256_add_pd(_mm256_mul_pd(ex, ex), _mm256_mul_pd(ey, ey));
            vbest = _mm256_min_pd(vbest, d2);
        }
        double buf[4];
        _mm256_storeu_pd(buf, vbest);
        best = fmin(fmin(buf[0], buf[1]), fmin(buf[2], buf[3]));
#elif defined(ESP_HAS_SSE2)
        const __m128d vpx = _mm_set1_pd(px);
        const __m128d vpy = _mm_set1_pd(py);
        const __m128d vzero = _mm_setzero_pd();
        const __m128d vone = _mm_set1_pd(1.0);
        __m128d vbest = _mm_set1_pd(INFINITY);
        for (; j + 2 <= ns; j += 2) {
            const __m128d vx = _mm_sub_pd(vpx, _mm_loadu_pd(sx + j));
            const __m128d vy = _mm_sub_pd(vpy, _mm_loadu_pd(sy + j));
            const __m128d ddx = _mm_loadu_pd(dx + j);
            const __m128d ddy = _mm_loadu_pd(dy + j);
            const __m128d inv = _mm_loadu_pd(inv_len_sq + j);
            const __m128d dot = _mm_add_pd(_mm_mul_pd(vx, ddx), _mm_mul_pd(vy, ddy));
            const __m128d t = _mm_min_pd(vone, _mm_max_pd(vzero, _mm_mul_pd(dot, inv)));
            const __m128d ex = _mm_sub_pd(vx, _mm_mul_pd(t, ddx));
            const __m128d ey = _mm_sub_pd(vy, _mm_mul_pd(t, ddy));
            const __m128d d2 = _mm_add_pd(_mm_mul_pd(ex, ex), _mm_mul_pd(ey, ey));
            vbest = _mm_min_pd(vbest, d2);
        }
        double buf[2];
        _mm_storeu_pd(buf, vbest);
        best = fmin(buf[0], buf[1]);
#endif
        for (; j < ns; ++j) {
            const double vx = px - sx[j];
            const double vy = py - sy[j];
            double t = (vx * dx[j] + vy * dy[j]) * inv_len_sq[j];
            if (t < 0.0) { t = 0.0; }
            else if (t > 1.0) { t = 1.0; }
            const double ex = vx - t * dx[j];
            const double ey = vy - t * dy[j];
            const double d2 = ex * ex + ey * ey;
            if (d2 < best) { best = d2; }
        }
        if (best > worst) {
            worst = best;
            if (worst > early_exit_sq) { return worst; }
        }
    }
    return worst;
}
