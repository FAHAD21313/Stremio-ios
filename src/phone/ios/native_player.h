#ifndef SB_IOS_NATIVE_PLAYER_H
#define SB_IOS_NATIVE_PLAYER_H
#include <stddef.h>

enum {
  SB_PLAYER_BACK, SB_PLAYER_CONTROLS, SB_PLAYER_PLAY, SB_PLAYER_JUMP,
  SB_PLAYER_NEXT, SB_PLAYER_ASPECT, SB_PLAYER_LOCK, SB_PLAYER_UNLOCK,
  SB_PLAYER_PANEL, SB_PLAYER_SPEED, SB_PLAYER_TAB, SB_PLAYER_EPISODES,
  SB_PLAYER_CAST, SB_PLAYER_WINDOW, SB_PLAYER_ZAP, SB_PLAYER_PROMPT,
  SB_PLAYER_RETRY, SB_PLAYER_PLAY_NOW, SB_PLAYER_DOWNLOAD,
  SB_PLAYER_DOWNLOAD_INFO, SB_PLAYER_DOWNLOAD_PAUSE, SB_PLAYER_DOWNLOADS,
  SB_PLAYER_DELAY, SB_PLAYER_POSITION, SB_PLAYER_STYLE, SB_PLAYER_FONT, SB_PLAYER_MARK
};
typedef struct {
  unsigned session;
  int controls, locked, show_lock, paused, playing, loading, waiting, failed, retry;
  int live, channels, next, episodes, trailer, fit_only, panel, sources;
  int cast_state, airplay, film_window, download, download_state, download_info, can_pause_download;
  int prompt, preview_progress, seek_step, credits, has_warning, external, play_now, tuning;
  float prompt_progress, speed, download_progress, subtitle_position, level, download_buffer;
  int level_kind;
  double time, duration, buffered, subtitle_delay;
  const char *title, *logo, *backdrop, *status, *aspect, *prompt_first, *prompt_second, *rating, *channel;
} SBPlayerState;
typedef struct {
  const char *key, *name, *subtitle, *value, *artwork, *tag, *episode;
  int kind, selected, pending, disabled, spoiler, upcoming, download;
  float progress;
} SBPlayerRow;
typedef struct {
  const char *name, *description, *file, *identity;
  int kind, group, selected;
} SBPlayerSource;
typedef struct { double start, end; } SBPlayerMark;

SBPlayerState sb_player_state(void);
void sb_player_text(int kind, int index, char *out, size_t cap);
void sb_player_action(unsigned session, int action, int value, int extra);
int sb_player_tabs(void);
int sb_player_selected_tab(void);
const char *sb_player_tab(int index);
const char *sb_player_panel_title(void);
int sb_player_columns(void);
const char *sb_player_column(int column);
int sb_player_rows(int column);
SBPlayerRow sb_player_row(int column, int index);
void sb_player_pick(unsigned session, int column, int index, const char *key, const char *episode, const char *name);
int sb_player_sources(void);
SBPlayerSource sb_player_source(int index);
void sb_player_pick_source(unsigned session, int index, const char *identity);
SBPlayerMark sb_player_mark(int index);
void sb_player_scrub(unsigned session, int phase, double time);
/* Offset 0 is the picture the seek lands on. Negative and positive offsets
   request the adjacent cached keyframes. */
size_t sb_player_preview(double time, int offset, unsigned char *bytes, size_t capacity, int *key);
float sb_player_level(int kind);
void sb_player_set_level(unsigned session, int kind, float level);
void sb_player_pinch(unsigned session, int phase, float scale);
void sb_player_hover(unsigned session);
int sb_player_font_count(int kind);
const char *sb_player_font_name(int kind, int index);
#endif
