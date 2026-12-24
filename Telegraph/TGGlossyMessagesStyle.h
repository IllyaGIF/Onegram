#import <UIKit/UIKit.h>

typedef enum
{
    TGGlossyMessagesSendButtonNormal = 0,
    TGGlossyMessagesSendButtonHighlighted = 1,
    TGGlossyMessagesSendButtonDisabled = 2
} TGGlossyMessagesSendButtonState;

@interface TGGlossyMessagesStyle : NSObject

+ (UIImage *)artworkNamed:(NSString *)name;

+ (UIColor *)transcriptBackgroundColor;
+ (UIColor *)transcriptCaptionColor;
+ (UIColor *)transcriptSenderColor;
+ (UIColor *)transcriptCaptionShadowColor;
+ (UIColor *)balloonTextShadowColorOutgoing:(bool)outgoing;

+ (UIImage *)balloonImageOutgoing:(bool)outgoing;
+ (UIImage *)selectedBalloonImageOutgoing:(bool)outgoing;
+ (UIImage *)mediaCutoutImageOutgoing:(bool)outgoing;
+ (UIImage *)failureButtonImage;

+ (UIImage *)entryBackgroundImage;
+ (UIImage *)entryCoverImage;
+ (UIColor *)entryExtensionColor;
+ (UIImage *)photoButtonImage;
+ (UIImage *)sendButtonImageForState:(TGGlossyMessagesSendButtonState)state;

+ (UIImage *)toolbarBackgroundImage;
+ (UIImage *)toolbarShadowImage;
+ (UIColor *)toolbarExtensionColor;
+ (UIImage *)toolbarButtonImageDestructive:(bool)destructive highlighted:(bool)highlighted;
+ (UIImage *)toolbarIconImageDestructive:(bool)destructive;
+ (UIImage *)selectionMarkImageChecked:(bool)checked;

+ (UIColor *)navigationPanelColor;
+ (UIColor *)navigationSegmentColor;
+ (UIImage *)navigationBarImageForSize:(CGSize)size overflow:(CGFloat)overflow;
+ (UIImage *)navigationButtonImageBack:(bool)back highlighted:(bool)highlighted landscape:(bool)landscape;
+ (UIImage *)navigationDoneButtonImageHighlighted:(bool)highlighted;
+ (UIButton *)navigationButtonWithImage:(UIImage *)image;
+ (UIImage *)composeImage;
+ (UIFont *)navigationTitleFont;
+ (UIFont *)navigationButtonFont;
+ (UIColor *)navigationTextColor;
+ (UIColor *)navigationShadowColor;

+ (UIImage *)searchBarImageForSize:(CGSize)size;
+ (UIImage *)searchFieldImage;
+ (UIImage *)searchIconImage;
+ (UIImage *)searchCancelImageHighlighted:(bool)highlighted;

+ (UIImage *)panelImage;
+ (UIColor *)panelSeparatorColor;
+ (UIFont *)folderTabFontSelected:(bool)selected;
+ (UIFont *)folderTabCountFont;
+ (UIColor *)folderTabTextColorSelected:(bool)selected;
+ (UIColor *)folderTabCountColorSelected:(bool)selected;
+ (UIImage *)tableHeaderImage;
+ (UIFont *)tableHeaderFont;
+ (UIColor *)tabBarBackgroundColor;

+ (UIImage *)badgeImage;
+ (UIFont *)badgeFont;
+ (CGSize)badgeSizeForText:(NSString *)text textWidth:(CGFloat)textWidth;
+ (CGRect)badgeTextFrameForBadgeFrame:(CGRect)badgeFrame textSize:(CGSize)textSize;

+ (CGFloat)conversationRowHeight;
+ (CGFloat)conversationContentInset;
+ (UIFont *)conversationNameFont;
+ (UIFont *)conversationSummaryFont;
+ (UIColor *)conversationSummaryColor;
+ (UIColor *)conversationDateColor;
+ (UIImage *)conversationSelectionImage;
+ (NSString *)conversationDateTextForDate:(int)date relativeToDate:(int)currentDate;
+ (UIImage *)selectedConversationBadgeImage;
+ (UIImage *)disclosureImageHighlighted:(bool)highlighted;
+ (UIImage *)groupIconImageHighlighted:(bool)highlighted;

@end
