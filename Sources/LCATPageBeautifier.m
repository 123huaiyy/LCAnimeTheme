#import "LCATPageBeautifier.h"
#import "LCATCommon.h"
#import "LCATThemeModel.h"
#import "LCATGlassAndDecor.h"
#import "LCATBackgroundEngine.h"
#import "LCATEmbeddedAssets.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>

static const void *kLCATSecondaryBackdropKey = &kLCATSecondaryBackdropKey;
static const NSInteger kLCATSecondaryBackdropTag = 0x4C434154;

@interface LCATSecondaryBackdropView : UIView
@property (nonatomic, strong) CAGradientLayer *gradLayer;
@property (nonatomic, strong) UIImageView *wallpaperView;
@property (nonatomic, strong) UIVisualEffectView *frostBlurView;
@property (nonatomic, strong) UIView *readabilityVeil;
@property (nonatomic, strong) UIImageView *cornerEmblemLeft;
@property (nonatomic, strong) UIImageView *cornerEmblemRight;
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
        _gradLayer.startPoint = CGPointMake(0.1, 0.0);
        _gradLayer.endPoint = CGPointMake(0.9, 1.0);
        [self.layer addSublayer:_gradLayer];

        _wallpaperView = [UIImageView new];
        _wallpaperView.contentMode = UIViewContentModeScaleAspectFill;
        _wallpaperView.clipsToBounds = YES;
        [self addSubview:_wallpaperView];

        _frostBlurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial]];
        [self addSubview:_frostBlurView];

        _readabilityVeil = [UIView new];
        [self addSubview:_readabilityVeil];

        _cornerEmblemLeft = [UIImageView new];
        _cornerEmblemLeft.contentMode = UIViewContentModeScaleAspectFit;
        _cornerEmblemLeft.alpha = 0.42;
        [self addSubview:_cornerEmblemLeft];

        _cornerEmblemRight = [UIImageView new];
        _cornerEmblemRight.contentMode = UIViewContentModeScaleAspectFit;
        _cornerEmblemRight.alpha = 0.42;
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
    self.readabilityVeil.frame = b;

    CGFloat botSafe = self.window ? self.window.safeAreaInsets.bottom : self.safeAreaInsets.bottom;
    CGFloat bottomY = MAX(80.0, b.size.height - botSafe - 92.0);
    self.cornerEmblemLeft.frame = CGRectMake(14.0, bottomY, 30.0, 30.0);
    self.cornerEmblemRight.frame = CGRectMake(MAX(14.0, b.size.width - 44.0), bottomY, 30.0, 30.0);
}

- (void)applyThemeWithCachedImage:(nullable UIImage *)wallpaper {
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    self.gradLayer.colors = @[(id)p.canvasTopColor.CGColor, (id)p.canvasBottomColor.CGColor];
    self.wallpaperView.image = wallpaper;
    self.wallpaperView.alpha = wallpaper ? MIN(0.75, MAX(0.32, s.backgroundOpacity * 0.72)) : 0.0;

    UIBlurEffectStyle blurStyle = p.isDark ? UIBlurEffectStyleSystemThinMaterialDark : UIBlurEffectStyleSystemThinMaterialLight;
    self.frostBlurView.effect = [UIBlurEffect effectWithStyle:blurStyle];
    self.frostBlurView.alpha = s.ultraMinimalMode ? 0.0 : (wallpaper ? MAX(0.45, s.backgroundBlur) : 0.20);

    UIColor *veilBase = p.isDark ? p.canvasTopColor : UIColor.whiteColor;
    self.readabilityVeil.backgroundColor = [veilBase colorWithAlphaComponent:wallpaper ? (p.isDark ? 0.44 : 0.34) : 0.12];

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
        // Keep secondary pages ultra-lightweight: skip video decoder on Settings/Tweaks/Sources!
        return nil;
    }
    NSString *full = [LCATSubdirectory(@"Backgrounds") stringByAppendingPathComponent:rel];
    return [NSFileManager.defaultManager fileExistsAtPath:full] ? full : nil;
}

- (void)ensureSharedWallpaperLoaded {
    if (self.suspended) return;
    NSString *path = [self currentStaticWallpaperFullPath];
    if (!path) {
        self.loadedWallpaperPath = nil;
        self.sharedWallpaperImage = nil;
        return;
    }
    if ([self.loadedWallpaperPath isEqualToString:path] && self.sharedWallpaperImage) return;
    self.loadedWallpaperPath = path;
    NSUInteger gen = ++self.decodeGeneration;
    __weak typeof(self) weakSelf = self;
    LCATLoadDownsampledImageAsync(path, 1100.0, ^(UIImage * _Nullable img) {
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

static void LCATStyleSwiftUIListHierarchy(UIView *view,
                                         BOOL enable,
                                         UIColor *cellSurface,
                                         UIColor *borderColor,
                                         NSUInteger depth) {
    if (!view || view.tag == kLCATSecondaryBackdropTag || depth > 7) return;
    NSString *clsName = NSStringFromClass(view.class);

    // Clear opaque backing of SwiftUI List/Form containers (UICollectionView / UITableView / Hosting wrapper)
    if ([view isKindOfClass:UICollectionView.class] || [view isKindOfClass:UITableView.class]) {
        view.backgroundColor = enable ? UIColor.clearColor : nil;
        if ([view isKindOfClass:UITableView.class]) {
            ((UITableView *)view).backgroundView = nil;
        }
        if ([view isKindOfClass:UICollectionView.class]) {
            ((UICollectionView *)view).backgroundView = nil;
        }
    } else if ([clsName containsString:@"ListCollectionView"] ||
               [clsName containsString:@"HostingView"] ||
               [clsName containsString:@"ScrollView"]) {
        if (enable && view.backgroundColor && ![view.backgroundColor isEqual:UIColor.clearColor]) {
            CGFloat alpha = 0;
            [view.backgroundColor getRed:nil green:nil blue:nil alpha:&alpha];
            if (alpha > 0.95) {
                view.backgroundColor = UIColor.clearColor;
            }
        }
    }

    // Softly frost grouped list cells on Sources / Tweaks / Settings without hurting text readability
    if ([view isKindOfClass:UICollectionViewCell.class] || [view isKindOfClass:UITableViewCell.class]) {
        if (enable) {
            view.backgroundColor = UIColor.clearColor;
            if ([view isKindOfClass:UICollectionViewCell.class]) {
                UICollectionViewCell *cell = (UICollectionViewCell *)view;
                if (cell.backgroundView) {
                    cell.backgroundView.backgroundColor = cellSurface;
                    cell.backgroundView.layer.borderWidth = 0.6;
                    cell.backgroundView.layer.borderColor = [borderColor colorWithAlphaComponent:0.28].CGColor;
                } else {
                    cell.contentView.backgroundColor = cellSurface;
                }
            } else if ([view isKindOfClass:UITableViewCell.class]) {
                UITableViewCell *cell = (UITableViewCell *)view;
                cell.backgroundColor = cellSurface;
            }
        } else {
            view.backgroundColor = nil;
            if ([view isKindOfClass:UICollectionViewCell.class]) {
                UICollectionViewCell *cell = (UICollectionViewCell *)view;
                cell.contentView.backgroundColor = nil;
                if (cell.backgroundView) {
                    cell.backgroundView.backgroundColor = nil;
                    cell.backgroundView.layer.borderWidth = 0.0;
                }
            }
        }
        return; // Don't recurse inside cell labels/toggles/icons
    }

    for (UIView *sub in view.subviews) {
        LCATStyleSwiftUIListHierarchy(sub, enable, cellSurface, borderColor, depth + 1);
    }
}

- (void)applyThemeToNavigationController:(UINavigationController *)nav enable:(BOOL)enable {
    if (!nav || !nav.navigationBar) return;
    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    if (enable && s.applyGlobalBarTheming) {
        UINavigationBarAppearance *nap = [UINavigationBarAppearance new];
        [nap configureWithTransparentBackground];
        nap.backgroundEffect = [UIBlurEffect effectWithStyle:p.isDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
        nap.backgroundColor = [p.cardTintColor colorWithAlphaComponent:p.isDark ? 0.18 : 0.24];
        nap.titleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};
        nap.largeTitleTextAttributes = @{NSForegroundColorAttributeName: [s resolvedTextColor]};
        nav.navigationBar.standardAppearance = nap;
        nav.navigationBar.scrollEdgeAppearance = nap;
        nav.navigationBar.tintColor = [s resolvedPrimaryColor];
    } else if (!enable) {
        UINavigationBarAppearance *def = [UINavigationBarAppearance new];
        [def configureWithDefaultBackground];
        nav.navigationBar.standardAppearance = def;
        nav.navigationBar.scrollEdgeAppearance = nil;
        nav.navigationBar.tintColor = nil;
    }
}

- (void)applyOrRestoreOnController:(UIViewController *)vc enable:(BOOL)enable {
    if (!vc || !vc.isViewLoaded || !vc.view) return;
    NSString *clsName = NSStringFromClass(vc.class);
    // Never restyle system pickers, alerts, or our own launcher/editor VCs
    if ([clsName hasPrefix:@"LCAT"] || [clsName hasPrefix:@"UIAlert"] || [clsName hasPrefix:@"PHPicker"] || [clsName hasPrefix:@"UIDocument"]) {
        return;
    }
    if (![clsName containsString:@"HostingController"]) return;

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];
    LCATSecondaryBackdropView *bg = objc_getAssociatedObject(vc, kLCATSecondaryBackdropKey);

    if (enable) {
        if (!bg || bg.superview != vc.view) {
            [bg removeFromSuperview];
            bg = [[LCATSecondaryBackdropView alloc] initWithFrame:vc.view.bounds];
            [vc.view insertSubview:bg atIndex:0];
            objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, bg, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        bg.frame = vc.view.bounds;
        if (vc.view.subviews.firstObject != bg) {
            [vc.view sendSubviewToBack:bg];
        }
        [bg applyThemeWithCachedImage:self.sharedWallpaperImage];
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.tintColor = [s resolvedPrimaryColor];

        UIColor *cellSurface = [p.cardTintColor colorWithAlphaComponent:p.isDark ? MAX(0.42, s.cardOpacity * 0.72) : MAX(0.56, s.cardOpacity * 0.86)];
        LCATStyleSwiftUIListHierarchy(vc.view, YES, cellSurface, [s resolvedCardBorderColor], 0);
        [self.trackedControllers addObject:vc];
    } else {
        if (bg) {
            [bg removeFromSuperview];
            objc_setAssociatedObject(vc, kLCATSecondaryBackdropKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        vc.view.backgroundColor = nil;
        vc.view.tintColor = nil;
        LCATStyleSwiftUIListHierarchy(vc.view, NO, UIColor.clearColor, UIColor.clearColor, 0);
    }
}

- (void)walkAndStyleController:(UIViewController *)vc skipping:(nullable UIViewController *)skipVC enable:(BOOL)enable {
    if (!vc || vc == skipVC) return;
    if ([vc isKindOfClass:UITabBarController.class]) {
        UITabBarController *tbc = (UITabBarController *)vc;
        LCATSettingsStore *s = [LCATSettingsStore shared];
        LCATThemePreset *p = [s activePreset];
        if (tbc.tabBar) {
            if (enable && s.applyGlobalBarTheming) {
                UITabBarAppearance *ap = [UITabBarAppearance new];
                [ap configureWithTransparentBackground];
                ap.backgroundEffect = [UIBlurEffect effectWithStyle:p.isDark ? UIBlurEffectStyleSystemUltraThinMaterialDark : UIBlurEffectStyleSystemUltraThinMaterialLight];
                ap.backgroundColor = [p.cardTintColor colorWithAlphaComponent:p.isDark ? 0.24 : 0.30];
                tbc.tabBar.standardAppearance = ap;
                tbc.tabBar.scrollEdgeAppearance = ap;
                tbc.tabBar.tintColor = [s resolvedPrimaryColor];
            } else if (!enable) {
                UITabBarAppearance *def = [UITabBarAppearance new];
                [def configureWithDefaultBackground];
                tbc.tabBar.standardAppearance = def;
                tbc.tabBar.scrollEdgeAppearance = nil;
                tbc.tabBar.tintColor = nil;
            }
        }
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
            [self applyOrRestoreOnController:top enable:enable];
        }
        return;
    }
    [self applyOrRestoreOnController:vc enable:enable];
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
    BOOL enable = [self shouldBeautifyNow];
    if (enable) [self ensureSharedWallpaperLoaded];
    for (UIViewController *vc in [self.trackedControllers.allObjects copy]) {
        if (vc.navigationController) {
            [self applyThemeToNavigationController:vc.navigationController enable:enable];
        }
        [self applyOrRestoreOnController:vc enable:enable];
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
