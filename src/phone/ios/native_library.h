#ifndef SB_IOS_NATIVE_LIBRARY_H
#define SB_IOS_NATIVE_LIBRARY_H
#include <stdint.h>
#include <stddef.h>

typedef struct {
  unsigned revision;
  int count, filter;
} SBLibraryState;

typedef struct {
  float top, bottom, top_inset, margin, gap;
  int columns, tablet;
} SBLibraryLayout;

typedef struct {
  const char *title;
  float progress;
  int watched, downloaded, collection;
} SBLibraryCard;

/* These queries and actions are called on the existing main-thread C owner.
   The returned strings are borrowed during the call into Swift. */
SBLibraryState sb_library_state(void);
int sb_library_card(unsigned revision, int row, SBLibraryCard *card, char *poster, char *backdrop, size_t capacity);
const char *T(const char *key);
int i18n_rtl(void);
uint32_t sb_library_accent(void);
void sb_library_open(unsigned revision, int row, int menu, float x, float y, float width, float height);
void sb_library_swipe(int delta);
void sb_library_activity(void);

/* Worker-thread API. The caller frees a successful image buffer with free(). */
unsigned char *sb_library_artwork(const char *url, size_t *length, int *downloaded);
void sb_library_artwork_cache(const char *url, const unsigned char *bytes, size_t length);

void ios_library_update(int foreground);
int ios_library_visible(void);
float ios_library_scroll_position(void);
void ios_library_scroll_top(int animated);
int app_allows_native_library(void);
int phone_library_layout(SBLibraryLayout *layout);

#endif
