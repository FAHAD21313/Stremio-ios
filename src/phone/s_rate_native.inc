static struct {
  int open, undo_count;
  char profile[80];
  char requested[RATE_MAX][SB_ID];
  struct { int index, previous; } undo[RATE_MAX];
} native_rating;

static int rating_active(void) {
  return native_rating.open && sb_home_active() && !strcmp(native_rating.profile, profiles_active());
}

int sb_rate_start(void) {
  if (!sb_home_active()) return 0;
  app_touch();
  rq_build();
  if (!rqN) {
    toast(T("Nothing to rate yet"), 2000, NULL);
    return 0;
  }
  memset(&native_rating, 0, sizeof native_rating);
  snprintf(native_rating.profile, sizeof native_rating.profile, "%s", profiles_active());
  native_rating.open = 1;
  return 1;
}

void sb_rate_close(void) { native_rating.open = 0; }

SBRateState sb_rate_state(void) {
  if (!rating_active()) return (SBRateState){0};
  return (SBRateState){ .index = rqAt, .count = rqN, .can_undo = native_rating.undo_count > 0 };
}

int sb_rate_card(SBHomeSpotlight *card, char *backdrop, char *poster, char *logo, size_t capacity) {
  if (!rating_active() || rqAt >= rqN || !card || !capacity) return 0;
  const Item *item = &rq[rqAt];
  const cJSON *meta = sb_meta_cached(item->type, item->id);
  if (!meta && !native_rating.requested[rqAt][0]) {
    snprintf(native_rating.requested[rqAt], SB_ID, "%s", item->id);
    sb_meta(item->type, item->id, rq_meta_in, NULL);
  }
  Item full = *item;
  if (meta) sb_fill_item(&full, meta, item->type);
  card->title = full.name[0] ? (meta ? js_str(meta, "name", item->name) : item->name) : item->id;
  snprintf(card->description, sizeof card->description, "%s", js_str(meta, "description", item->description));
  const char *rating = js_str(meta, "imdbRating", "");
  const char *year = js_str(meta, "releaseInfo", js_str(meta, "year", ""));
  snprintf(card->category, sizeof card->category, "%s%s%s%.4s", *rating ? "★ " : "", rating,
           *rating && *year ? " · " : "", year);
  const cJSON *genres = js_arr(meta, "genres");
  if (!genres) genres = js_arr(meta, "genre");
  const cJSON *genre;
  int count = 0;
  cJSON_ArrayForEach(genre, genres) {
    if (!cJSON_IsString(genre) || count++ >= 2) continue;
    const size_t n = strlen(card->category);
    snprintf(card->category + n, sizeof card->category - n, "%s%s", n ? " · " : "", genre->valuestring);
  }
  const char *value = rq_art(&full, backdrop, capacity);
  if (value != backdrop) snprintf(backdrop, capacity, "%s", value);
  value = rq_poster(&full, poster, capacity);
  if (value != poster) snprintf(poster, capacity, "%s", value);
  value = sb_logo_of(&full, logo, capacity);
  if (value != logo) snprintf(logo, capacity, "%s", value ? value : "");
  return 1;
}

void sb_rate_pick(int action) {
  if (!rating_active()) return;
  app_touch();
  if (action == SB_RATE_UNDO) {
    if (!native_rating.undo_count) return;
    const int previous = --native_rating.undo_count;
    rqAt = native_rating.undo[previous].index;
    taste_set_mark(rq[rqAt].id, rq[rqAt].type, native_rating.undo[previous].previous);
    pplat_haptic_k(HK_TICK, 0.5f);
    app_refresh_boards();
    return;
  }
  if (rqAt >= rqN || native_rating.undo_count >= RATE_MAX) return;
  int mark;
  switch (action) {
    case SB_RATE_NO: mark = TASTE_NO; break;
    case SB_RATE_LIKE: mark = TASTE_LIKE; break;
    case SB_RATE_LOVE: mark = TASTE_LOVE; break;
    case SB_RATE_SKIP: mark = TASTE_NONE; break;
    default: return;
  }
  Item *item = &rq[rqAt];
  const int index = native_rating.undo_count++;
  native_rating.undo[index].index = rqAt++;
  native_rating.undo[index].previous = taste_mark(item->id);
  if (mark) {
    taste_set_mark(item->id, item->type, mark);
    pplat_haptic_k(mark == TASTE_NO ? HK_TICK : HK_POP, 0.7f);
    app_refresh_boards();
  } else {
    pplat_haptic_k(HK_TICK, 0.4f);
  }
}

void sb_rate_open_title(void) {
  if (!rating_active() || rqAt >= rqN) return;
  DetailParams params = { .it = rq[rqAt] };
  sb_rate_close();
  app_go(SCR_DETAIL, &params, 0);
}
