#import <UIKit/UIKit.h>
#include "core/app.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_bridge.h"
#include "screens/player.h"
#include "screens/saver.h"
#include "screens/splash.h"

extern void *sb_native_settings_create(void);
extern void sb_native_settings_update(void *controller, int page);
extern void sb_native_settings_pause(void *controller);
extern void *sb_native_search_create(void);
extern void sb_native_search_update(void *controller);
extern void sb_native_search_pause(void *controller);
extern void *sb_native_downloads_create(void);
extern void sb_native_downloads_update(void *controller);
extern void sb_native_downloads_pause(void *controller);
extern int sb_native_downloads_back(void *controller);
extern void sb_native_downloads_scroll_top(void *controller);
extern void *sb_native_login_create(void);
extern void sb_native_login_update(void *controller);
extern void sb_native_login_pause(void *controller, int reset);
extern int sb_native_login_resign(void *controller);
extern void *sb_native_splash_create(void);
extern void sb_native_splash_update(void *controller, int loading, int finished);
extern void *sb_native_home_create(void);
extern void sb_native_home_update(void *controller);
extern void sb_native_home_pause(void *controller);
extern int sb_native_home_scroll_top(void *controller);
extern void *sb_native_streams_create(void);
extern void sb_native_streams_update(void *controller, int opened);
extern void sb_native_streams_pause(void *controller);
extern void *sb_native_dialogs_create(void);
extern void sb_native_dialogs_update(void *controller);
extern void sb_native_dialogs_pause(void *controller);
extern void *sb_native_episode_downloads_create(void);
extern void *sb_native_profiles_create(void);
extern void *sb_native_cast_create(void);
extern void *sb_native_live_create(void);
extern void sb_native_live_update(void *controller);
extern void sb_native_live_pause(void *controller);
extern void sb_native_live_scroll_top(void *controller);
extern void *sb_native_guide_create(void);
extern void *sb_native_player_create(void);
extern void sb_native_player_update(void *controller);
extern void sb_native_player_pause(void *controller);
extern void *sb_native_qr_create(void);
extern void *sb_native_collections_create(void);
extern void sb_native_collections_update(void *controller);
extern void sb_native_collections_pause(void *controller);
extern void sb_native_collections_scroll_top(void *controller);
extern void *sb_native_title_create(void);
extern void sb_native_title_update(void *controller);
extern void sb_native_title_pause(void *controller);
extern void sb_native_title_scroll_top(void *controller);
extern void *sb_native_card_menu_create(void);
extern void sb_native_card_menu_update(void *controller, int opened);
extern void sb_native_card_menu_pause(void *controller);
extern void *sb_native_sidebar_create(void);
extern void sb_native_sidebar_update(void *controller, int newly_opened);

static UIViewController *settings;
static UIViewController *sidebar;
static UIViewController *search;
static UIViewController *downloads;
static UIViewController *login;
static UIViewController *splash;
static UIViewController *home;
static UIViewController *streams;
static UIViewController *dialogs;
static UIViewController *episode_downloads;
static unsigned episode_downloads_session;
static UIViewController *profiles;
static unsigned profiles_session;
static UIViewController *cast_sheet;
static unsigned cast_sheet_session;
static UIViewController *live;
static UIViewController *guide;
static UIViewController *native_player;
static UIViewController *qr;
static unsigned qr_session;
static UIViewController *collections;
static UIViewController *title;
static UIViewController *card_menu;

static void mount(UIViewController *controller, UIViewController *host) {
  [host addChildViewController:controller];
  controller.view.frame = host.view.bounds;
  controller.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  [host.view addSubview:controller.view];
  [controller didMoveToParentViewController:host];
}
static void unmount(UIViewController *controller) {
  if (!controller.parentViewController) return;
  [controller willMoveToParentViewController:nil];
  [controller.view removeFromSuperview];
  [controller removeFromParentViewController];
}

int ios_settings_visible(void) { return settings.parentViewController != nil; }
int ios_sidebar_visible(void) { return sidebar.parentViewController != nil; }
int ios_search_visible(void) { return search.parentViewController != nil; }
int ios_downloads_visible(void) { return downloads.parentViewController != nil; }
int ios_login_visible(void) { return login.parentViewController != nil; }
int ios_home_visible(void) { return home.parentViewController != nil; }
int ios_collections_visible(void) { return collections.parentViewController != nil; }
void ios_collections_scroll_top(void) { if (ios_collections_visible()) sb_native_collections_scroll_top((__bridge void *)collections); }
int ios_title_visible(void) { return title.parentViewController != nil; }
int ios_profiles_visible(void) { return profiles.parentViewController != nil; }
int ios_live_visible(void) { return live.parentViewController != nil; }
void ios_live_scroll_top(void) { if (ios_live_visible()) sb_native_live_scroll_top((__bridge void *)live); }
void ios_title_scroll_top(void) { if (ios_title_visible()) sb_native_title_scroll_top((__bridge void *)title); }
int ios_native_sheet_visible(void) {
  return streams.parentViewController || dialogs.parentViewController || episode_downloads.parentViewController ||
         cast_sheet.parentViewController || guide.parentViewController || qr.parentViewController;
}
int ios_home_scroll_top(void) { return ios_home_visible() && sb_native_home_scroll_top((__bridge void *)home); }
int ios_login_resign(void) { return ios_login_visible() && sb_native_login_resign((__bridge void *)login); }
int ios_downloads_back(void) { return ios_downloads_visible() && sb_native_downloads_back((__bridge void *)downloads); }
void ios_downloads_scroll_top(void) { if (ios_downloads_visible()) sb_native_downloads_scroll_top((__bridge void *)downloads); }

int ios_panels_owns_frame(void) {
  if (saver_on() || player_shown()) return 0;
  return (ios_settings_visible() && sb_settings_page() >= 0 && (!app_overlay || sb_native_sheet_over_page())) ||
         (splash.parentViewController && splash_up()) ||
         (ios_login_visible() && sb_login_native_active()) ||
         (ios_home_visible() && sb_home_active()) ||
         (ios_collections_visible() && sb_collections_active()) ||
         (ios_title_visible() && sb_title_active()) ||
         (ios_live_visible() && sb_live_grid_active()) ||
         (ios_search_visible() && sb_search_active()) ||
         (ios_downloads_visible() && sb_downloads_active()) ||
         (ios_library_visible() && app_allows_native_library()) ||
         (card_menu.parentViewController && sb_card_menu_active()) ||
         (ios_profiles_visible() && sb_profiles_editor_active()) ||
         (guide.parentViewController && sb_guide_active()) ||
         (qr.parentViewController && sb_native_qr_active()) ||
         (ios_sidebar_visible() && sb_sidebar_requested());
}

void ios_panels_update(int foreground) {
  @autoreleasepool {
    UIViewController *host = foreground ? ios_vc() : nil;
    if (foreground) sb_search_reconcile();
    int page = sb_settings_page();
    int ready = host && app_splash_done && !splash_up() && !player_shown() && !saver_on();
    int kind = host && app_splash_done && !splash_up() && !saver_on() ? sb_native_sheet_kind() : 0;
    int should_show_player = host && player_shown();
    if (native_player.parentViewController && (!should_show_player || native_player.parentViewController != host)) {
      sb_native_player_pause((__bridge void *)native_player);
      unmount(native_player);
      if (!player_open()) native_player = nil;
    }
    int should_show_streams = kind == SB_SHEET_STREAMS;
    int should_show_dialogs = kind == SB_SHEET_CHOICES || kind == SB_SHEET_WHATS_NEW || kind == SB_SHEET_SUPPORT || kind == SB_SHEET_CRASH;
    int should_show_episodes = kind == SB_SHEET_EPISODES;
    int should_show_cast = kind == SB_SHEET_CAST_DISCOVERY || kind == SB_SHEET_CAST_REMOTE;
    unsigned sheet_session = sb_native_sheet_session();
    if (streams.parentViewController && (!should_show_streams || streams.parentViewController != host)) {
      sb_native_streams_pause((__bridge void *)streams);
      unmount(streams);
    }
    if (dialogs.parentViewController && (!should_show_dialogs || dialogs.parentViewController != host)) {
      sb_native_dialogs_pause((__bridge void *)dialogs);
      unmount(dialogs);
    }
    if (episode_downloads.parentViewController && (!should_show_episodes || episode_downloads.parentViewController != host ||
        episode_downloads_session != sheet_session)) {
      unmount(episode_downloads);
      episode_downloads = nil;
    }
    if (cast_sheet.parentViewController && (!should_show_cast || cast_sheet.parentViewController != host || cast_sheet_session != sheet_session)) {
      unmount(cast_sheet);
      cast_sheet = nil;
    }
    int should_show_guide = ready && sb_guide_active();
    if (guide.parentViewController && (!should_show_guide || guide.parentViewController != host)) {
      unmount(guide);
      guide = nil;
    }
    SBNativeQR qr_state = sb_native_qr_state();
    int should_show_qr = host && app_splash_done && !splash_up() && !saver_on() && qr_state.active;
    if (qr.parentViewController && (!should_show_qr || qr.parentViewController != host || qr_session != qr_state.session)) {
      unmount(qr);
      qr = nil;
    }
    int should_show_splash = host && splash_up();
    if (!should_show_splash || splash.parentViewController != host) unmount(splash);
    if (should_show_splash) {
      if (!splash) splash = (__bridge_transfer UIViewController *)sb_native_splash_create();
      int opened = !splash.parentViewController;
      if (opened) mount(splash, host);
      sb_native_splash_update((__bridge void *)splash, splash_signed_in(), app_splash_done);
    }
    int should_show_login = ready && sb_login_native_active();
    if (ios_login_visible() && (!should_show_login || login.parentViewController != host)) {
      int left_page = !sb_login_native_active();
      sb_native_login_pause((__bridge void *)login, left_page);
      unmount(login);
      if (left_page) login = nil;
    }
    if (ios_settings_visible() && (!ready || page < 0 || (app_overlay && !sb_native_sheet_over_page()) || settings.parentViewController != host)) {
      sb_native_settings_pause((__bridge void *)settings);
      unmount(settings);
    }
    int should_show_search = ready && sb_search_active();
    if (ios_search_visible() && (!should_show_search || search.parentViewController != host)) {
      sb_native_search_pause((__bridge void *)search);
      unmount(search);
    }
    int should_show_home = ready && sb_home_active() && !should_show_search;
    if (ios_home_visible() && (!should_show_home || home.parentViewController != host)) {
      sb_native_home_pause((__bridge void *)home);
      unmount(home);
    }
    int should_show_downloads = ready && sb_downloads_active() && !should_show_search;
    if (ios_downloads_visible() && (!should_show_downloads || downloads.parentViewController != host)) {
      sb_native_downloads_pause((__bridge void *)downloads);
      unmount(downloads);
    }
    int should_show_collections = ready && sb_collections_active() && !should_show_search;
    if (ios_collections_visible() && (!should_show_collections || collections.parentViewController != host)) {
      sb_native_collections_pause((__bridge void *)collections);
      unmount(collections);
    }
    int should_show_title = ready && sb_title_active() && !should_show_search;
    if (ios_title_visible() && (!should_show_title || title.parentViewController != host)) {
      sb_native_title_pause((__bridge void *)title);
      unmount(title);
    }
    int should_show_live = ready && sb_live_grid_active() && !should_show_search;
    if (ios_live_visible() && (!should_show_live || live.parentViewController != host)) {
      sb_native_live_pause((__bridge void *)live);
      unmount(live);
    }
    int should_show_menu = ready && sb_card_menu_active();
    if (card_menu.parentViewController && (!should_show_menu || card_menu.parentViewController != host)) {
      sb_native_card_menu_pause((__bridge void *)card_menu);
      unmount(card_menu);
    }
    int should_show_profiles = ready && sb_profiles_editor_active();
    unsigned editor_session = sb_profiles_editor_session();
    if (ios_profiles_visible() && (!should_show_profiles || profiles.parentViewController != host ||
        profiles_session != editor_session)) {
      unmount(profiles);
      profiles = nil;
    }
    if (!ready || !sb_sidebar_requested() || host.presentedViewController ||
        sidebar.parentViewController != host) unmount(sidebar);
    if (ready) {
      if (should_show_login) {
        if (!login) login = (__bridge_transfer UIViewController *)sb_native_login_create();
        if (!login.parentViewController) mount(login, host);
        sb_native_login_update((__bridge void *)login);
      }
      if (page >= 0 && (!app_overlay || sb_native_sheet_over_page()) && !should_show_search) {
        if (!settings) settings = (__bridge_transfer UIViewController *)sb_native_settings_create();
        if (!settings.parentViewController) mount(settings, host);
        sb_native_settings_update((__bridge void *)settings, page);
      }
      if (should_show_search) {
        if (!search) search = (__bridge_transfer UIViewController *)sb_native_search_create();
        if (!search.parentViewController) mount(search, host);
        sb_native_search_update((__bridge void *)search);
      }
      if (should_show_home) {
        if (!home) home = (__bridge_transfer UIViewController *)sb_native_home_create();
        if (!home.parentViewController) mount(home, host);
        sb_native_home_update((__bridge void *)home);
      }
      if (should_show_downloads) {
        if (!downloads) downloads = (__bridge_transfer UIViewController *)sb_native_downloads_create();
        if (!downloads.parentViewController) mount(downloads, host);
        sb_native_downloads_update((__bridge void *)downloads);
      }
      if (should_show_collections) {
        if (!collections) collections = (__bridge_transfer UIViewController *)sb_native_collections_create();
        if (!collections.parentViewController) mount(collections, host);
        sb_native_collections_update((__bridge void *)collections);
      }
      if (should_show_title) {
        if (!title) title = (__bridge_transfer UIViewController *)sb_native_title_create();
        if (!title.parentViewController) mount(title, host);
        sb_native_title_update((__bridge void *)title);
      }
      if (should_show_live) {
        if (!live) live = (__bridge_transfer UIViewController *)sb_native_live_create();
        if (!live.parentViewController) mount(live, host);
        sb_native_live_update((__bridge void *)live);
      }
      if (sb_sidebar_requested() && !host.presentedViewController) {
        if (!sidebar) sidebar = (__bridge_transfer UIViewController *)sb_native_sidebar_create();
        int opened = !sidebar.parentViewController;
        if (opened) mount(sidebar, host);
        else if (host.view.subviews.lastObject != sidebar.view) [host.view bringSubviewToFront:sidebar.view];
        sb_native_sidebar_update((__bridge void *)sidebar, opened);
      }
      if (should_show_menu) {
        if (!card_menu) card_menu = (__bridge_transfer UIViewController *)sb_native_card_menu_create();
        int opened = !card_menu.parentViewController;
        if (opened) mount(card_menu, host);
        else if (host.view.subviews.lastObject != card_menu.view) [host.view bringSubviewToFront:card_menu.view];
        sb_native_card_menu_update((__bridge void *)card_menu, opened);
      }
      if (should_show_profiles) {
        if (!profiles) {
          profiles_session = editor_session;
          profiles = (__bridge_transfer UIViewController *)sb_native_profiles_create();
          mount(profiles, host);
        } else if (host.view.subviews.lastObject != profiles.view) {
          [host.view bringSubviewToFront:profiles.view];
        }
      }
    }
    if (should_show_player) {
      if (!native_player) native_player = (__bridge_transfer UIViewController *)sb_native_player_create();
      if (!native_player.parentViewController) mount(native_player, host);
      sb_native_player_update((__bridge void *)native_player);
    }
    if (should_show_streams) {
      if (!streams) streams = (__bridge_transfer UIViewController *)sb_native_streams_create();
      int opened = !streams.parentViewController;
      if (opened) mount(streams, host);
      else if (host.view.subviews.lastObject != streams.view) [host.view bringSubviewToFront:streams.view];
      sb_native_streams_update((__bridge void *)streams, opened);
    }
    if (should_show_dialogs) {
      if (!dialogs) dialogs = (__bridge_transfer UIViewController *)sb_native_dialogs_create();
      if (!dialogs.parentViewController) mount(dialogs, host);
      else if (host.view.subviews.lastObject != dialogs.view) [host.view bringSubviewToFront:dialogs.view];
      sb_native_dialogs_update((__bridge void *)dialogs);
    }
    if (should_show_episodes) {
      if (!episode_downloads) {
        episode_downloads_session = sheet_session;
        episode_downloads = (__bridge_transfer UIViewController *)sb_native_episode_downloads_create();
        mount(episode_downloads, host);
      } else if (host.view.subviews.lastObject != episode_downloads.view) {
        [host.view bringSubviewToFront:episode_downloads.view];
      }
    }
    if (should_show_cast) {
      if (!cast_sheet) {
        cast_sheet_session = sheet_session;
        cast_sheet = (__bridge_transfer UIViewController *)sb_native_cast_create();
        mount(cast_sheet, host);
      } else if (host.view.subviews.lastObject != cast_sheet.view) {
        [host.view bringSubviewToFront:cast_sheet.view];
      }
    }
    if (should_show_guide && !guide) {
      guide = (__bridge_transfer UIViewController *)sb_native_guide_create();
      mount(guide, host);
    }
    if (should_show_qr) {
      if (!qr) {
        qr_session = qr_state.session;
        qr = (__bridge_transfer UIViewController *)sb_native_qr_create();
        mount(qr, host);
      } else if (host.view.subviews.lastObject != qr.view) {
        [host.view bringSubviewToFront:qr.view];
      }
    }
  }
}

void ios_panels_yield(void) {
  /* Keep UIKit and scroll tracking responsive while there is no GL presentation to pace the C loop. */
  @autoreleasepool {
    CFRunLoopRunInMode((__bridge CFStringRef)UITrackingRunLoopMode, 0.002, true);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.004, true);
  }
}
