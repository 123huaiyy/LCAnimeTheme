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
static const NSInteger kLCATSecondaryBackdropTag = 0x4C434154;

@interface LCATBeautifyState : NSObject
@property (nonatomic) NSUInteger appliedRevision;
@property (nonatomic) BOOL appliedEnabled;
@property (nonatomic) BOOL foundScrollContainer;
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
        _cornerEmblemLeft.alpha = 0.36;
        [self addSubview:_cornerEmblemLeft];

        _cornerEmblemRight = [UIImageView new];
        _cornerEmblemRight.contentMode = UIViewContentModeScaleAspectFit;
        _cornerEmblemRight.alpha = 0.36;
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

- (void)applyThemeWithCachedImage:(nullable UIImage *)wallpaper {
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    self.gradLayer.colors = @[(id)p.canvasTopColor.CGColor, (id)p.canvasBottomColor.CGColor];
    self.wallpaperView.image = wallpaper;
    self.wallpaperView.alpha = wallpaper ? (p.isDark ? MIN(0.55, MAX(0.24, s.backgroundOpacity * 0.50))
                                                     : MIN(0.58, MAX(0.26, s.backgroundOpacity * 0.54))) : 0.0;

    // Only recreate UIBlurEffect when dark/light actually changes (never thrash blur layer!)
    if (!self.blurInitialized || self.lastBlurWasDark != p.isDark) {
        self.blurInitialized = YES;
        self.lastBlurWasDark = p.isDark;
        UIBlurEffectStyle style = p.isDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight;
        self.frostBlurView.effect = [UIBlurEffect effectWithStyle:style];
    }
    self.frostBlurView.alpha = (s.ultraMinimalMode || !wallpaper) ? 0.0 : MIN(0.75, MAX(0.25, s.backgroundBlur * 0.72));

    // Gentle theme-tinted veil (not bleached white) so native grouped cards & text pop cleanly
    self.tintVeil.backgroundColor = [p.canvasTopColor colorWithAlphaComponent:wallpaper ? (p.isDark ? 0.36 : 0.22) : 0.08];

    if (s.ranaDecorationsEnabled && !s.ultraMinimalMode) {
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
        if (self.loadedWallpaperPath || self.sharedWallpaperImage) {
            self.loadedWallpaperPath = nil;
            self.sharedWallpaperImage = nil;
            self.styleRevision++;
        }
        return;
    }
    if ([self.loadedWallpaperPath isEqualToString:path] && self.sharedWallpaperImage) return;
    self.loadedWallpaperPath = path;
    NSUInteger gen = ++self.decodeGeneration;
    __weak typeof(self) weakSelf = self;
    LCATLoadDownsampledImageAsync(path, 1080.0, ^(UIImage * _Nullable img) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.decodeGeneration != gen || strongSelf.suspended) return;
        strongSelf.sharedWallpaperImage = img;
        for (UIViewController *vc in strongSelf.trackedControllers) {
            LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);
            [bg applyThemeWithCachedImage:img];
        }
    });
}

- (BOOL)shouldBeautifyNow {
    LCATSettingsStore *s = [LCATSettingsStore shared];
    return !self.suspended && s.beautifyOtherPages && s.layoutMode != LCATLayoutModeNativeList;
}

// ONLY clear outer SwiftUI List scroll container backgrounds (identical to .scrollContentBackground(.hidden)).
// NEVER mutate individual UICollectionViewCell / UITableViewCell / header / footer views — that fights iOS 26
// SwiftUI cell reuse and causes disappearing text & blocky headers during scroll!
static BOOL LCATUpdateSwiftUIScrollContainers(UIView *view, BOOL enable, NSUInteger depth) {
    if (!view || view.tag == kLCATSecondaryBackdropTag || depth > 4) return NO;
    if ([view isKindOfClass:UICollectionViewCell.class] ||
        [view isKindOfClass:UITableViewCell.class] ||
        [view isKindOfClass:UICollectionReusableView.class] ||
        [view isKindOfClass:UITableViewHeaderFooterView.class] ||
        [view isKindOfClass:UINavigationBar.class] ||
        [view isKindOfClass:UITabBar.class]) {
        return NO;
    }

    BOOL found = NO;
    if ([view isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)view;
        cv.backgroundColor = enable ? UIColor.clearColor : nil;
        if (enable && cv.backgroundView != nil) cv.backgroundView = nil;
        // Stop recursion immediately — NEVER touch cells or reusable headers/footers inside!
        return YES;
    }
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *tv = (UITableView *)view;
        tv.backgroundColor = enable ? UIColor.clearColor : nil;
        if (enable && tv.backgroundView != nil) tv.backgroundView = nil;
        return YES;
    }

    for (UIView *sub in view.subviews) {
        if (LCATUpdateSwiftUIScrollContainers(sub, enable, depth + 1)) {
            found = YES;
        }
    }
    return found;
}

- (void)applyThemeToNavigationController:(UINavigationController *)nav enable:(BOOL)enable {
    if (!nav || !nav.navigationBar) return;
    NSNumber *token = @(self.styleRevision * 2 + (enable ? 1 : 0));
    NSNumber *applied = objc_getAssociatedObject(nav, kLCATBarStyleRevisionKey);
    if ([applied isEqualToNumber:token]) return;
    objc_setAssociatedObject(nav, kLCATBarStyleRevisionKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    if (enable && s.applyGlobalBarTheming) {
        nav.navigationBar.tintColor = [s resolvedPrimaryColor];
        nav.overrideUserInterfaceStyle = p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
        // On iOS 26/27 (native Liquid Glass), DO NOT clobber standardAppearance/scrollEdgeAppearance
        // with legacy UIBlurEffect — native Liquid Glass navigation bars & large titles stay razor-sharp!
        if (!LCATIsNativeLiquidGlassAvailable()) {
            UINavigationBarAppearance *std = [UINavigationBarAppearance new];
            [std configureWithTransparentBackground];
            std.backgroundEffect = [UIBlurEffect effectWithStyle:p.isDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
            std.backgroundColor = [p.cardTintColor colorWithAlphaComponent:p.isDark ? 0.16 : 0.22];
            std.titleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};
            std.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};

            UINavigationBarAppearance *edge = [UINavigationBarAppearance new];
            [edge configureWithTransparentBackground];
            edge.titleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};
            edge.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};

            nav.navigationBar.standardAppearance = std;
            nav.navigationBar.scrollEdgeAppearance = edge;
        }
    } else if (!enable) {
        nav.navigationBar.tintColor = nil;
        nav.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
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
    NSNumber *token = @(self.styleRevision * 2 + (enable ? 1 : 0));
    NSNumber *applied = objc_getAssociatedObject(tbc, kLCATBarStyleRevisionKey);
    if ([applied isEqualToNumber:token]) return;
    objc_setAssociatedObject(tbc, kLCATBarStyleRevisionKey, token, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    if (enable && s.applyGlobalBarTheming) {
        tbc.tabBar.tintColor = [s resolvedPrimaryColor];
        // On iOS 26/27, preserve native floating Liquid Glass tab bar without legacy UIBlurEffect artifacts!
        if (!LCATIsNativeLiquidGlassAvailable()) {
            UITabBarAppearance *ap = [UITabBarAppearance new];
            [ap configureWithTransparentBackground];
            ap.backgroundEffect = [UIBlurEffect effectWithStyle:p.isDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
            ap.backgroundColor = [p.cardTintColor colorWithAlphaComponent:p.isDark ? 0.22 : 0.28];
            tbc.tabBar.standardAppearance = ap;
            tbc.tabBar.scrollEdgeAppearance = ap;
        }
    } else if (!enable) {
        tbc.tabBar.tintColor = nil;
        if (!LCATIsNativeLiquidGlassAvailable()) {
            UITabBarAppearance *def = [UITabBarAppearance new];
            [def configureWithDefaultBackground];
            tbc.tabBar.standardAppearance = def;
            tbc.tabBar.scrollEdgeAppearance = nil;
        }
    }
}

- (void)applyOrRestoreOnController:(UIViewController *)vc enable:(BOOL)enable force:(BOOL)force {
    if (!vc || !vc.isViewLoaded || !vc.view) return;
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

    LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);

    // Fast no-op path during the 0.12s discovery tick so scrolling is 100% untouched & 120fps!
    if (!force && state.appliedRevision == self.styleRevision && state.appliedEnabled == enable) {
        if (!enable) return;
        if (bg && bg.superview == vc.view && (state.foundScrollContainer || state.mountRetries >= 4)) {
            return;
        }
    }

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    if (enable) {
        if (!bg || bg.superview != vc.view) {
            [bg removeFromSuperview];
            bg = [[LCATSecondaryBackdropView alloc] initWithFrame:vc.view.bounds];
            [vc.view insertSubview:bg atIndex:0];
            objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (vc.view.subviews.firstObject != bg) {
            [vc.view sendSubviewToBack:bg];
        }
        if (force || state.appliedRevision != self.styleRevision || !state.appliedEnabled) {
            [bg applyThemeWithCachedImage:self.sharedWallpaperImage];
        }
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.tintColor = [s resolvedPrimaryColor];
        vc.overrideUserInterfaceStyle = p.isDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;

        BOOL foundList = LCATUpdateSwiftUIScrollContainers(vc.view, YES, 0);
        state.appliedRevision = self.styleRevision;
        state.appliedEnabled = YES;
        state.foundScrollContainer = foundList;
        state.mountRetries = foundList ? 4 : (state.mountRetries + 1);
        [self.trackedControllers addObject:vc];
    } else {
        if (bg) {
            [bg removeFromSuperview];
            objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        vc.view.backgroundColor = nil;
        vc.view.tintColor = nil;
        vc.overrideUserInterfaceStyle = UIUserInterfaceStyleUnspecified;
        LCATUpdateSwiftUIScrollContainers(vc.view, NO, 0);
        state.appliedRevision = self.styleRevision;
        state.appliedEnabled = NO;
        state.foundScrollContainer = NO;
        state.mountRetries = 0;
    }
}

- (void)walkAndStyleController:(UIViewController *)vc skipping:(nullable UIViewController *)skipVC enable:(BOOL)enable {
    if (!vc || vc == skipVC) return;
    if ([vc isKindOfClass:UITabBarController.class]) {
        UITabBarController *tbc = (UITabBarController *)vc;
        [self applyThemeToTabBarController:tbc enable:enable];
        if (tbc.selectedViewController) {
            [self walkAndStyleController:tbc.selectedViewController skipping:skipVC enable:enable];
        }
        return;
    }
    if ([vc isKindOfClass:UINavigationController.class]) {
        UINavigationController *nav = (UINavigationController *)vc;
        UIViewController *top = nav.topViewController;
        if (top && top != skipVC) {
            [self applyThemeToNavigationController:nav enable:enable];
            [self applyOrRestoreOnController:top enable:enable force:NO];
        }
        return;
    }
    [self applyOrRestoreOnController:vc enable:enable force:NO];
    for (UIViewController *child in vc.childViewControllers) {
        [self walkAndStyleController:child skipping:skipVC enable:enable];
    }
}

- (void)refreshWindow:(UIWindow *)window skippingViewController:(nullable UIViewController *)skipVC {
    if (!window || !window.rootViewController) return;
    BOOL enable = [self shouldBeautifyNow];
    if (enable) [self ensureSharedWallpaperLoaded];
    [self walkAndStyleController:window.rootViewController skipping:skipVC enable:enable];
}

- (void)reloadAllActiveBackdrops {
    self.styleRevision++;
    BOOL enable = [self shouldBeautifyNow];
    if (enable) [self ensureSharedWallpaperLoaded];
    for (UIViewController *vc in [self.trackedControllers.allObjects copy]) {
        if (vc.navigationController) {
            [self applyThemeToNavigationController:vc.navigationController enable:enable];
        }
        if (vc.tabBarController) {
            [self applyThemeToTabBarController:vc.tabBarController enable:enable];
        }
        [self applyOrRestoreOnController:vc enable:enable force:YES];
    }
}

- (void)suspendAndPurgeTextures:(BOOL)purge {
    self.suspended = YES;
    self.decodeGeneration++;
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
