#define SDL_MAIN_HANDLED
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#include "core/applog.h"
#include "phone/ios/ios.h"
#include "phone/ios/native_runtime.h"
#include "platform/plat.h"
#include "screens/player.h"

@interface SBSceneDelegate : UIResponder <UIWindowSceneDelegate>
@end

@interface SBRootViewController : UIViewController
@end
@implementation SBRootViewController {
  int pixelWidth, pixelHeight;
}
- (void)loadView {
  UIView *surface = [UIView new];
  surface.backgroundColor = [UIColor colorWithRed:12 / 255.0 green:11 / 255.0 blue:17 / 255.0 alpha:1];
  self.view = surface;
}
- (void)viewDidLayoutSubviews {
  [super viewDidLayoutSubviews];
  CGSize size = self.view.bounds.size;
  CGFloat scale = self.view.window.screen.scale ?: UIScreen.mainScreen.scale;
  int width = (int)lround(size.width * scale);
  int height = (int)lround(size.height * scale);
  if (width != pixelWidth || height != pixelHeight) {
    pixelWidth = width;
    pixelHeight = height;
    ios_runtime_layout(width, height);
  }
}
- (BOOL)canBecomeFirstResponder { return YES; }
- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  if (!self.view.isFirstResponder) [self becomeFirstResponder];
}
@end

@interface SBAppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic, strong) UIWindow *window;
- (UIWindow *)connectMainWindow:(UIWindowScene *)scene;
@end

@implementation SBAppDelegate {
  dispatch_source_t serviceTimer;
  BOOL foreground;
  BOOL launchAttempted;
  CFTimeInterval lastService;
  unsigned interval;
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
  (void)application;
  (void)options;
  plat_pre_init(SB_APP_ID);
  foreground = YES;
  NSNotificationCenter *notifications = NSNotificationCenter.defaultCenter;
  [notifications addObserver:self selector:@selector(enteredBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
  [notifications addObserver:self selector:@selector(enteringForeground:) name:UIApplicationWillEnterForegroundNotification object:nil];
  if (!ios_scenes()) [self connectMainWindow:nil];
  return YES;
}

- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
  (void)application;
  (void)options;
  UISceneConfiguration *configuration = [UISceneConfiguration configurationWithName:nil sessionRole:session.role];
  configuration.delegateClass = SBSceneDelegate.class;
  return configuration;
}

- (UIWindow *)connectMainWindow:(UIWindowScene *)scene {
  if (!self.window) {
    UIWindow *window = scene ? [[UIWindow alloc] initWithWindowScene:scene] : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    window.rootViewController = [SBRootViewController new];
    self.window = window;
    ios_attach_window(window);
  } else if (scene && self.window.windowScene != scene) {
    self.window.windowScene = scene;
  }
  [self.window makeKeyAndVisible];
  if (!launchAttempted) {
    launchAttempted = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (ios_runtime_start()) [self startServices];
      else [self showLaunchError];
    });
  }
  return self.window;
}

- (void)showLaunchError {
  UIViewController *root = self.window.rootViewController;
  UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Stremio Origin"
      message:NSLocalizedString(@"The app could not load its resources.", nil) preferredStyle:UIAlertControllerStyleAlert];
  [alert addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"OK", nil) style:UIAlertActionStyleDefault handler:nil]];
  [root presentViewController:alert animated:YES completion:nil];
}

- (void)startServices {
  if (serviceTimer) return;
  serviceTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
  __weak SBAppDelegate *owner = self;
  dispatch_source_set_event_handler(serviceTimer, ^{ [owner service]; });
  [self updateInterval];
  dispatch_activate(serviceTimer);
}

- (void)updateInterval {
  const unsigned ms = foreground ? (player_shown() ? 16 : 32) : (ios_video_pip() ? 60 : 250);
  if (!serviceTimer || interval == ms) return;
  interval = ms;
  dispatch_source_set_timer(serviceTimer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)ms * NSEC_PER_MSEC),
                            (uint64_t)ms * NSEC_PER_MSEC, NSEC_PER_MSEC);
}

- (void)service {
  CFTimeInterval now = CACurrentMediaTime();
  ios_runtime_tick(lastService > 0 ? now - lastService : 0, foreground);
  lastService = now;
  [self updateInterval];
}

- (void)enteredBackground:(NSNotification *)notification {
  (void)notification;
  foreground = NO;
  applog_line("[life] behind (out of sight)");
  [self service];
}

- (void)enteringForeground:(NSNotification *)notification {
  (void)notification;
  foreground = YES;
  lastService = 0;
  applog_line("[life] back in front");
  [self updateInterval];
}

- (void)applicationWillTerminate:(UIApplication *)application {
  (void)application;
  if (serviceTimer) {
    dispatch_source_cancel(serviceTimer);
    serviceTimer = nil;
  }
  ios_runtime_stop();
  extern void pplat_app_ended(void);
  pplat_app_ended();
}
@end

UIWindow *ios_main_window_connect(UIWindowScene *scene) {
  SBAppDelegate *delegate = (SBAppDelegate *)UIApplication.sharedApplication.delegate;
  return [delegate connectMainWindow:scene];
}

int main(int argc, char **argv) {
  @autoreleasepool {
    SDL_SetMainReady();
    return UIApplicationMain(argc, argv, nil, NSStringFromClass(SBAppDelegate.class));
  }
}
