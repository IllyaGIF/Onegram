#import <Foundation/Foundation.h>

@interface TGIconBadge : NSObject

+ (bool)includesMutedChats;
+ (void)setIncludesMutedChats:(bool)includesMutedChats;
+ (bool)includesChannels;
+ (void)setIncludesChannels:(bool)includesChannels;
+ (bool)countsMessages;
+ (void)setCountsMessages:(bool)countsMessages;

+ (void)reset;
+ (void)updateWithUnreadChatsCount:(int)unreadChatsCount;
+ (void)updateWithServerCount:(NSInteger)serverCount;
+ (void)scheduleUpdate;
+ (void)conversationsChanged;

@end
