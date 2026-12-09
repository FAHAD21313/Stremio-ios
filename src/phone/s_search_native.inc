/* Native Search keeps the query, catalogs, context and playback routes in the phone model. */
extern Screen searchLayer;
extern int app_can_back(void);

static int search_layer_key(int key) {
  if (key != K_BACK) return 0;
  search_layer_close();
  return 1;
}

Screen searchLayer = { .key = search_layer_key, .tick = q_tick };

void ph_search_open(void) {
  if (app_overlay && app_overlay != &searchLayer) return;
  search_menu_return = 0;
  if (!sOpen || app_overlay != &searchLayer) search_revision++;
  app_overlay = &searchLayer;
  sOpen = 1;
  search_focus++;
}
int ph_search_on(void) { return sOpen && app_overlay == &searchLayer; }
int ph_search_shown(void) { return ph_search_on(); }
void ph_search_close(void) { search_menu_return = 0; search_layer_close(); }
int sb_search_active(void) {
  return ph_search_on() || sb_card_menu_over_search() ||
         (sb_native_sheet_over_page() && (SCR == SCR_SEARCH || (search_menu_return && SCR == search_menu_origin))) ||
         (SCR == SCR_SEARCH && (!app_overlay || sb_card_menu_active()));
}
void sb_search_resume_after_action(void) {
  search_menu_return = 1;
  search_menu_origin = SCR;
}
void sb_search_reconcile(void) {
  if (!search_menu_return) return;
  if (SCR != search_menu_origin || player_open() || player_shown()) search_menu_return = 0;
  else if (!app_overlay) {
    search_menu_return = 0;
    if (SCR != SCR_SEARCH) { sOpen = 1; app_overlay = &searchLayer; }
    search_revision++;
  }
}

SBSearchState sb_search_state(void) {
  int link = qLink[0] != 0 && !qLinkHint;
  return (SBSearchState){link ? qLink : Q.q, search_revision, search_focus, link, qLinkHint,
    !link && Q.q[0] && (!Q.asked || Q.got < Q.nd), Q.nsug, rec_n()};
}

static void search_copy_text(char *out, size_t capacity, const char *text) {
  size_t length = strnlen(text, capacity - 1);
  while (length > 0 && ((unsigned char)text[length] & 0xc0) == 0x80) length--;
  memcpy(out, text, length);
  out[length] = 0;
}
static void search_expression(const char *text, int link_hint) {
  char query[sizeof Q.q];
  char address[sizeof qLink] = "";
  search_copy_text(query, sizeof query, text);
  if (!link_hint && is_link(text)) search_copy_text(address, sizeof address, text);
  if (!strcmp(query, Q.q) && !strcmp(address, qLink) && link_hint == qLinkHint) return;

  q_reset_catalogs();
  ++sugGen; /* late suggestions for the prior edit cannot replace the current list */
  Q.nsug = 0;
  Q.typedAt = app_now();
  Q.asked = Q.sugAsked = 0;
  snprintf(Q.q, sizeof Q.q, "%s", query);
  link_take(address);
  qLinkHint = link_hint;
}
void sb_search_change(const char *text) {
  if (!sb_search_active() || !text) return;
  app_touch();
  search_expression(text, 0);
}
void sb_search_paste(const char *text) {
  if (!sb_search_active()) return;
  app_touch();
  pplat_haptic_k(HK_TICK, 1);
  if (text && is_link(text)) search_expression(text, 0);
  else { search_expression("", 1); search_focus++; }
}
void sb_search_back(void) {
  if (ph_search_on()) search_layer_close();
  else if (SCR == SCR_SEARCH && app_can_back()) app_back();
  else if (SCR == SCR_SEARCH) app_go(SCR_HOME, NULL, 1);
}
void sb_search_submit(void) {
  if (!sb_search_active()) return;
  app_touch();
  if (qLink[0] && !qLinkHint) { play_link(); return; }
  if (!Q.q[0]) return;
  q_recent_add(Q.q);
  Q.asked = 1;
  q_ask();
}

const char *sb_search_recent(int index) {
  return index >= 0 && index < rec_n() ? rec_get(index) : "";
}
const char *sb_search_suggestion(int index) {
  return index >= 0 && index < Q.nsug ? Q.sug[index] : "";
}
void sb_search_pick_text(const char *text, int recent) {
  if (!sb_search_active() || !text || !*text) return;
  int n = recent ? rec_n() : Q.nsug;
  for (int i = 0; i < n; i++) {
    const char *candidate = recent ? rec_get(i) : Q.sug[i];
    if (strcmp(text, candidate)) continue;
    search_expression(text, 0);
    sb_search_submit();
    return;
  }
}
void sb_search_clear_recent(void) {
  if (!sb_search_active()) return;
  store_set_node("searchRecent", cJSON_CreateArray());
  search_revision++;
  pplat_haptic_k(HK_PICK, 0.6f);
}
void sb_search_remove_recent(const char *text) {
  if (!sb_search_active() || !text || !*text) return;
  cJSON *recent = cJSON_CreateArray();
  for (int i = 0, n = rec_n(); i < n; i++) if (strcmp(text, rec_get(i))) cJSON_AddItemToArray(recent, cJSON_CreateString(rec_get(i)));
  store_set_node("searchRecent", recent);
  search_revision++;
  pplat_haptic_k(HK_PICK, 0.5f);
}
void sb_search_link_label(char *title, size_t capacity, char *host, size_t host_capacity) {
  link_label(title, capacity, host, host_capacity);
}
int sb_search_sections(SBSearchSection *out, size_t capacity) {
  int used[MAXQ] = {0}, n = 0;
  /* Keep each addon's results and group catalogs of the same type together. */
  for (int i = 0; i < Q.nd; i++) if (!used[i]) {
    for (int j = i; j < Q.nd; j++) if (!strcmp(Q.defs[i].type, Q.defs[j].type)) {
      used[j] = 1;
      if (Q.res[j].n && (size_t)n < capacity)
        out[n++] = (SBSearchSection){search_catalog_revision[j], j, Q.res[j].n};
    }
  }
  return n;
}
void sb_search_section_title(int slot, char *title, size_t capacity) {
  if (slot < 0 || slot >= Q.nd) { if (capacity) title[0] = 0; return; }
  const char *type = Q.defs[slot].type;
  const unsigned char *p = (const unsigned char *)Q.defs[slot].title;
  for (; *p; p++) if (!strchr(" .-\xc2\xb7", *p)) break;
  if (*p) snprintf(title, capacity, "%s", Q.defs[slot].title);
  else {
    const char *name = !strcmp(type, "collection") ? T("Collections") : !strcmp(type, "movie") ? T("Movies") :
      !strcmp(type, "series") ? T("Series") : !strcmp(type, "tv") || !strcmp(type, "channel") ? T("Channels") : type;
    snprintf(title, capacity, "%s", name);
    if (capacity && title[0] >= 'a' && title[0] <= 'z') title[0] -= 32;
  }
}
static const Item *search_item(int slot, unsigned revision, int row) {
  if (slot < 0 || slot >= Q.nd || search_catalog_revision[slot] != revision || row < 0 || row >= Q.res[slot].n) return NULL;
  return &Q.res[slot].items[row];
}
int sb_search_card(int slot, unsigned revision, int row, SBLibraryCard *card,
                   char *poster, char *backdrop, size_t capacity) {
  const Item *item = search_item(slot, revision, row);
  if (!item) return 0;
  int ph_dl_done_any(const char *);
  *card = (SBLibraryCard){item->name, item->progress, lib_item_watched(item), ph_dl_done_any(item->id), !strcmp(item->type, "collection")};
  sb_poster_of(item, poster, capacity);
  sb_bg_small(item, backdrop, capacity);
  return 1;
}
void sb_search_open(int slot, unsigned revision, int row, int menu, float x, float y, float width, float height) {
  if (!sb_search_active()) return;
  const Item *item = search_item(slot, revision, row);
  if (!item) return;
  app_touch();
  Item copy = *item;
  if (!menu) {
    q_recent_add(Q.q);
    search_layer_close();
    app_open_item(&copy);
  } else if (strcmp(copy.type, "collection") && app_card_menu_hook) {
    extern void ph_held_at(float x, float y, float w, float h);
    ph_held_at(x * SB_W, y * SB_H, width * SB_W, height * SB_H);
    app_card_menu_hook(&copy);
  }
}
