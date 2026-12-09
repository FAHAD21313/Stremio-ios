#ifndef SB_IOS_NATIVE_PROFILES_H
#define SB_IOS_NATIVE_PROFILES_H
#include <stdint.h>

enum { SB_PROFILE_PICK, SB_PROFILE_PIN, SB_PROFILE_EDIT };
enum { SB_PROFILE_CHOOSE, SB_PROFILE_MANAGE, SB_PROFILE_ADD, SB_PROFILE_BACK, SB_PROFILE_SAVE,
       SB_PROFILE_DIGIT, SB_PROFILE_FACE, SB_PROFILE_COLOR, SB_PROFILE_LOCK, SB_PROFILE_DELETE, SB_PROFILE_NAME_DONE };

typedef struct {
  const char *name, *pin_name;
  uint32_t seed, pin_seed, failures;
  int mode, returning, closing, switching, is_new, locked, can_delete, pin_col, palette, digits, seconds, can_add;
} SBProfilesEditor;
typedef struct {
  const char *id, *name;
  uint32_t seed;
  int palette, active, locked;
} SBProfileTile;
typedef void (*SBProfileEmit)(void *, const SBProfileTile *);
int sb_profiles_editor_active(void);
unsigned sb_profiles_editor_session(void);
SBProfilesEditor sb_profiles_editor_state(unsigned session);
void sb_profiles_editor_tiles(unsigned session, SBProfileEmit emit, void *context);
void sb_profiles_editor_name(unsigned session, const char *name);
const char *sb_profiles_editor_name_label(void);
void sb_profiles_editor_action(unsigned session, int action, int value, const char *id);
int sb_profiles_face_count(void);
int sb_profiles_palette_count(void);
uint32_t sb_profiles_palette(int index);
#endif
