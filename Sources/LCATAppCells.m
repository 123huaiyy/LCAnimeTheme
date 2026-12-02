#import "LCATAppCells.h"
#import "LCATGlassAndDecor.h"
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

static void LCATApplyIconDecoration(UIImageView *iconView,
                                    UIView *glowWrapper,
                                    CGFloat iconSize,
                                    LCATSettingsStore *settings,
                                    UIColor *accent) {
    CGFloat radius = settings.iconCornerRadius > 0.5 ? MIN(settings.iconCornerRadius, iconSize * 0.5) : iconSize * 0.2237;
    iconView.layer.cornerRadius = radius;
    iconView.layer.cornerCurve = kCACornerCurveContinuous;
    iconView.clipsToBounds = YES;

    if (settings.iconBorderEnabled) {
        iconView.layer.borderWidth = 1.2;
        iconView.layer.borderColor = [[settings resolvedCardBorderColor] colorWithAlphaComponent:0.75].CGColor;
    } else {
        iconView.layer.borderWidth = 0.0;
    }

    if (glowWrapper) {
        glowWrapper.layer.cornerRadius = radius;
        if (settings.iconGlowEnabled && !settings.ultraMinimalMode) {
            glowWrapper.layer.shadowColor = accent.CGColor;
            glowWrapper.layer.shadowRadius = settings.activePreset.defaultGlowRadius * 0.7;
            glowWrapper.layer.shadowOffset = CGSizeMake(0, 3);
            glowWrapper.layer.shadowOpacity = settings.activePreset.isDark ? 0.45 : 0.28;
        } else {
            glowWrapper.layer.shadowOpacity = 0.0;
        }
    }
}

#pragma mark - LCATBaseAppCell

@implementation LCATBaseAppCell

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    self.representedKey = entry.storageKey;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
}

- (void)updateIconImage:(UIImage *)icon {}
- (void)updateCoverImage:(nullable UIImage *)cover {}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    LCATSettingsStore *store = [LCATSettingsStore shared];
    if (![store effectiveAnimationsEnabled] || !store.animIconBounceEnabled) {
        self.contentView.alpha = highlighted ? 0.72 : 1.0;
        return;
    }
    CGFloat dur = [store effectiveDuration:highlighted ? 0.14 : 0.34];
    if (highlighted) {
        [UIView animateWithDuration:dur delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            self.contentView.transform = CGAffineTransformMakeScale(0.93, 0.93);
            self.contentView.alpha = 0.88;
        } completion:nil];
    } else {
        [UIView animateWithDuration:dur delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.7 options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self.contentView.transform = CGAffineTransformIdentity;
            self.contentView.alpha = 1.0;
        } completion:nil];
    }
}

@end

#pragma mark - 1. LCATDesktopGridCell

@interface LCATDesktopGridCell ()
@property (nonatomic, strong) UIView *iconShadowWrap;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *jitBadge;
@property (nonatomic, strong) UIImageView *lockBadge;
@property (nonatomic) CGFloat cachedIconSize;
@property (nonatomic) BOOL cachedShowName;
@end

@implementation LCATDesktopGridCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;

        _iconShadowWrap = [UIView new];
        _iconShadowWrap.backgroundColor = UIColor.clearColor;
        [self.contentView addSubview:_iconShadowWrap];

        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        [_iconShadowWrap addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _titleLabel.numberOfLines = 1;
        [self.contentView addSubview:_titleLabel];

        _jitBadge = LCATMakeBadgeLabel(@"JIT", [UIColor colorWithRed:0.94 green:0.55 blue:0.18 alpha:0.92], UIColor.whiteColor);
        _jitBadge.hidden = YES;
        [self.contentView addSubview:_jitBadge];

        _lockBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
        _lockBadge.contentMode = UIViewContentModeCenter;
        _lockBadge.tintColor = UIColor.whiteColor;
        _lockBadge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
        _lockBadge.layer.cornerRadius = 9;
        _lockBadge.clipsToBounds = YES;
        _lockBadge.hidden = YES;
        [self.contentView addSubview:_lockBadge];
    }
    return self;
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);

    self.cachedIconSize = settings.iconSize;
    self.cachedShowName = settings.showAppNames;
    self.iconView.image = icon ?: [UIImage systemImageNamed:@"app.fill"];
    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:settings.fontSize weight:UIFontWeightMedium];
    self.titleLabel.textColor = [settings resolvedTextColor];
    self.titleLabel.hidden = !settings.showAppNames;
    self.titleLabel.layer.shadowColor = (settings.activePreset.isDark ? UIColor.blackColor : UIColor.whiteColor).CGColor;
    self.titleLabel.layer.shadowRadius = 3.0;
    self.titleLabel.layer.shadowOffset = CGSizeMake(0, 1);
    self.titleLabel.layer.shadowOpacity = 0.55;

    self.jitBadge.hidden = !(settings.showJITBadge && entry.isJITNeeded);
    self.lockBadge.hidden = !entry.isLocked;

    CGFloat maxSz = MIN(self.bounds.size.width - 8.0, self.cachedIconSize);
    LCATApplyIconDecoration(self.iconView, self.iconShadowWrap, MAX(40.0, maxSz), settings, accent);
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon { self.iconView.image = icon; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat sz = MAX(40.0, MIN(w - 8.0, self.cachedIconSize > 0 ? self.cachedIconSize : 60.0));
    self.iconShadowWrap.frame = CGRectMake((w - sz) * 0.5, 4.0, sz, sz);
    self.iconView.frame = self.iconShadowWrap.bounds;
    self.jitBadge.frame = CGRectMake(CGRectGetMaxX(self.iconShadowWrap.frame) - 24, 2, 26, 14);
    self.lockBadge.frame = CGRectMake(CGRectGetMaxX(self.iconShadowWrap.frame) - 18, CGRectGetMaxY(self.iconShadowWrap.frame) - 18, 18, 18);
    self.titleLabel.frame = CGRectMake(2, CGRectGetMaxY(self.iconShadowWrap.frame) + 6, w - 4, 18);
}

@end

#pragma mark - 2. LCATAnimeCardCell

@interface LCATAnimeCardCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *bannerImageView;
@property (nonatomic, strong) CAGradientLayer *bannerScrim;
@property (nonatomic, strong) UIView *accentStripe;
@property (nonatomic, strong) UIView *iconShadowWrap;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UILabel *jitBadge;
@property (nonatomic, strong) UILabel *sharedBadge;
@property (nonatomic, strong) UIImageView *lockBadge;
@end

@implementation LCATAnimeCardCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentView.backgroundColor = UIColor.clearColor;

        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:18.0];
        _glassCard.interactiveGlass = YES;
        [self.contentView addSubview:_glassCard];

        _bannerImageView = [UIImageView new];
        _bannerImageView.contentMode = UIViewContentModeScaleAspectFill;
        _bannerImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_bannerImageView];

        _bannerScrim = [CAGradientLayer layer];
        _bannerScrim.startPoint = CGPointMake(0.5, 0.0);
        _bannerScrim.endPoint = CGPointMake(0.5, 1.0);
        [_bannerImageView.layer addSublayer:_bannerScrim];

        _accentStripe = [UIView new];
        _accentStripe.layer.cornerRadius = 1.5;
        [_glassCard.contentView addSubview:_accentStripe];

        _iconShadowWrap = [UIView new];
        [_glassCard.contentView addSubview:_iconShadowWrap];

        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        [_iconShadowWrap addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_titleLabel];

        _subtitleLabel = [UILabel new];
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_subtitleLabel];

        _jitBadge = LCATMakeBadgeLabel(@"JIT", [UIColor colorWithRed:0.92 green:0.54 blue:0.16 alpha:0.92], UIColor.whiteColor);
        [_glassCard.contentView addSubview:_jitBadge];

        _sharedBadge = LCATMakeBadgeLabel(@"共享", [UIColor colorWithRed:0.26 green:0.62 blue:0.94 alpha:0.88], UIColor.whiteColor);
        [_glassCard.contentView addSubview:_sharedBadge];

        _lockBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
        _lockBadge.contentMode = UIViewContentModeCenter;
        _lockBadge.tintColor = UIColor.whiteColor;
        _lockBadge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.62];
        _lockBadge.layer.cornerRadius = 9;
        _lockBadge.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_lockBadge];
    }
    return self;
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

    [self.glassCard applyThemeWithTint:preset.cardTintColor
                           borderColor:border
                               opacity:settings.cardOpacity
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    self.bannerImageView.image = cover ?: icon;
    self.bannerImageView.alpha = cover ? 0.88 : 0.24;
    self.bannerScrim.colors = @[
        (id)[UIColor.clearColor CGColor],
        (id)[(preset.isDark ? [UIColor colorWithWhite:0.05 alpha:0.82] : [UIColor colorWithWhite:1.0 alpha:0.75]) CGColor]
    ];

    self.accentStripe.backgroundColor = accent;
    self.iconView.image = icon ?: [UIImage systemImageNamed:@"gamecontroller.fill"];
    LCATApplyIconDecoration(self.iconView, self.iconShadowWrap, 48.0, settings, accent);

    NSString *title = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.text = title;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(12.5, settings.fontSize + 0.5) weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [settings resolvedTextColor];
    self.titleLabel.hidden = !settings.showAppNames;

    NSString *bio = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.remark.length ? entry.remark : (entry.version.length ? [@"v" stringByAppendingString:entry.version] : entry.bundleId));
    self.subtitleLabel.text = bio;
    self.subtitleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(10.0, settings.fontSize - 2.0) weight:UIFontWeightRegular];
    self.subtitleLabel.textColor = [settings resolvedSecondaryTextColor];

    self.jitBadge.hidden = !(settings.showJITBadge && entry.isJITNeeded);
    self.sharedBadge.hidden = !entry.isShared;
    self.lockBadge.hidden = !entry.isLocked;

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.03, 1.03);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    self.iconView.image = icon;
    if (!self.bannerImageView.image) self.bannerImageView.image = icon;
}

- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) {
        self.bannerImageView.image = cover;
        self.bannerImageView.alpha = 0.88;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;

    CGFloat bannerH = floor(h * 0.54);
    self.bannerImageView.frame = CGRectMake(0, 0, w, bannerH);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bannerScrim.frame = self.bannerImageView.bounds;
    [CATransaction commit];

    self.accentStripe.frame = CGRectMake(10, bannerH - 3, 28, 3);
    CGFloat iconSz = MIN(48.0, MAX(38.0, h * 0.34));
    self.iconShadowWrap.frame = CGRectMake(10, h - iconSz - 10, iconSz, iconSz);
    self.iconView.frame = self.iconShadowWrap.bounds;

    CGFloat textX = CGRectGetMaxX(self.iconShadowWrap.frame) + 10;
    CGFloat textW = MAX(20, w - textX - 10);
    self.titleLabel.frame = CGRectMake(textX, CGRectGetMinY(self.iconShadowWrap.frame) + 3, textW, 20);
    self.subtitleLabel.frame = CGRectMake(textX, CGRectGetMaxY(self.titleLabel.frame) + 2, textW, 16);

    CGFloat badgeX = w - 8;
    if (!self.jitBadge.hidden) {
        badgeX -= 30;
        self.jitBadge.frame = CGRectMake(badgeX, 8, 30, 15);
        badgeX -= 4;
    }
    if (!self.sharedBadge.hidden) {
        badgeX -= 30;
        self.sharedBadge.frame = CGRectMake(badgeX, 8, 30, 15);
    }
    self.lockBadge.frame = CGRectMake(8, 8, 18, 18);
}

@end

#pragma mark - 3. LCATHorizontalCoverCell

@interface LCATHorizontalCoverCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *coverImageView;
@property (nonatomic, strong) CAGradientLayer *bottomGradient;
@property (nonatomic, strong) UIView *iconShadowWrap;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *bioLabel;
@property (nonatomic, strong) UILabel *jitBadge;
@end

@implementation LCATHorizontalCoverCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:22.0];
        _glassCard.interactiveGlass = YES;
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
        _bottomGradient.locations = @[@0.35, @1.0];
        [_coverImageView.layer addSublayer:_bottomGradient];

        _iconShadowWrap = [UIView new];
        [_glassCard.contentView addSubview:_iconShadowWrap];

        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        [_iconShadowWrap addSubview:_iconView];

        _titleLabel = [UILabel new];
        _titleLabel.textColor = UIColor.whiteColor;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_titleLabel];

        _bioLabel = [UILabel new];
        _bioLabel.textColor = [UIColor colorWithWhite:0.88 alpha:1.0];
        _bioLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_glassCard.contentView addSubview:_bioLabel];

        _jitBadge = LCATMakeBadgeLabel(@"JIT", [UIColor colorWithRed:0.94 green:0.55 blue:0.18 alpha:0.95], UIColor.whiteColor);
        [_glassCard.contentView addSubview:_jitBadge];
    }
    return self;
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);

    [self.glassCard applyThemeWithTint:accent
                           borderColor:isSelected ? accent : [settings resolvedCardBorderColor]
                               opacity:settings.cardOpacity
                                isDark:YES
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    self.coverImageView.image = cover ?: icon;
    self.coverImageView.alpha = cover ? 0.98 : 0.42;
    self.iconView.image = icon ?: [UIImage systemImageNamed:@"gamecontroller.fill"];
    LCATApplyIconDecoration(self.iconView, self.iconShadowWrap, 52.0, settings, accent);

    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(15.0, settings.fontSize + 3.0) weight:UIFontWeightBold];
    self.titleLabel.hidden = !settings.showAppNames;

    self.bioLabel.text = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.remark.length ? entry.remark : @"轻点启动 · 长按自定义专属封面与主题");
    self.bioLabel.font = [[LCATFontManager shared] fontOfSize:MAX(11.0, settings.fontSize - 1.0) weight:UIFontWeightRegular];
    self.jitBadge.hidden = !(settings.showJITBadge && entry.isJITNeeded);

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.035, 1.035);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    self.iconView.image = icon;
    if (!self.coverImageView.image) self.coverImageView.image = icon;
}
- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) { self.coverImageView.image = cover; self.coverImageView.alpha = 0.98; }
}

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
    self.iconShadowWrap.frame = CGRectMake(14, h - 66, 52, 52);
    self.iconView.frame = self.iconShadowWrap.bounds;
    self.titleLabel.frame = CGRectMake(78, h - 62, w - 94, 24);
    self.bioLabel.frame = CGRectMake(78, h - 36, w - 94, 18);
    self.jitBadge.frame = CGRectMake(w - 44, 12, 32, 17);
}

@end

#pragma mark - 4. LCATLargePosterCell

@interface LCATLargePosterCell ()
@property (nonatomic, strong) LCATGlassView *glassCard;
@property (nonatomic, strong) UIImageView *posterImageView;
@property (nonatomic, strong) LCATGlassView *bottomPlate;
@property (nonatomic, strong) UIImageView *miniIconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *metaLabel;
@property (nonatomic, strong) UILabel *jitBadge;
@end

@implementation LCATLargePosterCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _glassCard = [[LCATGlassView alloc] initWithCornerRadius:22.0];
        _glassCard.interactiveGlass = YES;
        [self.contentView addSubview:_glassCard];

        _posterImageView = [UIImageView new];
        _posterImageView.contentMode = UIViewContentModeScaleAspectFill;
        _posterImageView.clipsToBounds = YES;
        [_glassCard.contentView addSubview:_posterImageView];

        _bottomPlate = [[LCATGlassView alloc] initWithCornerRadius:14.0];
        [_glassCard.contentView addSubview:_bottomPlate];

        _miniIconView = [UIImageView new];
        _miniIconView.contentMode = UIViewContentModeScaleAspectFill;
        _miniIconView.layer.cornerRadius = 8.0;
        _miniIconView.clipsToBounds = YES;
        [_bottomPlate.contentView addSubview:_miniIconView];

        _titleLabel = [UILabel new];
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bottomPlate.contentView addSubview:_titleLabel];

        _metaLabel = [UILabel new];
        _metaLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_bottomPlate.contentView addSubview:_metaLabel];

        _jitBadge = LCATMakeBadgeLabel(@"JIT", [UIColor colorWithRed:0.94 green:0.55 blue:0.18 alpha:0.95], UIColor.whiteColor);
        [_glassCard.contentView addSubview:_jitBadge];
    }
    return self;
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

    [self.glassCard applyThemeWithTint:preset.cardTintColor
                           borderColor:isSelected ? accent : [settings resolvedCardBorderColor]
                               opacity:settings.cardOpacity
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:settings.glassIntensity];

    [self.bottomPlate applyThemeWithTint:preset.cardTintColor
                             borderColor:accent
                                 opacity:MIN(0.92, settings.cardOpacity + 0.14)
                                  isDark:preset.isDark
                            glassEnabled:settings.liquidGlassEnabled
                       preferNativeGlass:NO
                          glassIntensity:settings.glassIntensity];

    self.posterImageView.image = cover ?: icon;
    self.posterImageView.alpha = cover ? 1.0 : 0.48;
    self.miniIconView.image = icon ?: [UIImage systemImageNamed:@"gamecontroller.fill"];
    self.titleLabel.text = gameConfig.customDisplayName.length ? gameConfig.customDisplayName : entry.originalName;
    self.titleLabel.font = [[LCATFontManager shared] fontOfSize:MAX(13.0, settings.fontSize + 1.0) weight:UIFontWeightBold];
    self.titleLabel.textColor = [settings resolvedTextColor];
    self.titleLabel.hidden = !settings.showAppNames;

    self.metaLabel.text = gameConfig.gameBio.length ? gameConfig.gameBio : (entry.isShared ? @"共享应用" : @"私有应用");
    self.metaLabel.font = [[LCATFontManager shared] fontOfSize:MAX(10.0, settings.fontSize - 2.0) weight:UIFontWeightRegular];
    self.metaLabel.textColor = [settings resolvedSecondaryTextColor];
    self.jitBadge.hidden = !(settings.showJITBadge && entry.isJITNeeded);

    if (isSelected && [settings effectiveAnimationsEnabled] && settings.animCardScaleEnabled) {
        self.transform = CGAffineTransformMakeScale(1.03, 1.03);
    } else {
        self.transform = CGAffineTransformIdentity;
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon {
    self.miniIconView.image = icon;
    if (!self.posterImageView.image) self.posterImageView.image = icon;
}
- (void)updateCoverImage:(nullable UIImage *)cover {
    if (cover) { self.posterImageView.image = cover; self.posterImageView.alpha = 1.0; }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.glassCard.frame = self.contentView.bounds;
    self.posterImageView.frame = self.glassCard.bounds;
    CGFloat w = self.glassCard.bounds.size.width;
    CGFloat h = self.glassCard.bounds.size.height;
    CGFloat plateH = 54.0;
    self.bottomPlate.frame = CGRectMake(8, h - plateH - 8, w - 16, plateH);
    self.miniIconView.frame = CGRectMake(8, 9, 36, 36);
    self.titleLabel.frame = CGRectMake(52, 8, MAX(20, self.bottomPlate.bounds.size.width - 60), 20);
    self.metaLabel.frame = CGRectMake(52, 29, MAX(20, self.bottomPlate.bounds.size.width - 60), 16);
    self.jitBadge.frame = CGRectMake(w - 40, 10, 30, 16);
}

@end

#pragma mark - 5. LCATMinimalIconCell

@interface LCATMinimalIconCell ()
@property (nonatomic, strong) UIView *iconShadowWrap;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UIView *jitDot;
@property (nonatomic) CGFloat cachedIconSize;
@end

@implementation LCATMinimalIconCell

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _iconShadowWrap = [UIView new];
        [self.contentView addSubview:_iconShadowWrap];

        _iconView = [UIImageView new];
        _iconView.contentMode = UIViewContentModeScaleAspectFill;
        [_iconShadowWrap addSubview:_iconView];

        _jitDot = [UIView new];
        _jitDot.backgroundColor = [UIColor colorWithRed:0.95 green:0.56 blue:0.18 alpha:1.0];
        _jitDot.layer.cornerRadius = 4.0;
        _jitDot.layer.borderWidth = 1.0;
        _jitDot.layer.borderColor = UIColor.whiteColor.CGColor;
        _jitDot.hidden = YES;
        [self.contentView addSubview:_jitDot];
    }
    return self;
}

- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected {
    [super configureWithEntry:entry gameConfig:gameConfig icon:icon cover:cover settings:settings isSelected:isSelected];
    UIColor *accent = LCATResolveGameAccent(entry, gameConfig, cover, icon, settings);
    self.cachedIconSize = settings.iconSize;
    self.iconView.image = icon ?: [UIImage systemImageNamed:@"app.fill"];
    self.jitDot.hidden = !(settings.showJITBadge && entry.isJITNeeded);
    CGFloat sz = MAX(38.0, MIN(self.bounds.size.width - 6.0, settings.iconSize));
    LCATApplyIconDecoration(self.iconView, self.iconShadowWrap, sz, settings, accent);
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon { self.iconView.image = icon; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat sz = MAX(38.0, MIN(MIN(w, h) - 6.0, self.cachedIconSize > 0 ? self.cachedIconSize : 56.0));
    self.iconShadowWrap.frame = CGRectMake((w - sz) * 0.5, (h - sz) * 0.5, sz, sz);
    self.iconView.frame = self.iconShadowWrap.bounds;
    self.jitDot.frame = CGRectMake(CGRectGetMaxX(self.iconShadowWrap.frame) - 8, CGRectGetMinY(self.iconShadowWrap.frame), 8, 8);
}

@end
