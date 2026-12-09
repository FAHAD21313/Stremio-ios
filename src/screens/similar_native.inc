int sb_collections_active(void) {
  return SCR == SCR_SIM && (!app_overlay || sb_card_menu_active() || sb_native_sheet_over_page());
}

static int collection_play_target(float *progress) {
  int unwatched = -1;
  *progress = 0;
  for (int i = 0; i < G.items.n; ++i) {
    const Item *item = &G.items.items[i];
    CwInfo info = {0};
    if (lib_cw_info(item, &info) && info.pct > 0.01f && info.pct < 0.97f) {
      *progress = info.pct;
      return i;
    }
    if (unwatched < 0 && !lib_item_watched(item)) unwatched = i;
  }
  return unwatched >= 0 ? unwatched : 0;
}

SBCollectionsState sb_collections_state(char *artwork, size_t capacity) {
  const Coll *collection = G.coll ? coll_get(G.ckey) : NULL;
  const char *image = collection ? collection->backdrop : G.person ? G.p.it.poster : "";
  snprintf(artwork, capacity, "%s", image);
  SBCollectionsState state = {
    .title = G.title, .subtitle = G.sub, .overview = collection ? collection->overview : "",
    .session = G.gen, .revision = collections_revision, .count = G.items.n, .collection = G.coll, .person = G.person,
    .pending = G.loading, .pending_open = G.pendTmdb != 0, .all_library = 1, .all_watched = 1, .all_downloaded = 1
  };
  if (!G.coll || !G.items.n) return state;
  int any_film = 0;
  for (int i = 0; i < G.items.n; ++i) {
    const Item *item = &G.items.items[i];
    Item resolved;
    int watched = seen_item(i, &resolved) && lib_item_watched(&resolved);
    state.watched += watched;
    if (!watched) state.all_watched = 0;
    if (!strncmp(item->id, "tmdb:", 5)) continue;
    if (!lib_has(item->id)) state.all_library = 0;
    if (c_film(item)) {
      any_film = 1;
      int download = ph_dl_state(item->id, item->id, NULL);
      if (download < 0 || download == DL_FAILED || download == DL_NOSTREAM) state.all_downloaded = 0;
    }
  }
  if (!any_film) state.all_downloaded = 0;
  static char label[160];
  char number[12];
  const int index = collection_play_target(&state.play_progress);
  snprintf(number, sizeof number, "%d", index + 1);
  if (state.play_progress) snprintf(label, sizeof label, "%s · %s", T("Resume"), T1("Part {n}", "n", number));
  else if (state.watched && state.watched < G.items.n) snprintf(label, sizeof label, "%s", T1("Continue \xc2\xb7 Part {n}", "n", number));
  else if (index) snprintf(label, sizeof label, "%s", T1("Play \xc2\xb7 Part {n}", "n", number));
  else snprintf(label, sizeof label, "%s", T("Start"));
  state.play_title = label;
  return state;
}

int sb_collections_card(unsigned revision, int index, SBCollectionsCard *card,
                        char *poster, char *backdrop, size_t capacity) {
  if (revision != collections_revision || index < 0 || index >= G.items.n || !card || !capacity) return 0;
  const Item *item = &G.items.items[index];
  Item resolved;
  CwInfo progress = {0};
  lib_cw_info(item, &progress);
  const int watched = G.coll ? seen_item(index, &resolved) && lib_item_watched(&resolved) : lib_item_watched(item);
  *card = (SBCollectionsCard){
    .card = { .title = item->name, .progress = progress.pct, .watched = watched, .collection = !strcmp(item->type, "collection") },
    .year = item->metaLine, .from = G.coll && !strcmp(G.from, item->id),
    .source_label = T(!strcmp(item->type, "series") ? "This show" : "This film"),
    .can_download = G.coll && strncmp(item->id, "tmdb:", 5) != 0,
    .download_state = -1, .minutes_left = progress.leftMin
  };
  if (card->can_download) {
    card->download_state = ph_dl_state(item->id, item->id, &card->download_progress);
    card->card.downloaded = card->download_state == DL_DONE || card->download_state == DL_INPACK;
  }
  sb_poster_of(item, poster, capacity);
  sb_bg_small(item, backdrop, capacity);
  return 1;
}

void sb_collections_action(unsigned revision, int index, int action, float x, float y, float width, float height) {
  if (!sb_collections_active() || revision != collections_revision || !G.items.n) return;
  app_touch();
  float progress;
  if (G.coll) {
    switch (action) {
      case SB_COLLECTION_PLAY: c_play(collection_play_target(&progress), 0); return;
      case SB_COLLECTION_LIBRARY: c_all_lib(0, 0); return;
      case SB_COLLECTION_WATCHED: c_all_seen(0, 0); return;
      case SB_COLLECTION_DOWNLOAD: c_dl_all(0, 0); return;
      case SB_COLLECTION_ROW_WATCHED: c_seen(index, 0); return;
      case SB_COLLECTION_ROW_DOWNLOAD: c_dl(index, 0); return;
    }
  }
  if (index < 0 || index >= G.items.n) return;
  Item item = G.items.items[index];
  if (action == SB_COLLECTION_OPEN) open_it(&item);
  else if (action == SB_COLLECTION_MENU && app_card_menu_hook && strncmp(item.id, "tmdb:", 5)) {
    ph_held_at(x * SB_W, y * SB_H, width * SB_W, height * SB_H);
    app_card_menu_hook(&item);
  }
}

static void native_collections_enter(const void *params) { if (params) enter(params); }
static int native_collections_key(int key) {
  if (key == K_CH_UP) { ios_collections_scroll_top(); return 1; }
  return 0;
}
Screen simScreen = { .enter = native_collections_enter, .key = native_collections_key, .tick = tick, .open = open_it };
