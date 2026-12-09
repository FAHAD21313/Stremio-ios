int sb_live_grid_active(void) {
  return SCR == SCR_LIVE && PG.entered && (!app_overlay || sb_card_menu_active() || sb_native_sheet_over_page());
}

static int live_grid_mode(int in_player) {
  return in_player ? player_open() && panelOn : sb_live_grid_active();
}

static int live_current_tab(int in_player) { return in_player ? PN.cur : PG.cur; }

SBChannelGrid sb_live_grid(int in_player) {
  if (!live_grid_mode(in_player)) return (SBChannelGrid){ .selected = -1 };
  tabs_fresh(in_player ? &PN.cur : &PG.cur);
  const int selected_tab = live_current_tab(in_player);
  const int count = selected_tab >= 0 && selected_tab < ntab ? tab[selected_tab].n : 0;
  if (!in_player && !PG.sel[0] && count) pg_select(tab[selected_tab].p[0]);
  return (SBChannelGrid){ .revision = live_grid_revision, .tab = selected_tab, .tabs = ntab, .count = count,
    .selected = tab_find(selected_tab, in_player ? playing : PG.sel), .preview = !in_player && lpk_shown(PG.sel) };
}

SBChannelTab sb_live_tab(unsigned revision, int index) {
  if (revision != live_grid_revision || index < 0 || index >= ntab) return (SBChannelTab){0};
  return (SBChannelTab){ tab[index].name, tab[index].n };
}

static const LiveCh *live_grid_channel(unsigned revision, int in_player, int index) {
  if (revision != live_grid_revision || !live_grid_mode(in_player)) return NULL;
  const int selected_tab = live_current_tab(in_player);
  if (!in_player && index == -1) return pg_sel();
  if (selected_tab < 0 || selected_tab >= ntab || index < 0 || index >= tab[selected_tab].n) return NULL;
  return tab[selected_tab].p[index];
}

SBChannelTile sb_live_channel(unsigned revision, int in_player, int index) {
  const LiveCh *channel = live_grid_channel(revision, in_player, index);
  if (!channel) return (SBChannelTile){0};
  const LiveCard *card = live_card();
  static char catalog[96];
  const char *source = live_catalog_of(channel->id);
  short_name(source ? source : "", catalog, sizeof catalog);
  return (SBChannelTile){ .id = channel->id, .name = channel->name, .artwork = art_of(channel), .catalog = catalog,
    .favorite = live_pinned(channel->id), .reach = live_reach(channel->id), .playing = is_playing(channel->id),
    .tuning = card->tuning && card->it && !strcmp(card->it->id, channel->id) };
}

void sb_live_select_tab(unsigned revision, int in_player, int index) {
  if (revision != live_grid_revision || !live_grid_mode(in_player) || index < 0 || index >= ntab ||
      index == live_current_tab(in_player)) return;
  app_touch();
  if (in_player) { PN.cur = index; pplat_haptic_k(HK_TICK, 0.4f); }
  else pg_tab_pick(index, 0);
  ++live_grid_revision;
}

void sb_live_action(unsigned revision, int in_player, int action, int index, float x, float y, float width, float height) {
  const LiveCh *channel = live_grid_channel(revision, in_player, index);
  if (!channel) return;
  app_touch();
  if (action == SB_LIVE_FAVORITE) { fav_toggle(channel); return; }
  if (in_player) { if (action == SB_LIVE_WATCH) pn_pick(index, 0); return; }
  if (action == SB_LIVE_MENU) {
    Item item; live_item(channel, &item);
    ph_held_at(x * SB_W, y * SB_H, width * SB_W, height * SB_H);
    ph_menu_show(&item);
  } else if (action == SB_LIVE_SELECT && strcmp(PG.sel, channel->id)) {
    pg_select(channel);
    pplat_haptic_k(HK_TICK, 0.35f);
  } else if (action == SB_LIVE_SELECT || action == SB_LIVE_WATCH) {
    sb_live_preview_host(NULL);
    pg_watch();
  }
}

void sb_live_probe(unsigned revision, int in_player, const int *indices, size_t count) {
  const char *ids[48], *types[48]; int visible = 0;
  for (size_t i = 0; i < count && visible < 48; ++i) {
    const LiveCh *channel = live_grid_channel(revision, in_player, indices[i]);
    if (channel && !is_playing(channel->id)) { ids[visible] = channel->id; types[visible++] = channel->type; }
  }
  if (visible) live_probe_visible(ids, types, visible);
}

void sb_live_preview(float x, float y, float width, float height) {
  if (!sb_live_grid_active() || player_open() || width <= 0 || height <= 0) return;
  const LiveCh *channel = pg_sel();
  if (!channel) return;
  pvBox[0] = x * SB_W; pvBox[1] = y * SB_H; pvBox[2] = width * SB_W; pvBox[3] = height * SB_H;
  Item item; live_item(channel, &item);
  lpk_want(&item, pvBox[0], pvBox[1], pvBox[2], pvBox[3]);
}

int sb_live_preview_should_expand(void) {
  return sb_live_grid_active() && !app_overlay && !ph_tablet_seen() && !player_open() && lpk_shown(PG.sel) &&
         app_now() - returnedAt > 0.8;
}
