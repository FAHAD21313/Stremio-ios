#ifndef SB_IOS_NATIVE_HOME_H
#define SB_IOS_NATIVE_HOME_H
#include "native_library.h"

enum { SB_HOME_SPOTLIGHT = -7, SB_HOME_FOR_YOU = -6, SB_HOME_LIVE = -5, SB_HOME_UPCOMING = -4, SB_HOME_CONTINUE = -2 };
enum { SB_HOME_ALL, SB_HOME_SERIES, SB_HOME_MOVIES };
typedef struct {
  int slot, count, pending, rate;
  unsigned revision;
  const char *title;
} SBHomeSection;
typedef struct {
  int filter, pending, selected_spotlight;
} SBHomeState;
typedef struct {
  SBLibraryCard card;
  int live, all_channels, favorite;
} SBHomeCard;
typedef struct {
  const char *title;
  char description[1024], category[256];
} SBHomeSpotlight;

int sb_home_active(void);
SBHomeState sb_home_state(void);
int sb_home_sections(SBHomeSection *sections, size_t capacity);
void sb_home_filter(int filter);
int sb_home_category_count(void);
const char *sb_home_category_title(int slot);
void sb_home_arrange(int slot);
int sb_home_moods(int *choices, size_t capacity, int *selected);
const char *sb_home_mood_title(int mood);
const char *sb_home_mood_icon(int mood);
void sb_home_pick_mood(int mood);
typedef struct {
  int index, count, can_undo;
} SBRateState;
enum { SB_RATE_NO = -1, SB_RATE_LIKE = 1, SB_RATE_LOVE = 2, SB_RATE_SKIP = 3, SB_RATE_UNDO = 9 };
int sb_rate_start(void);
void sb_rate_close(void);
SBRateState sb_rate_state(void);
int sb_rate_card(SBHomeSpotlight *card, char *backdrop, char *poster, char *logo, size_t capacity);
void sb_rate_pick(int action);
void sb_rate_open_title(void);
int sb_home_card(int slot, unsigned revision, int index, SBHomeCard *card,
                 char *poster, char *backdrop, size_t capacity);
int sb_home_spotlight(unsigned revision, int index, SBHomeSpotlight *card,
                      char *backdrop, char *logo, size_t capacity);
void sb_home_spotlight_select(unsigned revision, int index);
void sb_home_open(int slot, unsigned revision, int index, int menu, float x, float y, float width, float height);
void sb_home_more(int slot, unsigned revision, int index, int visible_count);
void sb_home_recommendation_shown(unsigned revision, int index);
void sb_home_live_visible(unsigned revision, const int *indices, size_t count);
int ios_home_visible(void);
int ios_home_scroll_top(void);

#endif
