#ifndef SB_IOS_NATIVE_TITLE_H
#define SB_IOS_NATIVE_TITLE_H
#include <stddef.h>

enum {
  SB_TITLE_PLAY, SB_TITLE_STREAMS, SB_TITLE_DOWNLOAD, SB_TITLE_DOWNLOAD_STREAMS, SB_TITLE_LIBRARY,
  SB_TITLE_TRAILER, SB_TITLE_WATCHED, SB_TITLE_MARK, SB_TITLE_COLLECTION, SB_TITLE_SIMILAR, SB_TITLE_IMDB,
  SB_TITLE_CAST_MEMBER, SB_TITLE_SEASON, SB_TITLE_EPISODE, SB_TITLE_EPISODE_STREAMS, SB_TITLE_EPISODE_DOWNLOAD
};

typedef struct {
  const char *title, *description, *facts, *genres, *award, *country, *collection, *rating, *mark;
  unsigned session;
  int ready, resume, best, trailer, in_library, watched, show_mark, marked, imdb;
  int cast_count, season_count, season, episode_count;
  float progress, minutes_left, scroll_offset;
} SBTitleState;

typedef struct {
  const char *name, *date, *description, *still;
  int number, season, hidden, upcoming, watched, download;
  float resume, download_progress;
} SBTitleEpisode;

typedef struct { const char *name, *role, *photo; } SBTitleCast;

typedef struct {
  const char *source;
  unsigned revision;
  int pending, votes, sources, comments, has_distribution, distribution[10];
  float score;
} SBTitleReviews;

typedef struct { const char *source, *value; } SBTitleReviewSource;
typedef struct { const char *author, *source, *body; int days, score, spoiler; } SBTitleComment;

int sb_title_active(void);
SBTitleState sb_title_state(char *background, char *logo, size_t capacity);
int sb_title_season(unsigned session, int index, int *number);
int sb_title_episode(unsigned session, int season, int index, SBTitleEpisode *episode);
int sb_title_cast(unsigned session, int index, SBTitleCast *person);
void sb_title_action(unsigned session, int season, int index, int action);
int sb_title_take_reviews_jump(unsigned session);
void sb_title_set_scroll(unsigned session, float offset);
SBTitleReviews sb_title_reviews(unsigned session);
int sb_title_review_source(unsigned session, unsigned revision, int index, SBTitleReviewSource *source);
int sb_title_review_comment(unsigned session, unsigned revision, int index, SBTitleComment *comment);
int ios_title_visible(void);
void ios_title_scroll_top(void);

#endif
