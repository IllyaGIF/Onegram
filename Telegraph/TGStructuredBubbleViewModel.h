#import "TGContentBubbleViewModel.h"
#import "TGRichMessageTheme.h"

@class TGModernTextViewModel;

typedef void (^TGStructuredBubbleShapeBlock)(CGContextRef context, CGRect rect);

@interface TGStructuredBubbleViewModel : TGContentBubbleViewModel
{
    TGRichMessageTheme *_theme;
    int64_t _peerId;
}

- (void)readMessage:(TGMessage *)message;
- (NSString *)contentSignature;
- (void)buildContent;
- (CGFloat)contentWidthForAvailableWidth:(CGFloat)availableWidth;
- (CGFloat)layoutContentWithWidth:(CGFloat)width;
- (void)performAction:(NSString *)action payload:(id)payload;
- (NSDictionary *)selectionOptionsAtPoint:(CGPoint)point;

- (bool)isCloudMessage;

- (TGModernTextViewModel *)addText:(NSString *)text size:(CGFloat)size bold:(bool)bold color:(TGRichMessageColorKind)color alignment:(NSTextAlignment)alignment lines:(NSUInteger)lines;
- (TGModernTextViewModel *)addText:(NSString *)text entities:(NSArray *)entities size:(CGFloat)size bold:(bool)bold strike:(bool)strike color:(TGRichMessageColorKind)color;
- (void)addAvatarForPeerId:(int64_t)peerId identifier:(NSString *)identifier size:(CGFloat)size cutout:(CGRect)cutout;
- (void)placeAvatarWithIdentifier:(NSString *)identifier origin:(CGPoint)origin;

- (CGSize)layoutText:(TGModernTextViewModel *)model width:(CGFloat)width;
- (void)placeText:(TGModernTextViewModel *)model x:(CGFloat)x y:(CGFloat)y width:(CGFloat)width;
- (CGFloat)lineHeightForFontSize:(CGFloat)size;
- (void)addShapeInRect:(CGRect)rect drawing:(TGStructuredBubbleShapeBlock)drawing;
- (void)addSeparatorInRect:(CGRect)rect;
- (void)addRegion:(CGRect)rect action:(NSString *)action payload:(id)payload;
- (void)reloadContent;

+ (void)drawCheckmarkInContext:(CGContextRef)context rect:(CGRect)rect color:(UIColor *)color lineWidth:(CGFloat)lineWidth;

@end
