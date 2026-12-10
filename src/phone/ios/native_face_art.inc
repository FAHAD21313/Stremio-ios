/* Use the shared character artwork with Core Graphics bitmap primitives on iOS. */
#include "phone/ios/native_avatar.h"

#define FACE_RENDER_LOCAL _Thread_local
static _Thread_local CGContextRef face_bitmap;
static _Thread_local CGColorSpaceRef face_space;

static void bitmap_rgba(uint32_t color, CGFloat rgba[4]) {
  rgba[0] = ((color >> 16) & 255) / 255.0;
  rgba[1] = ((color >> 8) & 255) / 255.0;
  rgba[2] = (color & 255) / 255.0;
  rgba[3] = (color >> 24) / 255.0;
}
static CGPathRef bitmap_box(float x, float y, float w, float h, float radius) {
  return CGPathCreateWithRoundedRect(CGRectMake(x, y, w, h), radius, radius, NULL);
}
static void bitmap_fill(uint32_t color) {
  CGFloat rgba[4];
  bitmap_rgba(color, rgba);
  CGContextSetRGBFillColor(face_bitmap, rgba[0], rgba[1], rgba[2], rgba[3]);
}
static void bitmap_rect(float x, float y, float w, float h, float radius, uint32_t color) {
  if (!face_bitmap || w <= 0 || h <= 0 || !(color >> 24)) return;
  CGPathRef outline = bitmap_box(x, y, w, h, radius);
  bitmap_fill(color);
  CGContextAddPath(face_bitmap, outline);
  CGContextFillPath(face_bitmap);
  CGPathRelease(outline);
}
static void bitmap_gradient(float x, float y, float w, float h, float radius, uint32_t top, uint32_t bottom) {
  if (!face_bitmap || w <= 0 || h <= 0) return;
  if (top == bottom) { bitmap_rect(x, y, w, h, radius, top); return; }
  CGFloat colors[8];
  bitmap_rgba(top, colors);
  bitmap_rgba(bottom, colors + 4);
  CGGradientRef gradient = CGGradientCreateWithColorComponents(face_space, colors, NULL, 2);
  if (!gradient) return;
  CGPathRef outline = bitmap_box(x, y, w, h, radius);
  CGContextSaveGState(face_bitmap);
  CGContextAddPath(face_bitmap, outline);
  CGContextClip(face_bitmap);
  CGContextDrawLinearGradient(face_bitmap, gradient, CGPointMake(x, y), CGPointMake(x, y + h), 0);
  CGContextRestoreGState(face_bitmap);
  CGPathRelease(outline);
  CGGradientRelease(gradient);
}
static void bitmap_circle(float x, float y, float radius, uint32_t color) {
  bitmap_rect(x - radius, y - radius, 2 * radius, 2 * radius, radius, color);
}
static void bitmap_ring(float x, float y, float w, float h, float r, float thickness, uint32_t color) {
  if (!face_bitmap || thickness <= 0 || w <= 0 || h <= 0) return;
  CGPathRef outer = bitmap_box(x, y, w, h, r);
  CGContextAddPath(face_bitmap, outer);
  CGPathRelease(outer);
  if (w > 2 * thickness && h > 2 * thickness) {
    CGPathRef inner = bitmap_box(x + thickness, y + thickness, w - 2 * thickness, h - 2 * thickness, fmaxf(0, r - thickness));
    CGContextAddPath(face_bitmap, inner);
    CGPathRelease(inner);
  }
  bitmap_fill(color);
  CGContextEOFillPath(face_bitmap);
}
static void bitmap_shadow(float x, float y, float w, float h, float r, float blur, uint32_t color) {
  if (!face_bitmap || w <= 0 || h <= 0 || !(color >> 24)) return;
  if (blur <= 0) { bitmap_rect(x, y, w, h, r, color); return; }
  /* Nested coverage levels reproduce the soft distance-field edge of the artwork. */
  const float opacity = (color >> 24) / 255.0f;
  float previous = 0;
  for (int level = 1; level <= 8; ++level) {
    float k = level / 8.0f;
    float offset = blur * (1 - 2 * k);
    float alpha = opacity * (k * k * (3 - 2 * k));
    float layer = (alpha - previous) / fmaxf(0.01f, 1 - previous);
    uint32_t shade = (color & 0xffffffu) | ((uint32_t)(layer * 255 + 0.5f) << 24);
    bitmap_rect(x - offset, y - offset, w + 2 * offset, h + 2 * offset, fmaxf(0, r + offset), shade);
    previous = alpha;
  }
}
static void bitmap_opacity_push(float opacity) {
  if (!face_bitmap) return;
  CGContextSaveGState(face_bitmap);
  CGContextSetAlpha(face_bitmap, opacity);
}
static void bitmap_opacity_pop(void) {
  if (face_bitmap) CGContextRestoreGState(face_bitmap);
}

#define gfx_rrect bitmap_rect
#define gfx_rrect_v bitmap_gradient
#define gfx_circle bitmap_circle
#define gfx_ring bitmap_ring
#define gfx_shadow bitmap_shadow
#define gfx_live_shapes(value) ((void)(value), 0)
#define gfx_opacity_push bitmap_opacity_push
#define gfx_opacity_pop bitmap_opacity_pop
