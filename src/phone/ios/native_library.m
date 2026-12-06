#import <UIKit/UIKit.h>
#include "core/app.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_library.h"
#include <stdlib.h>

extern void *sb_native_library_create(void);
extern void sb_native_library_refresh(void *controller, const SBLibraryLayout *layout);
extern void sb_native_library_top(void *controller, int animated);
extern float sb_native_library_position(void *controller);
extern void sb_native_library_pause(void *controller);

static UIViewController *library;

int ios_library_visible(void) {
  return library.parentViewController && !library.view.hidden;
}

float ios_library_scroll_position(void) {
  return sb_native_library_position((__bridge void *)library);
}

void ios_library_scroll_top(int animated) {
  if (library) sb_native_library_top((__bridge void *)library, animated);
}

void ios_library_update(int foreground) {
  @autoreleasepool {
    static int legacy = -1;
    if (legacy < 0) legacy = getenv("SB_LEGACY_LIBRARY") != NULL;
    if (legacy) return;
    int allowed = foreground && app_allows_native_library();
    UIViewController *host = ios_vc();
    if (!foreground || SCR != SCR_LIB || !host ||
        (library.parentViewController && library.parentViewController != host)) {
      if (library.parentViewController) {
        sb_native_library_pause((__bridge void *)library);
        [library willMoveToParentViewController:nil];
        [library.view removeFromSuperview];
        [library removeFromParentViewController];
      }
      return;
    }

    SBLibraryLayout layout;
    if (!allowed || host.presentedViewController || sb_library_state().count == 0 ||
        !phone_library_layout(&layout)) {
      if (ios_library_visible()) library.view.hidden = YES;
      return;
    }

    if (!library) library = (__bridge_transfer UIViewController *)sb_native_library_create();
    if (!library.parentViewController) {
      [host addChildViewController:library];
      [host.view addSubview:library.view];
      [library didMoveToParentViewController:host];
    }
    CGRect bounds = host.view.bounds;
    CGRect region = CGRectMake(0, bounds.size.height * layout.top, bounds.size.width,
                                bounds.size.height * (layout.bottom - layout.top));
    if (!CGRectEqualToRect(library.view.frame, region)) library.view.frame = region;
    sb_native_library_refresh((__bridge void *)library, &layout);
    if (library.view.hidden) library.view.hidden = NO;
  }
}
