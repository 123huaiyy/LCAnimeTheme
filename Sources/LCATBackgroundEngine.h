#import <UIKit/UIKit.h>
#import "LCATThemeModel.h"

NS_ASSUME_NONNULL_BEGIN

// Hardware-downsampled ImageIO decoder (prevents 4K/8K wallpaper OOM crashes).
FOUNDATION_EXPORT void LCATLoadDownsampledImageAsync(NSString *filePath,
                                                     CGFloat maxPixelDimension,
                                                     void (^completion)(UIImage * _Nullable image));

// Full-bleed wallpaper & particle engine (static PNG/JPEG/HEIC, animated GIF, looping MP4,
// portrait/landscape independent media, blur/brightness/opacity/zoom/offset/crop, parallax,
// per-game crossfade override, and instant zero-leak teardown on game launch / background).
@interface LCATBackgroundEngineView : UIView

- (void)reloadFromSettings;
- (void)applyTemporaryGameBackgroundPath:(nullable NSString *)fullFilePath
                              themeColor:(nullable UIColor *)accentColor
                                animated:(BOOL)animated;
- (void)clearTemporaryGameBackgroundAnimated:(BOOL)animated;
- (void)updateScrollParallaxOffset:(CGFloat)scrollOffsetY;

// Performance guards: called before game launch, in background, on memory warning, or during multitask guest.
- (void)suspendForBackgroundOrGameLaunch:(BOOL)purgeDecodedTextures;
- (void)resumeForForeground;

@end

NS_ASSUME_NONNULL_END
