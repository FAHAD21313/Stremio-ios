#ifndef SB_IOS_NATIVE_SHEETS_H
#define SB_IOS_NATIVE_SHEETS_H
#include <stddef.h>
#include "native_panels.h"

enum { SB_SHEET_STREAMS = 1, SB_SHEET_CHOICES, SB_SHEET_WHATS_NEW, SB_SHEET_SUPPORT, SB_SHEET_CRASH, SB_SHEET_EPISODES,
       SB_SHEET_CAST_DISCOVERY, SB_SHEET_CAST_REMOTE };
enum { SB_STREAM_PLAY, SB_STREAM_EXTERNAL, SB_STREAM_DOWNLOAD };

typedef struct {
  const char *title, *episode;
  unsigned session, revision;
  int count, selected, pending, done, download, watched, cast, external_player;
} SBStreamsState;

typedef struct {
  const char *name;
  int count, selected;
} SBStreamAddon;

typedef struct {
  char name[160], title[600], stats[200];
  int row, p2p, best;
} SBStreamRow;

int sb_native_sheet_kind(void);
unsigned sb_native_sheet_session(void);
int sb_native_sheet_over_page(void);
void sb_native_sheet_close(void);
int ios_native_sheet_visible(void);
const char *sb_dialog_title(int kind);
void sb_dialog_snapshot(unsigned session, SBPanelEmit emit, void *context);
const char *sb_choice_title(void);
void sb_choice_snapshot(SBPanelEmit emit, void *context);
SBStreamsState sb_streams_native_state(char *logo, size_t capacity);
int sb_streams_native_addons(SBStreamAddon *addons, size_t capacity);
int sb_streams_native_rows(int *rows, size_t capacity);
int sb_streams_native_row(unsigned session, int index, SBStreamRow *row);
void sb_streams_native_select(unsigned session, int index);
void sb_streams_native_action(unsigned session, int index, int action);
int sb_streams_native_link(unsigned session, int index, char *link, size_t capacity);
void sb_streams_native_copied(void);
void sb_streams_native_watched(unsigned session);
void sb_streams_native_cast(unsigned session);

enum { SB_EPISODE_SEASON, SB_EPISODE_TOGGLE, SB_EPISODE_ALL, SB_EPISODE_UNWATCHED, SB_EPISODE_CLEAR, SB_EPISODE_START };
typedef struct {
  const char *title, *backdrop, *logo;
  int ready, season, seasons, count, available, picked, total, unwatched_option, mode, auto_pick, busy, found, finding;
} SBEpisodeDownloadState;
typedef struct {
  const char *title, *artwork;
  int index, season, episode, picked, watched, state;
  float progress;
} SBEpisodeDownloadRow;
typedef void (*SBEpisodeDownloadEmit)(void *, const SBEpisodeDownloadRow *);
SBEpisodeDownloadState sb_episode_download_state(unsigned session);
int sb_episode_download_season(unsigned session, int index, int *picked);
void sb_episode_download_rows(unsigned session, SBEpisodeDownloadEmit emit, void *context);
void sb_episode_download_action(unsigned session, int action, int index);

#endif
