#ifndef SB_IOS_NATIVE_CAST_H
#define SB_IOS_NATIVE_CAST_H
#include "native_panels.h"

enum { SB_CAST_PAD_CODE, SB_CAST_PAD_PIN, SB_CAST_PAD_IP, SB_CAST_PAD_HEX };
enum { SB_CAST_REFRESH, SB_CAST_ADD_ADDRESS, SB_CAST_CANCEL_ADDRESS, SB_CAST_DIGIT, SB_CAST_DEVICE, SB_CAST_DISCONNECT,
       SB_CAST_REMOTE_PAGE, SB_CAST_TOGGLE, SB_CAST_JUMP, SB_CAST_STOP, SB_CAST_SYNC, SB_CAST_DELAY, SB_CAST_CHANNEL };
typedef struct { int mode, scanning, blocked, wrong, locked, sent; } SBCastDiscovery;
typedef struct {
  const char *name, *title, *artwork, *logo, *description, *channel, *stream, *peers, *sync_status;
  double position, duration;
  unsigned generation;
  int active, page, idle, playing, loading, error, live, channels, tracks, delay, can_sync, syncing, previews;
} SBCastRemote;

SBCastDiscovery sb_cast_discovery_state(unsigned session, char *code, size_t capacity);
void sb_cast_discovery_rows(unsigned session, SBPanelEmit emit, void *context);
SBCastRemote sb_cast_remote_state(unsigned session);
void sb_cast_remote_rows(unsigned session, SBPanelEmit emit, void *context);
void sb_cast_sheet_action(unsigned session, int action, int argument);
void sb_cast_remote_seek(unsigned session, unsigned generation, double position);
void sb_cast_remote_track(unsigned session, unsigned generation, const char *id);
void sb_cast_remote_style(unsigned session, const char *key, int value);
#endif
