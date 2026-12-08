#ifndef SB_IOS_NATIVE_DOWNLOADS_H
#define SB_IOS_NATIVE_DOWNLOADS_H

#include <stddef.h>

enum {
  SB_DL_QUEUED, SB_DL_RUNNING, SB_DL_DONE, SB_DL_FAILED, SB_DL_PAUSED,
  SB_DL_CHOOSING, SB_DL_NOSTREAM, SB_DL_INPACK
};
enum { SB_DL_OPEN, SB_DL_TOGGLE, SB_DL_CAST };

typedef struct {
  const char *id, *video, *name, *episode, *poster, *group, *group_name, *group_poster, *status, *peers;
  long long received, total, speed;
  int state, playable, collection, episode_number;
} SBDownloadRow;

/* Snapshot strings are borrowed for the duration of the callback on the app thread. */
typedef void (*SBDownloadEmit)(void *, const SBDownloadRow *);
void sb_downloads_snapshot(SBDownloadEmit emit, void *context);
void sb_downloads_detail(const char *id, const char *video, char *info, size_t info_capacity,
                         char *file, size_t file_capacity);
void sb_download_action(const char *id, const char *video, int action);
int sb_download_remove(const char *id, const char *video);
void sb_downloads_deleted(int count);
int sb_downloads_tip(void);
void sb_downloads_tip_seen(int held);
void sb_downloads_settings(void);
void sb_downloads_home(void);
int sb_downloads_active(void);
int sb_downloads_cast_available(void);
int sb_downloads_running(void);
int ios_downloads_visible(void);
int ios_downloads_back(void);
void ios_downloads_scroll_top(void);

#endif
