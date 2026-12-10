/* iOS settings models. Share the stored values, option definitions and C actions with the phone screen. */
typedef struct { SBPanelEmit emit; void *context; } SettingsRows;

static void panel_row(SettingsRows rows, int kind, int flags, const char *title, const char *detail,
                      const char *symbol, SBPanelAction action, int argument) {
  rows.emit(rows.context, &(SBPanelRow){.kind = kind, .flags = flags, .title = title, .detail = detail,
                                      .symbol = symbol, .action = action, .argument = argument});
}
static void panel_section(SettingsRows rows, const char *title) {
  panel_row(rows, SB_PANEL_SECTION, 0, title, NULL, NULL, NULL, 0);
}
static void panel_info(SettingsRows rows, const char *title, const char *detail) {
  panel_row(rows, SB_PANEL_TEXT, 0, title, detail, NULL, NULL, 0);
}
static void panel_link(SettingsRows rows, const char *title, const char *detail, const char *symbol,
                       SBPanelAction action, int argument) {
  panel_row(rows, SB_PANEL_LINK, 0, title, detail, symbol, action, argument);
}
static void panel_page(SettingsRows rows, const char *title, const char *detail, const char *symbol, int page) {
  panel_link(rows, title, detail, symbol, page_act, page);
}
static void panel_toggle(SettingsRows rows, const char *title, const char *detail, const char *key, int fallback) {
  int on = store_bool(key, fallback);
  rows.emit(rows.context, &(SBPanelRow){.kind = SB_PANEL_TOGGLE, .flags = on ? SB_PANEL_SELECTED : 0,
                                      .title = title, .detail = detail, .key = key});
}
static void panel_options(SettingsRows rows, const char *title, const char *symbol,
                          const char *key, const char *fallback, const Opt *options, int count) {
  const char *value = store_get(key, fallback);
  const char *label = value;
  int selection = -1;
  for (int i = 0; i < count; i++) if (!strcmp(value, options[i].v)) { selection = i; label = T(options[i].lb); break; }
  rows.emit(rows.context, &(SBPanelRow){.kind = SB_PANEL_OPTIONS, .title = title, .detail = label,
                                      .symbol = symbol, .argument = selection, .key = key,
                                      .options = options, .option_count = count});
}

enum { D_ADDON_ADD = P_N, D_ADDON_DETAILS, D_PLAYERS, D_DELETE_DOWNLOADS, D_LOGS, D_NEWS };
static int nativeDialog;
static char nativeAddonKey[SB_ADDON_BASE];
int ph_whatsnew_native_load(void);
void ph_whatsnew_native_rows(SBPanelEmit emit, void *context);
void ph_whatsnew_native_seen(void);

static int native_settings_close_dialog(void) {
  if (!nativeDialog) return 0;
  if (nativeDialog == D_NEWS) ph_whatsnew_native_seen();
  nativeDialog = 0;
  return 1;
}
static void panel_dialog_close(int a, int b) {
  (void)a; (void)b;
  native_settings_close_dialog();
}
static void panel_dialog_open(int dialog, int unused) {
  (void)unused;
  if (dialog == D_PLAYERS) xp_load();
  if (dialog == D_LOGS) { LG.state = 2; LG.out[0] = 0; }
  if (dialog == D_NEWS && !ph_whatsnew_native_load()) return;
  nativeDialog = dialog;
}
static void native_settings_logs(void) { panel_dialog_open(D_LOGS, 0); }
static void panel_player_pick(int i, int unused) {
  if (i >= 0 && i < xpN + 2) xp_pick(i);
  panel_dialog_close(0, unused);
}
static void panel_delete_downloads(int i, int unused) {
  delall_pick(i);
  panel_dialog_close(0, unused);
}
static void panel_addon_install(int a, int b) {
  (void)a; (void)b;
  if (install_pasted_addon()) native_settings_close_dialog();
}
static const cJSON *panel_selected_addon(void) {
  const cJSON *addon;
  int index = 0;
  cJSON_ArrayForEach(addon, sb_addons()) {
    char key[SB_ADDON_BASE];
    sb_addon_key(addon, key, sizeof key);
    if (!strcmp(key, nativeAddonKey)) { adSel = index; return addon; }
    index++;
  }
  return NULL;
}
static void panel_addon_open(int i, int unused) {
  (void)unused;
  const cJSON *addon = cJSON_GetArrayItem(sb_addons(), i);
  if (!addon) return;
  sb_addon_key(addon, nativeAddonKey, sizeof nativeAddonKey);
  nativeDialog = D_ADDON_DETAILS;
}
static void panel_addon_toggle(int a, int b) { if (panel_selected_addon()) ad_toggle(a, b); }
static void panel_addon_configure(int a, int b) { if (panel_selected_addon()) ad_conf(a, b); }
static void panel_addon_remove(int a, int b) {
  const cJSON *addon = panel_selected_addon();
  if (addon && !sb_addon_protected(addon)) ad_remove(a, b);
  native_settings_close_dialog();
}

static void panel_dialog(SettingsRows rows, int page) {
  panel_section(rows, NULL);
  switch (page) {
    case D_ADDON_ADD:
      panel_info(rows, T("Copy the link of an addon (its manifest.json, or the stremio:// link of an install button), then paste it here."), NULL);
      panel_link(rows, T("Paste the link"), NULL, "doc.on.clipboard", panel_addon_install, 0);
      panel_link(rows, T("Find addons"), NULL, "arrow.up.right.square", add_find, 0);
      break;
    case D_ADDON_DETAILS: {
      const cJSON *addon = panel_selected_addon();
      if (!addon) { panel_link(rows, T("Close"), NULL, NULL, panel_dialog_close, 0); break; }
      const cJSON *manifest = js_obj(addon, "manifest");
      const char *name = js_str(manifest, "name", js_str(addon, "transportUrl", "?"));
      panel_info(rows, name, js_str(manifest, "description", ""));
      const char *version = js_str(manifest, "version", "");
      if (*version) panel_info(rows, T1("Version {v}", "v", version), NULL);
      panel_section(rows, NULL);
      const Profile *profile = profiles_on() && profiles_count() > 1 ? profiles_get(profiles_active()) : NULL;
      char profile_name[64] = "";
      if (profile) profiles_short(profile->name, profile_name, sizeof profile_name);
      panel_row(rows, SB_PANEL_TOGGLE, sb_addon_on(addon) ? SB_PANEL_SELECTED : 0,
        profile ? T1("On for {name}", "name", profile_name) : T("On on this phone"), NULL, NULL, panel_addon_toggle, 0);
      char configure[1100];
      if (*sb_addon_configure_url(addon, configure, sizeof configure))
        panel_link(rows, T("Configure"), T("Opens its own page"), "arrow.up.right.square", panel_addon_configure, 0);
      if (!sb_addon_protected(addon))
        panel_row(rows, SB_PANEL_LINK, SB_PANEL_DESTRUCTIVE, T("Remove from your account"), NULL, "trash", panel_addon_remove, 0);
      break;
    }
    case D_PLAYERS: {
      const char *chosen = store_get("extPlayer", "");
      for (int i = 0; i < xpN + 2; i++) {
        const char *option = i == 0 ? T("Built-in player") : i == 1 ? T("Ask every time") : xpLb[i - 2];
        const char *value = i == 0 ? "" : i == 1 ? "ask" : xpPk[i - 2];
        int flags = SB_PANEL_CHECK | (!strcmp(chosen, value) ? SB_PANEL_SELECTED : 0);
        panel_row(rows, SB_PANEL_LINK, flags, option, NULL, NULL, panel_player_pick, i);
      }
      break;
    }
    case D_DELETE_DOWNLOADS:
      panel_info(rows, T("Delete every download from this phone?"), NULL);
      panel_link(rows, T("Keep them"), NULL, NULL, panel_delete_downloads, 0);
      panel_row(rows, SB_PANEL_LINK, SB_PANEL_DESTRUCTIVE, T("Delete all downloads"), NULL, "trash", panel_delete_downloads, 1);
      break;
    case D_LOGS:
      lg_update();
      if (LG.state == 2) {
        panel_info(rows, T("What went wrong? Your logs go to the developer, sealed: only they can open them."), NULL);
        for (int i = 0; i < NREASON; i++) panel_link(rows, T(RL[i]), NULL, NULL, lg_reason, i);
      } else {
        panel_info(rows, T("The app's logs are sealed so only the developer can read them, and a code finds them. Give the code with what happened: nothing personal is in them."), NULL);
        if (LG.state == 1) {
          panel_info(rows, LG.out, NULL);
          panel_link(rows, T("Report an issue with this code"), NULL, "arrow.up.right.square", lg_issue, 0);
        } else if (LG.state == 0) panel_info(rows, T("Sending…"), NULL);
        else panel_info(rows, T(!strcmp(LG.out, "net") || !strcmp(LG.out, "timeout") ? "No internet connection" :
                                     "Couldn\xe2\x80\x99t share the logs. Try again in a moment"), NULL);
      }
      panel_link(rows, T("Close"), NULL, NULL, panel_dialog_close, 0);
      break;
    case D_NEWS:
      ph_whatsnew_native_rows(rows.emit, rows.context);
      if (*welcome_support_url()) panel_link(rows, T("Support"), NULL, "heart", url_act, 0);
      if (*welcome_github_url()) panel_link(rows, "GitHub", NULL, "star", url_act, 1);
      panel_link(rows, T("Continue"), NULL, NULL, panel_dialog_close, 0);
      break;
  }
}
static void panel_main(SettingsRows rows) {
  if (profiles_on()) {
    const Profile *p = profiles_get(profiles_active());
    char name[64] = "";
    if (p) profiles_short(p->name, name, sizeof name);
    panel_section(rows, NULL);
    rows.emit(rows.context, &(SBPanelRow){.kind = SB_PANEL_LINK, .title = T("Profiles"), .detail = name,
      .flags = SB_PANEL_TRAILING | (p ? SB_PANEL_PROFILE : 0), .symbol = "ph_user", .action = page_act,
      .argument = P_PROF, .avatar_seed = p ? p->seed : 0, .avatar_palette = p ? p->pal : 0});
  }
  panel_section(rows, T("Watch"));
  panel_page(rows, T("Playback"), NULL, "st_play", P_PLAY);
  panel_page(rows, T("Downloads"), NULL, "ph_down", P_DL);
  panel_section(rows, T("Screens"));
  panel_page(rows, T("Appearance"), NULL, "st_look", P_LOOK);
  panel_page(rows, T("Language"), NULL, "st_lang", P_LANG);
  panel_section(rows, T("Account and system"));
  panel_page(rows, T("Addons"), NULL, "st_addon", P_ADDONS);
  panel_page(rows, "Trakt", NULL, "trakt", P_TRAKT);
  const char *update = update_avail();
  panel_row(rows, SB_PANEL_LINK, update ? SB_PANEL_BADGE : 0, T("About"),
            update ? T1("Version {v} is available", "v", update) : NULL, "st_about", page_act, P_ABOUT);
  panel_section(rows, T("Support the project"));
  panel_link(rows, T("Join our Discord"), NULL, "discord", url_act, 2);
  if (*welcome_support_url()) panel_link(rows, T("Support on Ko-fi"), NULL, "ph_heart", url_act, 0);
  if (*welcome_github_url()) panel_link(rows, T("Star on GitHub"), NULL, "ph_star", url_act, 1);
  panel_section(rows, NULL);
  int signed_in = sb_signed_in();
  panel_row(rows, SB_PANEL_LINK, SB_PANEL_ACCOUNT | (signed_in ? SB_PANEL_DESTRUCTIVE : 0), T(signed_in ? "Log out" : "Sign in"),
            signed_in ? sb_user_email() : T("Not signed in"), "st_user", logout_act, 0);
}
static void panel_playback(SettingsRows rows) {
  static const Opt connections[] = {{ "auto", "Automatic" }, { "tcp", "TCP only" }};
  panel_section(rows, NULL);
  double speed = best_net_mbps();
  char mbps[16];
  snprintf(mbps, sizeof mbps, "%.0f", speed);
  panel_toggle(rows, T("Play the best stream automatically"), speed > 0 ?
    T1("Your connection: {n} Mbps. Play now starts the best stream", "n", mbps) :
    T("Chosen by itself when a film starts"), "autoBest", 1);
  if (!store_bool("autoBest", 1)) panel_info(rows, T("The app picks the best stream for you, using your languages and your connection."), NULL);
  panel_section(rows, NULL);
  panel_toggle(rows, T("Auto-play next episode"), NULL, "enableNextVideo", 1);
  panel_options(rows, T("Skip intro and recap"), NULL, "skipIntro", "auto", SKIPO, N(SKIPO));
  panel_options(rows, T("Seek step"), NULL, "seekStep", "10", SEEK, N(SEEK));
  if (prev_available() || getenv("SB_PVFAKE")) {
    int on = store_bool("seekPreviews", 1);
    panel_toggle(rows, T("Previews on the seek bar"), on ? T("Uses more data, on mobile data too.") : NULL,
                 "seekPreviews", 1);
    if (on) panel_toggle(rows, T("Previews for torrents"), store_bool("seekPreviewsTorrent", 0) ?
                        T("Slower than debrid, up to 500 MB extra per stream.") : NULL, "seekPreviewsTorrent", 0);
  }
  panel_options(rows, T("Picture size"), NULL, "aspectMode", "fit", ASPECT, N(ASPECT));
  const char *player = store_get("extPlayer", "");
  const char *player_name = !*player ? T("Built-in player") : !strcmp(player, "ask") ?
    T("Ask every time") : store_get("extPlayerName", player);
  panel_link(rows, T("External player"), player_name, NULL, panel_dialog_open, D_PLAYERS);
  if (*player) panel_info(rows, T("Skip intro, recap and resume work only in our player."), NULL);
  panel_section(rows, NULL);
  panel_page(rows, T("Subtitles"), NULL, "captions.bubble", P_SUBS);
  audio_defaults();
  panel_options(rows, T("Default audio language"), "speaker.wave.2", "defaultAudioTrack", "orig", AUDO, N(AUDO));
  panel_section(rows, NULL);
  panel_options(rows, T("Torrent connections"), NULL, "p2pTcpOnly", "auto", connections, N(connections));
}
static void panel_downloads(SettingsRows rows) {
  char folder[700];
  int picked = pplat_folder_take(folder, sizeof folder);
  if (picked > 0) { store_set("dlDir", folder); toast(T("Downloads go there now"), 1800, NULL); }
  else if (picked < 0) toast(T("That folder can\xe2\x80\x99t be written to"), 2400, NULL);
  const char *directory = store_get("dlDir", "");
  panel_section(rows, T("Quality"));
  panel_toggle(rows, T("Choose the stream for me"), ph_dl_auto() ? NULL : T("You choose the stream each time you download."),
               "dlAuto", 1);
  if (ph_dl_auto()) {
    panel_options(rows, T("Quality"), NULL, "dlQuality", "balanced", DLQ3, N(DLQ3));
    double mbps; int resolution, hdr;
    ph_dl_prefs(&mbps, &resolution, &hdr);
    char size[80], picture[24], episode[240], limits[240];
    if (mbps > 0) gb_s(mbps * 1e6 / 8 * 45 * 60, size, sizeof size);
    else snprintf(size, sizeof size, "%s", T("as big as your internet speed allows"));
    snprintf(picture, sizeof picture, "%s", resolution == 720 ? "720p" : resolution == 1080 ? "1080p" :
             resolution == 2160 ? "4K" : T("the phone\xe2\x80\x99s best"));
    snprintf(episode, sizeof episode, "%s %s", T("A 45-minute episode:"), size);
    snprintf(limits, sizeof limits, "%s %s · HDR %s", T("Up to"), picture,
             hdr == 0 ? T("off") : T("when the phone shows it"));
    panel_info(rows, episode, limits);
    panel_link(rows, T("Customize"), NULL, "slider.horizontal.3", dladv_act, 0);
    if (dlAdv) {
      panel_options(rows, T("Picture"), NULL, "dlMaxRes", "0", DLRES2, N(DLRES2));
      panel_options(rows, T("GB an hour"), NULL, "dlRate", "4", DLRATE2, N(DLRATE2));
      panel_toggle(rows, T("HDR"), NULL, "dlHdr", 1);
    }
  }
  panel_section(rows, T("Network"));
  panel_toggle(rows, T("Wi-Fi only"), NULL, "dlWifi", 0);
  panel_options(rows, T("At once"), NULL, "dlAtOnce", "0", DLONCE2, N(DLONCE2));
  panel_section(rows, T("Mode"));
  panel_options(rows, T("Download mode"), NULL, "dlMode", "fast", DLMODE, N(DLMODE));
  panel_info(rows, !strcmp(store_get("dlMode", "fast"), "order") ? T("Watch while it downloads.") :
                   T("Quickest. Watching before it finishes plays online."), NULL);
  panel_section(rows, T("Location"));
  panel_row(rows, SB_PANEL_LINK, !*directory ? SB_PANEL_CHECK | SB_PANEL_SELECTED : SB_PANEL_CHECK,
            T("In the app"), NULL, "internaldrive", loc_act, 0);
  panel_row(rows, SB_PANEL_LINK, *directory ? SB_PANEL_CHECK | SB_PANEL_SELECTED : SB_PANEL_CHECK, T("A folder on the phone"),
            *directory ? directory : T("Choose a folder"), "folder", loc_act, 1);
  panel_section(rows, NULL);
  panel_row(rows, SB_PANEL_LINK, SB_PANEL_DESTRUCTIVE, T("Delete all downloads"), NULL, "trash", panel_dialog_open, D_DELETE_DOWNLOADS);
}
static void panel_language(SettingsRows rows) {
  const char *cur = store_get("uiLang", "auto");
  panel_section(rows, NULL);
  for (int i = 0; i <= i18n_lang_count(); i++) {
    const char *code = i ? i18n_lang_code(i - 1) : "auto";
    int flags = SB_PANEL_CHECK | (!strcmp(cur, code) ? SB_PANEL_SELECTED : 0);
    panel_row(rows, SB_PANEL_LINK, flags, i ? i18n_lang_name(code) : T("Auto"), NULL, NULL, lang_row, i);
  }
  if (!tmdb_builtin()) {
    panel_section(rows, NULL);
    int on = tmdb_has_key();
    panel_info(rows, T("Titles and descriptions"), on ? T("In the app\xe2\x80\x99s language, from TMDB") :
      T("Only in English. Add a free TMDB key in Settings on the TV"));
    if (on) panel_link(rows, T("Remove the TMDB key"), T("Titles and descriptions go back to English"), NULL, tmdb_act, 0);
  }
}
static void panel_addons(SettingsRows rows) {
  panel_section(rows, NULL);
  panel_link(rows, T("Add an addon"), NULL, "plus.circle", panel_dialog_open, D_ADDON_ADD);
  panel_row(rows, SB_PANEL_LINK, S.syncing ? SB_PANEL_DISABLED : 0,
            S.syncing ? T("Syncing…") : T("Sync addons now"), NULL, "arrow.triangle.2.circlepath", sync_act, 0);
  panel_section(rows, NULL);
  const cJSON *list = sb_addons();
  const cJSON *addon;
  int i = 0;
  cJSON_ArrayForEach(addon, list) {
    const cJSON *manifest = js_obj(addon, "manifest");
    const char *title = js_str(manifest, "name", js_str(addon, "transportUrl", "?"));
    const int adult = js_bool(js_obj(manifest, "behaviorHints"), "adult", 0);
    char detail[400];
    const char *description = js_str(manifest, "description", "");
    snprintf(detail, sizeof detail, "%s%s%s%s%s", description, adult && *description ? "\n" : "",
             adult ? T("Adult content") : "", !sb_addon_on(addon) && (*description || adult) ? "\n" : "",
             sb_addon_on(addon) ? "" : T("Off"));
    panel_link(rows, title, detail, NULL, panel_addon_open, i++);
  }
  if (!i) panel_info(rows, T("No addons. Sign in, or add them from the Stremio site on this phone."), NULL);
}
static void panel_about(SettingsRows rows) {
  const char *version = update_avail();
  int state = update_state();
  panel_section(rows, NULL);
  panel_info(rows, "Stremio Origin", T1("Version {v}", "v", update_current()));
  panel_section(rows, NULL);
  if (version) panel_row(rows, SB_PANEL_LINK, state == UPD_INSTALLING ? SB_PANEL_DISABLED : 0,
    state == UPD_INSTALLING ? T1("Installing version {v}…", "v", version) : T1("Install version {v}", "v", version),
    *update_msg() ? update_msg() : T("Downloads, checks and installs it; the app opens again by itself"),
    "square.and.arrow.down", install_act, 0);
  const char *status = state == UPD_CHECKING ? T("Checking for updates…") :
    state == UPD_ERROR ? T("Could not check for updates") : version ? T1("Version {v} is available", "v", version) :
    state == UPD_NONE ? T("You have the latest version") : NULL;
  panel_row(rows, SB_PANEL_LINK, state == UPD_CHECKING ? SB_PANEL_DISABLED : 0,
            T("Check for updates"), status, "arrow.clockwise", check_act, 0);
  panel_link(rows, T("What\xe2\x80\x99s new"), T1("Version {v}", "v", update_current()), "sparkles", panel_dialog_open, D_NEWS);
  panel_link(rows, T("Share logs"), S.code[0] ? T1("Code {c}: give it with what happened", "c", S.code) :
             T("Share the code and describe the issue"), "doc.text", panel_dialog_open, D_LOGS);
  if (crashrep_available()) panel_toggle(rows, T("Send crash and device reports"), NULL, "crashReports", 1);
  panel_section(rows, NULL);
  panel_info(rows, T("Unofficial client for Stremio addons. Stremio is a trademark of its owner; this app is not affiliated with it."), NULL);
  panel_info(rows, T("This product uses the TMDB API but is not endorsed or certified by TMDB"), NULL);
  panel_info(rows, T("It hosts, stores and shares no films or series: it plays what your addons return."), NULL);
}
static void panel_trakt_cancel(int a, int b) {
  tk_off(a, b);
  sbGo = 0;
  S.page = P_MAIN;
}
static void panel_trakt(SettingsRows rows) {
  trakt_link_tick();
  panel_section(rows, NULL);
  if (!*trakt_client_id()) {
    panel_info(rows, T("Connect Trakt"), NULL);
  } else if (tkLinking) {
    panel_row(rows, SB_PANEL_LINK, tkLinking == 2 ? 0 : SB_PANEL_DISABLED,
              T("Open Trakt"), tkLinking == 2 ? scrobble_link_code() : NULL, "arrow.up.right.square", tk_open, 0);
    panel_link(rows, T("Cancel"), NULL, NULL, panel_trakt_cancel, 0);
  } else if (scrobble_state() == TRAKT_LINKED) {
    panel_toggle(rows, T("Track what you watch"), scrobble_user(), "traktScrobble", 1);
    panel_toggle(rows, T("Watched marks from Trakt"), NULL, "traktMarks", 1);
    panel_toggle(rows, T("Continue Watching from Trakt"), NULL, "traktCw", 1);
    if (!traktrows_official()) panel_toggle(rows, T("Trakt rows on Home"), NULL, "traktRows", 1);
    panel_link(rows, T("Disconnect Trakt"), NULL, NULL, tk_off, 0);
  } else {
    panel_link(rows, scrobble_state() == TRAKT_RELINK ? T("Connect Trakt again") : T("Connect Trakt"),
               NULL, "checkmark.circle", tk_link, 0);
  }
}
static void panel_profiles(SettingsRows rows) {
  int count = profiles_count();
  panel_section(rows, NULL);
  for (int i = 0; i < count; i++) {
    const Profile *p = profiles_at(i);
    if (!p) continue;
    char name[64]; profiles_short(p->name, name, sizeof name);
    int on = !strcmp(p->id, profiles_active());
    rows.emit(rows.context, &(SBPanelRow){.kind = SB_PANEL_LINK, .title = name, .flags = SB_PANEL_PROFILE | (on ? SB_PANEL_SELECTED : 0),
      .avatar_seed = p->seed, .avatar_palette = p->pal,
      .symbol = profiles_locked(p->id) ? "lock.circle" : "person.crop.circle", .color = face_glow(p->seed, p->pal),
      .action = prof_edit, .argument = i});
  }
  if (count < PROF_MAX) panel_link(rows, T("Add"), NULL, "plus.circle", prof_edit, count);
  panel_section(rows, NULL);
  panel_row(rows, SB_PANEL_TOGGLE, profiles_ask_at_start() ? SB_PANEL_SELECTED : 0,
            T("Ask at start"), NULL, NULL, ask_act, 0);
}

static void panel_subtitles(SettingsRows rows) {
  static const Opt mode[] = {{ "all", "All subtitles" }, { "forced", "Forced only" }};
  static const Opt brightness[] = {{ "100", "100%" }, { "80", "80%" }, { "60", "60%" }, { "40", "40%" }};
  static Opt latin[SUBF_N], arabic[SUBF_N];
  static const char *indices[] = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10" };
  for (int i = 0; i < SUBF_N; i++) {
    latin[i] = (Opt){indices[i], SUBF_LAT[i]};
    arabic[i] = (Opt){indices[i], SUBF_AR[i]};
  }
  panel_section(rows, NULL);
  panel_options(rows, T("Default subtitles"), NULL, "subsLang", "", LANGS, N(LANGS));
  panel_options(rows, T("Subtitle preference"), NULL, "subsMode", "all", mode, N(mode));
  panel_options(rows, T("Size"), NULL, "subtitleSize", "2", SIZES, N(SIZES));
  panel_options(rows, T("Font"), NULL, "subsFont", "0", latin, N(latin));
  panel_options(rows, T("Arabic font"), NULL, "subsFontAr", "0", arabic, N(arabic));
  panel_options(rows, T("Position"), NULL, "subsPosPct", "8", SPOS, N(SPOS));
  panel_options(rows, T("Colour"), NULL, "subsColor", "#ffffff", COLORS, N(COLORS));
  panel_options(rows, T("Outline"), NULL, "subsOutlineColor", "#000000", OUTL, N(OUTL));
  panel_options(rows, T("Background"), NULL, "subsBgStyle", "0", BGS, N(BGS));
  panel_options(rows, T("Brightness"), NULL, "subsBright", "100", brightness, N(brightness));
  panel_options(rows, T("Styled subtitles"), NULL, "subsAssStyle", "styled", ASSO, N(ASSO));
}
static void panel_appearance(SettingsRows rows) {
  panel_section(rows, NULL);
  panel_page(rows, T("Arrange rows"), NULL, "rectangle.3.group", P_ROWS);
  panel_section(rows, NULL);
  panel_options(rows, T("Accent colour"), NULL, "accent", "logo", ACCENTS, N(ACCENTS));
  panel_options(rows, T("Spoilers"), NULL, "spoilers", "off", SPOILO, N(SPOILO));
}
static void panel_rows_done(int a, int b) {
  (void)a; (void)b;
  arMode = 0; arLeaving = 0;
  pplat_haptic_k(HK_TICK, 0.5f);
  if (direct) app_back();
  else app_go(SCR_HOME, NULL, 1);
}
static void panel_rows(SettingsRows rows) {
  static unsigned signature;
  unsigned next = sb_addons_sig() ^ live_catalogs();
  for (const char *p = store_get("homeLayout", ""); *p; p++) next = (next ^ (unsigned char)*p) * 16777619u;
  if (!arN || signature != next) { signature = next; ar_load(); }
  panel_section(rows, NULL);
  panel_link(rows, T("Done"), T("Drag rows to move them"), "checkmark", panel_rows_done, 0);
  panel_section(rows, NULL);
  for (int i = 0; i < arN; i++) {
    const HomeSlot *slot = &arS[i];
    char detail[200];
    snprintf(detail, sizeof detail, "%s%s%s", ar_from(slot), slot->hidden ? " · " : "", slot->hidden ? T("Hidden") : "");
    panel_row(rows, SB_PANEL_TOGGLE, SB_PANEL_REORDER | (!slot->hidden ? SB_PANEL_SELECTED : 0),
              ar_title(slot), detail, slot->hidden ? "eye.slash" : "eye", ar_hide, i);
  }
}

const char *sb_subtitle_font_file(int arabic) {
  static const char *latin[] = {"InterVariable", "subs/roboto", "subs/opensans", "subs/notosans", "subs/lato",
    "subs/montserrat", "subs/sourcesans3", "subs/firasans", "subs/atkinson", "subs/merriweather", "subs/robotoslab"};
  static const char *arab[] = {"Cairo", "subs/notonaskh", "subs/notokufi", "subs/cairo", "subs/tajawal", "subs/almarai",
    "subs/amiri", "subs/plexarabic", "subs/changa", "subs/readexpro", "subs/elmessiri"};
  return arabic ? arab[subfont_ar()] : latin[subfont_lat()];
}
int sb_settings_preview(SBSettingsPreview *preview, char *art, size_t capacity) {
  *preview = (SBSettingsPreview){0};
  if (sb_settings_page() < 0 || (S.page != P_SUBS && S.page != P_LOOK)) return 0;
  Item item;
  if (S.page == P_SUBS) {
    static const int scales[] = {72, 80, 100, 120, 140, 160, 180, 200, 225, 250, 300};
    demo_item(0, &item, art, capacity);
    int i = atoi(store_get("subtitleSize", "2"));
    if (i < 0 || i >= N(scales)) i = 2;
    int arabic_sample = arPickAt > 0 && app_now() - arPickAt < 2.5;
    preview->title = arabic_sample ? "عدتُ لأخبرك بشيء." : T("Where were you last night?");
    preview->font = sb_subtitle_font_file(arabic_sample || i18n_rtl());
    preview->size = 16 * scales[i] / 100.0f;
    preview->position = clampf(atoi(store_get("subsPosPct", "8")) / 100.0f, 0.03f, 0.30f);
    preview->background = strtof(store_get("subsBgStyle", "0"), NULL);
    float brightness = clampf(atoi(store_get("subsBright", "100")) / 100.0f, 0.4f, 1);
    preview->foreground = col_mix(0xff000000u, hexcol(store_get("subsColor", "#ffffff")), brightness);
    preview->outline = col_mix(0xff000000u, hexcol(store_get("subsOutlineColor", "#000000")), brightness);
    return SB_PREVIEW_SUBTITLES;
  }
  const char *mode = store_get("accent", "logo");
  int dynamic = !strcmp(mode, "logo") || !strcmp(mode, "adaptive");
  const int demo = dynamic ? (int)(app_now() / 3.2) % N(DEMO_NM) : 0;
  demo_item(demo, &item, art, capacity);
  preview->title = dynamic ? DEMO_NM[demo] : "Origin";
  preview->detail = dynamic ? T(!strcmp(mode, "logo") ? "Colours from each titleâs logo" :
        "Colours from each titleâs artwork") : T("One colour everywhere");
  uint32_t colors[4];
  preview->accent = dynamic && accent_tint_of(item.id, item.poster, item.logo, colors) ? colors[0] : ACC;
  return SB_PREVIEW_APPEARANCE;
}
int sb_settings_swatch_count(void) { return N(ACCENTS); }
const char *sb_settings_swatch_name(int index) { return index >= 0 && index < N(ACCENTS) ? T(ACCENTS[index].lb) : ""; }
uint32_t sb_settings_swatch_color(int index) { return index >= 2 && index < N(ACCENTS) ? settings_accent_rgb(index - 2)[0] : 0; }
int sb_settings_swatch_selected(void) {
  const char *value = store_get("accent", "logo");
  for (int i = 0; i < N(ACCENTS); i++) if (!strcmp(value, ACCENTS[i].v)) return i;
  return -1;
}
void sb_settings_select_swatch(int index) {
  if (SCR != SCR_SET || S.page != P_LOOK || index < 0 || index >= N(ACCENTS) || index == sb_settings_swatch_selected()) return;
  swatch_act(index, 0);
  pplat_haptic_k(HK_TICK, 0.5f);
}
int sb_settings_highlight_row(void) {
  if (S.page != P_ROWS || !arWant[0]) return -1;
  int row = -1;
  for (int i = 0; i < arN; i++) if (!strcmp(ar_title(&arS[i]), arWant)) { row = i; break; }
  arWant[0] = 0;
  return row;
}
void sb_settings_move(int from, int to) {
  if (SCR != SCR_SET || S.page != P_ROWS || from < 0 || to < 0 || from >= arN || to >= arN || from == to) return;
  HomeSlot moved = arS[from];
  if (from < to) memmove(&arS[from], &arS[from + 1], (size_t)(to - from) * sizeof moved);
  else memmove(&arS[to + 1], &arS[to], (size_t)(from - to) * sizeof moved);
  arS[to] = moved;
  ar_save();
  pplat_haptic_k(HK_TICK, 0.6f);
}
int sb_settings_is_arranging(void) { return SCR == SCR_SET && S.page == P_ROWS; }

int sb_settings_page(void) {
  if (SCR != SCR_SET) return -1;
  if (nativeDialog) return nativeDialog;
  switch (S.page) {
    case P_AUDIO: return P_PLAY;
    case P_MAIN: case P_PLAY: case P_LANG: case P_ADDONS: case P_ABOUT:
    case P_DL: case P_TRAKT: case P_PROF: case P_LOOK: case P_SUBS: case P_ROWS: return S.page;
    default: return -1;
  }
}
const char *sb_settings_title(int page) {
  static const char *titles[P_N] = { "Settings", "Playback", "Subtitles", "Audio", "Appearance", "Language",
    "Addons", "About", "Downloads", "Trakt", "Profiles", "Arrange rows" };
  static const char *dialogs[] = { "Add an addon", "Addons", "Play with", "Delete all downloads",
    "Share logs", "What\xe2\x80\x99s new" };
  if (page >= P_N && page - P_N < N(dialogs)) return T(dialogs[page - P_N]);
  return page >= 0 && page < P_N ? T(titles[page]) : "";
}
void sb_settings_snapshot(int page, SBPanelEmit emit, void *context) {
  if (page != sb_settings_page()) return;
  SettingsRows rows = { emit, context };
  if (page >= P_N) { panel_dialog(rows, page); return; }
  switch (page) {
    case P_MAIN: panel_main(rows); break;
    case P_PLAY: panel_playback(rows); break;
    case P_LANG: panel_language(rows); break;
    case P_ADDONS: panel_addons(rows); break;
    case P_ABOUT: panel_about(rows); break;
    case P_DL: panel_downloads(rows); break;
    case P_TRAKT: panel_trakt(rows); break;
    case P_PROF: panel_profiles(rows); break;
    case P_LOOK: panel_appearance(rows); break;
    case P_SUBS: panel_subtitles(rows); break;
    case P_ROWS: panel_rows(rows); break;
  }
}
void sb_settings_write(const char *key, const char *value, int toggle) {
  if (sb_settings_page() < 0) return;
  if (toggle) switch_set(key, !strcmp(value, "true"));
  else {
    choice_set(key, value);
    if (!strncmp(key, "dl", 2)) pplat_haptic();
  }
}
const char *sb_settings_storage_path(void) {
  if (sb_settings_page() != P_DL) return "";
  const char *directory = store_get("dlDir", "");
  return *directory ? directory : store_data_dir();
}
long long sb_settings_download_bytes(void) { return ph_dl_bytes(); }

int sb_settings_row_artwork(int row, int index, char *url, size_t capacity) {
  if (!capacity || !sb_settings_is_arranging() || row < 0 || row >= arN || index < 0 || index >= 6) return 0;
  const HomeSlot *slot = &arS[row];
  const Item *items;
  int ph_home_slot_items(int kind, const char *key, const Item **items);
  int count = ph_home_slot_items(slot->kind, slot->key, &items);
  if (!items || index >= count) return 0;
  if (slot->kind == 2) snprintf(url, capacity, "%s", items[index].poster);
  else sb_poster_of(&items[index], url, capacity);
  return 1;
}
