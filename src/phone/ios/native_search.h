#ifndef SB_IOS_NATIVE_SEARCH_H
#define SB_IOS_NATIVE_SEARCH_H
#include "native_library.h"

typedef struct {
  const char *query;
  unsigned revision, focus_request;
  int link, link_hint, pending, suggestions, recent;
} SBSearchState;

typedef struct {
  unsigned revision;
  int slot, count;
} SBSearchSection;

/* Strings are borrowed on the main thread. A catalog revision validates each result action. */
int sb_search_active(void);
void sb_search_reconcile(void);
void sb_search_resume_after_action(void);
SBSearchState sb_search_state(void);
int sb_search_sections(SBSearchSection *sections, size_t capacity);
void sb_search_section_title(int slot, char *title, size_t capacity);
int sb_search_card(int slot, unsigned revision, int row, SBLibraryCard *card,
                   char *poster, char *backdrop, size_t capacity);
const char *sb_search_recent(int index);
const char *sb_search_suggestion(int index);
void sb_search_change(const char *text);
void sb_search_paste(const char *text);
void sb_search_submit(void);
void sb_search_back(void);
void sb_search_pick_text(const char *text, int recent);
void sb_search_clear_recent(void);
void sb_search_remove_recent(const char *text);
void sb_search_link_label(char *title, size_t capacity, char *host, size_t host_capacity);
void sb_search_open(int slot, unsigned revision, int row, int menu, float x, float y, float width, float height);
int ios_search_visible(void);

#endif
