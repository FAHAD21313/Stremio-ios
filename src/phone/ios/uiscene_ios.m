/* The formatting is rough and I'm not going to bother. Pull requests that fix it are welcome; complaints without one help neither me nor the end user. */
/* Main and player scenes share a single app runtime. The player retains its
   existing video session when iPadOS opens or closes its second window. */
#import <UIKit/UIKit.h>
#include <stdio.h>
#include "phone/ios/ios.h"
#include "phone/ios/native_runtime.h"

#define FILM_ACTIVITY @"app.stremioorigin.film"
int ios_scenes(void) { static int on = -1; if (on < 0) { on = 0; if (@available(iOS 13.0, *)) on = [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIApplicationSceneManifest"] != nil; } return on; }
static int is_film(UISceneSession *s, UISceneConnectionOptions *o) API_AVAILABLE(ios(13.0)) {
  if ([s.userInfo[@"sbFilm"] boolValue]) return 1; for (NSUserActivity *a in o.userActivities) if ([a.activityType isEqualToString:FILM_ACTIVITY]) return 1; return 0; }

API_AVAILABLE(ios(13.0)) @interface SBSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property(nonatomic, strong) UIWindow *window;
@end
@implementation SBSceneDelegate
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)o {
  if (![scene isKindOfClass:UIWindowScene.class]) return; UIWindowScene *ws = (UIWindowScene *)scene;
  if (![session.role isEqualToString:UIWindowSceneSessionRoleApplication]) { fprintf(stderr, "[scene] another screen's scene (%.0fx%.0f): the film's view goes there while a film plays\n", ws.screen.bounds.size.width, ws.screen.bounds.size.height); return; }
  if (is_film(session, o)) { session.userInfo = @{ @"sbFilm": @YES };
    extern int ios_film_connect(UIWindowScene *sc); if (!ios_film_connect(ws)) { fprintf(stderr, "[scene] a film window with no film (restored after a restart): closed\n"); [UIApplication.sharedApplication requestSceneSessionDestruction:session options:nil errorHandler:nil]; }
    return; }
  UIWindow *w = ios_window();
  if (w && w.windowScene && w.windowScene != ws && w.windowScene.activationState != UISceneActivationStateUnattached) { /* a second main window ("New Window"): the app has one; that one to the front, this one closed */
    UISceneSession *keep = w.windowScene.session; fprintf(stderr, "[scene] a second main window asked for: the app's own instead\n");
    [UIApplication.sharedApplication requestSceneSessionDestruction:session options:nil errorHandler:nil];
    [UIApplication.sharedApplication requestSceneSessionActivation:keep userActivity:nil options:nil errorHandler:nil]; return; }
  self.window = ios_main_window_connect(ws);
}
- (void)sceneDidDisconnect:(UIScene *)scene { if ([scene.session.userInfo[@"sbFilm"] boolValue]) { extern void ios_film_disconnect(UIScene *sc); ios_film_disconnect(scene); return; }
  fprintf(stderr, "[scene] %s scene let go\n", [scene.session.role isEqualToString:UIWindowSceneSessionRoleApplication] ? "the main window's" : "another screen's"); } /* (the app's window stays made, out of any scene, until one comes back) */
- (void)sceneDidEnterBackground:(UIScene *)scene { if ([scene.session.userInfo[@"sbFilm"] boolValue]) { extern void ios_film_background(UIScene *sc, int on); ios_film_background(scene, 1); } }
- (void)sceneWillEnterForeground:(UIScene *)scene { if ([scene.session.userInfo[@"sbFilm"] boolValue]) { extern void ios_film_background(UIScene *sc, int on); ios_film_background(scene, 0); } }
@end
