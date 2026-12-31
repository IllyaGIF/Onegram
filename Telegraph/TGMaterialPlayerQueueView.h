#import <UIKit/UIKit.h>

@class TGMusicPlayerItem;
@class TGMusicPlayerPlaylist;
@class TGMusicPlayerStatus;

@interface TGMaterialPlayerQueueView : UIView

@property (nonatomic, copy) void (^itemLongPressed)(TGMusicPlayerItem *item, bool queued);
@property (nonatomic, copy) void (^searchPressed)(void);
@property (nonatomic, copy) void (^willDismiss)(void);
@property (nonatomic, assign) CGFloat bottomInset;

- (instancetype)initWithFrame:(CGRect)frame palette:(NSDictionary *)palette;

- (void)setPalette:(NSDictionary *)palette;
- (void)setPlaylist:(TGMusicPlayerPlaylist *)playlist;
- (void)setStatus:(TGMusicPlayerStatus *)status;

- (void)present;
- (void)dismiss;

@end
