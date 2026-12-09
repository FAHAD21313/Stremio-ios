int sb_title_active(void) {
  return SCR == SCR_DETAIL && (!app_overlay || sb_native_sheet_over_page() || sb_card_menu_active());
}

static int title_session(unsigned session) { return SCR == SCR_DETAIL && D.gen == session; }

SBTitleState sb_title_state(char *background, char *logo, size_t capacity) {
  const char *image = sb_bg_mid(&D.it, background, capacity);
  if (image != background) snprintf(background, capacity, "%s", image ? image : "");
  image = sb_logo_of(&D.it, logo, capacity);
  if (image != logo) snprintf(logo, capacity, "%s", image ? image : "");
  const int mark = taste_mark(D.it.id);
  CwInfo resume = {0};
  const int resuming = lib_cw_info(&D.it, &resume) && resume.pct > 0.01f &&
    js_num(js_obj(lib_get(D.it.id), "state"), "timeOffset", 0) > 60000;
  const int collection_known = CL.gen == D.gen && CL.key[0];
  return (SBTitleState){
    .title = D.it.name, .description = D.it.description, .facts = D.it.metaLine, .genres = D.meta ? D.genres : "",
    .award = D.meta ? D.facts[0] : "", .country = D.meta ? D.facts[1] : "", .collection = collection_known ? CL.line : "",
    .rating = D.meta ? D.rate.rating : "", .mark = taste_mark_name(mark), .session = D.gen, .ready = D.gotMeta,
    .resume = resuming, .best = best_on(), .trailer = !D.gotMeta || trailer_available(D.meta, D.it.id),
    .in_library = lib_has(D.it.id), .watched = lib_is_marked_watched(&D.it),
    .show_mark = SB_TASTE_MARKS && !strncmp(D.it.id, "tt", 2), .marked = mark != TASTE_NONE,
    .imdb = sb_is_imdb(D.it.id), .cast_count = D.ncast, .season_count = D.ns, .season = D.cur,
    .episode_count = D.cur >= 0 && D.cur < D.ns ? D.seasons[D.cur].n : 0,
    .progress = resume.pct, .minutes_left = resume.leftMin, .scroll_offset = D.v.pos
  };
}

int sb_title_season(unsigned session, int index, int *number) {
  if (!title_session(session) || index < 0 || index >= D.ns) return 0;
  *number = D.seasons[index].sn;
  return 1;
}

static int native_episode_index(int season, int index) {
  if (season < 0 || season >= D.ns || index < 0 || index >= D.seasons[season].n) return -1;
  return D.seasons[season].first + index;
}

int sb_title_episode(unsigned session, int season, int index, SBTitleEpisode *episode) {
  if (!title_session(session)) return 0;
  const int key = native_episode_index(season, index);
  if (key < 0) return 0;
  const Ep *ep = &D.eps[key];
  const int hidden = ep_hid(key);
  CwInfo resume = {0};
  lib_cw_info(&D.it, &resume);
  *episode = (SBTitleEpisode){
    .name = ep->name, .date = ep->date, .description = hidden && spoil_mode() == 2 ? "" : ep->ov,
    .still = ep->thumb, .number = ep->ep, .season = ep->sn, .hidden = hidden, .upcoming = ep_unaired(key),
    .watched = D.watched && D.watched[key], .resume = !strcmp(resume.vid, ep->id) ? resume.pct : 0
  };
  episode->download = ph_dl_state(D.it.id, ep->id, &episode->download_progress);
  return 1;
}

int sb_title_cast(unsigned session, int index, SBTitleCast *person) {
  if (!title_session(session) || index < 0 || index >= D.ncast) return 0;
  *person = (SBTitleCast){ D.cast[index], D.role[index], D.face[index] };
  return 1;
}

void sb_title_action(unsigned session, int season, int index, int action) {
  if (!title_session(session) || !sb_title_active()) return;
  app_touch();
  switch (action) {
    case SB_TITLE_PLAY: {
      int at = place_k();
      if (resumes(at >= 0 ? D.eps[at].id : D.it.id)) resume_act(0, 0);
      else title_play(0, 0);
      break;
    }
    case SB_TITLE_STREAMS:
      if (D.gotMeta) open_streams_for_play();
      break;
    case SB_TITLE_DOWNLOAD: dl_act(0, 0); break;
    case SB_TITLE_DOWNLOAD_STREAMS: dl_streams(); break;
    case SB_TITLE_LIBRARY: list_act(0, 0); break;
    case SB_TITLE_TRAILER: trailer_act(0, 0); break;
    case SB_TITLE_WATCHED: seen_act(0, 0); break;
    case SB_TITLE_MARK: mark_act(0, 0); break;
    case SB_TITLE_COLLECTION: if (CL.gen == D.gen) coll_open(0, 0); break;
    case SB_TITLE_SIMILAR: similar_act(0, 0); break;
    case SB_TITLE_IMDB: if (sb_is_imdb(D.it.id)) reviews_act(0, 0); break;
    case SB_TITLE_CAST_MEMBER: face_act(index, 0); break;
    case SB_TITLE_SEASON: season_pick(index); break;
    case SB_TITLE_EPISODE:
    case SB_TITLE_EPISODE_STREAMS:
    case SB_TITLE_EPISODE_DOWNLOAD: {
      const int key = native_episode_index(season, index);
      if (key < 0) return;
      if (action == SB_TITLE_EPISODE) ep_act(key, 0);
      else if (action == SB_TITLE_EPISODE_DOWNLOAD) ep_dl(key, 0);
      else {
        char name[300];
        ep_name(key, name, sizeof name);
        ph_streams_pick(&D.it, D.eps[key].id, name);
      }
      break;
    }
  }
}

int sb_title_take_reviews_jump(unsigned session) {
  if (!title_session(session) || !toRev) return 0;
  toRev = 0;
  return 1;
}

void sb_title_set_scroll(unsigned session, float offset) {
  if (title_session(session) && isfinite(offset)) D.v.pos = offset > 0 ? offset : 0;
}

SBTitleReviews sb_title_reviews(unsigned session) {
  if (!title_session(session)) return (SBTitleReviews){0};
  const Reviews *reviews = reviews_get(D.it.type, D.it.id, 0, 0);
  SBTitleReviews result = {
    .source = reviews->scoreSrc, .revision = reviews->ver, .pending = reviews->pending, .votes = reviews->votes,
    .sources = reviews->ntiles, .comments = reviews->nc, .has_distribution = reviews->hasDist, .score = reviews->score
  };
  memcpy(result.distribution, reviews->dist, sizeof result.distribution);
  return result;
}

int sb_title_review_source(unsigned session, unsigned revision, int index, SBTitleReviewSource *source) {
  if (!title_session(session)) return 0;
  const Reviews *reviews = reviews_get(D.it.type, D.it.id, 0, 0);
  if (revision != reviews->ver || index < 0 || index >= reviews->ntiles) return 0;
  *source = (SBTitleReviewSource){ reviews->tiles[index].src, reviews->tiles[index].val };
  return 1;
}

int sb_title_review_comment(unsigned session, unsigned revision, int index, SBTitleComment *comment) {
  if (!title_session(session)) return 0;
  const Reviews *reviews = reviews_get(D.it.type, D.it.id, 0, 0);
  if (revision != reviews->ver || index < 0 || index >= reviews->nc) return 0;
  const RevComment *review = &reviews->c[index];
  *comment = (SBTitleComment){ review->user, review->from, review->text, review->days, review->score, review->spoiler };
  return 1;
}
