#import "LCATAppCells.h"
#import "LCATGlassAndDecor.h"
#import "LCATIconView.h"
#import "LCATCommon.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *LCATResolveGameAccent(LCATAppEntry *entry,
                                      LCATGameCustomConfig *gameConfig,
                                      UIImage * _Nullable cover,
                                      UIImage * _Nullable icon,
                                      LCATSettingsStore *settings) {
    if (gameConfig.themeColorHex.length > 0) {
        return [LCATSettingsStore colorFromHex:gameConfig.themeColorHex fallback:[settings resolvedPrimaryColor]];
    }
    if (settings.autoGameAccentColor) {
        UIImage *sample = cover ?: icon;
        NSString *key = cover ? [entry.storageKey stringByAppendingString:@":cover"] : entry.storageKey;
        UIColor *autoColor = LCATExtractDominantColorForImage(sample, key);
        if (autoColor) return autoColor;
    }
    return [settings resolvedPrimaryColor];
}

static UIColor *LCATAdaptiveDesktopLabelColor(LCATSettingsStore *settings, BOOL isDarkWall) {
    if (!settings.followsSystemAppearance && settings.customTextColorHex.length > 0) {
        return [settings resolvedTextColor];
    }
    if (isDarkWall) {
        return [UIColor colorWithWhite:1.0 alpha:0.96];
    }
    return [UIColor colorWithRed:0.06 green:0.09 blue:0.14 alpha:0.92];
}

static void LCATApplyAdaptiveLabelShadow(UILabel *label, BOOL isDarkWall, BOOL needsShadow, LCATSettingsStore *settings) {
    if (!settings.complexBgReadabilityEnabled || (!isDarkWall && !needsShadow)) {
        label.layer.shadowOpacity = 0.0;
        label.layer.shadowRadius = 0.0;
        return;
    }
    label.layer.shadowColor = isDarkWall ? UIColor.blackColor.CGColor : [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    label.layer.shadowOpacity = isDarkWall ? 0.42f : 0.55f;
    label.layer.shadowRadius = isDarkWall ? 2.4f : 1.6f;
    label.layer.shadowOffset = CGSizeMake(0, isDarkWall ? 1.0f : 0.5f);
    label.layer.masksToBounds = NO;
}

static UILabel *LCATMakeBadgeLabel(NSString *text, UIColor *bg, UIColor *fg) {
    UILabel *l = [UILabel new];
    l.text = text;
    l.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightBold];
    l.textColor = fg;
    l.backgroundColor = bg;
    l.textAlignment = NSTextAlignmentCenter;
    l.layer.cornerRadius = 6.0;
    l.clipsToBounds = YES;
    return l;
}

#pragma mark - LCATBaseAppCell

@interface LCATBaseAppCell ()
@property (nonatomic, strong, nullable) UIButton *jiggleDeleteButton;
@property (nonatomic, copy, nullable) void (^jiggleDeleteHandler)(void);
@property (nonatomic) BOOL jiggleActive;
@end

@implementation LCATBaseAppCell

- (void)prepareForReuse {
    [super prepareForReuse];
    self.representedKey = nil;
    self.targetIconSizeOverride = 0.0;
    [self.contentView.layer removeAllAnimations];
    self.contentView.transform = CGAffineTransformIdentity;
    self.contentView.alpha = 1.0;
    [self setJiggleEditing:NO phase:0 showDeleteBadge:NO onDeleteTapped:nil];
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    self.representedKey = entry.storageKey;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    NSString *title = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.accessibilityLabel = title;
    NSMutableArray<NSString *> *vals = [NSMutableArray array];
    if (entry.isLocked) [vals addObject:@"已锁定"];
    if (entry.isJITNeeded) [vals addObject:@"需要 JIT"];
    self.accessibilityValue = vals.count ? [vals componentsJoinedByString:@"，"] : nil;
}

- (void)updateIconImage:(UIImage *)icon {}
- (void)updateCoverImage:(nullable UIImage *)cover {}

- (UIView *)contextMenuPreviewTargetView {
    return self.contentView;
}

- (CGFloat)contextMenuPreviewCornerRadius {
    return 18.0;
}

- (void)ensureJiggleDeleteButton {
    if (self.jiggleDeleteButton) return;
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(0, 0, 22, 22);
    btn.layer.cornerRadius = 11.0;
    btn.clipsToBounds = YES;
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialLight]];
    blur.frame = btn.bounds;
    blur.userInteractionEnabled = NO;
    [btn addSubview:blur];
    UIImageSymbolConfiguration *sym = [UIImageSymbolConfiguration configurationWithPointSize:11.0 weight:UIImageSymbolWeightBold];
    UIImageView *minus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"minus" withConfiguration:sym]];
    minus.tintColor = [UIColor colorWithWhite:0.15 alpha:0.90];
    minus.contentMode = UIViewContentModeCenter;
    minus.frame = btn.bounds;
    minus.userInteractionEnabled = NO;
    [btn addSubview:minus];
    btn.hidden = YES;
    [btn addTarget:self action:@selector(handleJiggleDeleteTap) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:btn];
    self.jiggleDeleteButton = btn;
}

- (void)handleJiggleDeleteTap {
    LCATHapticImpact(UIImpactFeedbackStyleMedium, 0.7);
    if (self.jiggleDeleteHandler) self.jiggleDeleteHandler();
}

- (void)layoutJiggleDeleteBadge {
    if (!self.jiggleDeleteButton || self.jiggleDeleteButton.hidden) return;
    UIView *target = [self contextMenuPreviewTargetView];
    CGRect targetFrame = [target convertRect:target.bounds toView:self.contentView];
    self.jiggleDeleteButton.center = CGPointMake(MAX(12.0, CGRectGetMinX(targetFrame) + 3.0),
                                                 MAX(12.0, CGRectGetMinY(targetFrame) + 3.0));
    [self.contentView bringSubviewToFront:self.jiggleDeleteButton];
}

- (void)setJiggleEditing:(BOOL)editing
                   phase:(CFTimeInterval)phase
         showDeleteBadge:(BOOL)showDelete
          onDeleteTapped:(nullable void (^)(void))onDelete {
    self.jiggleActive = editing;
    self.jiggleDeleteHandler = [onDelete copy];
    if (editing) {
        if (showDelete) {
            [self ensureJiggleDeleteButton];
            self.jiggleDeleteButton.hidden = NO;
            [self layoutJiggleDeleteBadge];
        } else {
            self.jiggleDeleteButton.hidden = YES;
        }
        if (![self.contentView.layer animationForKey:@"lcat_springboard_jiggle"]) {
            CAKeyframeAnimation *rot = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
            rot.values = @[@(-0.032), @(0.032), @(-0.032)];
            rot.duration = 0.25;
            rot.repeatCount = HUGE_VALF;

            CAKeyframeAnimation *bob = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
            bob.values = @[@(-0.6), @(0.6), @(-0.6)];
            bob.duration = 0.28;
            bob.repeatCount = HUGE_VALF;

            CAAnimationGroup *grp = [CAAnimationGroup animation];
            grp.animations = @[rot, bob];
            grp.duration = 0.28;
            grp.repeatCount = HUGE_VALF;
            grp.timeOffset = phase;
            grp.removedOnCompletion = NO;
            [self.contentView.layer addAnimation:grp forKey:@"lcat_springboard_jiggle"];
        }
    } else {
        [self.contentView.layer removeAnimationForKey:@"lcat_springboard_jiggle"];
        self.jiggleDeleteButton.hidden = YES;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.jiggleActive) {
        [self layoutJiggleDeleteBadge];
    }
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (self.jiggleActive) return;
    LCATSettingsStore *store = [LCATSettingsStore shared];
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled() || ![store effectiveAnimationsEnabled];
    CGFloat scale = (highlighted && !reduceMotion) ? 0.975 : 1.0;
    UIViewAnimationOptions opts = UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction;
    if (highlighted || reduceMotion) {
        [UIView animateWithDuration:0.08 delay:0 options:(opts | UIViewAnimationOptionCurveEaseOut) animations:^{
            self.contentView.transform = CGAffineTransformMakeScale(scale, scale);
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.78 initialSpringVelocity:0.35 options:opts animations:^{
            self.contentView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

@end

#pragma mark - 1. LCATDesktopGridCell

@interface LCATDesktopGridCell ()
@property (nonatomic, strong) LCATIconView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic) CGFloat resolvedIconSize;
@property (nonatomic) CGFloat resolvedTitleSpacing;
@property (nonatomic) CGFloat resolvedTitleHeight;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATDesktopGridCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;

        _iconView = [LCATIconView new];
        [self.contentView addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.90;
        _titleLabel.numberOfLines = 1;
        [self.contentView addSubview:_titleLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.iconView resetPressStateImmediately];
}

- (void)setHighlighted:(BOOL)highlighted {
    // Keep title stationary and never leak wallpaper through icon alpha — let LCATIconView handle native dark press overlay
    [super setHighlighted:highlighted];
    if (self.jiggleActive) return;
    // Cancel base cell transform so only the icon itself gently scales, matching iOS SpringBoard
    self.contentView.transform = CGAffineTransformIdentity;
    [self.iconView setPressed:highlighted animated:YES];
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);

    CGFloat fallbackIcon = settings.iconSize > 1.0 ? settings.iconSize : 60.0;
    self.resolvedIconSize = self.targetIconSizeOverride > 1.0 ? self.targetIconSizeOverride : fallbackIcon;
    BOOL widePad = (UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad);
    self.resolvedTitleSpacing = widePad ? 6.0 : 5.0;
    self.resolvedTitleHeight = widePad ? 18.0 : 16.0;
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    CGFloat baseFont = (settings.fontSize > 1.0 && fabs(settings.fontSize - 13.0) > 0.5)
        ? MIN(15.0, MAX(10.0, settings.fontSize - 1.0))
        : (widePad ? 13.0 : 12.0);
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:baseFont weight:UIFontWeightMedium];
    self.titleLabel.textColor = LCATAdaptiveDesktopLabelColor(settings, self.darkWallContext);
    self.titleLabel.hidden = !settings.showAppNames;
    LCATApplyAdaptiveLabelShadow(self.titleLabel, self.darkWallContext, self.needsTextShadowContext, settings);

    [self.iconView configureWithImage:icon
                             cacheKey:entry.storageKey
                               accent:accent
                             settings:settings
                           isDarkWall:self.darkWallContext
                             needsJIT:entry.isJITNeeded
                             isLocked:entry.isLocked
                          minimalMode:NO];
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.iconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
}

- (UIView *)contextMenuPreviewTargetView { return self.iconView.iconClipView; }
- (CGFloat)contextMenuPreviewCornerRadius { return [self.iconView currentCornerRadius]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat scale = MAX(1.0, self.traitCollection.displayScale);
    CGFloat sz = MAX(36.0, MIN(w - 8.0, self.resolvedIconSize > 1.0 ? self.resolvedIconSize : 60.0));
    CGFloat ix = floor(((w - sz) * 0.5) * scale) / scale;
    self.iconView.frame = CGRectMake(ix, 2.0, sz, sz);
    CGFloat ty = CGRectGetMaxY(self.iconView.frame) + self.resolvedTitleSpacing;
    self.titleLabel.frame = CGRectMake(2.0, ty, MAX(20.0, w - 4.0), self.resolvedTitleHeight);
}

@end

#pragma mark - 2. LCATAnimeCardCell

@interface LCATAnimeCardCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *bannerImageView;
@property (nonatomic, strong) CAGradientLayer *bannerScrim;
@property (nonatomic, strong) LCATIconView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *sharedBadge;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATAnimeCardCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;

        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:20.0];
        _glassCard.interactiveGlass = NO;
        _glassCard.userInteractionEnabled = NO;
        [self.contentView addSubview:_glassCard];

        _bannerImageView = [UIImageView new];
        _bannerImageView.contentMode = UIViewContentModeScaleAspectFill;
        _bannerImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_bannerImageView];

        _bannerScrim = [CAGradientLayer layer];
        _bannerScrim.startPoint = CGPointMake(0.5, 0.0);
        _bannerScrim.endPoint = CGPointMake(0.5, 1.0);
        [_bannerImageView.layer addSublayer:_bannerScrim];

        _iconView = [LCATIconView new];
        [_glassCard.contentView addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_titleLabel];

        _subtitleLabel = [UILabel new];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_subtitleLabel];

        _sharedBadge = LCATMakeBadgeLabel(@"共享", [UIColor colorWithRed:0.26 green:0.62 blue:0.94 alpha:0.88], UIColor.whiteColor);
        [_glassCard.contentView addSubview:_sharedBadge];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.iconView resetPressStateImmediately];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (!self.jiggleActive) {
        [self.iconView setPressed:highlighted animated:YES];
    }
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];

    LCATThemePreset *preset = [settings activePreset];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    UIColor *border = (isSelected || settings.autoGameAccentColor) ? accent : [settings resolvedCardBorderColor];
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    [self.glassCard applyThemeWithTint:preset.cardTintColor
                           borderColor:border
                               opacity:settings.cardOpacity
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    self.bannerImageView.image = cover ?: icon;
    self.bannerImageView.alpha = cover ? 0.92 : 0.24;
    self.bannerScrim.colors = @[
        (id)[UIColor.clearColor CGColor],
        (id)[(preset.isDark ? [UIColor colorWithWhite:0.05 alpha:0.85] : [UIColor colorWithWhite:1.0 alpha:0.80]) CGColor]
    ];

    [self.iconView configureWithImage:icon
                             cacheKey:entry.storageKey
                               accent:accent
                             settings:settings
                           isDarkWall:preset.isDark
                             needsJIT:entry.isJITNeeded
                             isLocked:entry.isLocked
                          minimalMode:NO];

    NSString *title = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.text = title;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(12.5, settings.fontSize + 0.5) weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [settings resolvedTextColor];
    self.titleLabel.hidden = !settings.showAppNames;

    NSString *bio = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.remark.length ? entry.remark : (entry.version.length ? [@"v" stringByAppendingString:entry.version] : entry.bundleId));
    self.subtitleLabel.text = bio;
    self.subtitleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(10.0, settings.fontSize - 2.0) weight:UIFontWeightRegular];
    self.subtitleLabel.textColor = [settings resolvedSecondaryTextColor];
    self.sharedBadge.hidden = !entry.isShared;

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.03, 1.03);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.iconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
    if (!self.bannerImageView.image) self.bannerImageView.image = icon;
}

- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) {
        self.bannerImageView.image = cover;
        self.bannerImageView.alpha = 0.92;
    }
}

- (UIView *)contextMenuPreviewTargetView { return self.glassCard; }
- (CGFloat)contextMenuPreviewCornerRadius { return self.glassCard.cornerRadius; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;

    CGFloat bannerH = floor(h * 0.58);
    self.bannerImageView.frame = CGRectMake(0, 0, w, bannerH);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bannerScrim.frame = self.bannerImageView.bounds;
    [CATransaction commit];

    CGFloat iconSz = MIN(42.0, MAX(34.0, h * 0.24));
    self.iconView.frame = CGRectMake(10, h - iconSz - 10, iconSz, iconSz);

    CGFloat textX = CGRectGetMaxX(self.iconView.frame) + 10;
    CGFloat textW = MAX(20, w - textX - 10);
    self.titleLabel.frame = CGRectMake(textX, CGRectGetMinY(self.iconView.frame) + 1, textW, 20);
    self.subtitleLabel.frame = CGRectMake(textX, CGRectGetMaxY(self.titleLabel.frame) + 2, textW, 15);
    self.sharedBadge.frame = CGRectMake(w - 38, 8, 30, 15);
}

@end

#pragma mark - 3. LCATHorizontalCoverCell

@interface LCATHorizontalCoverCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *coverImageView;
@property (nonatomic, strong) CAGradientLayer *bottomGradient;
@property (nonatomic, strong) LCATIconView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *bioLabel;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATHorizontalCoverCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:22.0];
        _glassCard.interactiveGlass = NO;
        _glassCard.userInteractionEnabled = NO;
        [self.contentView addSubview:_glassCard];

        _coverImageView = [UIImageView new];
        _coverImageView.contentMode = UIViewContentModeScaleAspectFill;
        _coverImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_coverImageView];

        _bottomGradient = [CAGradientLayer layer];
        _bottomGradient.colors = @[
            (id)[UIColor.clearColor CGColor],
            (id)[[UIColor colorWithWhite:0.04 alpha:0.84] CGColor]
        ];
        _bottomGradient.locations = @[@0.38, @1.0];
        [_coverImageView.layer addSublayer:_bottomGradient];

        _iconView = [LCATIconView new];
        [_glassCard.contentView addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.textColor = UIColor.whiteColor;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_titleLabel];

        _bioLabel = [UILabel new];
        _bioLabel.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];
        _bioLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_bioLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.iconView resetPressStateImmediately];
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    [self.glassCard applyThemeWithTint:accent
                           borderColor:isSelected ? accent : [settings resolvedCardBorderColor]
                               opacity:settings.cardOpacity
                                isDark:YES
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    self.coverImageView.image = cover ?: icon;
    self.coverImageView.alpha = cover ? 0.98 : 0.42;

    [self.iconView configureWithImage:icon
                             cacheKey:entry.storageKey
                               accent:accent
                             settings:settings
                           isDarkWall:YES
                             needsJIT:entry.isJITNeeded
                             isLocked:entry.isLocked
                          minimalMode:NO];

    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(15.0, settings.fontSize + 3.0) weight:UIFontWeightBold];
    self.titleLabel.hidden = !settings.showAppNames;

    NSString *fallbackMeta = entry.version.length ? [NSString stringWithFormat:@"v%@", entry.version] : entry.bundleId;
    self.bioLabel.text = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.remark.length ? entry.remark : fallbackMeta);
    self.bioLabel.font = [[LCATFontManager shared] fontOfSize:MAX(11.0, settings.fontSize - 1.0) weight:UIFontWeightRegular];

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.035, 1.035);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.iconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
    if (!self.coverImageView.image) self.coverImageView.image = icon;
}
- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) { self.coverImageView.image = cover; self.coverImageView.alpha = 0.98; }
}

- (UIView *)contextMenuPreviewTargetView { return self.glassCard; }
- (CGFloat)contextMenuPreviewCornerRadius { return self.glassCard.cornerRadius; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    self.coverImageView.frame = self.glassCard.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bottomGradient.frame = self.coverImageView.bounds;
    [CATransaction commit];

    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;
    self.iconView.frame = CGRectMake(14, h - 66, 52, 52);
    self.titleLabel.frame = CGRectMake(78, h - 62, w - 94, 24);
    self.bioLabel.frame = CGRectMake(78, h - 36, w - 94, 18);
}

@end

#pragma mark - 4. LCATLargePosterCell

@interface LCATLargePosterCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *posterImageView;
@property (nonatomic, strong) CAGradientLayer *posterGradient;
@property (nonatomic, strong) LCATIconView *miniIconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATLargePosterCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:18.0];
        _glassCard.interactiveGlass = NO;
        _glassCard.userInteractionEnabled = NO;
        [self.contentView addSubview:_glassCard];

        _posterImageView = [UIImageView new];
        _posterImageView.contentMode = UIViewContentModeScaleAspectFill;
        _posterImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_posterImageView];

        _posterGradient = [CAGradientLayer layer];
        _posterGradient.colors = @[
            (id)[UIColor.clearColor CGColor],
            (id)[[UIColor colorWithWhite:0.03 alpha:0.84] CGColor]
        ];
        _posterGradient.locations = @[@0.52, @1.0];
        [_posterImageView.layer addSublayer:_posterGradient];

        _miniIconView = [LCATIconView new];
        [_glassCard.contentView addSubview:_miniIconView];

        _titleLabel = [UILabel new];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.textColor = UIColor.whiteColor;
        [_glassCard.contentView addSubview:_titleLabel];

        _metaLabel = [UILabel new];
        _metaLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _metaLabel.textColor = [UIColor colorWithWhite:0.86 alpha:1.0];
        [_glassCard.contentView addSubview:_metaLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.miniIconView resetPressStateImmediately];
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    LCATThemePreset *preset = [settings activePreset];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    [self.glassCard applyThemeWithTint:preset.cardTintColor
                           borderColor:isSelected ? accent : [settings resolvedCardBorderColor]
                               opacity:settings.cardOpacity
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    self.posterImageView.image = cover ?: icon;
    self.posterImageView.alpha = cover ? 1.0 : 0.45;
    self.miniIconView.hidden = (cover != nil);
    [self.miniIconView configureWithImage:icon
                                 cacheKey:entry.storageKey
                                   accent:accent
                                 settings:settings
                               isDarkWall:YES
                                 needsJIT:entry.isJITNeeded
                                 isLocked:entry.isLocked
                              minimalMode:NO];

    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(13.0, settings.fontSize + 0.5) weight:UIFontWeightBold];
    self.titleLabel.hidden = !settings.showAppNames;

    self.metaLabel.text = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.isShared ? @"共享应用" : @"私有应用");
    self.metaLabel.font = [[LCATFontManager shared] fontOfSize:MAX(10.0, settings.fontSize - 2.0) weight:UIFontWeightRegular];

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.03, 1.03);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.miniIconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
    if (!self.posterImageView.image) self.posterImageView.image = icon;
}
- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) {
        self.posterImageView.image = cover;
        self.posterImageView.alpha = 1.0;
        self.miniIconView.hidden = YES;
    }
}

- (UIView *)contextMenuPreviewTargetView { return self.glassCard; }
- (CGFloat)contextMenuPreviewCornerRadius { return self.glassCard.cornerRadius; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    self.posterImageView.frame = self.glassCard.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.posterGradient.frame = self.posterImageView.bounds;
    [CATransaction commit];

    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;
    self.miniIconView.frame = CGRectMake(10, h - 46, 36, 36);
    CGFloat textX = self.miniIconView.hidden ? 12.0 : 54.0;
    CGFloat textW = MAX(20.0, w - textX - 12.0);
    self.titleLabel.frame = CGRectMake(textX, h - 46, textW, 20);
    self.metaLabel.frame = CGRectMake(textX, h - 25, textW, 15);
}

@end

#pragma mark - 5. LCATMinimalIconCell

@interface LCATMinimalIconCell ()
@property (nonatomic, strong) LCATIconView *iconView;
@property (nonatomic) CGFloat resolvedIconSize;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATMinimalIconCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        _iconView = [LCATIconView new];
        [self.contentView addSubview:_iconView];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.iconView resetPressStateImmediately];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (self.jiggleActive) return;
    self.contentView.transform = CGAffineTransformIdentity;
    [self.iconView setPressed:highlighted animated:YES];
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    CGFloat fallbackSz = settings.iconSize > 1.0 ? settings.iconSize * 0.88 : 52.0;
    self.resolvedIconSize = self.targetIconSizeOverride > 1.0 ? self.targetIconSizeOverride : fallbackSz;
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    [self.iconView configureWithImage:icon
                             cacheKey:entry.storageKey
                               accent:accent
                             settings:settings
                           isDarkWall:self.darkWallContext
                             needsJIT:entry.isJITNeeded
                             isLocked:entry.isLocked
                          minimalMode:YES];
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.iconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
}

- (UIView *)contextMenuPreviewTargetView { return self.iconView.iconClipView; }
- (CGFloat)contextMenuPreviewCornerRadius { return [self.iconView currentCornerRadius]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat scale = MAX(1.0, self.traitCollection.displayScale);
    CGFloat maxSz = MIN(w - 6.0, h - 4.0);
    CGFloat sz = MAX(36.0, MIN(maxSz, self.resolvedIconSize > 1.0 ? self.resolvedIconSize : 52.0));
    CGFloat ix = floor(((w - sz) * 0.5) * scale) / scale;
    CGFloat iy = floor(((h - sz) * 0.5) * scale) / scale;
    self.iconView.frame = CGRectMake(ix, iy, sz, sz);
}

@end

#pragma mark - 6. LCATBannerTileCell

@interface LCATBannerTileCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *coverImageView;
@property (nonatomic, strong) CAGradientLayer *horizontalScrim;
@property (nonatomic, strong) LCATIconView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *tagPill;
@property (nonatomic) BOOL cachedSmartTrim;
@end

@implementation LCATBannerTileCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:20.0];
        _glassCard.interactiveGlass = NO;
        _glassCard.userInteractionEnabled = NO;
        [self.contentView addSubview:_glassCard];

        _coverImageView = [UIImageView new];
        _coverImageView.contentMode = UIViewContentModeScaleAspectFill;
        _coverImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_coverImageView];

        _horizontalScrim = [CAGradientLayer layer];
        _horizontalScrim.startPoint = CGPointMake(0.0, 0.5);
        _horizontalScrim.endPoint = CGPointMake(1.0, 0.5);
        [_coverImageView.layer addSublayer:_horizontalScrim];

        _iconView = [LCATIconView new];
        [_glassCard.contentView addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_titleLabel];

        _subtitleLabel = [UILabel new];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_subtitleLabel];

        _tagPill = LCATMakeBadgeLabel(@"", UIColor.clearColor, UIColor.labelColor);
        [_glassCard.contentView addSubview:_tagPill];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [self.iconView resetPressStateImmediately];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (!self.jiggleActive) {
        [self.iconView setPressed:highlighted animated:YES];
    }
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    LCATThemePreset *preset = [settings activePreset];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    self.cachedSmartTrim = settings.smartIconNormalizeEnabled;

    [self.glassCard applyThemeWithTint:preset.cardTintColor
                           borderColor:isSelected ? accent : [settings resolvedCardBorderColor]
                               opacity:MIN(0.92, settings.cardOpacity + 0.08)
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    BOOL hasCover = (cover != nil);
    self.coverImageView.image = cover ?: icon;
    self.coverImageView.alpha = hasCover ? 0.90 : 0.14;

    UIColor *scrimBase = preset.isDark ? [UIColor colorWithWhite:0.06 alpha:0.92] : [UIColor colorWithWhite:1.0 alpha:0.90];
    UIColor *scrimMid = preset.isDark ? [UIColor colorWithWhite:0.06 alpha:0.55] : [UIColor colorWithWhite:1.0 alpha:0.45];
    self.horizontalScrim.colors = @[
        (id)scrimBase.CGColor,
        (id)scrimMid.CGColor,
        (id)[UIColor.clearColor CGColor]
    ];
    self.horizontalScrim.locations = @[@0.0, @0.32, @0.85];

    [self.iconView configureWithImage:icon
                             cacheKey:entry.storageKey
                               accent:accent
                             settings:settings
                           isDarkWall:preset.isDark
                             needsJIT:entry.isJITNeeded
                             isLocked:entry.isLocked
                          minimalMode:NO];

    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(15.0, settings.fontSize + 2.5) weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [settings resolvedTextColor];
    self.titleLabel.hidden = !settings.showAppNames;

    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (gameConfig.categoryTag.length > 0) [parts addObject:gameConfig.categoryTag];
    else if (gameConfig.gameBio.length > 0) [parts addObject:gameConfig.gameBio];
    else if (entry.version.length > 0) [parts addObject:[@"v" stringByAppendingString:entry.version]];
    if (gameConfig.playCount > 0) [parts addObject:[NSString stringWithFormat:@"%lu次", (unsigned long)gameConfig.playCount]];
    self.subtitleLabel.text = parts.count ? [parts componentsJoinedByString:@" · "] : entry.bundleId;
    self.subtitleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(11.0, settings.fontSize - 1.5) weight:UIFontWeightRegular];
    self.subtitleLabel.textColor = [settings resolvedSecondaryTextColor];

    if (entry.isShared) {
        self.tagPill.hidden = NO;
        self.tagPill.text = @"共享";
        self.tagPill.backgroundColor = [accent colorWithAlphaComponent:0.18];
        self.tagPill.textColor = accent;
    } else {
        self.tagPill.hidden = YES;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    [self.iconView updateRawImage:icon cacheKey:self.representedKey trimOuterBands:self.cachedSmartTrim];
    if (!self.coverImageView.image) self.coverImageView.image = icon;
}

- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) {
        self.coverImageView.image = cover;
        self.coverImageView.alpha = 0.90;
    }
}

- (UIView *)contextMenuPreviewTargetView { return self.glassCard; }
- (CGFloat)contextMenuPreviewCornerRadius { return self.glassCard.cornerRadius; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;

    CGFloat coverW = floor(w * 0.56);
    self.coverImageView.frame = CGRectMake(w - coverW, 0, coverW, h);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.horizontalScrim.frame = self.coverImageView.bounds;
    [CATransaction commit];

    CGFloat iconSz = MIN(56.0, MAX(44.0, h - 28.0));
    self.iconView.frame = CGRectMake(14.0, floor((h - iconSz) * 0.5), iconSz, iconSz);

    CGFloat textX = CGRectGetMaxX(self.iconView.frame) + 12.0;
    CGFloat textW = MAX(40.0, w - textX - 16.0);
    CGFloat midY = floor(h * 0.5);
    self.titleLabel.frame = CGRectMake(textX, midY - 21.0, textW, 22.0);
    self.subtitleLabel.frame = CGRectMake(textX, midY + 4.0, textW, 17.0);
    self.tagPill.frame = CGRectMake(w - 44.0, 10.0, 34.0, 16.0);
}

@end

#pragma mark - 7. LCATFolderCell

@interface LCATFolderCell ()
@property (nonatomic, strong) LCATGlassView *folderGlass;
@property (nonatomic, strong) NSArray<UIImageView *> *miniIcons;
@property (nonatomic, strong) UILabel *moreBadge;
@property (nonatomic, strong) UILabel *titleLabel;
@end

@implementation LCATFolderCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;
        _folderGlass = [[LCATGlassView alloc] initWithCornerRadius:26.0];
        _folderGlass.interactiveGlass = NO;
        _folderGlass.userInteractionEnabled = NO;
        [self.contentView addSubview:_folderGlass];

        NSMutableArray<UIImageView *> *arr = [NSMutableArray arrayWithCapacity:4];
        for (int i = 0; i < 4; i++) {
            UIImageView *iv = [UIImageView new];
            iv.contentMode = UIViewContentModeScaleAspectFill;
            iv.clipsToBounds = YES;
            if (@available(iOS 13.0, *)) {
                iv.layer.cornerCurve = kCACornerCurveContinuous;
            }
            [_folderGlass.contentView addSubview:iv];
            [arr addObject:iv];
        }
        _miniIcons = arr;

        _moreBadge = [UILabel new];
        _moreBadge.textAlignment = NSTextAlignmentCenter;
        _moreBadge.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
        _moreBadge.clipsToBounds = YES;
        if (@available(iOS 13.0, *)) {
            _moreBadge.layer.cornerCurve = kCACornerCurveContinuous;
        }
        _moreBadge.hidden = YES;
        [_folderGlass.contentView addSubview:_moreBadge];

        _titleLabel = [UILabel new];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.88;
        [self.contentView addSubview:_titleLabel];
    }
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.contentView.transform = CGAffineTransformIdentity;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    CGFloat scale = highlighted ? 0.96 : 1.0;
    [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.contentView.transform = CGAffineTransformMakeScale(scale, scale);
    } completion:nil];
}

- (void)configureWithTitle:(NSString *)title
                   entries:(NSArray<LCATAppEntry *> *)entries
                 iconImages:(NSArray<UIImage *> *)icons
                totalCount:(NSUInteger)totalCount
                  settings:(LCATSettingsStore *)settings
                isDarkWall:(BOOL)isDarkWall
           needsTextShadow:(BOOL)needsTextShadow {
    LCATThemePreset *preset = [settings activePreset];
    [self.folderGlass applyThemeWithTint:preset.cardTintColor
                             borderColor:[settings resolvedCardBorderColor]
                                 opacity:MIN(0.86, MAX(0.50, settings.cardOpacity))
                                  isDark:preset.isDark
                            glassEnabled:YES
                       preferNativeGlass:settings.preferNativeLiquidGlass
                          glassIntensity:MAX(0.45, settings.glassIntensity)];
    self.folderGlass.interactiveGlass = NO;
    self.folderGlass.userInteractionEnabled = NO;

    BOOL showMore = (totalCount > 4);
    for (NSUInteger i = 0; i < 4; i++) {
        UIImageView *iv = self.miniIcons[i];
        if (i == 3 && showMore) {
            iv.hidden = YES;
        } else if (i < icons.count) {
            iv.hidden = NO;
            iv.image = icons[i];
        } else {
            iv.hidden = YES;
            iv.image = nil;
        }
    }

    if (showMore) {
        self.moreBadge.hidden = NO;
        self.moreBadge.text = [NSString stringWithFormat:@"+%lu", (unsigned long)(totalCount - 3)];
        self.moreBadge.backgroundColor = preset.isDark ? [UIColor colorWithWhite:1.0 alpha:0.14] : [UIColor colorWithWhite:0.0 alpha:0.08];
        self.moreBadge.textColor = [settings resolvedTextColor];
    } else {
        self.moreBadge.hidden = YES;
    }

    self.titleLabel.text = title;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(11.5, settings.fontSize - 0.5) weight:UIFontWeightMedium];
    self.titleLabel.textColor = LCATAdaptiveDesktopLabelColor(settings, isDarkWall);
    LCATApplyAdaptiveLabelShadow(self.titleLabel, isDarkWall, needsTextShadow, settings);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat tileSz = MIN(w - 8.0, h - 26.0);
    CGFloat tx = floor((w - tileSz) * 0.5);
    self.folderGlass.frame = CGRectMake(tx, 2.0, tileSz, tileSz);
    self.folderGlass.layer.cornerRadius = MAX(18.0, tileSz * 0.22);

    CGFloat pad = MAX(10.0, tileSz * 0.12);
    CGFloat gap = MAX(6.0, tileSz * 0.08);
    CGFloat cellSz = floor((tileSz - pad * 2.0 - gap) * 0.5);
    CGFloat miniRadius = MAX(6.0, cellSz * 0.2237);

    for (NSUInteger i = 0; i < 4; i++) {
        NSUInteger row = i / 2;
        NSUInteger col = i % 2;
        CGRect f = CGRectMake(pad + col * (cellSz + gap), pad + row * (cellSz + gap), cellSz, cellSz);
        self.miniIcons[i].frame = f;
        self.miniIcons[i].layer.cornerRadius = miniRadius;
        if (i == 3) {
            self.moreBadge.frame = f;
            self.moreBadge.layer.cornerRadius = miniRadius;
        }
    }

    self.titleLabel.frame = CGRectMake(2.0, CGRectGetMaxY(self.folderGlass.frame) + 5.0, MAX(20.0, w - 4.0), 18.0);
}

@end
