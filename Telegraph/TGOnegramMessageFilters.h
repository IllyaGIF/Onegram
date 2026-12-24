#import <Foundation/Foundation.h>

@class TGMessage;

typedef enum {
    TGOnegramFilterChatRuleDefault = 0,
    TGOnegramFilterChatRuleDisabled = 1
} TGOnegramFilterChatRule;

typedef enum {
    TGOnegramFilterVerdictNone = 0,
    TGOnegramFilterVerdictHide = 1,
    TGOnegramFilterVerdictDim = 2,
    TGOnegramFilterVerdictSpoiler = 3,
    TGOnegramFilterVerdictCollapse = 4
} TGOnegramFilterVerdict;

typedef enum {
    TGOnegramFilterScopeAny = 0,
    TGOnegramFilterScopeText = 1,
    TGOnegramFilterScopeSender = 2,
    TGOnegramFilterScopeForward = 3,
    TGOnegramFilterScopeButtons = 4,
    TGOnegramFilterScopeLinks = 5
} TGOnegramFilterScope;

typedef enum {
    TGOnegramFilterKindBlock = 0,
    TGOnegramFilterKindException = 1,
    TGOnegramFilterKindOnly = 2
} TGOnegramFilterKind;

@interface TGOnegramMessageFilters : NSObject

+ (NSArray *)patterns;
+ (void)setPatterns:(NSArray *)patterns;
+ (bool)isValidPattern:(NSString *)pattern;
+ (bool)regularExpressionsAvailable;
+ (NSString *)patternOfEntry:(id)entry;
+ (int64_t)peerIdOfEntry:(id)entry;
+ (bool)isExclusionEntry:(id)entry;
+ (id)entryWithPattern:(NSString *)pattern peerId:(int64_t)peerId exclusion:(bool)exclusion;
+ (id)entryWithPattern:(NSString *)pattern peerId:(int64_t)peerId kind:(TGOnegramFilterKind)kind scope:(TGOnegramFilterScope)scope;
+ (TGOnegramFilterKind)kindOfEntry:(id)entry;
+ (TGOnegramFilterScope)scopeOfEntry:(id)entry;
+ (NSInteger)actionForPeerId:(int64_t)peerId;
+ (NSInteger)actionOverrideForPeerId:(int64_t)peerId;
+ (void)setActionOverride:(NSInteger)action forPeerId:(int64_t)peerId;
+ (NSArray *)peerIdsWithRules;
+ (NSString *)escapedPatternForText:(NSString *)text;
+ (void)addEntry:(id)entry;
+ (TGOnegramFilterVerdict)verdictForMessage:(TGMessage *)message;
+ (bool)hidesMessage:(TGMessage *)message;
+ (bool)dimsMessage:(TGMessage *)message;
+ (bool)hidesNotificationForMessage:(TGMessage *)message;

+ (bool)isUserHidden:(int64_t)userId;
+ (void)setUserHidden:(int64_t)userId hidden:(bool)hidden;
+ (NSArray *)hiddenUserIds;

+ (bool)isDisabledInPeerId:(int64_t)peerId;
+ (void)setDisabled:(bool)disabled inPeerId:(int64_t)peerId;
+ (NSArray *)disabledPeerIds;

+ (void)reloadBlockedPeers;

+ (NSString *)exportedPatterns;
+ (NSUInteger)importPatternsFromString:(NSString *)string;

@end
