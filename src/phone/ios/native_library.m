#import <UIKit/UIKit.h>
#include "core/app.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_library.h"

extern void *sb_native_library_create(void);
extern void sb_native_library_refresh(void *controller);
extern void sb_native_library_top(void *controller, int animated);
extern void sb_native_library_pause(void *controller);

static UIViewController *library;

int ios_library_visible(void) { return library.parentViewController != nil; }

void ios_library_scroll_top(int animated) {
  if (library) sb_native_library_top((__bridge void *)library, animated);
}

void ios_library_update(int foreground) {
  @autoreleasepool {
    UIViewController *host = foreground ? ios_vc() : nil;
    int allowed = host && app_allows_native_library();
    if (library.parentViewController && (!allowed || library.parentViewController != host)) {
      sb_native_library_pause((__bridge void *)library);
      [library willMoveToParentViewController:nil];
      [library.view removeFromSuperview];
      [library removeFromParentViewController];
    }
    if (!allowed) return;

    if (!library) library = (__bridge_transfer UIViewController *)sb_native_library_create();
    if (!library.parentViewController) {
      [host addChildViewController:library];
      library.view.frame = host.view.bounds;
      library.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
      [host.view addSubview:library.view];
      [library didMoveToParentViewController:host];
    }
    sb_native_library_refresh((__bridge void *)library);
  }
}
