#ifndef SB_IOS_NATIVE_LIVE_H
#define SB_IOS_NATIVE_LIVE_H
#include <stddef.h>

enum { SB_LIVE_SELECT, SB_LIVE_WATCH, SB_LIVE_FAVORITE, SB_LIVE_MENU };
typedef struct { unsigned revision; int tab, tabs, count, selected, preview; } SBChannelGrid;
typedef struct { const char *name; int count; } SBChannelTab;
typedef struct {
  const char *id, *name, *artwork, *catalog;
  int favorite, reach, playing, tuning;
} SBChannelTile;

int sb_live_grid_active(void);
SBChannelGrid sb_live_grid(int in_player);
SBChannelTab sb_live_tab(unsigned revision, int index);
SBChannelTile sb_live_channel(unsigned revision, int in_player, int index);
void sb_live_select_tab(unsigned revision, int in_player, int index);
void sb_live_action(unsigned revision, int in_player, int action, int index, float x, float y, float width, float height);
void sb_live_probe(unsigned revision, int in_player, const int *indices, size_t count);
void sb_live_preview(float x, float y, float width, float height);
int sb_live_preview_should_expand(void);
void sb_live_preview_host(void *host);
int ios_live_visible(void);
void ios_live_scroll_top(void);
#endif
