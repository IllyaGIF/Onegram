#import "TGInterfaceAssets.h"
#import "TGOnegramSettings.h"
#import "TGReplyHeaderModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#if __has_include(<CoreText/CoreText.h>)
#import <CoreText/CoreText.h>
#else
#import "OGPlatformText.h"
#endif

#import "TGModernColorViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGModernImageViewModel.h"

#import "TGReusableLabel.h"

#import "TGPresentation.h"

@interface TGReplyHeaderModel ()
{
    CGFloat _cachedLayoutWidth;
    CGFloat _cachedLeftInset;
    UIColor *_lineColor;
    UIColor *_titleColor;
    UIColor *_linkColor;
    TGModernTextViewModel *_quoteMarkModel;
    NSArray *_quoteLineModels;
    TGModernImageViewModel *_sourceIconModel;
    TGModernTextViewModel *_sourceTitleModel;
}

@end

@implementation TGReplyHeaderContentProperty

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    self = [super init];
    if (self != nil)
    {
        _quote = [coder decodeInt32ForCKey:"quote"] != 0;
        _quoteEntities = [coder decodeArrayForCKey:"quoteEntities"];
        _sourceTitle = [coder decodeStringForCKey:"sourceTitle"];
        _sourceIsChannel = [coder decodeInt32ForCKey:"sourceIsChannel"] != 0;
    }
    return self;
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder
{
    [coder encodeInt32:_quote ? 1 : 0 forCKey:"quote"];
    if (_quoteEntities.count != 0)
        [coder encodeArray:_quoteEntities forCKey:"quoteEntities"];
    if (_sourceTitle.length != 0)
        [coder encodeString:_sourceTitle forCKey:"sourceTitle"];
    [coder encodeInt32:_sourceIsChannel ? 1 : 0 forCKey:"sourceIsChannel"];
}

@end

@implementation TGReplyHeaderModel

static CTFontRef nameFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (iosMajorVersion() >= 7) {
            font = OGCompatCreateCTFont(TGMediumSystemFontOfSize(14.0f));
        } else {
            UIFont *systemFont = TGMediumSystemFontOfSize(14.0f);
            font = CTFontCreateWithName((__bridge CFStringRef)systemFont.fontName, systemFont.pointSize, nil);
        }
    });
    
    return font;
}

static CTFontRef textFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (iosMajorVersion() >= 7) {
            font = OGCompatCreateCTFont(TGSystemFontOfSize(14.0f));
        } else {
            UIFont *systemFont = TGSystemFontOfSize(14.0f);
            font = CTFontCreateWithName((__bridge CFStringRef)systemFont.fontName, systemFont.pointSize, nil);
        }
    });
    
    return font;
}

static CTFontRef OGReplyHeaderCreateFont(UIFont *systemFont)
{
    if (iosMajorVersion() >= 7)
        return OGCompatCreateCTFont(systemFont);
    return CTFontCreateWithName((__bridge CFStringRef)systemFont.fontName, systemFont.pointSize, nil);
}

static CTFontRef quoteBoldFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = OGReplyHeaderCreateFont(TGBoldSystemFontOfSize(14.0f));
    });
    
    return font;
}

static CTFontRef quoteItalicFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = OGReplyHeaderCreateFont(TGItalicSystemFontOfSize(14.0f));
    });
    
    return font;
}

static CTFontRef quoteFixedFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = OGReplyHeaderCreateFont(TGFixedSystemFontOfSize(13.0f));
    });
    
    return font;
}

static CTFontRef quoteMarkFont()
{
    static CTFontRef font = nil;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        font = CTFontCreateWithName(CFSTR("Georgia-Bold"), 22.0f, nil);
    });
    
    return font;
}

static UIImage *OGReplyHeaderSourceIcon(UIColor *color, bool channel)
{
    CGSize size = CGSizeMake(13.0f, 12.0f);
    if (iosMajorVersion() >= 4)
        UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    else
        UIGraphicsBeginImageContext(size);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    if (channel)
    {
        CGContextMoveToPoint(context, 1.0f, 4.5f);
        CGContextAddLineToPoint(context, 4.5f, 4.5f);
        CGContextAddLineToPoint(context, 11.0f, 1.0f);
        CGContextAddLineToPoint(context, 11.0f, 11.0f);
        CGContextAddLineToPoint(context, 4.5f, 7.5f);
        CGContextAddLineToPoint(context, 1.0f, 7.5f);
        CGContextClosePath(context);
        CGContextFillPath(context);
        CGContextFillRect(context, CGRectMake(2.5f, 7.5f, 2.0f, 3.5f));
    }
    else
    {
        CGContextFillEllipseInRect(context, CGRectMake(7.5f, 1.5f, 4.0f, 4.0f));
        CGContextFillEllipseInRect(context, CGRectMake(5.5f, 6.5f, 8.0f, 9.0f));
        CGContextFillEllipseInRect(context, CGRectMake(2.0f, 1.0f, 5.0f, 5.0f));
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 7.0f, 9.0f, 10.0f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSString *OGCompatDefuseAngleBrackets(NSString *text)
{
    if (text == nil)
        return @"";
    NSString *result = [text stringByReplacingOccurrencesOfString:@">" withString:@"\u203a"];
    return [result stringByReplacingOccurrencesOfString:@"<" withString:@"\u2039"];
}


- (instancetype)initWithPeer:(id)peer incoming:(bool)incoming text:(NSString *)text truncateTextInTheMiddle:(bool)truncateTextInTheMiddle textColor:(UIColor *)textColor leftInset:(CGFloat)leftInset system:(bool)system presentation:(TGPresentation *)presentation
{
    self = [super init];
    if (self != nil)
    {   
        _leftInset = leftInset;
        _system = system;
        
        bool brandedOutgoing = [TGPresentation brandedIOS6Style] && !incoming && !system;
        UIColor *authorColor = nil;
        if (incoming && !system && [TGOnegramSettings boolForKey:TGOnegramSettingMessagesReplyAuthorColor])
        {
            if ([peer isKindOfClass:[TGUser class]])
            {
                TGUser *user = peer;
                int colorIndex = user.nameColorId >= 0 && user.nameColorId < 7 ? user.nameColorId : [[TGInterfaceAssets instance] userColorIndexForId:user.uid];
                authorColor = [[TGInterfaceAssets instance] userColorForIndex:colorIndex dark:presentation.pallete.isDark];
            }
            else if ([peer isKindOfClass:[TGConversation class]])
            {
                TGConversation *conversation = peer;
                int colorIndex = conversation.nameColorId >= 0 && conversation.nameColorId < 7 ? conversation.nameColorId : [[TGInterfaceAssets instance] groupColorIndex:conversation.conversationId];
                authorColor = [[TGInterfaceAssets instance] userColorForIndex:colorIndex dark:presentation.pallete.isDark];
            }
        }
        UIColor *lineColor = brandedOutgoing ? [UIColor whiteColor] : (authorColor ?: (incoming ? presentation.pallete.chatIncomingLineColor : presentation.pallete.chatOutgoingLineColor));
        _lineColor = system ? presentation.pallete.chatSystemTextColor : lineColor;
        _linkColor = system ? presentation.pallete.chatSystemTextColor : (brandedOutgoing ? [UIColor whiteColor] : (incoming ? presentation.pallete.chatIncomingLinkColor : presentation.pallete.chatOutgoingLinkColor));
        _lineModel = [[TGModernColorViewModel alloc] initWithColor:system ? presentation.pallete.chatSystemTextColor : lineColor cornerRadius:1.0f];
        [self addSubmodel:_lineModel];
        
        NSString *title = @"";
        if ([peer isKindOfClass:[TGUser class]]) {
            title = ((TGUser *)peer).displayName;
        } else if ([peer isKindOfClass:[TGConversation class]]) {
            title = ((TGConversation *)peer).chatTitle;
        }
        title = OGCompatDefuseAngleBrackets(title);
        text = OGCompatDefuseAngleBrackets(text);
        
        UIColor *titleColor = brandedOutgoing ? [UIColor whiteColor] : (authorColor ?: (incoming ? presentation.pallete.chatIncomingAccentColor : presentation.pallete.chatOutgoingAccentColor));
        _nameModel = [[TGModernTextViewModel alloc] initWithText:title font:nameFont()];
        _nameModel.textColor = system ? presentation.pallete.chatSystemTextColor : titleColor;
        _titleColor = _nameModel.textColor;
        [self addSubmodel:_nameModel];
        
        _textModel = [[TGModernTextViewModel alloc] initWithText:text font:textFont()];
        if (truncateTextInTheMiddle)
            _textModel.layoutFlags = TGReusableLabelTruncateInTheMiddle;
        _textModel.textColor = system ? presentation.pallete.chatSystemTextColor : (brandedOutgoing ? [UIColor whiteColor] : textColor);
        [self addSubmodel:_textModel];
    }
    return self;
}

- (void)setQuoteEntities:(NSArray *)entities
{
    NSUInteger textLength = _textModel.text.length;
    NSMutableArray *attributes = [[NSMutableArray alloc] init];
    for (TGMessageEntity *entity in entities)
    {
        NSRange range = entity.range;
        if (range.location >= textLength || range.length == 0)
            continue;
        range.length = MIN(range.length, textLength - range.location);

        NSArray *entityAttributes = nil;
        if ([entity isKindOfClass:[TGMessageEntityBold class]])
            entityAttributes = [[NSArray alloc] initWithObjects:(__bridge id)quoteBoldFont(), (__bridge NSString *)kCTFontAttributeName, nil];
        else if ([entity isKindOfClass:[TGMessageEntityItalic class]])
            entityAttributes = [[NSArray alloc] initWithObjects:(__bridge id)quoteItalicFont(), (__bridge NSString *)kCTFontAttributeName, nil];
        else if ([entity isKindOfClass:[TGMessageEntityCode class]] || [entity isKindOfClass:[TGMessageEntityPre class]])
            entityAttributes = [[NSArray alloc] initWithObjects:(__bridge id)quoteFixedFont(), (__bridge NSString *)kCTFontAttributeName, nil];
        else if ([entity isKindOfClass:[TGMessageEntityTextUrl class]] || [entity isKindOfClass:[TGMessageEntityUrl class]] || [entity isKindOfClass:[TGMessageEntityMention class]] || [entity isKindOfClass:[TGMessageEntityMentionName class]] || [entity isKindOfClass:[TGMessageEntityHashtag class]] || [entity isKindOfClass:[TGMessageEntityEmail class]])
            entityAttributes = [[NSArray alloc] initWithObjects:(__bridge id)_linkColor.CGColor, (__bridge NSString *)kCTForegroundColorAttributeName, nil];

        if (entityAttributes != nil)
        {
            [attributes addObject:[[NSValue alloc] initWithBytes:&range objCType:@encode(NSRange)]];
            [attributes addObject:entityAttributes];
        }
    }
    _textModel.additionalAttributes = attributes.count != 0 ? attributes : nil;

    if (_quoteMarkModel == nil)
    {
        _quoteMarkModel = [[TGModernTextViewModel alloc] initWithText:@"\u201d" font:quoteMarkFont()];
        _quoteMarkModel.textColor = _titleColor;
        [self addSubmodel:_quoteMarkModel];

        NSMutableArray *lineModels = [[NSMutableArray alloc] init];
        for (NSInteger index = 0; index < 2; index++)
        {
            TGModernColorViewModel *lineModel = [[TGModernColorViewModel alloc] initWithColor:_lineColor cornerRadius:1.0f];
            [self addSubmodel:lineModel];
            [lineModels addObject:lineModel];
        }
        _quoteLineModels = lineModels;
    }
    _cachedLayoutWidth = 0.0f;
}

- (void)setSourceChatTitle:(NSString *)title channel:(bool)channel
{
    if (title.length == 0 || _sourceTitleModel != nil)
        return;

    _sourceIconModel = [[TGModernImageViewModel alloc] initWithImage:OGReplyHeaderSourceIcon(_titleColor, channel)];
    [self addSubmodel:_sourceIconModel];

    _sourceTitleModel = [[TGModernTextViewModel alloc] initWithText:OGCompatDefuseAngleBrackets(title) font:nameFont()];
    _sourceTitleModel.textColor = _titleColor;
    [self addSubmodel:_sourceTitleModel];
    _cachedLayoutWidth = 0.0f;
}

+ (CGFloat)thumbnailCornerRadius
{
    return 4.0f;
}

- (void)bindSpecialViewsToContainer:(UIView *)__unused container viewStorage:(TGModernViewStorage *)__unused viewStorage atItemPosition:(CGPoint)__unused itemPosition
{
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    [self layoutForContainerSize:containerSize updateContent:NULL];
}

- (void)layoutForContainerSize:(CGSize)containerSize updateContent:(bool *)updateContent
{
    if (ABS(_cachedLayoutWidth - containerSize.width) > FLT_EPSILON || ABS(_cachedLeftInset - _leftInset) > FLT_EPSILON)
    {
        _cachedLayoutWidth = containerSize.width;
        _cachedLeftInset = _leftInset;
        if (updateContent)
            *updateContent = true;
    }
    
    CGFloat leftInset = 11.0f + _leftInset;
    
    CGSize maxTextSize = containerSize;
    maxTextSize.width -= leftInset + 6.0f;
    CGFloat quoteMarkWidth = 0.0f;
    if (_quoteMarkModel != nil)
    {
        [_quoteMarkModel layoutForContainerSize:maxTextSize];
        quoteMarkWidth = _quoteMarkModel.frame.size.width + 4.0f;
    }
    CGSize maxNameSize = maxTextSize;
    maxNameSize.width = MAX(0.0f, maxTextSize.width - quoteMarkWidth);
    CGSize sourceIconSize = _sourceIconModel.image.size;
    CGFloat sourceWidth = 0.0f;
    if (_sourceTitleModel != nil)
    {
        CGSize authorSize = maxNameSize;
        authorSize.width = (CGFloat)floor(maxNameSize.width * 0.55f);
        [_nameModel layoutForContainerSize:authorSize];
        CGSize sourceSize = maxNameSize;
        sourceSize.width = MAX(0.0f, maxNameSize.width - _nameModel.frame.size.width - sourceIconSize.width - 6.0f);
        [_sourceTitleModel layoutForContainerSize:sourceSize];
        sourceWidth = sourceIconSize.width + 6.0f + _sourceTitleModel.frame.size.width;
    }
    else
        [_nameModel layoutForContainerSize:maxNameSize];
    [_textModel layoutForContainerSize:maxTextSize];
    
    CGFloat additionalOffset = _system ? 1.0f : 0.0f;
    
    CGRect nameFrame = _nameModel.frame;
    nameFrame.origin.x = leftInset;
    nameFrame.origin.y = 3.0f + additionalOffset;;
    _nameModel.frame = nameFrame;
    
    CGRect textFrame = _textModel.frame;
    textFrame.origin.y = CGRectGetMaxY(nameFrame) + 2.0f;
    textFrame.origin.x = leftInset;
    _textModel.frame = textFrame;
    
    CGFloat additionalHeight = _system ? 2.0f : 0.0f;
    
    if (_sourceTitleModel != nil)
    {
        _sourceIconModel.frame = CGRectMake(CGRectGetMaxX(nameFrame) + 3.0f, nameFrame.origin.y + (CGFloat)floor((nameFrame.size.height - sourceIconSize.height) / 2.0f), sourceIconSize.width, sourceIconSize.height);
        CGRect sourceFrame = _sourceTitleModel.frame;
        sourceFrame.origin = CGPointMake(CGRectGetMaxX(_sourceIconModel.frame) + 3.0f, nameFrame.origin.y);
        _sourceTitleModel.frame = sourceFrame;
    }
    
    self.frame = CGRectMake(0.0f, 0.0f, leftInset + MAX(_nameModel.frame.size.width + sourceWidth + quoteMarkWidth, _textModel.frame.size.width), _nameModel.frame.size.height + _textModel.frame.size.height + 8.0f + additionalHeight);
    
    CGRect lineFrame = CGRectMake(1.0f, 7.0f, 2.0f, self.frame.size.height - 10.0f + additionalHeight);
    if (_quoteMarkModel != nil)
    {
        CGRect markFrame = _quoteMarkModel.frame;
        markFrame.origin = CGPointMake(self.frame.size.width - markFrame.size.width, additionalOffset);
        _quoteMarkModel.frame = markFrame;

        CGFloat segmentSpacing = 2.0f;
        NSInteger segmentCount = (NSInteger)_quoteLineModels.count + 1;
        CGFloat segmentHeight = (CGFloat)floor((lineFrame.size.height - segmentSpacing * (segmentCount - 1)) / segmentCount);
        _lineModel.frame = CGRectMake(lineFrame.origin.x, lineFrame.origin.y, lineFrame.size.width, segmentHeight);
        NSInteger segmentIndex = 1;
        for (TGModernColorViewModel *lineModel in _quoteLineModels)
        {
            CGFloat segmentTop = lineFrame.origin.y + (segmentHeight + segmentSpacing) * segmentIndex;
            lineModel.frame = CGRectMake(lineFrame.origin.x, segmentTop, lineFrame.size.width, segmentIndex == segmentCount - 1 ? CGRectGetMaxY(lineFrame) - segmentTop : segmentHeight);
            segmentIndex++;
        }
    }
    else
        _lineModel.frame = lineFrame;
}

@end
