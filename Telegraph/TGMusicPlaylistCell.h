#import <UIKit/UIKit.h>

@class TGMusicPlayerItem;
@class TGPresentation;

@interface TGMusicPlaylistCell : PSUICollectionViewCell

@property (nonatomic, strong) TGMusicPlayerItem *item;
@property (nonatomic, strong) TGPresentation *presentation;

- (void)setCurrent:(bool)current;
- (void)setPlaying:(bool)playing;
- (void)setQueuePosition:(NSUInteger)queuePosition;

@end

extern NSString *const TGMusicPlaylistCellKind;
extern const CGFloat TGMusicPlaylistCellHeight;
