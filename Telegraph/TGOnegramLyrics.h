#import <Foundation/Foundation.h>

@class SSignal;
@class TGMusicPlayerItem;
@class TGMusicPlayerStatus;

@interface TGOnegramLyricsLine : NSObject

@property (nonatomic, readonly) NSTimeInterval time;
@property (nonatomic, strong, readonly) NSString *text;

@end

@interface TGOnegramLyricsResult : NSObject

@property (nonatomic, strong, readonly) NSArray *lines;
@property (nonatomic, readonly) bool synced;
@property (nonatomic, readonly) bool instrumental;
@property (nonatomic, strong, readonly) NSString *source;

+ (instancetype)resultWithTimeline:(NSArray *)timeline;
- (NSInteger)lineForStatus:(TGMusicPlayerStatus *)status nextDelay:(NSTimeInterval *)nextDelay;
- (NSString *)plainText;

@end

@interface TGOnegramLyrics : NSObject

+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item;
+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item geniusOnly:(bool)geniusOnly;
+ (SSignal *)lyricsForItem:(TGMusicPlayerItem *)item geniusOnly:(bool)geniusOnly duration:(int32_t)duration;
+ (TGOnegramLyricsResult *)resultWithText:(NSString *)text source:(NSString *)source;
+ (void)forgetLyricsForItem:(TGMusicPlayerItem *)item;
+ (void)forgetLyricsForItem:(TGMusicPlayerItem *)item duration:(int32_t)duration;

@end
