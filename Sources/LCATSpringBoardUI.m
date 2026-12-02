#import "LCATSpringBoardUI.h"
#import "LCATGlassAndDecor.h"
#import "LCATCommon.h"
#import <QuartzCore/QuartzCore.h>

#pragma mark - LCATDockItemButton

@interface LCATDockItemButton : UIButton <UIContextMenuInteractionDelegate>
@property (nonatomic, strong) LCATAppEntry *entry;
@property (nonatomic, strong) UIView *shadowWrap;
@property (nonatomic, strong) UIImageView *squircleView;
@property (nonatomic, copy, nullable) UIMenu * _Nullable (^menuProvider)(LCATAppEntry *entry);
@property (nonatomic) BOOL jiggleOn;
@end

@implementation LCATDockItemButton

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _shadowWrap = [UIView new];
        _shadowWrap.userInteractionEnabled = NO;
        [self addSubview:_shadowWrap];

        _squircleView = [UIImageView new];
        _squircleView.contentMode = UIViewContentModeScaleAspectFill;
        _squircleView.clipsToBounds = YES;
        _squircleView.layer.cornerCurve = kCACornerCurveContinuous;
        _squircleView.userInteractionEnabled = NO;
        [_shadowWrap addSubview:_squircleView];

        UIContextMenuInteraction *cm = [[UIContextMenuInteraction alloc] initWithDelegate:self];
        [self addInteraction:cm];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat sz = MIN(self.bounds.size.width, self.bounds.size.height);
    self.shadowWrap.frame = CGRectMake((self.bounds.size.width - sz) * 0.5, (self.bounds.size.height - sz) * 0.5, sz, sz);
    self.squircleView.frame = self.shadowWrap.bounds;
    CGFloat r = sz * 0.225;
    self.squircleView.layer.cornerRadius = r;
    self.shadowWrap.layer.cornerRadius = r;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (self.jiggleOn) return;
    [UIView animateWithDuration:highlighted ? 0.12 : 0.28
                          delay:0
         usingSpringWithDamping:0.65
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.shadowWrap.transform = highlighted ? CGAffineTransformMakeScale(0.90, 0.90) : CGAffineTransformIdentity;
        self.shadowWrap.alpha = highlighted ? 0.86 : 1.0;
    } completion:nil];
}

- (void)applyJiggle:(BOOL)editing phase:(CFTimeInterval)phase {
    self.jiggleOn = editing;
    if (editing) {
        if (![self.shadowWrap.layer animationForKey:@"lcat_dock_jiggle"]) {
            CAKeyframeAnimation *rot = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
            rot.values = @[@(-0.036), @(0.036), @(-0.036)];
            rot.duration = 0.25;
            rot.repeatCount = HUGE_VALF;
            rot.timeOffset = phase;
            rot.removedOnCompletion = NO;
            [self.shadowWrap.layer addAnimation:rot forKey:@"lcat_dock_jiggle"];
        }
    } else {
        [self.shadowWrap.layer removeAnimationForKey:@"lcat_dock_jiggle"];
    }
}

- (nullable UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                                 configurationForMenuAtLocation:(CGPoint)location {
    if (self.jiggleOn || !self.entry || !self.menuProvider) return nil;
    LCATAppEntry *entry = self.entry;
    UIMenu * _Nullable (^provider)(LCATAppEntry *) = self.menuProvider;
    return [UIContextMenuConfiguration configurationWithIdentifier:entry.storageKey
                                                   previewProvider:nil
                                                    actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> *suggestedActions) {
        return provider(entry);
    }];
}

- (nullable UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
             previewForHighlightingMenuWithConfiguration:(UIContextMenuConfiguration *)configuration {
    UIPreviewParameters *params = [UIPreviewParameters new];
    params.backgroundColor = UIColor.clearColor;
    params.visiblePath = [UIBezierPath bezierPathWithRoundedRect:self.squircleView.bounds
                                                    cornerRadius:self.squircleView.layer.cornerRadius];
    return [[UITargetedPreview alloc] initWithView:self.squircleView parameters:params];
}

- (nullable UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
               previewForDismissingMenuWithConfiguration:(UIContextMenuConfiguration *)configuration {
    return [self contextMenuInteraction:interaction previewForHighlightingMenuWithConfiguration:configuration];
}

@end

#pragma mark - LCATDesktopDockView

@interface LCATDesktopDockView ()
@property (nonatomic, strong) LCATGlassView *dockGlass;
@property (nonatomic, strong) NSMutableArray<LCATDockItemButton *> *itemButtons;
@property (nonatomic, copy) NSArray<LCATAppEntry *> *dockEntries;
@end

@implementation LCATDesktopDockView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _dockGlass = [[LCATGlassView alloc] initWithCornerRadius:29.0];
        _dockGlass.interactiveGlass = YES;
        [self addSubview:_dockGlass];
        _itemButtons = [NSMutableArray array];
        _dockEntries = @[];
    }
    return self;
}

- (void)configureWithEntries:(NSArray<LCATAppEntry *> *)entries
                iconProvider:(UIImage * _Nullable (^)(LCATAppEntry *entry))iconProvider
                    settings:(LCATSettingsStore *)settings
               jiggleEditing:(BOOL)jiggleEditing {
    LCATThemePreset *preset = [settings activePreset];
    [self.dockGlass applyThemeWithTint:preset.cardTintColor
                           borderColor:[settings resolvedCardBorderColor]
                               opacity:MIN(0.84, MAX(0.45, settings.cardOpacity * 0.92))
                                isDark:preset.isDark
                          glassEnabled:settings.liquidGlassEnabled
                     preferNativeGlass:settings.preferNativeLiquidGlass
                        glassIntensity:MAX(0.65, settings.glassIntensity)];

    NSUInteger count = MIN(4, entries.count);
    self.dockEntries = [entries subarrayWithRange:NSMakeRange(0, count)];

    while (self.itemButtons.count > count) {
        LCATDockItemButton *btn = self.itemButtons.lastObject;
        [btn removeFromSuperview];
        [self.itemButtons removeLastObject];
    }
    while (self.itemButtons.count < count) {
        LCATDockItemButton *btn = [LCATDockItemButton buttonWithType:UIButtonTypeCustom];
        [btn addTarget:self action:@selector(dockItemTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.dockGlass.contentView addSubview:btn];
        [self.itemButtons addObject:btn];
    }

    for (NSUInteger i = 0; i < count; i++) {
        LCATAppEntry *e = self.dockEntries[i];
        LCATDockItemButton *btn = self.itemButtons[i];
        btn.entry = e;
        btn.tag = (NSInteger)i;
        btn.menuProvider = self.menuProvider;
        UIImage *img = iconProvider ? iconProvider(e) : nil;
        btn.squircleView.image = img ?: [UIImage systemImageNamed:@"app.fill"];
        btn.squircleView.layer.borderWidth = 0.5;
        btn.squircleView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:preset.isDark ? 0.24 : 0.62].CGColor;
        btn.shadowWrap.layer.shadowColor = UIColor.blackColor.CGColor;
        btn.shadowWrap.layer.shadowRadius = 7.0;
        btn.shadowWrap.layer.shadowOffset = CGSizeMake(0, 3.0);
        btn.shadowWrap.layer.shadowOpacity = settings.ultraMinimalMode ? 0.0 : (preset.isDark ? 0.40 : 0.22);
        [btn applyJiggle:jiggleEditing phase:(i * 0.07)];
    }
    [self setNeedsLayout];
}

- (void)updateIconImage:(UIImage *)icon forStorageKey:(NSString *)storageKey {
    if (!icon || !storageKey.length) return;
    for (LCATDockItemButton *btn in self.itemButtons) {
        if ([btn.entry.storageKey isEqualToString:storageKey]) {
            btn.squircleView.image = icon;
        }
    }
}

- (void)setJiggleEditing:(BOOL)jiggleEditing {
    for (NSUInteger i = 0; i < self.itemButtons.count; i++) {
        [self.itemButtons[i] applyJiggle:jiggleEditing phase:(i * 0.07)];
    }
}

- (void)dockItemTapped:(LCATDockItemButton *)btn {
    if (btn.jiggleOn) return;
    if (btn.entry && self.onTapEntry) {
        LCATHapticSelection();
        self.onTapEntry(btn.entry);
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.dockGlass.frame = self.bounds;
    NSUInteger n = self.itemButtons.count;
    if (n == 0) return;

    CGFloat w = self.dockGlass.bounds.size.width;
    CGFloat h = self.dockGlass.bounds.size.height;
    CGFloat iconSz = MIN(58.0, MAX(44.0, h - 20.0));
    CGFloat sidePad = 18.0;
    CGFloat slotW = (w - sidePad * 2.0) / (CGFloat)MAX(1, n);
    for (NSUInteger i = 0; i < n; i++) {
        CGFloat cx = sidePad + slotW * ((CGFloat)i + 0.5);
        self.itemButtons[i].frame = CGRectMake(cx - iconSz * 0.5, (h - iconSz) * 0.5, iconSz, iconSz);
    }
}

@end

#pragma mark - LCATToastBannerView

static const NSInteger kLCATActiveToastTag = 0x544F4153;

@implementation LCATToastBannerView

+ (void)showInView:(UIView *)container
        symbolName:(NSString *)symbolName
           message:(NSString *)message {
    if (!container || message.length == 0) return;

    // Dismiss any previous active toast cleanly
    UIView *old = [container viewWithTag:kLCATActiveToastTag];
    [old removeFromSuperview];

    LCATSettingsStore *s = [LCATSettingsStore shared];
    LCATThemePreset *p = [s activePreset];

    LCATGlassView *pill = [[LCATGlassView alloc] initWithCornerRadius:20.0];
    pill.tag = kLCATActiveToastTag;
    pill.userInteractionEnabled = NO;
    [pill applyThemeWithTint:p.cardTintColor
                 borderColor:[s resolvedCardBorderColor]
                     opacity:0.90
                      isDark:p.isDark
                glassEnabled:s.liquidGlassEnabled
           preferNativeGlass:s.preferNativeLiquidGlass
              glassIntensity:MAX(0.75, s.glassIntensity)];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:13.5 weight:UIFontWeightSemibold];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName ?: @"checkmark.circle.fill" withConfiguration:cfg]];
    iv.tintColor = [s resolvedPrimaryColor];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    [pill.contentView addSubview:iv];

    UILabel *lbl = [UILabel new];
    lbl.text = message;
    lbl.font = [[LCATFontManager shared] fontOfSize:13.0 weight:UIFontWeightSemibold];
    lbl.textColor = [s resolvedTextColor];
    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
    [pill.contentView addSubview:lbl];

    CGFloat maxW = MIN(320.0, container.bounds.size.width - 40.0);
    CGSize txtSz = [lbl sizeThatFits:CGSizeMake(maxW - 48.0, 22.0)];
    CGFloat pw = MIN(maxW, MAX(120.0, txtSz.width + 48.0));
    CGFloat ph = 38.0;
    CGFloat topY = MAX(52.0, container.safeAreaInsets.top + 8.0);
    pill.frame = CGRectMake((container.bounds.size.width - pw) * 0.5, topY, pw, ph);
    iv.frame = CGRectMake(14.0, (ph - 18.0) * 0.5, 18.0, 18.0);
    lbl.frame = CGRectMake(38.0, 0, pw - 50.0, ph);

    pill.alpha = 0.0;
    pill.transform = CGAffineTransformMakeTranslation(0, -18.0);
    [container addSubview:pill];
    [container bringSubviewToFront:pill];

    [UIView animateWithDuration:0.32
                          delay:0
         usingSpringWithDamping:0.74
          initialSpringVelocity:0.6
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        pill.alpha = 1.0;
        pill.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.26
                              delay:1.55
                            options:UIViewAnimationOptionCurveEaseIn
                         animations:^{
            pill.alpha = 0.0;
            pill.transform = CGAffineTransformMakeTranslation(0, -14.0);
        } completion:^(BOOL f) {
            [pill removeFromSuperview];
        }];
    }];
}

@end
