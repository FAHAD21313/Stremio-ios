const char *sb_dialog_title(int kind) {
  switch (kind) {
    case SB_SHEET_CHOICES: return sb_choice_title();
    case SB_SHEET_WHATS_NEW: return T("What\xe2\x80\x99s new");
    case SB_SHEET_SUPPORT: return T("Enjoying Stremio Origin?");
    case SB_SHEET_CRASH: return T("Stremio Origin closed unexpectedly");
    default: return "";
  }
}

static void dialog_row(SBPanelEmit emit, void *context, const char *title, const char *symbol,
                       SBPanelAction action, int argument, int flags) {
  emit(context, &(SBPanelRow){ .kind = action ? SB_PANEL_LINK : SB_PANEL_TEXT, .title = T(title), .symbol = symbol,
                               .action = action, .argument = argument, .flags = flags });
}

void sb_dialog_snapshot(unsigned session, SBPanelEmit emit, void *context) {
  if (!emit || session != sb_native_sheet_session()) return;
  switch (sb_native_sheet_kind()) {
    case SB_SHEET_CHOICES:
      sb_choice_snapshot(emit, context);
      break;
    case SB_SHEET_WHATS_NEW:
      ph_whatsnew_native_rows(emit, context);
      emit(context, &(SBPanelRow){ .kind = SB_PANEL_SECTION });
      if (welcome_support_url()[0]) dialog_row(emit, context, "Support", "heart", wn_url, 0, 0);
      if (welcome_github_url()[0]) dialog_row(emit, context, "Star on GitHub", "star", wn_url, 1, 0);
      dialog_row(emit, context, "Continue", "arrow.forward", wn_ok, 0, 0);
      break;
    case SB_SHEET_SUPPORT:
      dialog_row(emit, context, "One person makes it in their spare time. Support or a star keeps it going.", NULL, NULL, 0, 0);
      if (welcome_support_url()[0]) dialog_row(emit, context, "Support on Ko-fi", "heart", sup_link, 0, 0);
      if (welcome_github_url()[0]) dialog_row(emit, context, "Star on GitHub", "star", sup_link, 1, 0);
      dialog_row(emit, context, "Maybe later", NULL, sup_pick, 0, 0);
      dialog_row(emit, context, "Don't show again", NULL, sup_pick, 1, 0);
      break;
    case SB_SHEET_CRASH:
      dialog_row(emit, context, "Send crash reports by themselves? Only what led to the crash, sealed so only the developer can read it, and deleted after 30 days.", NULL, NULL, 0, 0);
      dialog_row(emit, context, "Send reports", "paperplane", cr_pick, 1, 0);
      dialog_row(emit, context, "Not now", NULL, cr_pick, 0, 0);
      dialog_row(emit, context, "Never ask again", NULL, cr_pick, -1, 0);
      break;
  }
}
