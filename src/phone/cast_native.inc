static int cast_sheet_session(unsigned session, int kind) {
  return sb_native_sheet_session() == session && sb_native_sheet_kind() == kind;
}

SBCastDiscovery sb_cast_discovery_state(unsigned session, char *code, size_t capacity) {
  SBCastDiscovery state = { .mode = -1 };
  if (!cast_sheet_session(session, SB_SHEET_CAST_DISCOVERY)) return state;
  state.mode = pad_mode();
  state.blocked = lanBlocked;
  pthread_mutex_lock(&mu);
  state.scanning = scanning;
  static int last_wrong;
  if (state.mode == PAD_CODE && CX.wrong != last_wrong) { last_wrong = CX.wrong; CX.code[0] = 0; }
  state.wrong = state.mode == PAD_CODE ? CX.wrong : state.mode == PAD_HEX ? atvWrong : 0;
  state.locked = state.mode == PAD_CODE && CX.locked;
  state.sent = state.mode == PAD_CODE ? strlen(CX.code) == 4 : state.mode == PAD_HEX && atvCodeSet;
  const char *value = state.mode == PAD_CODE ? CX.code : state.mode == PAD_HEX ? atvCode :
                      state.mode == PAD_PIN ? ssapPin : state.mode == PAD_IP ? ipBuf : "";
  snprintf(code, capacity, "%s", value);
  pthread_mutex_unlock(&mu);
  return state;
}

void sb_cast_discovery_rows(unsigned session, SBPanelEmit emit, void *context) {
  if (!cast_sheet_session(session, SB_SHEET_CAST_DISCOVERY) || !emit) return;
  Tv list[16];
  int indices[16], count = 0;
  pthread_mutex_lock(&mu);
  for (int i = 0; i < ntv; ++i) if (tv_here(i)) { indices[count] = i; list[count++] = tvs[i]; }
  pthread_mutex_unlock(&mu);
  for (int i = 0; i < count; ++i) {
    const Tv *tv = &list[i];
    const char *model = tv->kind == K_LG ? "LG" : tv->kind == K_SAMSUNG ? "Samsung" : tv->kind == K_ANDROID ? "Android TV" : "";
    const char *status = tv->state == S_ON ? T("Connected") : tv->state == S_OFF ? T("Off") :
                         tv->state == S_WAKING ? T("Waking up") : tv->state == S_OPENING ? T("Opening the app") :
                         tv->state == S_ALLOW ? T("Allow on the TV") : tv->state == S_FAIL ? tv->err : "";
    char detail[280];
    snprintf(detail, sizeof detail, "%s%s%s", model, *model && *status ? " · " : "", status);
    const int busy = tv->state == S_CONNECTING || tv->state == S_WAKING || tv->state == S_OPENING ||
                     tv->state == S_ALLOW || tv->state == S_PAIR || tv->state == S_PIN;
    emit(context, &(SBPanelRow){ .kind = SB_PANEL_LINK, .title = tv->name, .detail = detail,
      .symbol = tv->state == S_ON ? "tv.fill" : "tv", .flags = busy ? SB_PANEL_DISABLED : tv->state == S_ON ? SB_PANEL_SELECTED : 0,
      .color = tv->state == S_FAIL ? 0xef8f8a : 0, .key = tv->ip, .argument = indices[i] });
  }
}

SBCastRemote sb_cast_remote_state(unsigned session) {
  SBCastRemote state = {0};
  if (!cast_sheet_session(session, SB_SHEET_CAST_REMOTE)) return state;
  static char name[96], title[200], detail[230], stream[850], peers[160], sync[120];
  pthread_mutex_lock(&mu);
  state.active = CX.st == CX_READY;
  state.playing = !strcmp(CX.ts, "playing");
  state.loading = !strcmp(CX.ts, "loading") || !strcmp(CX.ts, "choosing");
  state.error = !strcmp(CX.ts, "error");
  state.idle = rm_idle(CX.ts);
  state.position = CX.pos + (state.playing && CX.posAt > 0 ? now_s() - CX.posAt : 0);
  state.duration = CX.dur;
  state.generation = CX.pgen;
  state.tracks = CX.nsub || CX.naud;
  state.previews = CX.pw;
  state.delay = CX.delay; state.can_sync = CX.canSync; state.syncing = CX.syncing;
  snprintf(name, sizeof name, "%s", CX.name);
  snprintf(title, sizeof title, "%s", CX.title);
  snprintf(peers, sizeof peers, "%s", CX.p2p);
  snprintf(sync, sizeof sync, "%s", CX.syncSt);
  snprintf(stream, sizeof stream, "%s", CX.nchip ? "" : CX.pinfo);
  size_t used = strlen(stream);
  const char *separator = "";
  for (int i = 0; i < CX.nchip && i < 8 && used < sizeof stream - 1; ++i) {
    if (CX.chip[i].sep) { separator = "\n"; continue; }
    if (!CX.chip[i].t[0]) continue;
    used += snprintf(stream + used, sizeof stream - used, "%s%s", separator, CX.chip[i].t);
    separator = " · ";
  }
  pthread_mutex_unlock(&mu);
  if (!state.active) { ph_sheet_close(); return state; }
  if (state.idle && rmView) rmView = 0;
  state.page = rmView;
  state.live = rm_live();
  state.channels = state.live ? live_lineup_n() : 0;
  state.channel = state.live ? live_catalog_of(castId) : "";
  state.position = state.duration > 0 ? fmax(0, fmin(state.position, state.duration)) : 0;
  const cJSON *meta = castId[0] ? sb_meta_cached(castType, castId) : NULL;
  static char requested[128]; char key[128];
  snprintf(key, sizeof key, "%s:%s", castType, castId);
  if (!meta && castId[0] && strcmp(key, requested)) {
    snprintf(requested, sizeof requested, "%s", key);
    sb_meta(castType, castId, rm_meta_cb, NULL);
  }
  const LiveCh *live = state.live ? rm_live_ch() : NULL;
  state.artwork = js_str(meta, "background", js_str(meta, "poster", live ? live->poster : ""));
  state.logo = js_str(meta, "logo", live ? live->logo : "");
  if (!title[0]) snprintf(title, sizeof title, "%s", js_str(meta, "name", live ? live->name : ""));
  int season, episode;
  const char *numbers = strchr(castVid, ':');
  if (!strcmp(castType, "series") && numbers && sscanf(numbers, ":%d:%d", &season, &episode) == 2) {
    const char *episode_name = ""; const cJSON *video;
    cJSON_ArrayForEach(video, js_arr(meta, "videos")) if (!strcmp(js_str(video, "id", ""), castVid)) {
      episode_name = js_str(video, "name", js_str(video, "title", "")); break;
    }
    snprintf(detail, sizeof detail, "S%d E%d%s%s", season, episode, *episode_name ? " · " : "", episode_name);
  } else snprintf(detail, sizeof detail, "%.4s", js_str(meta, "releaseInfo", js_str(meta, "year", "")));
  state.name = name; state.title = title; state.description = detail;
  state.stream = stream; state.peers = peers; state.sync_status = sync;
  return state;
}

static const char *const style_keys[] = { "subtitleSize", "subsColor", "subsOutlineColor", "subsBgStyle", "subsAssStyle",
  "subsPosPct", "subsFont", "subsFontAr", "subsBright" };
static const int style_counts[] = { 7, 3, 2, 3, 2, 6, SUBF_N, SUBF_N, 4 };
static int cast_style_disabled(int index, int scope, int arabic) {
  return (scope == 2 && index != 4) || (scope == 1 && (index == 1 || index == 3 || index == 6 || index == 7)) ||
         (index == 7 && !arabic);
}
static void cast_style_rows(SBPanelEmit emit, void *context) {
  static const char *const names[] = { "Size", "Colour", "Outline", "Background", "Styled subtitles", "Position",
    "Font", "Arabic font", "Brightness" };
  static const char *const sizes[] = { "72%", "80%", "100%", "120%", "140%", "160%", "180%" };
  static const char *const colors[] = { "White", "Yellow", "Cyan" };
  static const char *const outlines[] = { "Black", "White" };
  static const char *const backgrounds[] = { "None", "Solid", "Transparent" };
  static const char *const styled[] = { "Styled", "Plain" };
  static const char *const positions[] = { "3%", "5%", "8%", "12%", "18%", "25%" };
  static const char *const brightness[] = { "100%", "80%", "60%", "40%" };
  const char *const *labels[] = { sizes, colors, outlines, backgrounds, styled, positions, SUBF_LAT, SUBF_AR, brightness };
  const char *const *values[] = { SY_SZ, SY_COL, SY_OUT, SY_BG, SY_ASS, SY_POS, SY_SZ, SY_SZ, SY_BR };
  const int defaults[] = { 2, 0, 0, 0, 0, 2, 0, 0, 0 };
  int scope, arabic, pictures;
  pthread_mutex_lock(&mu); scope = CX.scope; arabic = CX.subAr; pictures = CX.pics; pthread_mutex_unlock(&mu);
  if (scope) emit(context, &(SBPanelRow){ .kind = SB_PANEL_TEXT,
    .title = T(scope == 2 ? (pictures ? "These subtitles are pictures: their look can\xe2\x80\x99t be changed." :
     "The TV draws these subtitles: their look can\xe2\x80\x99t be changed.") : "Styled subtitles keep their own fonts, colours and background.") });
  static const int order[] = { 0, 6, 7, 1, 2, 3, 8, 4, 5 };
  for (int row = 0; row < 9; ++row) {
    const int i = order[row];
    if (i == 7 && !arabic) continue;
    SBPanelOption options[SUBF_N]; char indices[SUBF_N][8];
    const char *current = store_get(style_keys[i], values[i][defaults[i]]);
    int selected = defaults[i];
    for (int k = 0; k < style_counts[i]; ++k) {
      snprintf(indices[k], sizeof indices[k], "%d", k);
      options[k] = (SBPanelOption){ .v = indices[k], .lb = labels[i][k] };
      if (!strcmp(current, i == 6 || i == 7 ? indices[k] : values[i][k])) selected = k;
    }
    if (i == 5) for (int k = 0; k < 6; ++k)
      if (abs(atoi(SY_POS[k]) - atoi(current)) < abs(atoi(SY_POS[selected]) - atoi(current))) selected = k;
    const int disabled = cast_style_disabled(i, scope, arabic);
    emit(context, &(SBPanelRow){ .kind = SB_PANEL_OPTIONS, .title = T(names[i]), .key = style_keys[i], .argument = selected,
      .options = options, .option_count = style_counts[i], .flags = disabled ? SB_PANEL_DISABLED : 0 });
  }
}

void sb_cast_remote_rows(unsigned session, SBPanelEmit emit, void *context) {
  if (!cast_sheet_session(session, SB_SHEET_CAST_REMOTE) || !emit) return;
  if (rmView == 3) { cast_style_rows(emit, context); return; }
  if (rmView == 4) {
    for (int i = 0; i < live_lineup_n(); ++i) {
      const LiveCh *channel = live_lineup_item(i);
      if (channel) emit(context, &(SBPanelRow){ .kind = SB_PANEL_LINK, .title = channel->name, .key = channel->id, .argument = i,
        .flags = !strcmp(channel->id, castId) ? SB_PANEL_SELECTED : 0 });
    }
    return;
  }
  if (rmView != 1 && rmView != 2) return;
  const int subs = rmView == 1;
  __typeof__(CX.subs) tracks;
  char current[64];
  pthread_mutex_lock(&mu);
  const int count = subs ? CX.nsub : CX.naud;
  memcpy(tracks, subs ? CX.subs : CX.auds, (size_t)count * sizeof tracks[0]);
  snprintf(current, sizeof current, "%s", subs ? CX.sub : CX.aud);
  pthread_mutex_unlock(&mu);
  if (subs) emit(context, &(SBPanelRow){ .kind = SB_PANEL_LINK, .title = T("Off"), .key = "off",
    .flags = !current[0] || !strcmp(current, "off") ? SB_PANEL_SELECTED : 0 });
  char preferred[16]; lang_key(store_get("subsLang", ""), preferred, sizeof preferred);
  for (int i = 0; i < count; ++i) {
    char label[130], lang[16];
    lang_key(tracks[i].lang, lang, sizeof lang);
    const char *raw = tracks[i].label[0] ? tracks[i].label : tracks[i].lang;
    if (*raw) snprintf(label, sizeof label, "%s", raw);
    else snprintf(label, sizeof label, "%s %d", T(subs ? "Subtitle" : "Track"), i + 1);
    const char *group = !subs ? "" : !strncmp(tracks[i].id, "emb:", 4) ? T("In the file") :
                        tracks[i].from[0] ? tracks[i].from : T("Other");
    emit(context, &(SBPanelRow){ .kind = SB_PANEL_LINK, .title = label, .detail = lang_title(lang), .symbol = group,
      .key = tracks[i].id, .argument = !strcmp(lang, preferred), .flags = !strcmp(tracks[i].id, current) ? SB_PANEL_SELECTED : 0 });
  }
}

void sb_cast_sheet_action(unsigned session, int action, int argument) {
  if (cast_sheet_session(session, SB_SHEET_CAST_DISCOVERY)) {
    switch (action) {
      case SB_CAST_REFRESH: again_act(0, 0); break;
      case SB_CAST_ADD_ADDRESS: if (pad_mode() < 0) ip_open(0, 0); break;
      case SB_CAST_CANCEL_ADDRESS: if (pad_mode() == PAD_IP) ip_close(0, 0); break;
      case SB_CAST_DIGIT: {
        const int mode = pad_mode();
        if (mode < 0) break;
        pthread_mutex_lock(&mu); int pending = mode == PAD_CODE && (CX.locked || strlen(CX.code) >= 4); pthread_mutex_unlock(&mu);
        if (pending) break;
        if (argument == -1 || (argument >= 0 && argument < (mode == PAD_HEX ? 16 : 10)) ||
            (argument == -3 && (mode == PAD_PIN || mode == PAD_IP)) || (argument == -4 && mode == PAD_IP)) digit_act(argument, 0);
        break;
      }
      case SB_CAST_DEVICE: {
        pthread_mutex_lock(&mu); const int present = argument >= 0 && argument < ntv && tv_here(argument); pthread_mutex_unlock(&mu);
        if (present && pad_mode() < 0) tv_act(argument, 0);
        break;
      }
      case SB_CAST_DISCONNECT: off_act(0, 0); break;
    }
  } else if (cast_sheet_session(session, SB_SHEET_CAST_REMOTE) && cast_connected()) {
    switch (action) {
      case SB_CAST_REMOTE_PAGE: if (argument >= 0 && argument <= 4) rm_view(argument, 0); break;
      case SB_CAST_DISCONNECT: off_act(0, 0); break;
      case SB_CAST_TOGGLE: rm_play(0, 0); break;
      case SB_CAST_JUMP: if (argument == -1 || argument == 1) { if (rm_live()) rm_ch(argument, 0); else rm_jump(argument * 10, 0); } break;
      case SB_CAST_STOP: rm_stop_home(0, 0); break;
      case SB_CAST_SYNC: {
        pthread_mutex_lock(&mu); const int allowed = CX.canSync && !CX.syncing; pthread_mutex_unlock(&mu);
        if (allowed) rm_sync(0, 0);
        break;
      }
      case SB_CAST_DELAY: if (argument == -100 || argument == 0 || argument == 100) rm_delay(argument, 0); break;
      case SB_CAST_CHANNEL: if (rm_live()) rm_ch_pick(argument, 0); break;
    }
  }
}

void sb_cast_remote_seek(unsigned session, unsigned generation, double position) {
  if (!cast_sheet_session(session, SB_SHEET_CAST_REMOTE) || !isfinite(position) || rm_live()) return;
  pthread_mutex_lock(&mu);
  if (CX.st != CX_READY || CX.pgen != generation || CX.dur <= 0) { pthread_mutex_unlock(&mu); return; }
  position = fmax(0, fmin(position, CX.dur));
  CX.pos = position; CX.posAt = now_s();
  pthread_mutex_unlock(&mu);
  char message[80]; snprintf(message, sizeof message, "{\"t\":\"seek\",\"pos\":%.1f}", position);
  cmd(message); pplat_haptic_k(HK_TICK, 0.5f);
}

void sb_cast_remote_track(unsigned session, unsigned generation, const char *id) {
  if (!cast_sheet_session(session, SB_SHEET_CAST_REMOTE) || !id || (rmView != 1 && rmView != 2)) return;
  const int subs = rmView == 1;
  pthread_mutex_lock(&mu);
  int found = subs && !strcmp(id, "off");
  for (int i = 0; !found && i < (subs ? CX.nsub : CX.naud); ++i) found = !strcmp(id, subs ? CX.subs[i].id : CX.auds[i].id);
  if (!found || CX.pgen != generation || CX.st != CX_READY) { pthread_mutex_unlock(&mu); return; }
  snprintf(subs ? CX.sub : CX.aud, sizeof CX.sub, "%s", id);
  pthread_mutex_unlock(&mu);
  cJSON *message = cJSON_CreateObject();
  cJSON_AddStringToObject(message, "t", subs ? "sub" : "audio");
  cJSON_AddStringToObject(message, "id", id);
  char *encoded = cJSON_PrintUnformatted(message);
  cJSON_Delete(message);
  if (encoded) { cmd(encoded); free(encoded); }
  pplat_haptic_k(HK_TICK, 0.6f);
}

void sb_cast_remote_style(unsigned session, const char *key, int value) {
  if (!cast_sheet_session(session, SB_SHEET_CAST_REMOTE) || rmView != 3 || !cast_connected() || !key) return;
  pthread_mutex_lock(&mu); int scope = CX.scope, arabic = CX.subAr; pthread_mutex_unlock(&mu);
  for (int i = 0; i < 9; ++i) if (!strcmp(key, style_keys[i]) && value >= 0 && value < style_counts[i]) {
    if (cast_style_disabled(i, scope, arabic)) return;
    if (i < 6) sy_pick(i, value);
    else if (i == 8) sy_bright(0, value);
    else sy_font(i == 6 ? 1 : 2, value);
    return;
  }
}
