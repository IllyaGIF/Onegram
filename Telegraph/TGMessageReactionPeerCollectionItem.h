#import "TGCollectionItem.h"
#import "TGCollectionItemView.h"

@interface TGMessageReactionPeerCollectionItem : TGCollectionItem

@property (nonatomic, strong) id peer;
@property (nonatomic, copy) NSString *reaction;
@property (nonatomic) int32_t date;
@property (nonatomic) bool dateIsReaction;
@property (nonatomic, copy) void (^activated)(void);

+ (NSString *)dateTextForDate:(int32_t)date;

@end

@interface TGMessageReactionPeerCollectionItemView : TGCollectionItemView

- (void)setPeer:(id)peer reaction:(NSString *)reaction date:(int32_t)date dateIsReaction:(bool)dateIsReaction;

@end
