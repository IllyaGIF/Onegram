#import "TGCollectionItemView.h"

@class TGDocumentMediaAttachment;

@interface TGPollOptionCollectionItemView : TGCollectionItemView

@property (nonatomic, strong) NSString *placeholder;
@property (nonatomic) NSUInteger maxLength;
@property (nonatomic) bool disallowNewLines;
@property (nonatomic) bool allowsFormatting;
@property (nonatomic, copy) void (^contentChanged)(NSAttributedString *attributedText, NSString *text, NSArray *entities);
@property (nonatomic, copy) void (^textHeightChanged)(CGFloat height, CGFloat width);
@property (nonatomic, copy) void (^returned)(void);
@property (nonatomic, copy) void (^deletePressed)(void);
@property (nonatomic, copy) void (^correctPressed)(void);
@property (nonatomic, copy) void (^attachPressed)(void);
@property (nonatomic, copy) void (^emojiPressed)(void);

- (void)setAttributedText:(NSAttributedString *)attributedText text:(NSString *)text;
- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType;
- (void)setQuiz:(bool)quiz correct:(bool)correct canDelete:(bool)canDelete allowsMedia:(bool)allowsMedia allowsCustomEmoji:(bool)allowsCustomEmoji;
- (void)setHasMedia:(bool)hasMedia previewImage:(UIImage *)previewImage document:(TGDocumentMediaAttachment *)document fileName:(NSString *)fileName uploading:(bool)uploading progress:(CGFloat)progress;
- (void)insertCustomEmojiWithDocumentId:(int64_t)documentId alt:(NSString *)alt image:(UIImage *)image;

+ (CGFloat)textWidthForWidth:(CGFloat)width safeAreaInset:(UIEdgeInsets)safeAreaInset quiz:(bool)quiz canDelete:(bool)canDelete allowsMedia:(bool)allowsMedia allowsCustomEmoji:(bool)allowsCustomEmoji;
+ (CGFloat)estimatedTextHeightForText:(NSString *)text width:(CGFloat)width;
+ (CGFloat)heightForTextHeight:(CGFloat)textHeight hasCaption:(bool)hasCaption;

@end
