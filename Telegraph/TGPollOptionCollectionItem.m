#import "TGPollOptionCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPollOptionCollectionItemView.h"
#import "TGOnegramTranslatorMarkup.h"

@interface TGPollOptionCollectionItem ()
{
    NSAttributedString *_attributedText;
    NSString *_text;
    NSArray *_entities;
    CGFloat _textHeight;
    CGFloat _textHeightWidth;
    CGFloat _itemHeight;
    UIImage *_mediaPreviewImage;
    TGDocumentMediaAttachment *_mediaDocument;
    NSString *_mediaFileName;
    CGFloat _mediaProgress;
}

@end

@implementation TGPollOptionCollectionItem


- (bool)scalesWithInterface
{
    return false;
}
- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        _text = @"";
        _disallowNewLines = true;
        _returnKeyType = UIReturnKeyNext;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGPollOptionCollectionItemView class];
}

- (TGPollOptionCollectionItemView *)optionView
{
    return (TGPollOptionCollectionItemView *)self.boundView;
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGFloat textWidth = [TGPollOptionCollectionItemView textWidthForWidth:containerSize.width safeAreaInset:safeAreaInset quiz:_quiz canDelete:_canDelete allowsMedia:_allowsMedia allowsCustomEmoji:_allowsCustomEmoji];
    CGFloat textHeight = _textHeight > FLT_EPSILON && ABS(_textHeightWidth - textWidth) < 0.5f ? _textHeight : [TGPollOptionCollectionItemView estimatedTextHeightForText:_text width:textWidth];
    _itemHeight = [TGPollOptionCollectionItemView heightForTextHeight:textHeight hasCaption:_mediaFileName.length != 0];
    return CGSizeMake(containerSize.width, _itemHeight);
}

- (void)applyStateToView:(TGPollOptionCollectionItemView *)view
{
    [view setQuiz:_quiz correct:_correct canDelete:_canDelete allowsMedia:_allowsMedia allowsCustomEmoji:_allowsCustomEmoji];
    [view setHasMedia:_hasMedia previewImage:_mediaPreviewImage document:_mediaDocument fileName:_mediaFileName uploading:_mediaUploading progress:_mediaProgress];
}

- (void)bindView:(TGPollOptionCollectionItemView *)view
{
    [super bindView:view];

    view.placeholder = _placeholder;
    view.maxLength = _maxLength;
    view.disallowNewLines = _disallowNewLines;
    view.allowsFormatting = _allowsFormatting;
    [view setReturnKeyType:_returnKeyType];
    [self applyStateToView:view];
    [view setAttributedText:_attributedText text:_text];

    __weak TGPollOptionCollectionItem *weakSelf = self;
    view.contentChanged = ^(NSAttributedString *attributedText, NSString *text, NSArray *entities)
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_attributedText = attributedText;
        strongSelf->_text = text ?: @"";
        strongSelf->_entities = entities;
        if (strongSelf->_textChanged)
            strongSelf->_textChanged();
    };
    view.textHeightChanged = ^(CGFloat height, CGFloat width)
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        bool changed = ABS(strongSelf->_itemHeight - [TGPollOptionCollectionItemView heightForTextHeight:height hasCaption:strongSelf->_mediaFileName.length != 0]) > FLT_EPSILON;
        strongSelf->_textHeight = height;
        strongSelf->_textHeightWidth = width;
        if (changed && strongSelf->_heightChanged)
            strongSelf->_heightChanged();
    };
    view.returned = ^
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_returned)
            strongSelf->_returned();
    };
    view.deletePressed = ^
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_deletePressed)
            strongSelf->_deletePressed();
    };
    view.correctPressed = ^
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_correctPressed)
            strongSelf->_correctPressed();
    };
    view.attachPressed = ^
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_attachPressed)
            strongSelf->_attachPressed();
    };
    view.emojiPressed = ^
    {
        __strong TGPollOptionCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_emojiPressed)
            strongSelf->_emojiPressed();
    };
}

- (void)unbindView
{
    TGPollOptionCollectionItemView *view = [self optionView];
    view.contentChanged = nil;
    view.textHeightChanged = nil;
    view.returned = nil;
    view.deletePressed = nil;
    view.correctPressed = nil;
    view.attachPressed = nil;
    view.emojiPressed = nil;
    [super unbindView];
}

- (void)setPlaceholder:(NSString *)placeholder
{
    _placeholder = placeholder;
    [self optionView].placeholder = placeholder;
}

- (void)setReturnKeyType:(UIReturnKeyType)returnKeyType
{
    _returnKeyType = returnKeyType;
    [[self optionView] setReturnKeyType:returnKeyType];
}

- (void)setQuiz:(bool)quiz
{
    _quiz = quiz;
    [self applyStateToView:[self optionView]];
}

- (void)setCorrect:(bool)correct
{
    _correct = correct;
    [self applyStateToView:[self optionView]];
}

- (void)setCanDelete:(bool)canDelete
{
    _canDelete = canDelete;
    [self applyStateToView:[self optionView]];
}

- (void)setAllowsMedia:(bool)allowsMedia
{
    _allowsMedia = allowsMedia;
    [self applyStateToView:[self optionView]];
}

- (void)setAllowsCustomEmoji:(bool)allowsCustomEmoji
{
    _allowsCustomEmoji = allowsCustomEmoji;
    [self applyStateToView:[self optionView]];
}

- (NSString *)text
{
    return _text;
}

+ (TGMessageEntity *)entity:(TGMessageEntity *)entity withRange:(NSRange)range
{
    if (NSEqualRanges(entity.range, range))
        return entity;
    
    NSArray *allowedKinds = @[[TGMessageEntityBold class], [TGMessageEntityItalic class], [TGMessageEntityMentionName class], [TGMessageEntityCustomEmoji class]];
    return [allowedKinds containsObject:[entity class]] ? [TGOnegramTranslatorMarkup entity:entity withRange:range] : nil;
}

- (NSString *)trimmedTextWithEntities:(__autoreleasing NSArray **)entities
{
    NSString *text = _text ?: @"";
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSUInteger start = 0;
    NSUInteger end = text.length;
    while (start < end && [whitespace characterIsMember:[text characterAtIndex:start]])
        start++;
    while (end > start && [whitespace characterIsMember:[text characterAtIndex:end - 1]])
        end--;

    if (entities != NULL)
    {
        NSMutableArray *result = [[NSMutableArray alloc] init];
        for (TGMessageEntity *entity in _entities)
        {
            bool customEmoji = [entity isKindOfClass:[TGMessageEntityCustomEmoji class]];
            if (!customEmoji && !_allowsFormatting)
                continue;
            NSRange range = NSIntersectionRange(entity.range, NSMakeRange(start, end - start));
            if (range.length == 0 || (customEmoji && range.length != entity.range.length))
                continue;
            TGMessageEntity *adjusted = [TGPollOptionCollectionItem entity:entity withRange:NSMakeRange(range.location - start, range.length)];
            if (adjusted != nil)
                [result addObject:adjusted];
        }
        *entities = result;
    }
    return [text substringWithRange:NSMakeRange(start, end - start)];
}

- (void)insertCustomEmojiWithDocumentId:(int64_t)documentId alt:(NSString *)alt image:(UIImage *)image
{
    [[self optionView] insertCustomEmojiWithDocumentId:documentId alt:alt image:image];
}

- (void)updateMediaFileName:(NSString *)fileName
{
    bool hadCaption = _mediaFileName.length != 0;
    _mediaFileName = [fileName copy];
    if (hadCaption != (fileName.length != 0) && _heightChanged)
        _heightChanged();
}

- (void)setMediaPreviewImage:(UIImage *)previewImage fileName:(NSString *)fileName uploading:(bool)uploading progress:(CGFloat)progress
{
    _hasMedia = true;
    if (previewImage != nil)
        _mediaPreviewImage = previewImage;
    _mediaUploading = uploading;
    _mediaProgress = progress;
    if (fileName != nil)
        [self updateMediaFileName:fileName];
    [self applyStateToView:[self optionView]];
}

- (void)setMediaAttachment:(TGMediaAttachment *)attachment previewImage:(UIImage *)previewImage
{
    _hasMedia = true;
    _mediaUploading = false;
    _mediaProgress = 1.0f;
    if (previewImage != nil)
        _mediaPreviewImage = previewImage;
    if (_mediaPreviewImage == nil && [attachment isKindOfClass:[TGDocumentMediaAttachment class]])
    {
        _mediaDocument = (TGDocumentMediaAttachment *)attachment;
        bool visual = [_mediaDocument isSticker] || [_mediaDocument isAnimated];
        [self updateMediaFileName:visual ? nil : [_mediaDocument fileName]];
    }
    [self applyStateToView:[self optionView]];
}

- (void)clearMedia
{
    _hasMedia = false;
    _mediaPreviewImage = nil;
    _mediaDocument = nil;
    [self updateMediaFileName:nil];
    _mediaUploading = false;
    _mediaProgress = 0.0f;
    [self applyStateToView:[self optionView]];
}

- (void)becomeFirstResponder
{
    [[self optionView] becomeFirstResponder];
}

@end
