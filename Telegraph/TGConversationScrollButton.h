#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

@class TGPresentation;

typedef NS_ENUM(NSInteger, TGConversationScrollButtonKind)
{
    TGConversationScrollButtonKindDown,
    TGConversationScrollButtonKindMentions,
    TGConversationScrollButtonKindReactions
};

@interface TGConversationScrollButton : TGModernButton

@property (nonatomic, strong) TGPresentation *presentation;
@property (nonatomic) NSInteger badgeCount;

- (instancetype)initWithKind:(TGConversationScrollButtonKind)kind;

@end
