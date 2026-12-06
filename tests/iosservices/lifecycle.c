#include "core/app_services.h"
#include <assert.h>
#include <string.h>

static char order[16];
static int next;

void app_clock(void)    { order[next++] = 't'; }
void net_pump(void)     { order[next++] = 'n'; }
void sb_meta_tick(void) { order[next++] = 'm'; }
void store_pump(void)   { order[next++] = 's'; }
void coll_pump(void)    { order[next++] = 'l'; }
void p2p_pump(void)     { order[next++] = 'p'; }
void ph_dl_tick(void)   { order[next++] = 'd'; }
void cast_pump(void)    { order[next++] = 'c'; }

static void check(int foreground, const char *expected) {
  next = 0;
  memset(order, 0, sizeof order);
  app_services_pump(foreground);
  assert(strcmp(order, expected) == 0);
}

int main(void) {
  check(1, "nmslp");
  check(0, "tnspdc");
  check(0, "tnspdc");
  check(1, "nmslp");
  return 0;
}
