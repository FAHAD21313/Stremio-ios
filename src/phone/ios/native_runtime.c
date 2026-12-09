#include "phone/ios/native_runtime.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_bridge.h"
#include "core/app.h"
#include "core/app_services.h"
#include "core/applog.h"
#include "core/crashrep.h"
#include "core/i18n.h"
#include "core/net.h"
#include "core/p2p.h"
#include "core/profiles.h"
#include "core/seekprev.h"
#include "core/store.h"
#include "core/stremio.h"
#include "core/video.h"
#include "phone/phone.h"
#include "platform/mem.h"
#include "platform/plat.h"
#include "screens/player.h"
#include "screens/splash.h"
#include "ui/gfx.h"
#include "ui/text.h"
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#define STB_IMAGE_WRITE_IMPLEMENTATION
#include "stb_image_write.h"

static int started, stopped;

int ios_runtime_start(void) {
  if (started) return !stopped;
  setlocale(LC_NUMERIC, "C");
  store_init(plat_data_dir());
  sb_profiles_init();
  p2p_server_init();
  profiles_account_enter(sb_user_id());
  const char *overrides = getenv("SB_STORE_SET");
  if (overrides && *overrides) {
    char settings[1024];
    snprintf(settings, sizeof settings, "%s", overrides);
    char *next = NULL;
    for (char *entry = strtok_r(settings, ",", &next); entry; entry = strtok_r(NULL, ",", &next)) {
      char *separator = strchr(entry, '=');
      if (!separator) continue;
      *separator = '\0';
      store_set(entry, separator + 1);
    }
  }
  extern void crashrep_start(void), supportcard_start(int);
  crashrep_start();
  supportcard_start(0);

  crashrep_stage("network");
  char path[1100];
  snprintf(path, sizeof path, "%s/cacert.pem", plat_asset_dir());
  net_init(path);
  cache_prune_start(400);
  i18n_init(plat_asset_dir(), getenv("SB_LANG") ? getenv("SB_LANG") : store_get("uiLang", "auto"));
  crashrep_stage("fonts");
  if (!text_init(plat_asset_dir(), 1)) return 0;
  text_set_rtl(i18n_rtl());
  sb_init();
  extern void taste_init(void);
  taste_init();
  crashrep_stage("account");
  app_init();
  player_init();
  phone_register();
  if (sb_signed_in() || getenv("SB_SKIP_LOGIN")) {
    app_go(SCR_HOME, NULL, 1);
    splash_start(1, 0);
  } else {
    app_splash_done = 1;
    app_go(SCR_LOGIN, NULL, 1);
  }
  started = 1;
  crashrep_stage("frame");
  return 1;
}

void ios_runtime_layout(int pixel_width, int pixel_height) {
  if (pixel_width < 1 || pixel_height < 1) return;
  phone_layout(pixel_width, pixel_height);
  gfx_resize(pixel_width, pixel_height);
}

static void memory_guard(void) {
  static double checked;
  static int previous = -1;
  if (app_now() < checked + 2) return;
  checked = app_now();
  int rss, swap;
  plat_mem_self(&rss, &swap);
  int free_mb = plat_mem_free_mb();
  int total_mb = plat_mem_total_mb();
  int level = 0;
  if ((free_mb >= 0 && free_mb < 60) || (total_mb > 0 && rss > total_mb * 30 / 100)) level = 1;
  if ((free_mb >= 0 && free_mb < 35) || (total_mb > 0 && rss > total_mb * 40 / 100)) level = 2;
  if (level != previous) { previous = level; sp_mem_level(level); }
}

void ios_runtime_tick(double elapsed, int foreground) {
  if (!started || stopped) return;
  extern int sbInBg;
  sbInBg = !foreground;
  applog_heartbeat(foreground && ios_active() && crashrep_power_on());
  app_services_pump(foreground);

  if (foreground) {
    const float delta = (float)(elapsed > 0.05 ? 0.05 : elapsed < 0 ? 0 : elapsed);
    phone_tick(delta);
    crashrep_tick();
    app_tick(delta);
    splash_tick(delta);
    ios_library_update(1);
    ios_panels_update(1);
    memory_guard();
    static int ticks;
    if (ticks < 10 && ++ticks == 10) crashrep_stage(NULL);
  } else {
    ios_library_update(0);
    ios_panels_update(0);
  }

  static int pip_was;
  int pip = !foreground && player_open() && ios_video_pip();
  if (pip || pip_was) {
    extern void pplat_pip_sub(const char *), player_sub_text(char *, size_t);
    if (pip) {
      if (!pip_was) pplat_pip_sub(NULL);
      char captions[1200];
      video_pump();
      player_sub_text(captions, sizeof captions);
      pplat_pip_sub(captions);
    } else pplat_pip_sub("");
    pip_was = pip;
  }

  if (app_quitting()) {
    ios_runtime_stop();
    extern void pplat_app_ended(void);
    pplat_app_ended();
    exit(0);
  }
}

void ios_runtime_stop(void) {
  if (!started || stopped) return;
  stopped = 1;
  applog_heartbeat(0);
  p2p_shutdown();
  store_flush();
}
