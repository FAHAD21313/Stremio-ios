int sb_guide_active(void) {
  return W.open && !W.closing && (app_overlay == &card || sb_native_qr_over(&card));
}

SBNativeGuide sb_guide_snapshot(SBPanelEmit emit, void *context) {
  if (!sb_guide_active() || W.cur < 0 || W.cur >= W.n) return (SBNativeGuide){0};
  const Page *page = &W.p[W.cur];
  const char *title = T(page->title), *lead = T(page->lead);
  if (page->pv == PV_KEYS) { title = T("Navigation"); lead = ""; }
  if (page->pv == PV_CUSTOM) lead = T("Arrange rows");
  if (page->pv == PV_HOLD) { title = T("Hold for options"); lead = ""; }
  static char eyebrow[160]; step_label(W.cur, eyebrow, sizeof eyebrow);
  const Item *art = nsi ? &SI[(W.cur + W.step) % nsi] : NULL;
  const char *support = W.tipWant ? welcome_github_url() : welcome_support_url();
  if (emit && page->pv == PV_NEWS) {
    for (int i = 0; i < W.nnews; ++i) emit(context, &(SBPanelRow){ .kind = SB_PANEL_TEXT, .title = T(W.news[i].t), .detail = T(W.news[i].x), .symbol = W.news[i].ic });
    if (W.note[0]) emit(context, &(SBPanelRow){ .kind = SB_PANEL_TEXT, .title = T(W.note) });
  } else if (emit) {
    static const char *navigation[] = { "Settings", "Search", "Home", "Back" };
    for (int i = 0; i < page->nb; ++i) {
      const char *word = page->pv == PV_KEYS ? navigation[i] : page->b[i];
      if (page->pv == PV_CUSTOM && i == 0) word = "Arrange rows";
      if (page->pv == PV_CUSTOM && i == 1) word = "Subtitles";
      if (page->pv == PV_CUSTOM && i == 2) word = "Settings";
      emit(context, &(SBPanelRow){ .kind = SB_PANEL_LINK, .title = T(word), .argument = i, .symbol = page->ic[i],
        .flags = (i == W.step ? SB_PANEL_SELECTED : 0) | (page->ctl && i == page->nb - 1 ? SB_PANEL_ACTION_ID : 0) });
    }
  }
  return (SBNativeGuide){ .title = title, .eyebrow = eyebrow, .lead = lead, .artwork = art ? art->background : "",
    .logo = art ? art->logo : "", .speed = W.speedFail ? W.speed : "", .support = T(W.smsg), .support_url = support,
    .active = 1, .page = W.cur, .pages = W.n, .step = W.step, .category = page->pv, .best = best_on(),
    .checking = best_speed_busy(), .version_card = page->pv == PV_NEWS, .code = at_codes() ? 1 + W.tipWant : 0 };
}

void sb_guide_action(int action, int step) {
  if (!sb_guide_active() || app_overlay != &card) return;
  switch (action) {
    case SB_GUIDE_PREVIOUS: if (W.cur > 0) go(W.cur - 1, 0); break;
    case SB_GUIDE_NEXT_PAGE: if (W.cur + 1 < W.n) go(W.cur + 1, 0); else close_guide(); break;
    case SB_GUIDE_STEP:
      if (step < 0) next();
      else if (step < W.p[W.cur].nb) {
        go(W.cur, step);
        if (at_keys() || (at_ctl() && !best_on())) next();
      }
      break;
    case SB_GUIDE_SKIP: close_guide(); break;
    case SB_GUIDE_SUPPORT: case SB_GUIDE_GITHUB: {
      extern int pplat_open_url(const char *url);
      const char *url = action == SB_GUIDE_SUPPORT ? welcome_support_url() : welcome_github_url();
      if (url && *url && !pplat_open_url(url)) toast(url, 2800, NULL);
      break;
    }
  }
}
