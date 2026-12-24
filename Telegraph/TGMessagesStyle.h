#import <UIKit/UIKit.h>

#import "../OnegramPlatform/OGPlatformText.h"

@interface TGMessagesStyle : NSObject

+ (CGFloat)bubbleTailWidth;
+ (CGFloat)minimumBubbleHeight;
+ (CGFloat)minimumBubbleWidth;
+ (UIEdgeInsets)bubbleTextInsetsOutgoing:(bool)outgoing;
+ (CGFloat)maximumBubbleWidthForContainerWidth:(CGFloat)containerWidth;
+ (CGFloat)textLineHeightForFontSize:(CGFloat)fontSize;
+ (CGFloat)textAdditionalLineSpacingForFont:(CTFontRef)font;
+ (CGFloat)textTopOffsetForFont:(CTFontRef)font outgoing:(bool)outgoing;
+ (CGFloat)textBottomForLayoutHeight:(CGFloat)layoutHeight font:(CTFontRef)font outgoing:(bool)outgoing;

+ (CGFloat)mediaWidth;
+ (CGSize)mediaSizeForImageSize:(CGSize)imageSize width:(CGFloat)width;
+ (CGSize)mediaSizeForImageSize:(CGSize)imageSize fillingWidth:(CGFloat)width;
+ (UIEdgeInsets)bubbleMediaInsetsOutgoing:(bool)outgoing;
+ (CGFloat)mediaCaptionSpacing;

+ (CGFloat)audioButtonDiameter;
+ (CGFloat)audioButtonInset;
+ (CGFloat)audioItemSpacing;
+ (CGFloat)audioTrailingInset;
+ (CGFloat)audioWaveformWidthForDuration:(int32_t)duration maximumWidth:(CGFloat)maximumWidth;
+ (UIFont *)audioTimeFont;
+ (CGFloat)audioTimeWidthForDuration:(int32_t)duration;
+ (NSString *)audioTimeTextForSeconds:(int32_t)seconds;

+ (CGSize)minimumAttachmentSize;

+ (CGFloat)conversationRowHeight;
+ (CGFloat)conversationLeadingInset;
+ (CGFloat)conversationTrailingInset;
+ (CGFloat)conversationAccessoryWidth;
+ (bool)conversationDisplaysAvatar;
+ (CGFloat)conversationAvatarDiameter;
+ (CGFloat)conversationTextLeading;
+ (CGFloat)conversationNameCapTop;
+ (CGFloat)conversationSummarySpacing;
+ (CGFloat)conversationSummaryLineHeight;
+ (UIFont *)conversationNameFont;
+ (UIFont *)conversationSummaryFont;
+ (UIImage *)conversationUnreadIndicatorImage;
+ (UIImage *)conversationMutedIndicatorImageForUnread:(bool)unread;
+ (UIImage *)conversationDisclosureImage;
+ (UIImage *)conversationSelectionImageForSelected:(bool)selected;
+ (UIImage *)conversationReorderImage;
+ (bool)displaysTitleMuteIcon;
+ (bool)displaysMessageShareButton;

+ (CGFloat)avatarSide;
+ (CGFloat)avatarInset;
+ (CGFloat)avatarOffset;
+ (CGFloat)avatarFontSize;
+ (CGFloat)senderNameHeight;
+ (CGPoint)senderNameOffset;
+ (UIImage *)senderNameImageForText:(NSString *)text maximumWidth:(CGFloat)maximumWidth;

+ (UIEdgeInsets)inputFieldInsets;
+ (CGFloat)sendTitleWidth;
+ (CGFloat)inputFieldHeightForFontSize:(CGFloat)fontSize;
+ (CGFloat)inputFieldTextInset;
+ (CGSize)photoButtonSize;
+ (NSString *)sendTitle;
+ (UIFont *)sendFont;

+ (UIFont *)captionFont;
+ (UIFont *)boldCaptionFont;
+ (UIColor *)captionColor;
+ (UIColor *)captionShadowColor;

+ (CGFloat)bottomSpacing;
+ (CGFloat)timestampHeight;
+ (CGFloat)timestampBaselineInset;
+ (CGFloat)timestampWordSpacing;
+ (CGFloat)deliveryStatusHeight;
+ (CGFloat)deliveryStatusDescent;
+ (CGFloat)deliveryStatusTopForContentHeight:(CGFloat)contentHeight imageHeight:(CGFloat)imageHeight;
+ (UIImage *)deliveryStatusImageForRead:(bool)read;
+ (CGFloat)timeDrawerWidth;
+ (CGFloat)timeDrawerSpacing;

+ (NSTimeInterval)contiguousMessageInterval;
+ (NSTimeInterval)timestampInterval;
+ (NSString *)dayTextForDate:(int32_t)date;
+ (NSString *)timeTextForDate:(int32_t)date;
+ (NSString *)timestampTextForDate:(int32_t)date;

@end
