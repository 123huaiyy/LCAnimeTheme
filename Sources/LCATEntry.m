// LCAnimeTheme entry point: strict host-only guard, zero method swizzling,
// full compatibility with LiveContainer, Live2/3, SideStore, LCFloatingMenu, LCQuickLaunch, and iOS 15-27.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "LCATCommon.h"
#import "LCATHostBridge.h"
#import "LCATThemeModel.h"
#import "LCATLauncherViewController.h"
#import "LCATAudioAndMascot.h"
#import "LCATPageBeautifier.h"

static const void *kLCATOverlayAssocKey = &kLCATOverlayAssocKey;
static NSHashTable<LCATLauncherViewController *> *LCATActiveLaunchers = nil;
static CFTimeInterval LCATBootTimestamp = 0;
static BOOL LCATMultitaskSuspended = NO;

static UIViewController *LCATFindMyAppsHostController(UIViewController *vc) {
    if (!vc || !vc.isViewLoaded || !vc.view.window || vc.view.hidden) return nil;
    if ([vc isKindOfClass:LCATLauncherViewController.class]) return nil;
    if ([vc isKindOfClass:UITabBarController.class]) {
        return LCATFindMyAppsHostController(((UITabBarController *)vc).selectedViewController);
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        UINavigationController *nav = (UINavigationController *)vc;
        UIViewController *top = nav.topViewController;
        if (!top || nav.viewControllers.count != 1) return nil;
        NSString *clsName = NSStringFromClass(top.class);
        if (![clsName containsString:@"HostingController"]) return nil;
        NSString *title = top.navigationItem.title ?: nav.navigationBar.topItem.title;
        NSString *expectedTitle = [LCATHostBridge localizedMyAppsTitle];
        BOOL titleOK = (title.length == 0 || [title isEqualToString:expectedTitle] || [title isEqualToString:@"My Apps"] || [title isEqualToString:@"我的应用"]);
        return titleOK ? top : nil;
    }
    for (UIViewController *child in vc.childViewControllers) {
        UIViewController *found = LCATFindMyAppsHostController(child);
        if (found) return found;
    }
    return nil;
}

static void LCATDiscoveryTick(void) {
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateBackground) return;

    NSHashTable<LCATLauncherViewController *> *visibleLaunchers = [NSHashTable weakObjectsHashTable];
    BOOL multitaskGuestOnScreen = NO;

    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        if (scene.activationState == UISceneActivationStateUnattached || scene.activationState == UISceneActivationStateBackground) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *window in ws.windows) {
            if (window.hidden || window.alpha < 0.01 || window.windowLevel != UIWindowLevelNormal) continue;
            if ([LCATHostBridge isMultitaskGuestVisibleInWindow:window]) {
                multitaskGuestOnScreen = YES;
            }
            UIViewController *host = LCATFindMyAppsHostController(window.rootViewController);
            // Beautify secondary pages (Sources, Tweaks, Settings & pushed detail views)
            [[LCATPageBeautifier shared] refreshWindow:window skippingViewController:host];
            if (!host) continue;

            LCATLauncherViewController *launcher = objc_getAssociatedObject(host, kLCATOverlayAssocKey);
            if (launcher && launcher.view.superview != host.view) {
                objc_setAssociatedObject(host, kLCATOverlayAssocKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                launcher = nil;
            }
            if (launcher) {
                if (host.view.subviews.lastObject != launcher.view) {
                    [host.view bringSubviewToFront:launcher.view];
                }
                [visibleLaunchers addObject:launcher];
                continue;
            }

            launcher = [LCATLauncherViewController new];
            [host addChildViewController:launcher];
            launcher.view.translatesAutoresizingMaskIntoConstraints = NO;
            [host.view addSubview:launcher.view];
            [NSLayoutConstraint activateConstraints:@[
                [launcher.view.leadingAnchor constraintEqualToAnchor:host.view.leadingAnchor],
                [launcher.view.trailingAnchor constraintEqualToAnchor:host.view.trailingAnchor],
                [launcher.view.topAnchor constraintEqualToAnchor:host.view.topAnchor],
                [launcher.view.bottomAnchor constraintEqualToAnchor:host.view.bottomAnchor]
            ]];
            [launcher didMoveToParentViewController:host];
            objc_setAssociatedObject(host, kLCATOverlayAssocKey, launcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [LCATActiveLaunchers addObject:launcher];
            [visibleLaunchers addObject:launcher];
            LCATLog(@"Mounted LCAnimeTheme on LiveContainer host after %.0f ms (LC=%@, secondary=%d)",
                    (CFAbsoluteTimeGetCurrent() - LCATBootTimestamp) * 1000.0,
                    [LCATHostBridge detectedLiveContainerVersion],
                    [LCATHostBridge isSecondaryLiveContainer]);
        }
    }

    // Automatically suspend heavy particles / video / BGM whenever a LiveProcess multitask guest is open!
    if (multitaskGuestOnScreen && !LCATMultitaskSuspended) {
        LCATMultitaskSuspended = YES;
        LCATLog(@"Multitask guest detected; suspending theme effects & BGM for full game performance");
        for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
            [vc suspendForBackgroundOrMultitask:YES];
        }
        [[LCATPageBeautifier shared] suspendAndPurgeTextures:YES];
    } else if (!multitaskGuestOnScreen && LCATMultitaskSuspended) {
        LCATMultitaskSuspended = NO;
        [[LCATPageBeautifier shared] resumeIfNeeded];
        for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
            if ([visibleLaunchers containsObject:vc]) [vc resumeForForeground];
        }
    }

    for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
        if ([visibleLaunchers containsObject:vc]) {
            if (vc.wasAway) {
                vc.wasAway = NO;
                [vc refreshApps];
                if (!LCATMultitaskSuspended) [vc resumeForForeground];
            }
            [vc syncWithHostNavigationGeometry];
        } else {
            if (!vc.wasAway) {
                vc.wasAway = YES;
                [vc suspendForBackgroundOrMultitask:NO];
            }
        }
    }
}

__attribute__((constructor))
static void LCAnimeThemeInitialize(void) {
    @autoreleasepool {
        // CRITICAL HOST GUARD: Immediately exit with ZERO memory / timer / audio overhead inside any Guest game!
        if (![LCATHostBridge isLiveContainerHostUI]) {
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            LCATBootTimestamp = CFAbsoluteTimeGetCurrent();
            LCATActiveLaunchers = [NSHashTable weakObjectsHashTable];
            (void)[LCATSettingsStore shared]; // pre-load settings

            LCATLog(@"Host gate passed: %@ v%@ (%@) on LiveContainer %@; zero method swizzling",
                    LCATLoadedDylibName(), LCAT_VERSION, LCAT_BUILD_COMMIT, [LCATHostBridge detectedLiveContainerVersion]);

            // Steady lightweight discovery timer (0.12s) + fast 30ms startup burst for first 1.2s
            NSTimer *steady = [NSTimer scheduledTimerWithTimeInterval:0.12 repeats:YES block:^(NSTimer *t) {
                LCATDiscoveryTick();
            }];
            steady.tolerance = 0.04;

            LCATDiscoveryTick();
            [NSTimer scheduledTimerWithTimeInterval:0.03 repeats:YES block:^(NSTimer *burst) {
                LCATDiscoveryTick();
                if (CFAbsoluteTimeGetCurrent() - LCATBootTimestamp > 1.2) {
                    [burst invalidate];
                }
            }];

            NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
            [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
                    [vc suspendForBackgroundOrMultitask:NO];
                }
            }];
            [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                // Stop all animations, particles, video, gyro & BGM cleanly, but keep static wallpaper/mascot
                // rendered so iOS App Switcher snapshots preserve Kaname Rāna. Full texture purge still runs
                // immediately on game launch, multitask guest entry, and system memory warnings!
                for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
                    [vc suspendForBackgroundOrMultitask:NO];
                }
                [[LCATPageBeautifier shared] suspendAndPurgeTextures:NO];
            }];
            [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                LCATDiscoveryTick();
                if (!LCATMultitaskSuspended) {
                    [[LCATPageBeautifier shared] resumeIfNeeded];
                    for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
                        [vc refreshApps];
                        [vc resumeForForeground];
                    }
                }
            }];
            [nc addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                for (LCATLauncherViewController *vc in LCATActiveLaunchers) {
                    [vc handleMemoryWarningCleanup];
                }
                [[LCATPageBeautifier shared] suspendAndPurgeTextures:YES];
            }];
            [nc addObserverForName:LCATPrepareForGameLaunchNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [[LCATPageBeautifier shared] suspendAndPurgeTextures:YES];
            }];
            [nc addObserverForName:NSProcessInfoPowerStateDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [NSNotificationCenter.defaultCenter postNotificationName:LCATSettingsDidChangeNotification object:[LCATSettingsStore shared]];
            }];
        });
    }
}
