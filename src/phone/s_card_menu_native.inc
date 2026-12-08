/* Keep the shared action policy and C item ownership. UIKit renders the menu for iOS. */
static Screen native_card_menu;
static Screen *native_card_menu_behind;
static Scr native_card_menu_origin;
static SBCardMenuInfo native_card_anchor;
static unsigned native_card_menu_revision;

int sb_card_menu_active(void) {
  if (app_overlay != &native_card_menu) return 0;
  if (SCR == native_card_menu_origin && !player_shown()) return 1;
  app_overlay = NULL;
  native_card_menu_behind = NULL;
  return 0;
}
int sb_card_menu_over_search(void) {
  extern Screen searchLayer;
  return sb_card_menu_active() && native_card_menu_behind == &searchLayer;
}
void sb_card_menu_close(void) {
  if (app_overlay != &native_card_menu) return;
  app_overlay = SCR == native_card_menu_origin ? native_card_menu_behind : NULL;
  native_card_menu_behind = NULL;
}
static int native_card_menu_key(int key) {
  if (key == K_BACK) sb_card_menu_close();
  return 1;
}
static Screen native_card_menu = { .key = native_card_menu_key };

static void show_card_menu(void) {
  extern Screen searchLayer;
  if (app_overlay && app_overlay != &searchLayer) return;
  native_card_menu_origin = SCR;
  native_card_menu_behind = app_overlay;
  native_card_menu_revision++;
  native_card_anchor = (SBCardMenuInfo){0};
  extern float phHeldR[5];
  unsigned app_frame_no(void);
  if (phHeldR[2] > 4 && app_frame_no() - (unsigned)phHeldR[4] < 4) {
    native_card_anchor.has_anchor = 1;
    native_card_anchor.x = phHeldR[0] / SB_W;
    native_card_anchor.y = phHeldR[1] / SB_H;
    native_card_anchor.width = phHeldR[2] / SB_W;
    native_card_anchor.height = phHeldR[3] / SB_H;
  }
  ph_press_cancel();
  app_overlay = &native_card_menu;
}
SBCardMenuInfo sb_card_menu_info(char *facts, size_t facts_capacity, char *art, size_t art_capacity) {
  SBCardMenuInfo info = native_card_anchor;
  info.revision = native_card_menu_revision;
  info.title = M.it.name;
  info.episode = M.it.epName;
  info.rating = mAge;
  const cJSON *meta = sb_meta_cached(M.it.type, M.it.id);
  info.description = M.it.description[0] ? M.it.description : js_str(meta, "description", "");
  if (meta && !M.it.metaLine[0]) sb_meta_line(meta, facts, facts_capacity);
  else snprintf(facts, facts_capacity, "%s", M.it.metaLine);
  sb_poster_of(&M.it, art, art_capacity);
  return info;
}

#define CARD_MARK_ACTION 100
static void native_card_row(SBPanelEmit emit, void *context, const char *title, const char *symbol, int action, int flags) {
  emit(context, &(SBPanelRow){.kind = SB_PANEL_LINK, .flags = flags | SB_PANEL_ACTION_ID, .title = title, .symbol = symbol, .argument = action});
}
void sb_card_menu_snapshot(unsigned revision, SBPanelEmit emit, void *context) {
  if (!sb_card_menu_active() || revision != native_card_menu_revision) return;
  static const char *symbols[] = {
    [A_PLAY] = "play.fill", [A_RESTART] = "gobackward", [A_DETAILS] = "info.circle", [A_LIB] = "books.vertical",
    [A_SEEN] = "eye", [A_TRAILER] = "film", [A_STREAMS] = "list.bullet", [A_REVIEWS] = "text.bubble",
    [A_PICK] = "list.bullet", [A_DL] = "arrow.down.to.line", [A_DISMISS] = "xmark.circle",
    [A_CHPLAY] = "play.fill", [A_CHSTREAMS] = "list.bullet", [A_CHPIN] = "star", [A_CHFORGET] = "eye.slash",
    [A_NEWWIN] = "macwindow.on.rectangle", [A_MORE] = "square.grid.2x2",
  };
  for (int i = 0; i < M.n; i++) {
    const int what = M.a[i].what;
    if (what == A_MARKS) {
      static const int marks[] = {TASTE_LOVE, TASTE_LIKE, TASTE_NO};
      static const char *icons[] = {"heart", "hand.thumbsup", "hand.thumbsdown"};
      const int current = taste_mark(M.it.id);
      emit(context, &(SBPanelRow){.kind = SB_PANEL_SECTION});
      for (int mark = 0; mark < 3; mark++) {
        const int selected = current == marks[mark];
        native_card_row(emit, context, taste_mark_name(marks[mark]), icons[mark], CARD_MARK_ACTION + marks[mark],
                        SB_PANEL_CHECK | (selected ? SB_PANEL_SELECTED : 0));
      }
      emit(context, &(SBPanelRow){.kind = SB_PANEL_SECTION});
    } else {
      const int destructive = (what == A_LIB && lib_has(M.it.id)) || what == A_DISMISS;
      native_card_row(emit, context, M.a[i].label, symbols[what], i, destructive ? SB_PANEL_DESTRUCTIVE : 0);
    }
  }
}
void sb_card_menu_pick(unsigned revision, int action) {
  if (!sb_card_menu_active() || revision != native_card_menu_revision) return;
  int mark = action >= CARD_MARK_ACTION ? action - CARD_MARK_ACTION : TASTE_NONE;
  if (mark != TASTE_NONE && mark != TASTE_LOVE && mark != TASTE_LIKE && mark != TASTE_NO) return;
  if (mark == TASTE_NONE && (action < 0 || action >= M.n || M.a[action].what == A_MARKS)) return;
  int has_marks = 0;
  if (mark != TASTE_NONE) for (int i = 0; i < M.n; i++) if (M.a[i].what == A_MARKS) has_marks = 1;
  if (mark != TASTE_NONE && !has_marks) return;
  if (sb_card_menu_over_search()) sb_search_resume_after_action();
  app_overlay = NULL;
  native_card_menu_behind = NULL;
  app_touch();
  if (mark != TASTE_NONE) mark_perform(mark);
  else m_perform(M.a[action].what);
}
