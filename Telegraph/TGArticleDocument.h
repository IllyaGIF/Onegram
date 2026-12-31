#import <Foundation/Foundation.h>

@class TGArticleTable;
@class TGRichMessage;

typedef enum {
    TGArticleBlockKindParagraph = 0,
    TGArticleBlockKindHeading = 1,
    TGArticleBlockKindQuote = 2,
    TGArticleBlockKindCode = 3,
    TGArticleBlockKindBulletItem = 4,
    TGArticleBlockKindNumberedItem = 5,
    TGArticleBlockKindCheckItem = 6,
    TGArticleBlockKindDivider = 7,
    TGArticleBlockKindTable = 8,
    TGArticleBlockKindFormula = 9,
    TGArticleBlockKindMedia = 10,
    TGArticleBlockKindTableCell = 11
} TGArticleBlockKind;

typedef enum {
    TGArticleTextStyleBold = 1 << 0,
    TGArticleTextStyleItalic = 1 << 1,
    TGArticleTextStyleUnderline = 1 << 2,
    TGArticleTextStyleStrike = 1 << 3,
    TGArticleTextStyleSpoiler = 1 << 4
} TGArticleTextStyle;

typedef enum {
    TGArticleTextAlignmentLeft = 0,
    TGArticleTextAlignmentCenter = 1,
    TGArticleTextAlignmentRight = 2
} TGArticleTextAlignment;

extern NSString *const TGArticleFormulaCharacter;

@interface TGArticleTextFormat : NSObject <NSCoding>

@property (nonatomic, readonly) int32_t styles;
@property (nonatomic, strong, readonly) NSString *link;
@property (nonatomic, strong, readonly) NSString *formula;

+ (instancetype)plainFormat;
- (instancetype)initWithStyles:(int32_t)styles link:(NSString *)link;
- (instancetype)formatWithStyle:(TGArticleTextStyle)style enabled:(bool)enabled;
- (instancetype)formatWithLink:(NSString *)link;
- (instancetype)formatWithFormula:(NSString *)formula;

@end

@interface TGArticleBlock : NSObject <NSCoding, NSCopying>

@property (nonatomic) TGArticleBlockKind kind;
@property (nonatomic) int32_t level;
@property (nonatomic) bool checked;
@property (nonatomic) bool headerCell;
@property (nonatomic) TGArticleTextAlignment alignment;
@property (nonatomic) bool spoiler;
@property (nonatomic, strong) NSString *formula;
@property (nonatomic, strong) TGArticleTable *table;
@property (nonatomic, strong) NSArray *medias;
@property (nonatomic, strong, readonly) NSString *text;

+ (instancetype)blockWithKind:(TGArticleBlockKind)kind;

- (bool)isListItem;
- (bool)isMultiline;
- (bool)isText;
- (bool)isStandalone;
- (bool)hasVisibleText;
- (bool)hasContent;
- (bool)supportsFormatting;

- (TGArticleTextFormat *)formatAtIndex:(NSUInteger)index effectiveRange:(NSRange *)effectiveRange;
- (TGArticleTextFormat *)formatForTypingAtIndex:(NSUInteger)index;
- (bool)range:(NSRange)range hasStyle:(TGArticleTextStyle)style;

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string format:(TGArticleTextFormat *)format;
- (void)setStyle:(TGArticleTextStyle)style enabled:(bool)enabled inRange:(NSRange)range;
- (void)setLink:(NSString *)link inRange:(NSRange)range;
- (void)clearFormatting;
- (void)appendContentOfBlock:(TGArticleBlock *)block;
- (TGArticleBlock *)splitAtIndex:(NSUInteger)index;

@end

@interface TGArticleDocument : NSObject

+ (NSArray *)copyOfBlocks:(NSArray *)blocks;
+ (bool)blocksAreEmpty:(NSArray *)blocks;
+ (bool)blocksRequireRichMessage:(NSArray *)blocks;
+ (int32_t)numberOfItemAtIndex:(NSUInteger)index inBlocks:(NSArray *)blocks;

+ (TGRichMessage *)richMessageWithBlocks:(NSArray *)blocks;
+ (NSString *)textWithBlocks:(NSArray *)blocks entities:(NSArray **)entities;

+ (NSArray *)draftForKey:(NSString *)key;
+ (void)saveDraft:(NSArray *)blocks forKey:(NSString *)key;
+ (NSString *)draftKeyForPeerId:(int64_t)peerId topicId:(int32_t)topicId;

@end
