#ifndef SB_IOS_NATIVE_COLLECTIONS_H
#define SB_IOS_NATIVE_COLLECTIONS_H
#include "native_library.h"

enum { SB_COLLECTION_OPEN, SB_COLLECTION_MENU, SB_COLLECTION_PLAY, SB_COLLECTION_LIBRARY,
       SB_COLLECTION_WATCHED, SB_COLLECTION_DOWNLOAD, SB_COLLECTION_ROW_WATCHED, SB_COLLECTION_ROW_DOWNLOAD };

typedef struct {
  const char *title, *subtitle, *overview, *play_title;
  unsigned session, revision;
  int count, collection, person, pending, pending_open, watched, all_library, all_watched, all_downloaded;
  float play_progress;
} SBCollectionsState;

typedef struct {
  SBLibraryCard card;
  const char *year, *source_label;
  int from, download_state, can_download;
  float download_progress, minutes_left;
} SBCollectionsCard;

int sb_collections_active(void);
SBCollectionsState sb_collections_state(char *artwork, size_t capacity);
int sb_collections_card(unsigned revision, int index, SBCollectionsCard *card,
                        char *poster, char *backdrop, size_t capacity);
void sb_collections_action(unsigned revision, int index, int action, float x, float y, float width, float height);
int ios_collections_visible(void);
void ios_collections_scroll_top(void);

#endif
