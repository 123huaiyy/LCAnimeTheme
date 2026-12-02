#import <UIKit/UIKit.h>
#import "LCATHostBridge.h"
#import "LCATThemeModel.h"

NS_ASSUME_NONNULL_BEGIN

// Authentic iOS 26 Liquid Glass Home Screen Floating Dock (up to 4 pinned/favorite squircle icons,
// native UIContextMenu lifted icon popup, and synchronized SpringBoard jiggle animation).
@interface LCATDesktopDockView : UIView
@property (nonatomic, copy, nullable) void (^onTapEntry)(LCATAppEntry *entry);
@property (nonatomic, copy, nullable) UIMenu * _Nullable (^menuProvider)(LCATAppEntry *entry);

- (void)configureWithEntries:(NSArray<LCATAppEntry *> *)entries
                iconProvider:(UIImage * _Nullable (^)(LCATAppEntry *entry))iconProvider
                    settings:(LCATSettingsStore *)settings
               jiggleEditing:(BOOL)jiggleEditing;
- (void)updateIconImage:(UIImage *)icon forStorageKey:(NSString *)storageKey;
- (void)setJiggleEditing:(BOOL)jiggleEditing;
@end

// Native iOS Dynamic Island / Liquid Glass floating pill toast for unobtrusive confirmation feedback.
@interface LCATToastBannerView : UIView
+ (void)showInView:(UIView *)container
        symbolName:(NSString *)symbolName
           message:(NSString *)message;
@end

NS_ASSUME_NONNULL_END
