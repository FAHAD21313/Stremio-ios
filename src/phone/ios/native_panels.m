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
extern void *sb_native_card_menu_create(void);
extern void sb_native_card_menu_update(void *controller, int opened);
extern void sb_native_card_menu_pause(void *controller);
extern void *sb_native_sidebar_create(void);
extern void sb_native_sidebar_update(void *controller, int newly_opened);

static UIViewController *settings;
static UIViewController *sidebar;
static UIViewController *search;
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

int ios_panels_owns_frame(void) {
  if (saver_on() || player_open() || player_shown()) return 0;
  return (ios_settings_visible() && sb_settings_page() >= 0 && !app_overlay) ||
         (ios_search_visible() && sb_search_active()) ||
         (ios_library_visible() && app_allows_native_library()) ||
         (card_menu.parentViewController && sb_card_menu_active()) ||
         (ios_sidebar_visible() && sb_sidebar_requested());
}

void ios_panels_update(int foreground) {
  @autoreleasepool {
    UIViewController *host = foreground ? ios_vc() : nil;
    if (foreground) sb_search_reconcile();
    int page = sb_settings_page();
    int ready = host && app_splash_done && !splash_up() && !player_open() && !player_shown() && !saver_on();
    if (ios_settings_visible() && (!ready || page < 0 || app_overlay || settings.parentViewController != host)) {
      sb_native_settings_pause((__bridge void *)settings);
      unmount(settings);
    }
    int should_show_search = ready && sb_search_active();
    if (ios_search_visible() && (!should_show_search || search.parentViewController != host)) {
      sb_native_search_pause((__bridge void *)search);
      unmount(search);
    }
    int should_show_menu = ready && sb_card_menu_active();
    if (card_menu.parentViewController && (!should_show_menu || card_menu.parentViewController != host)) {
      sb_native_card_menu_pause((__bridge void *)card_menu);
      unmount(card_menu);
    }
    if (!ready || !sb_sidebar_requested() || host.presentedViewController ||
        sidebar.parentViewController != host) unmount(sidebar);
    if (!ready) return;

    if (page >= 0 && !app_overlay && !should_show_search) {
      if (!settings) settings = (__bridge_transfer UIViewController *)sb_native_settings_create();
      if (!settings.parentViewController) mount(settings, host);
      sb_native_settings_update((__bridge void *)settings, page);
    }
    if (should_show_search) {
      if (!search) search = (__bridge_transfer UIViewController *)sb_native_search_create();
      if (!search.parentViewController) mount(search, host);
      sb_native_search_update((__bridge void *)search);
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
  }
}

void ios_panels_yield(void) {
  /* Keep UIKit and scroll tracking responsive while there is no GL presentation to pace the C loop. */
  @autoreleasepool {
    CFRunLoopRunInMode((__bridge CFStringRef)UITrackingRunLoopMode, 0.002, true);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.004, true);
  }
}
