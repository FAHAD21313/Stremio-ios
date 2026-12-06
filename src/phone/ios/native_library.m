#import <UIKit/UIKit.h>
#include "phone/ios/ios.h"
#include "phone/ios/native_library.h"
#include <stdlib.h>

extern void *sb_native_library_create(void);
extern void sb_native_library_refresh(void *controller);
extern void sb_native_library_top(void *controller);
extern void sb_native_library_pause(void *controller);

static UIViewController *library;

int ios_library_visible(void) {
  return library && !library.view.hidden;
}

void ios_library_scroll_top(void) {
  if (library) sb_native_library_top((__bridge void *)library);
}

void ios_library_update(int foreground) {
  @autoreleasepool {
    static int legacy = -1;
    static int was_foreground = 1;
    if (legacy < 0) legacy = getenv("SB_LEGACY_LIBRARY") != NULL;
    UIViewController *host = ios_vc();
    if (was_foreground && !foreground && library) sb_native_library_pause((__bridge void *)library);
    was_foreground = foreground;
    float start = 0, end = 0;
    if (legacy || !foreground || !host || host.presentedViewController ||
        !app_allows_native_library() || !phone_library_band(&start, &end)) {
      if (ios_library_visible()) library.view.hidden = YES;
      return;
    }

    if (!library) {
      library = (__bridge_transfer UIViewController *)sb_native_library_create();
      [host addChildViewController:library];
      [host.view addSubview:library.view];
      [library didMoveToParentViewController:host];
    }
    CGRect bounds = host.view.bounds;
    CGRect region = CGRectMake(0, bounds.size.height * start, bounds.size.width,
                                bounds.size.height * (end - start));
    if (!CGRectEqualToRect(library.view.frame, region)) library.view.frame = region;
    sb_native_library_refresh((__bridge void *)library);
    if (library.view.hidden) library.view.hidden = NO;
  }
}
