#import "TGCollectionItem.h"

@class TGStarGift;

@interface TGWalletHeaderCollectionItem : TGCollectionItem

@property (nonatomic, copy) void (^cardPressed)(void);
@property (nonatomic, copy) void (^addFundsPressed)(void);

- (void)setBalance:(int64_t)balance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address;
- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift;
- (void)setMotionActive:(bool)motionActive;

@end
