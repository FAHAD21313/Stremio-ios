#ifndef SB_IOS_NATIVE_CAPTIONS_H
#define SB_IOS_NATIVE_CAPTIONS_H
#include <stdint.h>

/* Normalized screen coordinates. A bitmap is borrowed for the duration of
   emit. Its bytes and dimensions are stable until its id changes. */
enum { SB_CAPTION_TEXT, SB_CAPTION_RGBA, SB_CAPTION_ALPHA };
typedef struct {
  int kind, width, height, alignment, italic, bold;
  uint64_t bitmap_id;
  float x, y, w, h, scale, font_size, background;
  uint32_t color, outline;
  const unsigned char *pixels;
  const char *text, *font;
} SBPlayerCaption;
typedef void (*SBPlayerCaptionEmit)(void *, const SBPlayerCaption *);

void sb_player_captions(int controls, SBPlayerCaptionEmit emit, void *context);
void sb_ass_captions(float scale, float offset, SBPlayerCaptionEmit emit, void *context);
const char *sb_subtitle_font_file(int arabic);

#ifdef __OBJC__
@class UIView;
UIView *ios_captions_create(void);
void ios_captions_update(UIView *view, int controls);
#endif
#endif
