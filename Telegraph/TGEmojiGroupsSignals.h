#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

typedef enum {
    TGEmojiGroupsKindEmoji = 0,
    TGEmojiGroupsKindStickers = 1,
    TGEmojiGroupsKindStatus = 2,
    TGEmojiGroupsKindProfilePhoto = 3
} TGEmojiGroupsKind;

@interface TGEmojiGroup : NSObject

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, readonly) int64_t iconDocumentId;
@property (nonatomic, strong, readonly) NSArray *emoticons;
@property (nonatomic, readonly) bool isPremium;

@end

@interface TGEmojiGroupsSignals : NSObject

+ (SSignal *)groupsForKind:(TGEmojiGroupsKind)kind;

+ (SSignal *)customEmojiInGroup:(TGEmojiGroup *)group installedPacks:(NSArray *)installedPacks;
+ (SSignal *)customEmojiForQuery:(NSString *)query installedPacks:(NSArray *)installedPacks;
+ (SSignal *)stickersInGroup:(TGEmojiGroup *)group;
+ (SSignal *)stickersForQuery:(NSString *)query emoticons:(NSArray *)emoticons;

+ (SSignal *)featuredEmojiPacks;
+ (SSignal *)installEmojiPackWithId:(int64_t)packId accessHash:(int64_t)accessHash;

@end
