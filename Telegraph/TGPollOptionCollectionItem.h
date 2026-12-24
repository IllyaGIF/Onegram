#import "TGCollectionItem.h"

@class TGMediaAttachment;

@interface TGPollOptionCollectionItem : TGCollectionItem

@property (nonatomic, strong) NSString *placeholder;
@property (nonatomic) NSUInteger maxLength;
@property (nonatomic) bool disallowNewLines;
@property (nonatomic) bool allowsFormatting;
@property (nonatomic) bool allowsCustomEmoji;
@property (nonatomic) bool allowsMedia;
@property (nonatomic) UIReturnKeyType returnKeyType;
@property (nonatomic) bool quiz;
@property (nonatomic) bool correct;
@property (nonatomic) bool canDelete;
@property (nonatomic, readonly) bool hasMedia;
@property (nonatomic, readonly) bool mediaUploading;
@property (nonatomic, copy) void (^textChanged)(void);
@property (nonatomic, copy) void (^heightChanged)(void);
@property (nonatomic, copy) void (^returned)(void);
@property (nonatomic, copy) void (^deletePressed)(void);
@property (nonatomic, copy) void (^correctPressed)(void);
@property (nonatomic, copy) void (^attachPressed)(void);
@property (nonatomic, copy) void (^emojiPressed)(void);

- (NSString *)text;
- (NSString *)trimmedTextWithEntities:(__autoreleasing NSArray **)entities;
- (void)insertCustomEmojiWithDocumentId:(int64_t)documentId alt:(NSString *)alt image:(UIImage *)image;
- (void)setMediaPreviewImage:(UIImage *)previewImage fileName:(NSString *)fileName uploading:(bool)uploading progress:(CGFloat)progress;
- (void)setMediaAttachment:(TGMediaAttachment *)attachment previewImage:(UIImage *)previewImage;
- (void)clearMedia;
- (void)becomeFirstResponder;

@end
