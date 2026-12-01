#import <UIKit/UIKit.h>
#import "LCATHostBridge.h"
#import "LCATThemeModel.h"

NS_ASSUME_NONNULL_BEGIN

// Shared base cell handling elastic press bounce, card scale, icon glow/border, and badges.
@interface LCATBaseAppCell : UICollectionViewCell
@property (nonatomic, copy, nullable) NSString *representedKey;
- (void)configureWithEntry:(LCATAppEntry *)entry
                gameConfig:(LCATGameCustomConfig *)gameConfig
                      icon:(nullable UIImage *)icon
                     cover:(nullable UIImage *)cover
                  settings:(LCATSettingsStore *)settings
                isSelected:(BOOL)isSelected;
- (void)updateIconImage:(UIImage *)icon;
- (void)updateCoverImage:(nullable UIImage *)cover;
@end

// Layout 1: iOS Desktop Grid Mode
@interface LCATDesktopGridCell : LCATBaseAppCell
@end

// Layout 2: Anime Game Card Mode (HSR / Genshin Liquid Glass Card with cover + icon + bio + badges)
@interface LCATAnimeCardCell : LCATBaseAppCell
@end

// Layout 3: Horizontal Game Cover Mode (Console-style 16:9 cover carousel)
@interface LCATHorizontalCoverCell : LCATBaseAppCell
@end

// Layout 4: Large Poster Showcase Mode (Editorial 2:3 vertical game poster)
@interface LCATLargePosterCell : LCATBaseAppCell
@end

// Layout 5: Minimalist Icon Mode (Ultra-clean floating icons)
@interface LCATMinimalIconCell : LCATBaseAppCell
@end

NS_ASSUME_NONNULL_END
