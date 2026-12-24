#import <Foundation/Foundation.h>

@interface TGOnegramSubtitleCue : NSObject

@property (nonatomic, readonly) NSTimeInterval start;
@property (nonatomic, readonly) NSTimeInterval end;
@property (nonatomic, strong, readonly) NSString *text;

@end

@interface TGOnegramSubtitles : NSObject

@property (nonatomic, strong, readonly) NSArray *cues;

+ (bool)isSubtitleFileName:(NSString *)fileName;
+ (instancetype)subtitlesWithData:(NSData *)data;
- (NSString *)textAtTime:(NSTimeInterval)time;

@end
