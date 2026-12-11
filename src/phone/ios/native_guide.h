#ifndef SB_IOS_NATIVE_GUIDE_H
#define SB_IOS_NATIVE_GUIDE_H
#include "native_panels.h"

enum { SB_GUIDE_PREVIOUS, SB_GUIDE_NEXT_PAGE, SB_GUIDE_STEP, SB_GUIDE_SKIP, SB_GUIDE_SUPPORT, SB_GUIDE_GITHUB };
typedef struct {
  const char *title, *eyebrow, *lead, *artwork, *logo, *speed, *support, *support_url;
  int active, page, pages, step, category, best, checking, version_card, code;
} SBNativeGuide;
SBNativeGuide sb_guide_snapshot(SBPanelEmit emit, void *context);
int sb_guide_active(void);
void sb_guide_action(int action, int step);

typedef struct {
  const char *title, *message, *url, *shown, *badge;
  unsigned session;
  uint32_t badge_color;
  int active, done, code, closing;
} SBNativeQR;
SBNativeQR sb_native_qr_state(void);
int sb_native_qr_active(void);
int sb_native_qr_over(const void *screen);
void sb_native_qr_close(unsigned session);
#endif
