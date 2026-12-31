#import "LCATPageBeautifier.h"
#import "LCATCommon.h"
#import "LCATThemeModel.h"
#import "LCATGlassAndDecor.h"
#import "LCATBackgroundEngine.h"
#import "LCATEmbeddedAssets.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static const void *kLCATSecondaryBackdropKey = &kLCATSecondaryBackdropKey;
static const void *kLCATBeautifyStateKey = &kLCATBeautifyStateKey;
static const void *kLCATBarStyleRevisionKey = &kLCATBarStyleRevisionKey;
static const void *kLCATOriginalScrollBgColorKey = &kLCATOriginalScrollBgColorKey;
static const NSInteger kLCATSecondaryBackdropTag = 0x4C434154;

@interface LCATBeautifyState : NSObject
@property (nonatomic) NSUInteger appliedRevision;
@property (nonatomic) BOOL appliedEnabled;
@property (nonatomic) NSUInteger mountRetries;
@end
@implementation LCATBeautifyState
@end

@interface LCATSecondaryBackdropView : UIView
@property (nonatomic, strong) CAGradientLayer *gradLayer;
@property (nonatomic, strong) UIImageView *wallpaperView;
@property (nonatomic, strong) UIVisualEffectView *frostBlurView;
@property (nonatomic, strong) UIView *tintVeil;
@property (nonatomic, strong) UIImageView *cornerEmblemLeft;
@property (nonatomic, strong) UIImageView *cornerEmblemRight;
@property (nonatomic) BOOL lastBlurWasDark;
@property (nonatomic) BOOL blurInitialized;
- (void)applyThemeWithCachedImage:(nullable UIImage *)wallpaper;
@end

@implementation LCATSecondaryBackdropView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.tag = kLCATSecondaryBackdropTag;
        self.userInteractionEnabled = NO;
        self.clipsToBounds = YES;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        _gradLayer = [CAGradientLayer layer];
        _gradLayer.startPoint = CGPointMake(0.08, 0.0);
        _gradLayer.endPoint = CGPointMake(0.92, 1.0);
        [self.layer addSublayer:_gradLayer];

        _wallpaperView = [UIImageView new];
        _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
        _wallpaperView.clipsToBounds = YES;
        [self addSubview:_wallpaperView];

        _frostBlurView = [[UIVisualEffectView alloc] initWithEffect:nil];
        [self addSubview:_frostBlurView];

        _tintVeil = [UIView new];
        [self addSubview:_tintVeil];

        _cornerEmblemLeft = [UIImageView new];
        _cornerEmblemLeft.contentMode = UIViewContentModeScaleAspectFit;
        _cornerEmblemLeft.alpha = 0.34;
        [self addSubview:_cornerEmblemLeft];

        _cornerEmblemRight = [UIImageView new];
        _cornerEmblemRight.contentMode = UIViewContentModeScaleAspectFit;
        _cornerEmblemRight.alpha = 0.34;
        [self addSubview:_cornerEmblemRight];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.gradLayer.frame = b;
    [CATransaction commit];
    self.wallpaperView.frame = b;
    self.frostBlurView.frame = b;
    self.tintVeil.frame = b;

    CGFloat botSafe = self.window ? self.window.safeAreaInsets.bottom : self.safeAreaInsets.bottom;
    CGFloat bottomY = MAX(80.0, b.size.height - botSafe - 96.0);
    self.cornerEmblemLeft.frame = CGRectMake(14.0, bottomY, 26.0, 26.0);
    self.cornerEmblemRight.frame = CGRectMake(MAX(14.0, b.size.width - 40.0), bottomY, 26.0, 26.0);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (previousTraitCollection &&
        previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle) {
        [self applyThemeWithCachedImage:self.wallpaperView.image];
    }
}

- (void)applyThemeWithCachedImage:(nullable UIImage *)wallpaper {
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    // Match the theme's Light/Dark style when global bar theming is active; otherwise follow system style.
    BOOL effectiveDark = s.applyGlobalBarTheming ? p.isDark : (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    UIColor *topColor = nil;
    UIColor *bottomColor = nil;
    if (p.isDark == effectiveDark) {
        topColor = p.canvasTopColor;
        bottomColor = p.canvasBottomColor;
    } else if (effectiveDark) {
        topColor = [UIColor colorWithRed:0.08 green:0.09 blue:0.12 alpha:1.0];
        bottomColor = [UIColor colorWithRed:0.12 green:0.13 blue:0.18 alpha:1.0];
    } else {
        topColor = UIColor.systemGroupedBackgroundColor;
        bottomColor = UIColor.secondarySystemGroupedBackgroundColor;
    }

    BOOL waiting = !wallpaper && (s.portraitBackgroundPath.length || s.landscapeBackgroundPath.length);
    self.gradLayer.colors = @[(id)topColor.CGColor, (id)(waiting ? topColor : bottomColor).CGColor];
    self.wallpaperView.image = wallpaper;
    self.wallpaperView.alpha = wallpaper ? (effectiveDark ? MIN(0.32, MAX(0.14, s.backgroundOpacity * 0.30))
                                                          : MIN(0.28, MAX(0.12, s.backgroundOpacity * 0.26))) : 0.0;

    BOOL useFrostBlur = (wallpaper != nil && s.liquidGlassEnabled && s.backgroundBlur > 0.05 && !s.ultraMinimalMode && !s.lowPowerMode);
    if (useFrostBlur) {
        if (!self.blurInitialized || self.lastBlurWasDark != effectiveDark) {
            self.blurInitialized = YES;
            self.lastBlurWasDark = effectiveDark;
            UIBlurEffectStyle style = effectiveDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight;
            self.frostBlurView.effect = [UIBlurEffect effectWithStyle:style];
        }
        self.frostBlurView.alpha = MIN(0.55, MAX(0.18, s.backgroundBlur * 0.55));
        self.frostBlurView.hidden = NO;
    } else {
        self.frostBlurView.effect = nil;
        self.frostBlurView.alpha = 0.0;
        self.frostBlurView.hidden = YES;
        self.blurInitialized = NO;
    }
    self.tintVeil.backgroundColor = [topColor colorWithAlphaComponent:wallpaper ? (effectiveDark ? 0.56 : 0.52) : 0.04];

    // Only draw extra corner emblems when there is no wallpaper (avoids doubling baked icons on Rāna wallpaper)
    if (!waiting && !wallpaper && s.ranaDecorationsEnabled && !s.ultraMinimalMode) {
        self.cornerEmblemLeft.image = LCATRanaMatchaIcon();
        self.cornerEmblemRight.image = LCATRanaPawIcon();
        self.cornerEmblemLeft.hidden = NO;
        self.cornerEmblemRight.hidden = NO;
    } else {
        self.cornerEmblemLeft.hidden = YES;
        self.cornerEmblemRight.hidden = YES;
    }
}

@end

@interface LCATPageBeautifier ()
@property (nonatomic, strong) NSHashTable<UIViewController *> *trackedControllers;
@property (nonatomic, strong, nullable) UIImage *sharedWallpaperImage;
@property (nonatomic, copy, nullable) NSString *loadedWallpaperPath;
@property (nonatomic, copy, nullable) NSString *loadingWallpaperPath;
@property (nonatomic) NSUInteger decodeGeneration;
@property (nonatomic) NSUInteger styleRevision;
@property (nonatomic) BOOL suspended;
@end

@implementation LCATPageBeautifier

+ (instancetype)shared {
    static LCATPageBeautifier *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [LCATPageBeautifier new]; });
    return inst;
}

- (instancetype)init {
    if ((self = [super init])) {
        _trackedControllers = [NSHashTable weakObjectsHashTable];
        _styleRevision = 1;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadAllActiveBackdrops) name:LCATSettingsDidChangeNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (nullable NSString *)currentStaticWallpaperFullPath {
    LCATSettingsStore *s = [LCATSettingsStore shared];
    NSString *rel = s.portraitBackgroundPath ?: s.landscapeBackgroundPath;
    if (rel.length == 0 || !LCATIsSafeRelativePath(rel)) return nil;
    NSString *ext = rel.pathExtension.lowercaseString;
    if ([ext isEqualToString:@"mp4"] || [ext isEqualToString:@"mov"] || [ext isEqualToString:@"m4v"]) {
        return nil;
    }
    NSString *full = [LCATSubdirectory(@"Backgrounds") stringByAppendingPathComponent:rel];
    return [NSFileManager.defaultManager fileExistsAtPath:full] ? full : nil;
}

- (void)ensureSharedWallpaperLoaded {
    if (self.suspended) return;
    NSString *path = [self currentStaticWallpaperFullPath];
    if (!path) {
        if (self.loadingWallpaperPath) {
            ++self.decodeGeneration;
            self.loadingWallpaperPath = nil;
        }
        if (self.loadedWallpaperPath || self.sharedWallpaperImage) {
            self.loadedWallpaperPath = nil;
            self.sharedWallpaperImage = nil;
            self.styleRevision++;
        }
        return;
    }
    if ([self.loadingWallpaperPath isEqualToString:path]) return;
    if ([self.loadedWallpaperPath isEqualToString:path] && self.sharedWallpaperImage) return;
    self.loadingWallpaperPath = path;
    self.loadedWallpaperPath = nil;
    self.sharedWallpaperImage = nil;
    self.styleRevision++;
    NSUInteger gen = ++self.decodeGeneration;
    __weak typeof(self) weakSelf = self;
    LCATLoadDownsampledImageAsync(path, 1080.0, ^(UIImage * _Nullable img) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.decodeGeneration != gen || strongSelf.suspended) return;
        strongSelf.loadingWallpaperPath = nil;
        if (![path isEqualToString:[strongSelf currentStaticWallpaperFullPath]]) return;
        strongSelf.loadedWallpaperPath = img ? path : nil;
        strongSelf.sharedWallpaperImage = img;
        for (UIViewController *vc in strongSelf.trackedControllers) {
            LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);
            [bg applyThemeWithCachedImage:img];
        }
    });
}

- (BOOL)isHostThemeEnabledNow {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    BOOL hostManaged = [ud boolForKey:@"LCUltimateBuiltInHostManaged"];
    if (hostManaged &&
        [ud objectForKey:@"LCUltimateBuiltInAnimeThemeEnabled"] != nil &&
        ![ud boolForKey:@"LCUltimateBuiltInAnimeThemeEnabled"]) {
        return NO;
    }
    LCATSettingsStore *s = [LCATSettingsStore shared];
    if (!hostManaged && s.layoutMode == LCATLayoutModeNativeList) {
        return NO;
    }
    return !self.suspended;
}

- (BOOL)shouldThemeBarsNow {
    return [self isHostThemeEnabledNow] && [LCATSettingsStore shared].applyGlobalBarTheming;
}

- (BOOL)shouldBeautifyNow {
    return [self isHostThemeEnabledNow] && [LCATSettingsStore shared].beautifyOtherPages;
}

// Locates the primary SwiftUI List / Form scroll container (UICollectionView on iOS 16+, UITableView on iOS 15).
// Stops immediately at the scroll container — NEVER inspects or mutates cells, headers, or footers.
static UIScrollView * _Nullable LCATFindPrimaryListScrollView(UIView *view, NSUInteger depth) {
    if (!view || view.tag == kLCATSecondaryBackdropTag || depth > 4) return nil;
    if ([view isKindOfClass:UICollectionView.class] || [view isKindOfClass:UITableView.class]) {
        return (UIScrollView *)view;
    }
    if ([view isKindOfClass:UINavigationBar.class] || [view isKindOfClass:UITabBar.class]) {
        return nil;
    }
    for (UIView *sub in view.subviews) {
        UIScrollView *found = LCATFindPrimaryListScrollView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

- (void)applyThemeToNavigationController:(UINavigationController *)nav enable:(BOOL)enable {
    if (!nav || !nav.navigationBar) return;
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    BOOL active = enable && s.applyGlobalBarTheming;

    // Always re-sync style & tint directly (SwiftUI tab switches can reset UINavigationBar tint asynchronously).
    UIUserInterfaceStyle targetStyle = active ? (p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight) : UIUserInterfaceStyleUnspecified;
    if (nav.overrideUserInterfaceStyle != targetStyle) {
        nav.overrideUserInterfaceStyle = targetStyle;
    }
    if (nav.navigationBar.overrideUserInterfaceStyle != targetStyle) {
        nav.navigationBar.overrideUserInterfaceStyle = targetStyle;
    }
    UIColor *targetTint = active ? [s resolvedPrimaryColor] : nil;
    if ((targetTint == nil && nav.navigationBar.tintColor != nil) ||
        (targetTint != nil && ![nav.navigationBar.tintColor isEqual:targetTint])) {
        nav.navigationBar.tintColor = targetTint;
    }

    NSNumber *token = @(self.styleRevision * 2 + (active ? 1 : 0));
    NSNumber *applied = objc_getAssociatedObject(nav, kLCATBarStyleRevisionKey);
    if ([applied isEqualToNumber:token]) return;
    objc_setAssociatedObject(nav, kLCATBarStyleRevisionKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (active) {
        // On iOS 26/27, preserve native Liquid Glass navigation bars & large titles while syncing Dark/Light & tint!
        if (!LCATIsNativeLiquidGlassAvailable()) {
            BOOL navDark = p.isDark;
            UINavigationBarAppearance *std = [UINavigationBarAppearance new];
            [std configureWithTransparentBackground];
            std.backgroundEffect = [UIBlurEffect effectWithStyle:navDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
            std.backgroundColor = [p.cardTintColor colorWithAlphaComponent:navDark ? 0.16 : 0.22];
            std.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.labelColor};
            std.largeTitleTextAttributes = @{NSForegroundColorAttributeName: UIColor.labelColor};

            UINavigationBarAppearance *edge = [UINavigationBarAppearance new];
            [edge configureWithTransparentBackground];
            edge.titleTextAttributes = @{NSForegroundColorAttributeName: UIColor.labelColor};
            edge.largeTitleTextAttributes = @{NSForegroundColorAttributeName: UIColor.labelColor};

            nav.navigationBar.standardAppearance = std;
            nav.navigationBar.scrollEdgeAppearance = edge;
        }
    } else {
        if (!LCATIsNativeLiquidGlassAvailable()) {
            UINavigationBarAppearance *def = [UINavigationBarAppearance new];
            [def configureWithDefaultBackground];
            nav.navigationBar.standardAppearance = def;
            nav.navigationBar.scrollEdgeAppearance = nil;
        }
    }
}

- (void)applyThemeToTabBarController:(UITabBarController *)tbc enable:(BOOL)enable {
    if (!tbc || !tbc.tabBar) return;
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    BOOL active = enable && s.applyGlobalBarTheming;

    // Always re-sync style & tint directly (SwiftUI TabView updates can revert tabBar tintColor/style).
    UIUserInterfaceStyle targetStyle = active ? (p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight) : UIUserInterfaceStyleUnspecified;
    if (tbc.overrideUserInterfaceStyle != targetStyle) {
        tbc.overrideUserInterfaceStyle = targetStyle;
    }
    if (tbc.tabBar.overrideUserInterfaceStyle != targetStyle) {
        tbc.tabBar.overrideUserInterfaceStyle = targetStyle;
    }
    UIColor *targetTint = active ? [s resolvedPrimaryColor] : nil;
    if ((targetTint == nil && tbc.tabBar.tintColor != nil) ||
        (targetTint != nil && ![tbc.tabBar.tintColor isEqual:targetTint])) {
        tbc.tabBar.tintColor = targetTint;
    }

    NSNumber *token = @(self.styleRevision * 2 + (active ? 1 : 0));
    NSNumber *applied = objc_getAssociatedObject(tbc, kLCATBarStyleRevisionKey);
    if ([applied isEqualToNumber:token]) return;
    objc_setAssociatedObject(tbc, kLCATBarStyleRevisionKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (active) {
        if (!LCATIsNativeLiquidGlassAvailable()) {
            BOOL tabDark = p.isDark;
            UITabBarAppearance *ap = [UITabBarAppearance new];
            [ap configureWithTransparentBackground];
            ap.backgroundEffect = [UIBlurEffect effectWithStyle:tabDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
            ap.backgroundColor = [p.cardTintColor colorWithAlphaComponent:tabDark ? 0.22 : 0.28];
            tbc.tabBar.standardAppearance = ap;
            tbc.tabBar.scrollEdgeAppearance = ap;
        }
    } else {
        if (!LCATIsNativeLiquidGlassAvailable()) {
            UITabBarAppearance *def = [UITabBarAppearance new];
            [def configureWithDefaultBackground];
            tbc.tabBar.standardAppearance = def;
            tbc.tabBar.scrollEdgeAppearance = nil;
        }
    }
}

// Mounts backdrop STRICTLY via UICollectionView.backgroundView / UITableView.backgroundView.
// NEVER inserts subviews into SwiftUI's _UIHostingView or window.rootViewController — makes it
// architecturally impossible to ever cover page content, navigation bars, or the tab bar!
- (void)applyOrRestoreOnLeafController:(UIViewController *)vc enable:(BOOL)enable force:(BOOL)force {
    if (!vc || !vc.isViewLoaded || !vc.view) return;
    // Safety guard: NEVER touch container VCs (e.g. root UIHostingController<LCTabView>!)
    if (vc.childViewControllers.count > 0) return;

    NSString *clsName = NSStringFromClass(vc.class);
    if ([clsName hasPrefix:@"LCAT"] || [clsName hasPrefix:@"UIAlert"] || [clsName hasPrefix:@"PHPicker"] || [clsName hasPrefix:@"UIDocument"]) {
        return;
    }
    if (![clsName containsString:@"HostingController"]) return;

    LCATBeautifyState *state = objc_getAssociatedObject(vc, kLCATBeautifyStateKey);
    if (!state) {
        state = [LCATBeautifyState new];
        objc_setAssociatedObject(vc, kLCATBeautifyStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    UIScrollView *listScroll = LCATFindPrimaryListScrollView(vc.view, 0);
    UIView *currentBgView = nil;
    if ([listScroll isKindOfClass:UICollectionView.class]) {
        currentBgView = ((UICollectionView *)listScroll).backgroundView;
    } else if ([listScroll isKindOfClass:UITableView.class]) {
        currentBgView = ((UITableView *)listScroll).backgroundView;
    }

    // Zero-cost no-op during 0.12s discovery ticks while scrolling or idle
    if (!force && state.appliedRevision == self.styleRevision && state.appliedEnabled == enable) {
        if (!enable) return;
        if (listScroll && currentBgView.tag == kLCATSecondaryBackdropTag) return;
        if (!listScroll && state.mountRetries >= 5) return;
    }

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);

    BOOL barEnable = [self shouldThemeBarsNow];
    UIUserInterfaceStyle targetStyle = barEnable ? (p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight) : UIUserInterfaceStyleUnspecified;
    if (vc.overrideUserInterfaceStyle != targetStyle) {
        vc.overrideUserInterfaceStyle = targetStyle;
    }

    if (enable || barEnable) {
        UIColor *targetTint = [s resolvedPrimaryColor];
        if (![vc.view.tintColor isEqual:targetTint]) {
            vc.view.tintColor = targetTint;
        }
    }
    if (enable) {

        if (listScroll) {
            if (!objc_getAssociatedObject(listScroll, kLCATOriginalScrollBgColorKey)) {
                UIColor *origColor = listScroll.backgroundColor;
                if (!origColor || [origColor isEqual:UIColor.clearColor]) {
                    origColor = UIColor.systemGroupedBackgroundColor;
                }
                objc_setAssociatedObject(listScroll, kLCATOriginalScrollBgColorKey, origColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (!bg) {
                bg = [[LCATSecondaryBackdropView alloc] initWithFrame:listScroll.bounds];
                objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            if (force || state.appliedRevision != self.styleRevision || !state.appliedEnabled || currentBgView != bg) {
                [bg applyThemeWithCachedImage:self.sharedWallpaperImage];
            }
            if ([listScroll isKindOfClass:UICollectionView.class]) {
                UICollectionView *cv = (UICollectionView *)listScroll;
                if (cv.backgroundView != bg) {
                    bg.frame = cv.bounds;
                    cv.backgroundView = bg;
                }
                cv.backgroundColor = UIColor.clearColor;
            } else if ([listScroll isKindOfClass:UITableView.class]) {
                UITableView *tv = (UITableView *)listScroll;
                if (tv.backgroundView != bg) {
                    bg.frame = tv.bounds;
                    tv.backgroundView = bg;
                }
                tv.backgroundColor = UIColor.clearColor;
            }
            state.mountRetries = 5;
        } else {
            state.mountRetries++;
        }

        state.appliedRevision = self.styleRevision;
        state.appliedEnabled = YES;
        [self.trackedControllers addObject:vc];
    } else {
        UIColor *restoredColor = listScroll ? objc_getAssociatedObject(listScroll, kLCATOriginalScrollBgColorKey) : nil;
        if (!restoredColor || [restoredColor isEqual:UIColor.clearColor]) {
            restoredColor = UIColor.systemGroupedBackgroundColor;
        }
        if ([listScroll isKindOfClass:UICollectionView.class]) {
            UICollectionView *cv = (UICollectionView *)listScroll;
            if (cv.backgroundView.tag == kLCATSecondaryBackdropTag) cv.backgroundView = nil;
            cv.backgroundColor = restoredColor;
        } else if ([listScroll isKindOfClass:UITableView.class]) {
            UITableView *tv = (UITableView *)listScroll;
            if (tv.backgroundView.tag == kLCATSecondaryBackdropTag) tv.backgroundView = nil;
            tv.backgroundColor = restoredColor;
        }
        objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        vc.view.tintColor = [self shouldThemeBarsNow] ? [s resolvedPrimaryColor] : nil;
        state.appliedRevision = self.styleRevision;
        state.appliedEnabled = NO;
        state.mountRetries = 0;
    }
}

- (void)walkAndStyleController:(UIViewController *)vc skipping:(nullable UIViewController *)skipVC barEnable:(BOOL)barEnable leafEnable:(BOOL)enable {
    if (!vc) return;

    if ([vc isKindOfClass:UITabBarController.class]) {
        UITabBarController *tbc = (UITabBarController *)vc;
        [self applyThemeToTabBarController:tbc enable:barEnable];
        if (!enable) {
            for (UIViewController *tabVC in tbc.viewControllers) {
                [self walkAndStyleController:tabVC skipping:skipVC barEnable:barEnable leafEnable:NO];
            }
        } else if (tbc.selectedViewController) {
            [self walkAndStyleController:tbc.selectedViewController skipping:skipVC barEnable:barEnable leafEnable:YES];
        }
        return;
    }

    if ([vc isKindOfClass:UINavigationController.class]) {
        UINavigationController *nav = (UINavigationController *)vc;
        [self applyThemeToNavigationController:nav enable:barEnable];
        if (!enable) {
            for (UIViewController *stackVC in nav.viewControllers) {
                if (stackVC != skipVC) {
                    [self applyOrRestoreOnLeafController:stackVC enable:NO force:NO];
                }
            }
            return;
        }
        UIViewController *top = nav.topViewController;
        if (top && top != skipVC) {
            [self applyOrRestoreOnLeafController:top enable:YES force:NO];
        }
        return;
    }

    if (vc == skipVC) return;

    // Container VC (e.g. root UIHostingController<LCTabView>): ONLY recurse into children, NEVER style it!
    for (UIViewController *child in vc.childViewControllers) {
        [self walkAndStyleController:child skipping:skipVC barEnable:barEnable leafEnable:enable];
    }
}

- (void)syncBarsInControllerTree:(UIViewController *)vc barEnable:(BOOL)barEnable {
    if (!vc) return;
    if ([vc isKindOfClass:UITabBarController.class]) {
        UITabBarController *tbc = (UITabBarController *)vc;
        [self applyThemeToTabBarController:tbc enable:barEnable];
        if (tbc.selectedViewController) {
            [self syncBarsInControllerTree:tbc.selectedViewController barEnable:barEnable];
        }
        return;
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        UINavigationController *nav = (UINavigationController *)vc;
        [self applyThemeToNavigationController:nav enable:barEnable];
        return;
    }
    for (UIViewController *child in vc.childViewControllers) {
        [self syncBarsInControllerTree:child barEnable:barEnable];
    }
}

- (void)syncBarsIfNeededInWindow:(UIWindow *)window {
    if (!window || !window.rootViewController) return;
    BOOL barEnable = [self shouldThemeBarsNow];
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    UIUserInterfaceStyle winStyle = barEnable ? (p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight) : UIUserInterfaceStyleUnspecified;
    if (window.overrideUserInterfaceStyle != winStyle) {
        window.overrideUserInterfaceStyle = winStyle;
    }
    UIColor *winTint = (barEnable || [self shouldBeautifyNow]) ? [s resolvedPrimaryColor] : nil;
    if ((winTint == nil && window.tintColor != nil) ||
        (winTint != nil && ![window.tintColor isEqual:winTint])) {
        window.tintColor = winTint;
    }
    [self syncBarsInControllerTree:window.rootViewController barEnable:barEnable];
}

- (void)refreshWindow:(UIWindow *)window skippingViewController:(nullable UIViewController *)skipVC {
    if (!window || !window.rootViewController) return;
    BOOL barEnable = [self shouldThemeBarsNow];
    BOOL enable = [self shouldBeautifyNow];
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    UIUserInterfaceStyle winStyle = barEnable ? (p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight) : UIUserInterfaceStyleUnspecified;
    if (window.overrideUserInterfaceStyle != winStyle) {
        window.overrideUserInterfaceStyle = winStyle;
    }
    UIColor *winTint = (barEnable || enable) ? [s resolvedPrimaryColor] : nil;
    if ((winTint == nil && window.tintColor != nil) ||
        (winTint != nil && ![window.tintColor isEqual:winTint])) {
        window.tintColor = winTint;
    }

    if (enable) [self ensureSharedWallpaperLoaded];
    [self walkAndStyleController:window.rootViewController skipping:skipVC barEnable:barEnable leafEnable:enable];
}

- (void)reloadAllActiveBackdrops {
    self.styleRevision++;
    BOOL barEnable = [self shouldThemeBarsNow];
    BOOL enable = [self shouldBeautifyNow];
    if (enable) [self ensureSharedWallpaperLoaded];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        for (UIWindow *window in ws.windows) {
            if (window.hidden || window.alpha < 0.01 || window.windowLevel != UIWindowLevelNormal) continue;
            if (window.rootViewController) {
                [self refreshWindow:window skippingViewController:nil];
            }
        }
    }
    for (UIViewController *vc in [self.trackedControllers.allObjects copy]) {
        if (vc.navigationController) {
            [self applyThemeToNavigationController:vc.navigationController enable:barEnable];
        }
        if (vc.tabBarController) {
            [self applyThemeToTabBarController:vc.tabBarController enable:barEnable];
        }
        [self applyOrRestoreOnLeafController:vc enable:enable force:YES];
    }
}

- (void)suspendAndPurgeTextures:(BOOL)purge {
    self.suspended = YES;
    self.decodeGeneration++;
    self.loadingWallpaperPath = nil;
    if (purge) {
        self.sharedWallpaperImage = nil;
        self.loadedWallpaperPath = nil;
        for (UIViewController *vc in self.trackedControllers) {
            LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);
            bg.wallpaperView.image = nil;
        }
    }
}

- (void)resumeIfNeeded {
    if (!self.suspended) return;
    self.suspended = NO;
    [self reloadAllActiveBackdrops];
}

@end
