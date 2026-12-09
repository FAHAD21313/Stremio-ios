/* UIKit presents the list. Download identity, state transitions and playback remain owned by C. */
_Static_assert((int)SB_DL_QUEUED == (int)DL_QUEUED && (int)SB_DL_RUNNING == (int)DL_RUNNING &&
               (int)SB_DL_DONE == (int)DL_DONE && (int)SB_DL_FAILED == (int)DL_FAILED &&
               (int)SB_DL_PAUSED == (int)DL_PAUSED && (int)SB_DL_CHOOSING == (int)DL_CHOOSING &&
               (int)SB_DL_NOSTREAM == (int)DL_NOSTREAM && (int)SB_DL_INPACK == (int)DL_INPACK,
               "download states must match the engine");

int sb_downloads_active(void) { return SCR == SCR_DISC && (!app_overlay || sb_native_sheet_over_page()); }
int sb_downloads_running(void) { return ph_dl_active() != 0; }
int sb_downloads_cast_available(void) { return cast_connected(); }
int sb_downloads_tip(void) { return !store_bool("dlTipSeen", 0); }
void sb_downloads_tip_seen(int held) {
  if (held) store_set("dlHoldSeen", "true");
  if (sb_downloads_tip()) store_set("dlTipSeen", "true");
}
void sb_downloads_settings(void) { dl_settings_act(0, 0); }
void sb_downloads_home(void) { app_go(SCR_HOME, NULL, 1); }

void sb_downloads_snapshot(SBDownloadEmit emit, void *context) {
  if (!emit) return;
  const int n = ph_dl_count();
  const char *queue = st_word(DL_QUEUED);
  for (int i = 0; i < n; ++i) {
    const Dl *d = ph_dl_get(i);
    if (!d) continue;
    const int collection = ph_dl_group_is_coll(d);
    const char *group_poster = d->poster;
    if (collection) {
      const char *start = d->group + 5, *end = strchr(start, '\x1f');
      char key[24];
      snprintf(key, sizeof key, "%.*s", end ? (int)(end - start) : (int)strlen(start), start);
      const Coll *coll = coll_get(key);
      if (coll && coll->poster[0]) group_poster = coll->poster;
    }
    char peers[160] = "";
    if (d->state == DL_RUNNING) ph_dl_peers(d, peers, sizeof peers);
    const char *episode = strrchr(d->vid, ':');
    const char *status = ph_dl_wait_word(d);
    const SBDownloadRow row = {
      .id = d->id, .video = d->vid, .name = d->name, .episode = d->ep, .poster = d->poster,
      .group = d->group, .group_name = ph_dl_group_name(d), .group_poster = group_poster,
      .status = status ? status : d->state == DL_QUEUED ? queue : st_word(d->state), .peers = peers,
      .received = d->state == DL_DONE ? d->size : d->got, .total = d->size,
      .speed = d->state == DL_RUNNING ? d->speed : 0, .state = d->state,
      .playable = d->url[0] != '\0', .collection = collection, .episode_number = episode ? atoi(episode + 1) : 0
    };
    emit(context, &row);
  }
}

static int dl_find(const char *id, const char *video) {
  if (!id || !video) return -1;
  for (int i = 0; i < ph_dl_count(); ++i) {
    const Dl *d = ph_dl_get(i);
    if (d && !strcmp(d->id, id) && !strcmp(d->vid, video)) return i;
  }
  return -1;
}

void sb_downloads_detail(const char *id, const char *video, char *info, size_t info_capacity,
                         char *file, size_t file_capacity) {
  const Dl *d = ph_dl_get(dl_find(id, video));
  if (!d) return;
  const char *name = strrchr(d->file, '/');
  snprintf(info, info_capacity, "%s", d->info);
  snprintf(file, file_capacity, "%s", name ? name + 1 : d->file);
}

void sb_download_action(const char *id, const char *video, int action) {
  const int i = dl_find(id, video);
  const Dl *d = ph_dl_get(i);
  if (!d) return;
  if (action == SB_DL_OPEN) dl_open(i, d);
  else if (action == SB_DL_TOGGLE && d->state != DL_DONE && d->state != DL_INPACK) ph_dl_retry(i);
  else if (action == SB_DL_CAST && d->state == DL_DONE) ph_dl_cast(i);
}

int sb_download_remove(const char *id, const char *video) {
  const int i = dl_find(id, video);
  if (i < 0) return 0;
  ph_dl_remove(i);
  return 1;
}

void sb_downloads_deleted(int count) {
  if (count <= 0) return;
  char number[16];
  snprintf(number, sizeof number, "%d", count);
  toast(count == 1 ? T("Deleted") : T1("{n} deleted", "n", number), 1600, NULL);
  pplat_haptic();
}

static void dl_enter(const void *params) { (void)params; bg_clear(); }
static int dl_key(int key) {
  if (key == K_BACK) { if (!ios_downloads_back()) sb_downloads_home(); return 1; }
  if (key == K_CH_UP) { ios_downloads_scroll_top(); return 1; }
  return 0;
}
Screen phDl = { .enter = dl_enter, .key = dl_key };
