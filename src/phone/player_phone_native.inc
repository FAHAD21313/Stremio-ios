#include "phone/ios/native_player.h"

static unsigned native_player_session;
static int native_scrubbing, native_level_kind;
static double native_level_until, native_focus_at;
static float native_level;

static int native_player_valid(unsigned session) {
  return player_shown() && session == native_player_session && !player_closing();
}

void sb_player_phone_begin(void) {
  native_player_session++;
  native_scrubbing = 0;
  native_level_until = native_focus_at = 0;
  seekAt = 0;
  heldT = -1;
  dlOpen = dlMode = dlReading = 0;
}

static const Dl *native_download(float *progress, int *state, float *buffer) {
  extern const Dl *ph_dl_find(const char *, const char *);
  Item item;
  char video[SB_VID];
  const Stream *stream;
  dlMode = dlReading = 0;
  *state = -1;
  *progress = 0;
  if (buffer) *buffer = 0;
  if (!player_now(&item, video, sizeof video, &stream)) return NULL;
  if (!strncmp(stream->url, "file:", 5)) { dlMode = 3; return NULL; }
  if (stream->p2p || strncmp(stream->url, "http", 4) || live_now()) return NULL;
  const Dl *download = ph_dl_find(item.id, video);
  dlMode = download && !strncmp(download->url, "p2p://", 6) ? 2 : 1;
  dlReading = !strncmp(stream->url, "http://127.0.0.1", 16);
  *state = ph_dl_state(item.id, video, progress);
  if (buffer && download) {
    extern float ph_dl_fraction(const char *, const char *);
    *buffer = ph_dl_fraction(item.id, video);
  }
  return download;
}

void sb_player_phone_tick(float dt) {
  if (!player_shown()) return;
  extern int player_failed(void), player_waiting_picture(void);
  static char mode[16];
  const char *wanted = phone_fit_only() ? "fit" : player_aspect();
  if (strcmp(mode, wanted)) {
    snprintf(mode, sizeof mode, "%s", wanted);
    extern void video_size_mode(const char *);
    video_size_mode(mode);
  }
  if (panel >= 1 && panel <= 4 && !player_tray_kind()) a_back(0, 0);
  if (player_failed() && !locked) ui_show(1);
  else if (ui_on() && !player_paused() && !panel && !dlOpen && !native_scrubbing && app_now() > hideAt) ui_show(0);
  const double time = player_time();
  if (heldT >= 0 && (fabs(time - heldT) < 1.5 || app_now() > heldUntil)) heldT = -1;
  if (seekHeld && !native_scrubbing && heldT < 0 && app_now() - seekAt >= 0.4 &&
      (!player_waiting_picture() || app_now() - seekAt >= 5)) {
    seekHeld = 0;
    video_play();
  }
  tween_tick(&uiA, dt);
  tween_tick(&panA, dt);
  tween_tick(&posA, dt);
  lvl_apply(0);
  extern float pplat_volume_key(void);
  float volume = pplat_volume_key();
  if (volume >= 0 && !lvlDirty && app_now() - lvlAt > 0.25) {
    if (volume < 1 && vBoost > 1) { vBoost = 1; video_set_volume(kbMuted ? 0 : 100, 0); }
    native_level_kind = 3;
    native_level = vBoost > 1 ? vBoost : volume;
    native_level_until = app_now() + 1.2;
  }
  extern const char *player_title_id(void);
  const char *id = player_title_id();
  if (strcmp(id, PGN.id)) {
    snprintf(PGN.id, sizeof PGN.id, "%s", id);
    PGN.at = 0;
    PGN.g.n = 0;
    PGN.sess++;
  }
  if (ui_on() && strcmp(id, ageFor)) {
    extern const char *player_title_type(void);
    snprintf(ageFor, sizeof ageFor, "%s", id);
    ageLbl[0] = 0;
    ageSess++;
    if (*id && !player_is_trailer()) rating_get(player_title_type(), id, on_age, (void *)(uintptr_t)ageSess);
  }
  static unsigned asked;
  if (asked != PGN.sess && player_live() && !player_is_trailer() && !strncmp(id, "tt", 2)) {
    asked = PGN.sess;
    parental_get(id, on_pgn, (void *)(uintptr_t)PGN.sess);
  }
  if (kbLvlAt > 0 && app_now() - kbLvlAt < 1.2) {
    native_level_kind = 3;
    native_level = lvl;
    native_level_until = kbLvlAt + 1.2;
  }
}

SBPlayerState sb_player_state(void) {
  extern int player_failed(void), player_waiting_picture(void), player_has_eps(void), player_has_next(void);
  extern int player_native_can_retry(void), player_native_loading(void), player_native_play_now(void);
  extern const char *player_title_id(void), *player_name(void), *player_logo(void), *player_backdrop(void), *player_native_status(void);
  extern double player_buffered(void);
  extern int player_prompt(const char **, const char **, float *);
  SBPlayerState state = {0};
  int tray = player_tray_kind();
  state.session = native_player_session;
  state.panel = panel;
  state.sources = tray == 2 || tray == 5 ? tray : 0;
  state.controls = ui_on() && !locked;
  state.locked = locked;
  state.show_lock = locked && app_now() - lockShownAt < 2.5;
  state.playing = player_live();
  state.paused = player_paused() && !seekHeld;
  state.failed = player_failed();
  state.retry = state.failed && player_native_can_retry();
  state.loading = player_native_loading();
  state.play_now = player_native_play_now();
  state.waiting = player_waiting_picture() || seekHeld;
  state.live = live_now();
  state.channels = player_live_channel() && live_catalogs() > 0;
  state.episodes = player_has_eps();
  state.next = player_has_next();
  state.trailer = player_is_trailer();
  state.fit_only = phone_fit_only();
  state.speed = speed;
  state.seek_step = seek_step();
  state.title = player_name();
  state.logo = player_logo();
  state.backdrop = player_backdrop();
  state.status = player_native_status();
  state.aspect = player_aspect();
  state.time = heldT >= 0 ? heldT : player_time();
  state.duration = player_dur();
  state.buffered = player_buffered();
  state.cast_state = cast_icon_state();
  state.airplay = pplat_air_button();
  state.film_window = pplat_film_window_can();
  state.rating = ageLbl;
  const LiveCard *channel = live_card();
  if (channel->on && channel->it && !panel) {
    state.channel = channel->it->name;
    state.tuning = channel->tuning;
  }
  const Dl *download = native_download(&state.download_progress, &state.download_state, &state.download_buffer);
  state.download = dlMode;
  state.download_info = dlOpen && download;
  state.can_pause_download = dlMode == 2 && !dlReading && state.download_state != DL_DONE;
  if (!download) dlOpen = 0;
  state.prompt = player_prompt(&state.prompt_first, &state.prompt_second, &state.prompt_progress);
  state.preview_progress = sp_progress();
  int preview_ready = state.preview_progress >= 100 && native_scrubbing;
  if (preview_ready && ready_hidden(state.preview_progress)) state.preview_progress = -1;
  state.has_warning = PGN.at > 0 && app_now() - PGN.at < 6 && !panel;
  extern int player_credits_now(void);
  const char *id = player_title_id();
  state.credits = !panel && !locked && player_credits_now() && taste_mark(id) == TASTE_NONE;
  char display[128];
  state.external = pplat_ext_film(display, sizeof display, state.controls || state.panel);
  state.subtitle_position = player_sub_pos();
  state.subtitle_delay = player_sub_delay();
  state.level_kind = app_now() < native_level_until ? native_level_kind : 0;
  state.level = native_level;
  return state;
}

void sb_player_action(unsigned session, int action, int value, int extra) {
  if (!native_player_valid(session)) return;
  if (locked && action != SB_PLAYER_BACK && action != SB_PLAYER_CONTROLS && action != SB_PLAYER_UNLOCK) return;
  keep();
  switch (action) {
    case SB_PLAYER_BACK:
      if (locked || panel) { if (locked) lockShownAt = app_now(); else a_back(0, 0); }
      else { extern void player_close_swiped(void); player_close_swiped(); }
      break;
    case SB_PLAYER_CONTROLS:
      if (locked) lockShownAt = app_now();
      else if (panel) a_back(0, 0);
      else if (player_live()) ui_show(!ui_on());
      break;
    case SB_PLAYER_PLAY: if (can_seek()) { seekHeld = 0; a_play(0, 0); } break;
    case SB_PLAYER_JUMP: if (!live_now() && (value == -1 || value == 1)) a_jump(value, 0); break;
    case SB_PLAYER_NEXT: a_next(0, 0); break;
    case SB_PLAYER_ASPECT: if (!phone_fit_only()) a_size(0, 0); break;
    case SB_PLAYER_LOCK: a_lock(0, 0); break;
    case SB_PLAYER_UNLOCK: if (locked) { locked = 0; ui_show(1); pplat_haptic_k(HK_POP, 1); } break;
    case SB_PLAYER_PANEL:
      if ((value >= 1 && value <= 4) || value == 6 || value == 9) {
        if (panel != value) a_panel(value, 0);
      }
      break;
    case SB_PLAYER_SPEED: if (panel == 6 && value >= 0 && value < (int)(sizeof SPEEDS / sizeof *SPEEDS)) a_speed(value, 0); break;
    case SB_PLAYER_TAB: if (value >= 0 && value < player_tray_ntabs()) a_tab(value, 0); break;
    case SB_PLAYER_EPISODES: if (player_tray_kind() == 5) a_epback(0, 0); break;
    case SB_PLAYER_CAST: a_tv(0, 0); break;
    case SB_PLAYER_WINDOW: if (pplat_film_window_can()) a_win(0, 0); break;
    case SB_PLAYER_ZAP: if (player_live_channel()) a_zap(value, 0); break;
    case SB_PLAYER_PROMPT: if (value == 0 || value == 1) { player_prompt_go(value); pplat_haptic(); } break;
    case SB_PLAYER_RETRY: { extern void player_try_next(void); player_try_next(); break; }
    case SB_PLAYER_PLAY_NOW: player_key(K_OK, 1); player_key(K_OK, 0); break;
    case SB_PLAYER_DOWNLOAD:
    case SB_PLAYER_DOWNLOAD_INFO:
    case SB_PLAYER_DOWNLOAD_PAUSE:
    case SB_PLAYER_DOWNLOADS: {
      float progress;
      int state;
      const Dl *download = native_download(&progress, &state, NULL);
      if (action == SB_PLAYER_DOWNLOAD && (dlMode == 1 || dlMode == 2)) a_dl(0, 0);
      if (action == SB_PLAYER_DOWNLOAD_INFO && download) { if (dlOpen) a_dlfold(0, 0); else dlOpen = 1; }
      if (action == SB_PLAYER_DOWNLOAD_PAUSE && dlMode == 2 && !dlReading && state >= 0 && state != DL_DONE) a_dlcardpause(0, 0);
      if (action == SB_PLAYER_DOWNLOADS) a_todl(0, 0);
      break;
    }
    case SB_PLAYER_DELAY: if (value == -100 || value == -25 || value == 0 || value == 25 || value == 100) a_dlystep(value, 0); break;
    case SB_PLAYER_POSITION:
      if (!sty_off("pos") && value >= 2 && value <= 30) { player_sub_pos_set((float)value); styleAt = app_now(); player_tray_refresh_subs(); }
      break;
    case SB_PLAYER_STYLE: {
      static const char *const keys[] = {"size", "color", "bg", "bright"};
      static const int counts[] = {7, 3, 3, 4};
      if (value >= 0 && value < 4 && extra >= 0 && extra < counts[value] && !sty_off(keys[value])) a_style(value, extra);
      break;
    }
    case SB_PLAYER_MARK: {
      extern int player_credits_now(void);
      extern const char *player_title_id(void), *player_title_type(void);
      if (value >= 0 && value < 3 && player_credits_now() && taste_mark(player_title_id()) == TASTE_NONE) {
        taste_set_mark(player_title_id(), player_title_type(), MKC[value]);
        pplat_haptic_k(value ? HK_POP : HK_TICK, 0.7f);
      }
      break;
    }
    case SB_PLAYER_FONT:
      if ((value == 1 || value == 2) && extra >= 0 && extra < SUBF_N && !sty_off(value == 2 ? "fontar" : "font")) a_font(value, extra);
      break;
  }
}

void sb_player_scrub(unsigned session, int phase, double time) {
  if (!native_player_valid(session) || locked || live_now() || !isfinite(time)) return;
  if (phase == 0 && can_seek()) {
    native_scrubbing = 1;
    seekStartAt = app_now();
    hold_for_seek();
  }
  if (phase == 0 || phase == 1) {
    if (native_scrubbing && (phase == 0 || app_now() >= native_focus_at)) {
      sp_focus(time, 1);
      native_focus_at = app_now() + 0.12;
    }
  }
  else {
    const int commit = phase == 2 && native_scrubbing;
    native_scrubbing = 0;
    if (commit) seek_here(sp_snap(time));
    else if (seekHeld) { seekHeld = 0; video_play(); }
    sp_focus(-1, 0);
  }
  keep();
}

SBPlayerMark sb_player_mark(int index) {
  extern int player_marks(double *, double *, int);
  double ends[3], starts[3];
  const int count = player_marks(starts, ends, 3);
  return index >= 0 && index < count ? (SBPlayerMark){starts[index], ends[index]} : (SBPlayerMark){0};
}

float sb_player_level(int kind) { return kind == 2 ? pplat_brightness(-1) : vBoost > 1 ? vBoost : pplat_volume(-1); }

void sb_player_set_level(unsigned session, int kind, float level) {
  if (!native_player_valid(session) || locked || !isfinite(level) || (kind != 2 && kind != 3)) return;
  lvlKind = native_level_kind = kind;
  lvl = native_level = clampf(level, 0, kind == 2 ? 1 : 2);
  native_level_until = app_now() + 1.2;
  if (kind == 3 && (lvl > 1 || vBoost > 1)) {
    if (lvl > 1 && vBoost <= 1) pplat_volume(1);
    vBoost = fmaxf(1, lvl);
    int percent = kbMuted ? 0 : (int)roundf(100 * vBoost);
    if (percent != sentVol) { sentVol = percent; video_set_volume(percent, 0); }
  }
  if (lvl <= 1) { lvlDirty = 1; lvl_apply(0); }
}

void sb_player_pinch(unsigned session, int phase, float scale) {
  if (!native_player_valid(session) || locked || panel || phone_fit_only() || !player_live() || !isfinite(scale)) return;
  extern void video_pinch(float);
  extern void video_pinch_end(float, char *, size_t);
  if (phase == 1) { char aspect[16] = ""; video_pinch_end(scale, aspect, sizeof aspect); pinch_set(aspect); }
  else video_pinch(phase == 2 ? 1 : scale);
}

void sb_player_hover(unsigned session) { if (native_player_valid(session)) phone_player_pointer(0, 0); }

int sb_player_tabs(void) { return player_tray_ntabs(); }
int sb_player_selected_tab(void) { return player_tray_tab(); }
const char *sb_player_tab(int index) { return player_tray_tabname(index); }
const char *sb_player_panel_title(void) { return player_tray_title(); }
int sb_player_columns(void) { return player_tray_ncols(); }
const char *sb_player_column(int column) { return player_tray_coltitle(column); }
int sb_player_rows(int column) { return player_tray_count(column); }

SBPlayerRow sb_player_row(int column, int index) {
  extern const char *player_tray_itemkey(int, int), *player_tray_item_tag(int, int), *player_tray_item_vid(int, int);
  extern const char *player_title_id(void), *player_backdrop(void);
  extern int player_tray_item_hid(int, int), player_tray_item_unaired(int, int), player_tray_item_lang(int, int, int *, int *);
  SBPlayerRow row = {0};
  int tool = 0, highlighted = 0;
  row.kind = player_tray_item(column, index, &row.name, &row.subtitle, &row.value, &row.artwork, &row.selected, &row.pending, &tool);
  if (row.kind < 0) return row;
  row.key = player_tray_itemkey(column, index);
  row.tag = player_tray_item_tag(column, index);
  row.episode = player_tray_item_vid(column, index);
  row.disabled = sty_off(row.key);
  row.download = -1;
  player_tray_item_lang(column, index, &highlighted, &row.selected);
  if (row.kind == 2) {
    row.spoiler = player_tray_item_hid(column, index);
    row.upcoming = player_tray_item_unaired(column, index);
    if (!row.artwork[0]) row.artwork = player_backdrop();
    row.download = ph_dl_state(player_title_id(), row.episode, &row.progress);
  }
  return row;
}

void sb_player_pick(unsigned session, int column, int index, const char *key, const char *episode, const char *name) {
  if (!native_player_valid(session) || locked || !panel || !key || !episode || !name) return;
  SBPlayerRow row = sb_player_row(column, index);
  if (row.kind >= 2 && !row.disabled && !strcmp(row.key, key) && !strcmp(row.episode, episode) && !strcmp(row.name, name)) a_item(column, index);
}

int sb_player_sources(void) { return player_src_count(); }

SBPlayerSource sb_player_source(int index) {
  extern const char *player_src_file(int), *player_native_source_identity(int);
  extern int player_src_group(int);
  SBPlayerSource row = {0};
  int open;
  row.kind = player_src_row(index, &row.name, &row.description, &row.selected, &open);
  row.group = player_src_group(index);
  row.file = player_src_file(index);
  row.identity = player_native_source_identity(index);
  return row;
}

void sb_player_pick_source(unsigned session, int index, const char *identity) {
  if (!native_player_valid(session) || locked || !identity || !*identity) return;
  if (player_tray_kind() != 2 && player_tray_kind() != 5) return;
  SBPlayerSource row = sb_player_source(index);
  if (row.kind == 3 && !strcmp(row.identity, identity)) a_src(index, 0);
}

int sb_player_font_count(int kind) { return kind == 1 || kind == 2 ? SUBF_N : 0; }
const char *sb_player_font_name(int kind, int index) {
  if (index < 0 || index >= sb_player_font_count(kind)) return "";
  return index ? (kind == 2 ? SUBF_AR[index] : SUBF_LAT[index]) : T("Default");
}

void sb_player_text(int kind, int index, char *out, size_t cap) {
  if (!cap) return;
  *out = 0;
  extern void player_facts(char *, size_t);
  if (kind == 0) player_facts(out, cap);
  else if (kind == 1) snprintf(out, cap, "%s", player_p2p_line());
  else if (kind == 2) {
    const char *addon = "";
    double size = 0;
    player_src_detail(index, out, cap, &addon, &size);
  } else if (kind == 3) {
    float progress;
    int state;
    const Dl *download = native_download(&progress, &state, NULL);
    if (!download) return;
    char received[32], total[32], peers[160] = "";
    bytes_s2((double)download->got, received, sizeof received);
    bytes_s2((double)download->size, total, sizeof total);
    const char *label = state == DL_DONE ? T("Downloaded") : state == DL_PAUSED ? T("Paused") :
      state == DL_RUNNING ? T("Downloading") : state == DL_FAILED ? T("Stopped") : T("Waiting");
    extern int ph_dl_peers(const Dl *, char *, int);
    if (dlMode == 2 && state != DL_DONE) ph_dl_peers(download, peers, sizeof peers);
    if (state == DL_RUNNING && download->speed > 0 && download->size > download->got)
      snprintf(out, cap, "%s · %.0f%%\n%s / %s · %.1f MB/s · %lld min%s%s", label, progress * 100,
               received, total, download->speed / 1e6, (long long)(download->size - download->got) / download->speed / 60,
               peers[0] ? " · " : "", peers);
    else snprintf(out, cap, "%s · %.0f%%\n%s / %s%s%s", label, progress * 100, received, total, peers[0] ? " · " : "", peers);
  } else if (kind == 5) {
    size_t used = (size_t)snprintf(out, cap, "%d+", PGN.age);
    for (int i = 0; i < PGN.g.n && used + 1 < cap; i++)
      used += (size_t)snprintf(out + used, cap - used, " · %s", parental_cat_name(PGN.g.cat[i]));
  } else if (kind == 6) {
    char device[128] = "";
    int external = pplat_ext_film(device, sizeof device, ui_on() || panel);
    const char *name = device[0] ? device : T("your TV");
    if (external == 1) snprintf(out, cap, "%s", T1("Playing on {name}", "name", name));
    else if (external == 2) snprintf(out, cap, "%s",
      T1("The sound plays on {name}. To see the film there too, turn on Screen Mirroring", "name", name));
  } else if (kind == 4) {
    const char *text[8], *icons[8];
    int bold[8];
    extern int player_specs(const char **, const char **, int *, int);
    int n = player_specs(text, icons, bold, 8);
    size_t used = 0;
    for (int i = 0; i < n && used + 1 < cap; i++)
      if (strcmp(text[i], "|")) used += (size_t)snprintf(out + used, cap - used, "%s%s", used ? " · " : "", text[i]);
  }
}
