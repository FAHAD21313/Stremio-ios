#ifndef SB_IOS_NATIVE_LOGIN_H
#define SB_IOS_NATIVE_LOGIN_H

typedef struct {
  const char *email, *error;
  int error_field, busy;
} SBNativeLoginState;

int sb_login_native_active(void);
SBNativeLoginState sb_login_native_state(void);
void sb_login_native_edit(int field, const char *email);
void sb_login_native_submit(const char *email, const char *password);
void sb_login_native_link(int reset);
void sb_login_native_skip(void);
int ios_login_visible(void);
int ios_login_resign(void);

#endif
