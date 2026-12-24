#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/PSCoding.h"

@class TLChatReactions;

typedef enum {
    TGChatReactionModeNone = 0,
    TGChatReactionModeAll = 1,
    TGChatReactionModeSome = 2
} TGChatReactionMode;

@interface TGChatReactionSettings : NSObject <PSCoding>

@property (nonatomic, readonly) TGChatReactionMode mode;
@property (nonatomic, readonly) bool allowCustom;
@property (nonatomic, strong, readonly) NSArray *emojis;
@property (nonatomic, strong, readonly) NSArray *customEmojiIds;
@property (nonatomic, readonly) int32_t limit;
@property (nonatomic, readonly) bool paidEnabled;

- (instancetype)initWithMode:(TGChatReactionMode)mode allowCustom:(bool)allowCustom emojis:(NSArray *)emojis customEmojiIds:(NSArray *)customEmojiIds limit:(int32_t)limit paidEnabled:(bool)paidEnabled;
- (instancetype)initWithTL:(TLChatReactions *)reactions limit:(int32_t)limit paidEnabled:(bool)paidEnabled;

- (TLChatReactions *)tlReactions;

@end
