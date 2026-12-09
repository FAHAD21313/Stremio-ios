#ifndef SB_IOS_NATIVE_RUNTIME_H
#define SB_IOS_NATIVE_RUNTIME_H

/* The runtime and all screen actions share UIKit's main-thread owner. */
int ios_runtime_start(void);
void ios_runtime_layout(int pixel_width, int pixel_height);
void ios_runtime_tick(double elapsed, int foreground);
void ios_runtime_stop(void);

#ifdef __OBJC__
@class UIWindow, UIWindowScene;
void ios_attach_window(UIWindow *window);
UIWindow *ios_main_window_connect(UIWindowScene *scene);
#endif
#endif
