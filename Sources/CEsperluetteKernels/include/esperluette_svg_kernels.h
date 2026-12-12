#ifndef ESPERLUETTE_SVG_KERNELS_H
#define ESPERLUETTE_SVG_KERNELS_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    double max_dist_sq;
    size_t split_index;
    ptrdiff_t first_turn_index; /* -1 when vertices advance monotonically within tolerance */
} esp_svg_polyline_dev_t;

/*
 * Computes the maximum squared distance from vertices `start ..< end` (in SoA arrays `xs`, `ys`)
 * to the finite chord segment A(ax, ay) -> B(bx, by), together with the farthest vertex index
 * (`split_index`) and the first monotonicity reversal along the chord (`first_turn_index`).
 */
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
);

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
);

/*
 * Computes Raph Levien's exact analytic Green's theorem signed area and first moments (A, Mx, My)
 * for `count` cubic Béziers stored in Structure-of-Arrays layout, writing inclusive prefix sums
 * into `prefix_area`, `prefix_mx`, `prefix_my` (each of length `count`).
 */
void esp_svg_cubic_moments_batch_scalar(
    const double *x0,
    const double *y0,
    const double *x1,
    const double *y1,
    const double *x2,
    const double *y2,
    const double *x3,
    const double *y3,
    size_t count,
    double *prefix_area,
    double *prefix_mx,
    double *prefix_my
);

void esp_svg_cubic_moments_batch(
    const double *x0,
    const double *y0,
    const double *x1,
    const double *y1,
    const double *x2,
    const double *y2,
    const double *x3,
    const double *y3,
    size_t count,
    double *prefix_area,
    double *prefix_mx,
    double *prefix_my
);

/*
 * Batch-evaluates a single cubic Bézier (p0..p3) at `count` parameter values `ts[0 ..< count]`,
 * writing positions to `out_x`, `out_y` and (when non-NULL) first derivatives to `out_dx`, `out_dy`.
 */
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
);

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
);

/*
 * Computes the maximum radial deviation `max_k |hypot(px[k] - cx, py[k] - cy) - radius|`
 * across `count` points in SoA layout.
 */
double esp_svg_circle_max_err_scalar(
    const double *px,
    const double *py,
    size_t count,
    double cx,
    double cy,
    double radius
);

double esp_svg_circle_max_err(
    const double *px,
    const double *py,
    size_t count,
    double cx,
    double cy,
    double radius
);

/*
 * Exact Farin/Lachance degree-3 -> degree-2 reduction in SoA batch:
 * computes Q1 = 0.75*(P1 + P2) - 0.25*(P0 + P3) and exact L_inf error
 * E_inf = (sqrt(3)/36) * ||P3 - 3*P2 + 3*P1 - P0||.
 */
void esp_svg_cubic_degree_reduce_batch_scalar(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *out_qx,
    double *out_qy,
    double *out_err
);

void esp_svg_cubic_degree_reduce_batch(
    const double *x0, const double *y0,
    const double *x1, const double *y1,
    const double *x2, const double *y2,
    const double *x3, const double *y3,
    size_t count,
    double *out_qx,
    double *out_qy,
    double *out_err
);

/* Unified mode-dispatched entrypoints (op: 0 = moments, 1 = degree-reduce; scalar: 0 = SIMD, 1 = scalar). */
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
);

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
);

/*
 * Computes the maximum squared one-sided Hausdorff distance from point set A (`ax, ay`, count `na`)
 * to point set B (`bx, by`, count `nb`): max_{i < na} min_{j < nb} ||A[i] - B[j]||^2.
 * Vectorized with ARM64 NEON / x86-64 AVX2 / SSE2 over `j` for fast curve verification.
 */
double esp_svg_hausdorff_max_sq_scalar(
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
);

double esp_svg_hausdorff_max_sq(
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
);

double esp_svg_hausdorff_sym_mode(
    int use_scalar,
    const double *ax, const double *ay, size_t na,
    const double *bx, const double *by, size_t nb
);

/*
 * Computes directed continuous point-to-segment Hausdorff squared distance from query points
 * `(qx, qy)` (count `nq`) to precomputed SoA segments `(sx, sy, dx, dy, inv_len_sq)` (count `ns`),
 * using zero divisions in the inner SIMD loop (NEON float64x2 / AVX2 __m256d / SSE2 __m128d) and
 * early branch-and-bound abort as soon as any query point's min distance exceeds `early_exit_sq`.
 */
double esp_svg_directed_p2s_sq_scalar(
    const double *qx, const double *qy, size_t nq,
    const double *sx, const double *sy,
    const double *dx, const double *dy, const double *inv_len_sq,
    size_t ns,
    double early_exit_sq
);

double esp_svg_directed_p2s_sq(
    const double *qx, const double *qy, size_t nq,
    const double *sx, const double *sy,
    const double *dx, const double *dy, const double *inv_len_sq,
    size_t ns,
    double early_exit_sq
);

#ifdef __cplusplus
}
#endif

#endif
