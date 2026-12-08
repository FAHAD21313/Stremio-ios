#import <UIKit/UIKit.h>
#include "core/app.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_panels.h"
#include "screens/player.h"
#include "screens/saver.h"
#include "screens/splash.h"

extern void *sb_native_settings_create(void);
extern void sb_native_settings_update(void *controller, int page);
extern void sb_native_settings_pause(void *controller);
extern void *sb_native_sidebar_create(void);
extern void sb_native_sidebar_update(void *controller, int newly_opened);

static UIViewController *settings;
static UIViewController *sidebar;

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

int ios_panels_owns_frame(void) {
  if (saver_on() || player_open() || player_shown()) return 0;
  return (ios_settings_visible() && sb_settings_page() >= 0 && !app_overlay) ||
         (ios_sidebar_visible() && sb_sidebar_requested());
}

void ios_panels_update(int foreground) {
  @autoreleasepool {
    UIViewController *host = foreground ? ios_vc() : nil;
    int page = sb_settings_page();
    int ready = host && app_splash_done && !splash_up() && !player_open() && !player_shown() && !saver_on();
    if (ios_settings_visible() && (!ready || page < 0 || app_overlay || settings.parentViewController != host)) {
      sb_native_settings_pause((__bridge void *)settings);
      unmount(settings);
    }
    if (!ready || !sb_sidebar_requested() || host.presentedViewController ||
        sidebar.parentViewController != host) unmount(sidebar);
    if (!ready) return;

    if (page >= 0 && !app_overlay) {
      if (!settings) settings = (__bridge_transfer UIViewController *)sb_native_settings_create();
      if (!settings.parentViewController) mount(settings, host);
      sb_native_settings_update((__bridge void *)settings, page);
    }
    if (sb_sidebar_requested() && !host.presentedViewController) {
      if (!sidebar) sidebar = (__bridge_transfer UIViewController *)sb_native_sidebar_create();
      int opened = !sidebar.parentViewController;
      if (opened) mount(sidebar, host);
      else if (host.view.subviews.lastObject != sidebar.view) [host.view bringSubviewToFront:sidebar.view];
      sb_native_sidebar_update((__bridge void *)sidebar, opened);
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
