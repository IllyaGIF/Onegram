#import <UIKit/UIKit.h>

@class TGMusicPlayerStatus;

@interface TGMaterialPlayerLyricsView : UIView

- (instancetype)initWithFrame:(CGRect)frame palette:(NSDictionary *)palette;

- (void)setPalette:(NSDictionary *)palette;
- (void)setCoverImage:(UIImage *)image;
- (void)setStatus:(TGMusicPlayerStatus *)status;

@end
