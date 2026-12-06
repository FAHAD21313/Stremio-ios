#include "core/app_services.h"
#include "core/coll.h"
#include "core/net.h"
#include "core/p2p.h"
#include "core/service_clock.h"
#include "core/store.h"
#include "core/stremio.h"

void app_clock(void);
void coll_pump(void);
#ifdef SB_PHONE
void ph_dl_tick(void);
void cast_pump(void);
#endif

uint32_t app_services_pump(int foreground) {
  if (!foreground) app_clock();
  uint64_t start = service_clock_ms();
  net_pump();
  if (foreground) sb_meta_tick();
  uint32_t network_ms = (uint32_t)(service_clock_ms() - start);
  store_pump();
  if (foreground) coll_pump();
  p2p_pump();
#ifdef SB_PHONE
  if (!foreground) {
    ph_dl_tick();
    cast_pump();
  }
#endif
  return network_ms;
}
