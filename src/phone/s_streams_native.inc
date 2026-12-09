static int streams_valid(unsigned session) {
  return sb_native_sheet_kind() == SB_SHEET_STREAMS && session == S.session;
}

static void streams_addon_counts(int counts[12]) {
  for (int row = 0; row < S.n; ++row) {
    for (int addon = 0; addon < S.na; ++addon) {
      if (!strcmp(S.s[row].addon, S.addons[addon])) {
        ++counts[addon];
        break;
      }
    }
  }
  if (S.only < 0 || S.only >= S.na) {
    S.only = S.na ? 0 : -1;
    if (S.best >= 0 && S.best < S.n) {
      for (int addon = 0; addon < S.na; ++addon)
        if (!strcmp(S.s[S.best].addon, S.addons[addon])) { S.only = addon; break; }
    }
  }
  if (!stPicked && S.only >= 0 && !counts[S.only]) {
    for (int addon = 0; addon < S.na; ++addon)
      if (counts[addon]) { S.only = addon; break; }
  }
}

SBStreamsState sb_streams_native_state(char *logo, size_t capacity) {
  if (!streams_valid(S.session)) return (SBStreamsState){0};
  const char *image = sb_logo_of(&S.it, logo, capacity);
  if (image != logo) snprintf(logo, capacity, "%s", image ? image : "");
  int watched = -1;
  if (!dlMode && strchr(S.vid, ':')) {
    Item episode = ep_item_of();
    watched = lib_is_marked_watched(&episode);
  }
  int counts[12] = {0};
  streams_addon_counts(counts);
  return (SBStreamsState){
    .title = S.it.name, .episode = S.ep, .session = S.session,
    .revision = S.revision, .count = S.n, .selected = S.only, .pending = S.pending,
    .done = S.done, .download = dlMode, .watched = watched, .cast = cast_icon_state(),
    .external_player = ph_ext_player_on()
  };
}

int sb_streams_native_addons(SBStreamAddon *addons, size_t capacity) {
  int counts[12] = {0};
  streams_addon_counts(counts);
  int count = S.na < (int)capacity ? S.na : (int)capacity;
  for (int i = 0; i < count; ++i)
    addons[i] = (SBStreamAddon){ .name = S.addons[i], .count = counts[i], .selected = S.only == i };
  return count;
}

int sb_streams_native_rows(int *rows, size_t capacity) {
  if (!streams_valid(S.session) || S.only < 0 || S.only >= S.na) return 0;
  int count = 0;
  const char *addon = S.addons[S.only];
  for (int index = 0; index < S.n && count < (int)capacity; ++index)
    if (!strcmp(S.s[index].addon, addon)) rows[count++] = index;
  return count;
}

int sb_streams_native_row(unsigned session, int index, SBStreamRow *row) {
  if (!streams_valid(session) || !row || index < 0 || index >= S.n) return 0;
  StInfo info;
  st_info(&S.s[index], &info);
  memcpy(row->name, info.name, sizeof row->name);
  memcpy(row->title, info.title, sizeof row->title);
  memcpy(row->stats, info.stats, sizeof row->stats);
  row->row = index;
  row->p2p = S.s[index].p2p;
  row->best = index == S.best;
  return 1;
}

void sb_streams_native_select(unsigned session, int index) {
  if (!streams_valid(session) || index < 0 || index >= S.na) return;
  app_touch();
  stPicked = 1;
  S.only = index;
}

void sb_streams_native_action(unsigned session, int index, int action) {
  if (!streams_valid(session) || index < 0 || index >= S.n) return;
  app_touch();
  switch (action) {
    case SB_STREAM_PLAY: stream_play(index); break;
    case SB_STREAM_EXTERNAL: ext_open(index); break;
    case SB_STREAM_DOWNLOAD: stream_download(index); break;
  }
}

int sb_streams_native_link(unsigned session, int index, char *link, size_t capacity) {
  if (!streams_valid(session) || index < 0 || index >= S.n || !link || !capacity || !S.s[index].url[0]) return 0;
  app_touch();
  stream_link(&S.s[index], link, capacity);
  return 1;
}

void sb_streams_native_copied(void) { stream_link_copied(); }

void sb_streams_native_watched(unsigned session) {
  if (streams_valid(session) && !dlMode && strchr(S.vid, ':')) {
    app_touch();
    ep_seen_act(0, 0);
  }
}

void sb_streams_native_cast(unsigned session) {
  if (streams_valid(session)) {
    app_touch();
    cast_open();
  }
}
