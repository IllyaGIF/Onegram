#import <UIKit/UIKit.h>

@class TGStarGift;

#ifdef __cplusplus
extern "C" {
#endif

UIFont *TGWalletMonospaceFont(CGFloat size, bool bold);

#ifdef __cplusplus
}
#endif

@interface TGWalletCardView : UIView

@property (nonatomic, copy) void (^cardPressed)(void);
@property (nonatomic, copy) void (^qrPressed)(void);

- (void)setBalance:(int64_t)balance hasBalance:(bool)hasBalance fiatText:(NSString *)fiatText name:(NSString *)name address:(NSString *)address;
- (void)setStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift;
- (void)setMotionScale:(CGFloat)motionScale duration:(NSTimeInterval)duration;

+ (void)prepareForStickers:(NSArray *)stickers backgroundGift:(TGStarGift *)backgroundGift;
+ (CGSize)sizeForWidth:(CGFloat)width;
+ (UIImage *)gramIconWithSize:(CGFloat)size color:(UIColor *)color highlightColor:(UIColor *)highlightColor;

@end
