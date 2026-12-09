int sb_profiles_editor_active(void) { return W.open && app_overlay == &page; }
unsigned sb_profiles_editor_session(void) { return editor_session; }
static int profile_session(unsigned session) { return sb_profiles_editor_active() && session == editor_session; }

SBProfilesEditor sb_profiles_editor_state(unsigned session) {
  if (!profile_session(session)) return (SBProfilesEditor){0};
  const Profile *pin = profiles_get(W.pinFor == PIN_SET ? W.edId : W.pinId);
  static char pin_name[64];
  profiles_short(pin ? pin->name : "", pin_name, sizeof pin_name);
  return (SBProfilesEditor){ .name = W.name, .pin_name = pin_name, .seed = W.seed,
    .pin_seed = pin ? pin->seed : 0, .pin_col = pin ? pin->pal : 0, .failures = pin_failures,
    .mode = W.mode, .returning = W.from || W.mode != M_PICK, .closing = W.closing, .switching = W.chosen[0] != 0,
    .is_new = W.isNew, .locked = !W.isNew && profiles_locked(W.edId),
    .can_delete = !W.isNew && W.edId[0] && strcmp(W.edId, PROF_MAIN), .palette = W.pal, .digits = W.nd,
    .seconds = W.mode == M_PIN && W.pinFor != PIN_SET ? (int)ceil(profiles_pin_wait()) : 0,
    .can_add = profiles_count() < PROF_MAX };
}

void sb_profiles_editor_tiles(unsigned session, SBProfileEmit emit, void *context) {
  if (!profile_session(session) || !emit || W.mode != M_PICK) return;
  for (int i = 0; i < profiles_count(); ++i) {
    const Profile *p = profiles_at(i);
    if (!p) continue;
    char name[64];
    profiles_short(p->name, name, sizeof name);
    emit(context, &(SBProfileTile){ .id = p->id, .name = name, .seed = p->seed, .palette = p->pal,
      .active = !strcmp(p->id, profiles_active()), .locked = profiles_locked(p->id) });
  }
}

void sb_profiles_editor_name(unsigned session, const char *name) {
  if (profile_session(session) && W.mode == M_EDIT && !W.closing) profiles_short(name, W.name, sizeof W.name);
}

const char *sb_profiles_editor_name_label(void) { return name_word(); }

void sb_profiles_editor_action(unsigned session, int action, int value, const char *id) {
  if (!profile_session(session) || W.closing || W.chosen[0]) return;
  if (action == SB_PROFILE_BACK) { p_key(K_BACK); return; }
  if (W.mode == M_PICK) {
    if (action == SB_PROFILE_ADD && profiles_count() < PROF_MAX) { edit_open(NULL); return; }
    const Profile *p = id && *id ? profiles_get(id) : NULL;
    if (!p || p->del) return;
    if (action == SB_PROFILE_MANAGE) hold_edit(p->id);
    if (action == SB_PROFILE_CHOOSE) {
      if (profiles_locked(p->id) && strcmp(p->id, profiles_active())) pin_open(p->id, PIN_CHOOSE);
      else choose(p->id, 0, 0, 0);
    }
  } else if (W.mode == M_PIN) {
    if (action == SB_PROFILE_DIGIT && value >= 0 && value <= 10) pin_key(value, 0);
  } else if (W.mode == M_EDIT) {
    switch (action) {
      case SB_PROFILE_SAVE: ed_back(0, 0); break;
      case SB_PROFILE_NAME_DONE: ed_save_name(); break;
      case SB_PROFILE_FACE: if (value >= 0 && value < FACE_STARTERS) ed_face(value, 0); break;
      case SB_PROFILE_COLOR: if (value >= 0 && value < FACE_PALETTES) ed_pal(value, 0); break;
      case SB_PROFILE_LOCK: if (!W.isNew) ed_lock(0, 0); break;
      case SB_PROFILE_DELETE:
        if (W.isNew || !W.edId[0] || !strcmp(W.edId, PROF_MAIN)) break;
        if (profiles_delete(W.edId)) fprintf(stderr, "[whos] deleted %s\n", W.edId);
        pplat_haptic_k(HK_POP, 1);
        W.edId[0] = 0;
        if (W.edFrom) close_page(); else set_mode(M_PICK);
        break;
    }
  }
}

int sb_profiles_face_count(void) { return FACE_STARTERS; }
int sb_profiles_palette_count(void) { return FACE_PALETTES; }
uint32_t sb_profiles_palette(int index) { uint32_t color; face_colors(index, &color, NULL); return color; }
