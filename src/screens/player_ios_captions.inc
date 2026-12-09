#include "phone/ios/native_captions.h"

static void caption_text(SBPlayerCaptionEmit emit, void *context, const char *raw, const MkvLine *line,
                         float x, float y, float room, const SubStyle *style) {
  char text[4096];
  sub_plain(raw, text, sizeof text);
  if (!text[0]) return;
  int arabic = 0;
  for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
    if (*p >= 0xd8 && *p <= 0xdb && (p[1] & 0xc0) == 0x80) { arabic = 1; break; }
  }
  SBPlayerCaption caption = {
    .kind = SB_CAPTION_TEXT, .text = text, .font = sb_subtitle_font_file(arabic),
    .x = x / SB_W, .y = y / SB_H, .w = room / SB_W,
    .alignment = line && line->an ? line->an : 2,
    .italic = line && line->italic, .bold = line && line->bold,
    .color = line && line->color ? 0xff000000u | line->color : style->col,
    .outline = style->ol, .font_size = (float)style->px / SB_H, .background = style->bo
  };
  emit(context, &caption);
}

static void caption_bitmap(const PicFrame *frame, SBPlayerCaptionEmit emit, void *context) {
  if (!frame || frame->cw <= 0 || frame->ch <= 0) return;
  extern float ph_vid_rect[4];
  float x = ph_vid_rect[2] > 1 ? ph_vid_rect[0] : 0;
  float y = ph_vid_rect[3] > 1 ? ph_vid_rect[1] : 0;
  float w = ph_vid_rect[2] > 1 ? ph_vid_rect[2] : SB_W;
  float h = ph_vid_rect[3] > 1 ? ph_vid_rect[3] : SB_H;
  float sx = w / frame->cw, sy = h / frame->ch;
  if (frame->cw >= 1280) {
    sx = sy = fminf(sx, sy);
    x += (w - sx * frame->cw) / 2;
    y += (h - sy * frame->ch) / 2;
  }
  for (int i = 0; i < frame->n && i < PIC_MAXR; i++) {
    const PicRect *rect = &frame->r[i];
    SBPlayerCaption caption = {
      .kind = SB_CAPTION_RGBA, .bitmap_id = ((uint64_t)frame->id << 32) | (uint32_t)i,
      .width = rect->w, .height = rect->h, .pixels = rect->rgba,
      .x = (x + rect->x * sx) / SB_W, .y = (y + rect->y * sy) / SB_H,
      .w = rect->w * sx / SB_W, .h = rect->h * sy / SB_H
    };
    emit(context, &caption);
  }
}

void sb_player_captions(int controls, SBPlayerCaptionEmit emit, void *context) {
  if (!emit || !P.open || !P.live || P.closing) return;
  extern float phone_sub_sample_k(void), phone_subs_dx(void), phone_subs_room(void);
  extern void phone_subs_ass_fit(float *, float *);
  const SubStyle *style = sub_style();
  const float sample = player_shown() ? phone_sub_sample_k() : 0;
  if (asssubs_on()) {
    asssubs_sample(sample > 0.01f);
    if (asssubs_ready()) {
      float scale = 1, offset = 0;
      if (player_shown()) phone_subs_ass_fit(&scale, &offset);
      sb_ass_captions(scale, offset / SB_W, emit, context);
      return;
    }
  }
  const double time = video_time() - P.subDelay;
  if (picsubs_on()) {
    caption_bitmap(picsubs_frame(time), emit, context);
    return;
  }
  const float center = SB_W / 2 + (player_shown() ? phone_subs_dx() : 0);
  const float room = player_shown() ? phone_subs_room() : SB_W - 80;
  float baseline = player_shown() ? SB_H - P.subB.v : SB_H - fmaxf(controls ? SB_H * 0.19f : 0, pos_pct() * SB_H / 100);
  int count = 0;
  if (!strncmp(P.curSub, "emb:", 4) && SL.mkv && !SL.tv && mkv) {
    MkvLine lines[8];
    char buffer[4096];
    const int track = atoi(P.curSub + 4);
    int flat = 0;
    for (int i = 0; i < P.nEmb && i < 16; i++) if (P.emb[i].idx == track) flat = embKind[i] == 2;
    count = mkv_lines_at(mkv, track, time, lines, 8, buffer, sizeof buffer);
    for (int i = count - 1; i >= 0; i--) {
      MkvLine line = lines[i];
      if (flat) { line.an = 2; line.x = line.y = -1; line.color = 0; }
      int align = line.an ? line.an : 2;
      float x = align % 3 == 1 ? center - room / 2 : align % 3 == 0 ? center + room / 2 : center;
      float y = align >= 7 ? 70 : align >= 4 ? SB_H / 2 : baseline;
      if (line.x >= 0 && line.y >= 0) { x = line.x * SB_W / 100; y = line.y * SB_H / 100; }
      caption_text(emit, context, line.t, &line, x, y, room, style);
      if (align < 4 && line.y < 0) {
        baseline -= style->px * 1.35f;
        for (const char *ch = line.t; *ch; ch++) if (*ch == '\n') baseline -= style->px * 1.35f;
      }
    }
  } else if (P.ncues && strncmp(P.curSub, "emb", 3)) {
    const Cue *cues[2];
    count = shown_cues(time, cue_ix(), cues);
    if (count) {
      char text[4096];
      if (count == 2) snprintf(text, sizeof text, "%s\n%s", cues[0]->t, cues[1]->t);
      else snprintf(text, sizeof text, "%s", cues[0]->t);
      caption_text(emit, context, text, NULL, center, baseline, room, style);
    }
  }
  if (!count && sample > 0.01f && player_sub_scope() != 2) {
    const char *example = sub_is_arabic() ? "ستظهر الترجمة هنا" : T("Subtitles appear here");
    caption_text(emit, context, example, NULL, center, baseline, room, style);
  }
}
