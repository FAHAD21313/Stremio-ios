#ifndef SB_IOS_NATIVE_PANELS_H
#define SB_IOS_NATIVE_PANELS_H
#include <stdint.h>
#include <stddef.h>

enum { SB_PANEL_SECTION, SB_PANEL_LINK, SB_PANEL_TOGGLE, SB_PANEL_OPTIONS, SB_PANEL_TEXT };
enum {
  SB_PANEL_SELECTED = 1, SB_PANEL_DESTRUCTIVE = 2, SB_PANEL_DISABLED = 4,
  SB_PANEL_CHECK = 8, SB_PANEL_INDENTED = 16, SB_PANEL_REORDER = 32, SB_PANEL_ACTION_ID = 64,
  SB_PANEL_TRAILING = 128, SB_PANEL_ACCOUNT = 256, SB_PANEL_BADGE = 512, SB_PANEL_PROFILE = 1024
};
enum { SB_NAV_TAB, SB_NAV_TV, SB_NAV_SIDEBAR, SB_NAV_BACK, SB_NAV_SETTINGS };

typedef struct { const char *v, *lb; } SBPanelOption;
typedef void (*SBPanelAction)(int, int);

typedef struct {
  int kind, flags;
  const char *title, *detail, *symbol;
  uint32_t color;
  SBPanelAction action;
  int argument;
  const char *key;
  const SBPanelOption *options;
  int option_count;
  uint32_t avatar_seed;
  int avatar_palette;
} SBPanelRow;

/* Snapshot strings are borrowed only during emit. The existing C app owns its state on the main thread. */
typedef void (*SBPanelEmit)(void *, const SBPanelRow *);
void sb_sidebar_snapshot(SBPanelEmit emit, void *context);
void sb_profiles_snapshot(SBPanelEmit emit, void *context);
int sb_active_profile_avatar(uint32_t *seed, int *palette);
const char *sb_native_notice(void);
typedef struct {
  int active, loading, playing, live;
  double position, duration;
} SBNativeCastMini;
enum { SB_CAST_MINI_OPEN, SB_CAST_MINI_TOGGLE, SB_CAST_MINI_STOP };
SBNativeCastMini sb_cast_mini_snapshot(char *title, size_t title_capacity, char *receiver, size_t receiver_capacity,
                                       char *art, size_t art_capacity);
void sb_cast_mini_action(int action);
void sb_panel_navigate(int route, int argument);
int sb_sidebar_requested(void);
int sb_sidebar_available(void);
float sb_panel_layout_width(void);
uint32_t sb_panel_accent(void);

int sb_settings_page(void);
const char *sb_settings_title(int page);
void sb_settings_snapshot(int page, SBPanelEmit emit, void *context);
void sb_settings_write(const char *key, const char *value, int flags);
const char *sb_settings_storage_path(void);
long long sb_settings_download_bytes(void);
const char *sb_settings_notice(void);
void sb_panel_activity(void);
void sb_settings_move(int from, int to);
int sb_settings_highlight_row(void);
int sb_settings_is_arranging(void);
int sb_settings_row_artwork(int row, int index, char *url, size_t capacity);
int sb_settings_swatch_count(void);
const char *sb_settings_swatch_name(int index);
uint32_t sb_settings_swatch_color(int index);
int sb_settings_swatch_selected(void);
void sb_settings_select_swatch(int index);

enum { SB_PREVIEW_SUBTITLES = 1, SB_PREVIEW_APPEARANCE };
typedef struct {
  const char *title, *detail, *font;
  float size, position, background;
  uint32_t foreground, outline, accent;
} SBSettingsPreview;
int sb_settings_preview(SBSettingsPreview *preview, char *art, size_t capacity);

void ios_panels_update(int foreground);
int ios_settings_visible(void);
int ios_sidebar_visible(void);
int ios_profiles_visible(void);

#endif
