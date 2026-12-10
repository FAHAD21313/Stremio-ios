#ifndef SB_IOS_NATIVE_CARD_MENU_H
#define SB_IOS_NATIVE_CARD_MENU_H
#include "native_panels.h"

typedef struct {
  unsigned revision;
  const char *title, *episode, *rating, *description;
  float x, y, width, height;
  int has_anchor, channel;
} SBCardMenuInfo;

/* Strings are borrowed and the revision identifies the item the user opened. */
int sb_card_menu_active(void);
int sb_card_menu_over_search(void);
SBCardMenuInfo sb_card_menu_info(char *facts, size_t facts_capacity, char *art, size_t art_capacity);
void sb_card_menu_snapshot(unsigned revision, SBPanelEmit emit, void *context);
void sb_card_menu_pick(unsigned revision, int action);
void sb_card_menu_close(void);

#endif
