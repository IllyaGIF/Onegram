#import <UIKit/UIKit.h>

@class TGPresentation;
@class TGCollectionItemView;
@class TGWalletTransaction;
@class TGWalletNftItem;
@class SSignal;
@class TGPresentationPallete;

#ifdef __cplusplus
extern "C" {
#endif

UIColor *TGWalletConstructiveColor(TGPresentation *presentation);
UIImage *TGWalletGradientCircleImage(CGFloat diameter, uint32_t topColor, uint32_t bottomColor);
UIImage *TGWalletTintedIcon(NSString *name, UIColor *color);
NSString *TGWalletCompactDateText(int32_t date);
NSString *TGWalletTransactionDateText(int32_t date);
NSString *TGWalletSignedGramAmountText(int64_t value, NSInteger maxDecimalPositions);
CGRect TGWalletCollectionContentFrame(TGCollectionItemView *view);
NSString *TGWalletPeerDisplayName(int64_t peerId);
SSignal *TGWalletNftImageSignal(TGWalletNftItem *item, CGSize size, CGFloat cornerRadius, bool largeImage);
UIImage *TGWalletNftPlaceholderImage(TGWalletNftItem *item, CGSize size, CGFloat cornerRadius, UIColor *placeholderColor);

#ifdef __cplusplus
}
#endif

@interface TGWalletAmountView : UIView

@property (nonatomic, strong) UIImage *icon;
@property (nonatomic) CGFloat iconSpacing;
@property (nonatomic) CGFloat iconOffsetY;
@property (nonatomic, strong) NSString *suffix;
@property (nonatomic, strong) UIColor *suffixColor;
@property (nonatomic) CGFloat suffixSpacing;

- (void)setText:(NSString *)text integralFont:(UIFont *)integralFont fractionalFont:(UIFont *)fractionalFont color:(UIColor *)color;
- (CGSize)sizeThatFits:(CGSize)size;

@end

typedef enum {
    TGWalletTransactionAvatarKindNone,
    TGWalletTransactionAvatarKindIncoming,
    TGWalletTransactionAvatarKindOutgoing,
    TGWalletTransactionAvatarKindKey,
    TGWalletTransactionAvatarKindCard,
    TGWalletTransactionAvatarKindWalt
} TGWalletTransactionAvatarKind;

@interface TGWalletTransactionAvatarView : UIView

- (void)setTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress presentation:(TGPresentation *)presentation;

+ (TGWalletTransactionAvatarKind)avatarKindForTransaction:(TGWalletTransaction *)transaction walletAddress:(NSString *)walletAddress;
+ (bool)transaction:(TGWalletTransaction *)transaction isSelfTransferForWalletAddress:(NSString *)walletAddress;

@end

@interface TGWalletAddressValueView : UIControl

@property (nonatomic, strong, readonly) NSString *address;

- (instancetype)initWithAddress:(NSString *)address primaryColor:(UIColor *)primaryColor secondaryColor:(UIColor *)secondaryColor;

@end

@interface TGWalletInfoTableView : UIView

- (instancetype)initWithPallete:(TGPresentationPallete *)pallete;

- (void)addRowWithTitle:(NSString *)title valueView:(UIView *)valueView;
- (bool)isEmpty;
- (CGFloat)layoutForWidth:(CGFloat)width apply:(bool)apply;

@end

#ifdef __cplusplus
extern "C" {
#endif

UILabel *TGWalletInfoTableLabel(NSString *text, UIColor *color);
UIColor *TGWalletSheetControlColor(TGPresentationPallete *pallete);

#ifdef __cplusplus
}
#endif
