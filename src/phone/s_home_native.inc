/* Home exposes ordered, revision-checked shelves. Only visible cards request strings and artwork. */
int ph_foryou_native(int filter, const Item **items, unsigned *revision, int *rate, int *pending);
int ph_foryou_native_moods(int *choices, size_t capacity, int *selected);
void ph_foryou_native_shown(unsigned revision, int index);
void ph_foryou_opened(int index);
void ph_settings_arrange_from_home(const char *title);
int ph_live_native_band(const Item **items, unsigned *revision);
int ph_dl_done_any(const char *id);
int sb_card_menu_active(void);

static struct {
  int *indices, count, filter;
  unsigned source_revision, revision;
} native_cw;

static int home_kind_matches(const char *type, int filter) {
  return !filter || !strcmp(type, filter == SB_HOME_SERIES ? "series" : "movie");
}

static void home_cw_sync(Board *board) {
  if (library_rows_revision == native_cw.source_revision && board->filter == native_cw.filter) return;
  native_cw.source_revision = library_rows_revision;
  native_cw.revision = ++home_revision;
  native_cw.filter = board->filter;
  native_cw.count = 0;
  if (!board->filter || !board->cw.n) return;
  int *indices = realloc(native_cw.indices, (size_t)board->cw.n * sizeof *indices);
  if (!indices) return;
  native_cw.indices = indices;
  for (int i = 0; i < board->cw.n; ++i)
    if (home_kind_matches(board->cw.items[i].type, board->filter)) indices[native_cw.count++] = i;
}

static SBHomeSection home_section(int slot, const Item **items) {
  Board *board = me();
  *items = NULL;
  SBHomeSection result = { .slot = slot };
  switch (slot) {
    case SB_HOME_SPOTLIGHT:
      *items = F.it;
      result.count = F.n;
      result.revision = spotlight_revision;
      break;
    case SB_HOME_CONTINUE:
      home_cw_sync(board);
      result.title = T("Continue Watching");
      result.revision = native_cw.revision;
      result.count = board->filter ? native_cw.count : board->cw.n;
      *items = board->cw.items;
      break;
    case SB_HOME_UPCOMING:
      result.title = T("Upcoming episodes");
      result.revision = library_rows_revision;
      if (board->filter != SB_HOME_MOVIES) { result.count = board->up.n; *items = board->up.items; }
      break;
    case SB_HOME_LIVE:
      result.title = T("Live TV");
      if (!board->filter) result.count = ph_live_native_band(items, &result.revision);
      break;
    case SB_HOME_FOR_YOU:
      result.title = T("For you");
      if (SB_TASTE_ROW) result.count = ph_foryou_native(board->filter, items, &result.revision, &result.rate, &result.pending);
      break;
    default:
      if (slot >= 0 && slot < board->n) {
        HRow *row = &board->rows[slot];
        result.title = T(row->def.title);
        result.revision = row->revision;
        if (home_kind_matches(row->def.type, board->filter)) {
          result.count = row->list.n;
          result.pending = !row->got;
          *items = row->list.items;
        }
      }
  }
  return result;
}

int sb_home_active(void) { return SCR == SCR_HOME && (!app_overlay || sb_card_menu_active() || sb_native_sheet_over_page()); }

SBHomeState sb_home_state(void) {
  Board *board = me();
  if (board->ordKey != lay_key()) home_order(board);
  int ready = 0, pending = 0;
  for (int i = 0; i < board->n; ++i) {
    ready += board->rows[i].got;
    if (!board->rows[i].got && home_kind_matches(board->rows[i].def.type, board->filter)) ++pending;
  }
  if (!F.n && (ready >= 2 || (board->n && ready == board->n))) feat_from_rows(board);
  return (SBHomeState){.filter = board->filter, .pending = pending, .selected_spotlight = F.idx};
}

int sb_home_sections(SBHomeSection *sections, size_t capacity) {
  if (!sections || !capacity) return 0;
  const Board *board = me();
  const Item *items;
  size_t used = 0;
  SBHomeSection spotlight = home_section(SB_HOME_SPOTLIGHT, &items);
  if (spotlight.count) sections[used++] = spotlight;
  for (int i = 0; i < board->nord && used < capacity; ++i) {
    SBHomeSection section = home_section(board->ord[i], &items);
    if (section.count || section.rate || (section.slot == SB_HOME_FOR_YOU && section.pending))
      sections[used++] = section;
  }
  return (int)used;
}

void sb_home_filter(int filter) {
  Board *board = me();
  if (filter < SB_HOME_ALL || filter > SB_HOME_MOVIES || board->filter == filter) return;
  app_touch();
  board->filter = filter;
  F.n = F.idx = 0;
  spotlight_revision = ++home_revision;
}
int sb_home_category_count(void) { return me()->n < 14 ? me()->n : 14; }
const char *sb_home_category_title(int slot) {
  return slot >= 0 && slot < sb_home_category_count() ? T(me()->rows[slot].def.title) : "";
}
void sb_home_arrange(int slot) {
  const Item *items;
  SBHomeSection section = home_section(slot, &items);
  if (section.title && sb_home_active()) ph_settings_arrange_from_home(section.title);
}
int sb_home_moods(int *choices, size_t capacity, int *selected) {
  return ph_foryou_native_moods(choices, capacity, selected);
}
const char *sb_home_mood_title(int mood) { return taste_moment_name(mood); }
const char *sb_home_mood_icon(int mood) { return taste_moment_icon(mood); }
void sb_home_pick_mood(int mood) {
  if (!sb_home_active()) return;
  app_touch();
  taste_pick_moment(mood);
}
static const Item *home_item(int slot, unsigned revision, int index) {
  const Item *items;
  SBHomeSection section = home_section(slot, &items);
  if (!items || revision != section.revision || index < 0 || index >= section.count) return NULL;
  if (slot == SB_HOME_CONTINUE && me()->filter) index = native_cw.indices[index];
  return &items[index];
}

int sb_home_card(int slot, unsigned revision, int index, SBHomeCard *card,
                 char *poster, char *backdrop, size_t capacity) {
  const Item *it = home_item(slot, revision, index);
  if (!it) return 0;
  const int live = slot == SB_HOME_LIVE;
  *card = (SBHomeCard){
    .card = { it->name, it->progress, !live && lib_item_watched(it), !live && ph_dl_done_any(it->id),
              !strcmp(it->type, "collection") },
    .live = live ? live_reach(it->id) : 0,
    .all_channels = live && !strcmp(it->id, LIVE_ALL_ID),
    .favorite = live && live_pinned(it->id)
  };
  if (live) {
    snprintf(poster, capacity, "%s", it->logo[0] ? it->logo : it->poster[0] ? it->poster : it->background);
    backdrop[0] = 0;
  } else {
    sb_poster_of(it, poster, capacity);
    sb_bg_small(it, backdrop, capacity);
  }
  return 1;
}

int sb_home_spotlight(unsigned revision, int index, SBHomeSpotlight *card,
                      char *backdrop, char *logo, size_t capacity) {
  const Item *it = home_item(SB_HOME_SPOTLIGHT, revision, index);
  if (!it) return 0;
  const cJSON *metadata = sb_meta_cached(it->type, it->id);
  Item full = *it;
  if (metadata) sb_fill_item(&full, metadata, it->type);
  const char *bg = sb_bg_mid(&full, backdrop, capacity), *mark = sb_logo_of(&full, logo, capacity);
  if (bg != backdrop) snprintf(backdrop, capacity, "%s", bg ? bg : "");
  if (mark != logo) snprintf(logo, capacity, "%s", mark ? mark : "");
  card->title = it->name;
  snprintf(card->description, sizeof card->description, "%s", js_str(metadata, "description", it->description));
  snprintf(card->category, sizeof card->category, "%s · %s", T("Trending now"), T(!strcmp(it->type, "series") ? "Series" : "Film"));
  const cJSON *genre;
  int count = 0;
  cJSON_ArrayForEach(genre, js_arr(metadata, "genres")) {
    if (!cJSON_IsString(genre) || count++ >= 2) continue;
    const size_t size = strlen(card->category);
    snprintf(card->category + size, sizeof card->category - size, " · %s", genre->valuestring);
  }
  return 1;
}

void sb_home_spotlight_select(unsigned revision, int index) {
  const Item *it = home_item(SB_HOME_SPOTLIGHT, revision, index);
  if (!it || !sb_home_active()) return;
  F.idx = index;
  accent_scope(it->id, it->poster, it->logo);
}
void sb_home_open(int slot, unsigned revision, int index, int menu, float x, float y, float width, float height) {
  if (!sb_home_active()) return;
  const Item *it = home_item(slot, revision, index);
  if (!it) return;
  app_touch();
  Item copy = *it;
  if (!menu) {
    if (slot == SB_HOME_FOR_YOU) ph_foryou_opened(index);
    app_open_item(&copy);
  } else if (strcmp(copy.type, "collection") && strcmp(copy.id, LIVE_ALL_ID) && app_card_menu_hook) {
    ph_held_at(x * SB_W, y * SB_H, width * SB_W, height * SB_H);
    app_card_menu_hook(&copy);
  }
}
void sb_home_more(int slot, unsigned revision, int index, int visible_count) {
  Board *board = me();
  if (slot < 0 || slot >= board->n || visible_count <= 0 || !sb_home_active()) return;
  HRow *row = &board->rows[slot];
  if (row->revision == revision && row->list.n > visible_count && row->list.n - index <= 1 + visible_count * 2)
    home_request_more(board, slot);
}
void sb_home_recommendation_shown(unsigned revision, int index) { ph_foryou_native_shown(revision, index); }
void sb_home_live_visible(unsigned revision, const int *indices, size_t count) {
  const Item *items;
  SBHomeSection live = home_section(SB_HOME_LIVE, &items);
  const char *ids[20], *types[20];
  int active = 0;
  if (items && revision == live.revision) for (size_t i = 0; i < count && active < 20; ++i) {
    int idx = indices[i];
    if (idx < 0 || idx >= live.count || !strcmp(items[idx].id, LIVE_ALL_ID)) continue;
    ids[active] = items[idx].id;
    types[active++] = items[idx].type;
  }
  live_probe_visible(ids, types, active);
}
