#import "TGTodoMessageViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernTextViewModel.h"
#import "TGModernViewContext.h"
#import "TGTelegraph.h"
#import "TGTodoMediaAttachment.h"
#import "TGTodoSignals.h"

static const CGFloat TGTodoMinimumWidth = 248.0f;
static const CGFloat TGTodoMarkInset = 46.0f;
static const CGFloat TGTodoIconInset = 18.0f;
static const CGFloat TGTodoRightInset = 1.0f;
static const CGFloat TGTodoControlSize = 22.0f;

@interface TGTodoMessageViewModel ()
{
    TGTodoMediaAttachment *_todo;
    bool _forwarded;
    bool _canMark;
    
    TGModernTextViewModel *_titleModel;
    TGModernTextViewModel *_typeModel;
    TGModernTextViewModel *_summaryModel;
    NSArray *_itemModels;
    NSArray *_completerModels;
    NSMutableArray *_itemFrames;
}

@end

@implementation TGTodoMessageViewModel

- (void)readMessage:(TGMessage *)message
{
    TGTodoMediaAttachment *todo = [TGTodoMediaAttachment attachmentInMessage:message];
    if (todo != nil)
        _todo = todo;
    _forwarded = false;
    for (id attachment in message.mediaAttachments)
    {
        if ([attachment isKindOfClass:[TGForwardedMessageMediaAttachment class]])
            _forwarded = true;
    }
    _canMark = !_forwarded && [TGTodoSignals canMarkItemsOfTodo:_todo authorPeerId:_authorPeerId];
}

- (NSString *)contentSignature
{
    NSMutableString *signature = [[NSMutableString alloc] initWithFormat:@"%d|%d|%d|%d|%@|%d", _mid, _canMark ? 1 : 0, _todo.othersCanAppend ? 1 : 0, _todo.othersCanComplete ? 1 : 0, _todo.title, (int)_todo.titleEntities.count];
    for (TGTodoItem *item in _todo.items)
        [signature appendFormat:@"|%d:%@:%d:%lld", item.itemId, item.text, (int)item.entities.count, [_todo completionForItemId:item.itemId].peerId];
    return signature;
}

- (NSString *)authorName
{
    return _authorPeerId == TGTelegraphInstance.clientUserId ? nil : [TGTodoSignals shortNameForPeerId:_authorPeerId];
}

- (NSString *)typeText
{
    if (_todo.othersCanComplete)
        return TGLocalized(@"Chat.Todo.Message.TitleGroup");
    NSString *authorName = [self authorName];
    if (authorName.length != 0)
        return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.Todo.Message.TitlePersonal"), authorName];
    return TGLocalized(@"Chat.Todo.Message.Title");
}

- (NSString *)summaryText
{
    NSString *authorName = _todo.othersCanComplete ? nil : [self authorName];
    NSString *format = [effectiveLocalization() getPluralized:authorName.length != 0 ? @"Chat.Todo.Message.CompletedBy" : @"Chat.Todo.Message.Completed" count:(int32_t)_todo.completions.count];
    NSString *text = [format stringByReplacingOccurrencesOfString:@"{count}" withString:[[NSString alloc] initWithFormat:@"%d", (int)_todo.items.count]];
    return [text stringByReplacingOccurrencesOfString:@"{name}" withString:authorName ?: @""];
}

- (NSString *)avatarIdentifierForItem:(TGTodoItem *)item
{
    return [[NSString alloc] initWithFormat:@"%d", item.itemId];
}

- (void)buildContent
{
    CGFloat fontSize = _theme.fontSize;
    _titleModel = [self addText:_todo.title entities:_todo.titleEntities size:fontSize bold:true strike:false color:TGRichMessageColorPrimary];
    _typeModel = [self addText:[self typeText] size:fontSize - 3.0f bold:false color:TGRichMessageColorSecondary alignment:NSTextAlignmentLeft lines:0];
    
    NSMutableArray *itemModels = [[NSMutableArray alloc] init];
    NSMutableArray *completerModels = [[NSMutableArray alloc] init];
    for (TGTodoItem *item in _todo.items)
    {
        TGTodoCompletion *completion = [_todo completionForItemId:item.itemId];
        [itemModels addObject:[self addText:item.text entities:item.entities size:fontSize bold:false strike:!_canMark && completion != nil color:TGRichMessageColorPrimary]];
        NSString *completerName = completion != nil && _todo.othersCanComplete ? [TGTodoSignals fullNameForPeerId:completion.peerId] : nil;
        if (completerName.length != 0)
            [completerModels addObject:[self addText:completerName size:fontSize - 6.0f bold:false color:TGRichMessageColorSecondary alignment:NSTextAlignmentLeft lines:1]];
        else
            [completerModels addObject:[NSNull null]];
        if (_canMark && completion != nil && _todo.othersCanComplete)
            [self addAvatarForPeerId:completion.peerId identifier:[self avatarIdentifierForItem:item] size:TGTodoControlSize cutout:CGRectMake(-13.0f, -1.0f, 24.0f, 24.0f)];
    }
    _itemModels = itemModels;
    _completerModels = completerModels;
    _summaryModel = [self addText:[self summaryText] size:fontSize - 3.0f bold:false color:TGRichMessageColorSecondary alignment:NSTextAlignmentCenter lines:1];
}

- (CGFloat)itemInset
{
    return _canMark ? TGTodoMarkInset : TGTodoIconInset;
}

- (CGFloat)contentWidthForAvailableWidth:(CGFloat)availableWidth
{
    CGFloat width = MAX(MIN(TGTodoMinimumWidth, availableWidth), [self layoutText:_titleModel width:availableWidth].width);
    width = MAX(width, [self layoutText:_typeModel width:availableWidth].width);
    width = MAX(width, [self layoutText:_summaryModel width:availableWidth].width);
    for (TGModernTextViewModel *model in _itemModels)
        width = MAX(width, [self layoutText:model width:availableWidth - [self itemInset] - TGTodoRightInset].width + [self itemInset] + TGTodoRightInset);
    return width;
}

- (CGFloat)layoutContentWithWidth:(CGFloat)width
{
    _itemFrames = [[NSMutableArray alloc] init];
    CGFloat y = 0.0f;
    [self layoutText:_titleModel width:width];
    [self placeText:_titleModel x:0.0f y:y width:width];
    y += _titleModel.frame.size.height + 1.0f;
    [self layoutText:_typeModel width:width];
    [self placeText:_typeModel x:0.0f y:y width:width];
    y += _typeModel.frame.size.height + 3.0f;
    
    CGFloat inset = [self itemInset];
    CGFloat lineHeight = [self lineHeightForFontSize:_theme.fontSize];
    for (NSUInteger index = 0; index < _todo.items.count; index++)
    {
        TGTodoItem *item = _todo.items[index];
        bool completed = [_todo completionForItemId:item.itemId] != nil;
        TGModernTextViewModel *textModel = _itemModels[index];
        TGModernTextViewModel *completerModel = [_completerModels[index] isKindOfClass:[TGModernTextViewModel class]] ? _completerModels[index] : nil;
        CGFloat textWidth = width - inset - TGTodoRightInset;
        CGFloat textHeight = [self layoutText:textModel width:textWidth].height;
        CGFloat rowHeight = MAX(46.0f, textHeight + 24.0f);
        CGFloat textY = y + 12.0f + CGFloor((TGTodoControlSize - lineHeight) / 2.0f);
        if (completerModel != nil)
            textY -= 6.0f;
        [self placeText:textModel x:inset y:textY width:textWidth];
        if (completerModel != nil)
        {
            [self layoutText:completerModel width:textWidth];
            [self placeText:completerModel x:inset y:CGRectGetMaxY(textModel.frame) width:textWidth];
        }
        
        if (_canMark)
        {
            [self addControlInRect:CGRectMake(1.0f, y + 12.0f, TGTodoControlSize, TGTodoControlSize) completed:completed];
            [self placeAvatarWithIdentifier:[self avatarIdentifierForItem:item] origin:CGPointMake(13.0f, y + 12.0f)];
        }
        else
            [self addIconInRect:CGRectMake(0.0f, y + 18.0f, 10.0f, 10.0f) completed:completed];
        
        if (index + 1 < _todo.items.count)
            [self addSeparatorInRect:CGRectMake(inset, y + rowHeight - TGScreenPixel, width - inset, TGScreenPixel)];
        CGRect rowFrame = CGRectMake(0.0f, y, width, rowHeight);
        [_itemFrames addObject:[NSValue valueWithCGRect:rowFrame]];
        [self addRegion:rowFrame action:@"item" payload:@(item.itemId)];
        y += rowHeight;
    }
    
    y += 8.0f;
    [self layoutText:_summaryModel width:width];
    [self placeText:_summaryModel x:0.0f y:y width:width];
    return y + _summaryModel.frame.size.height;
}

- (void)addControlInRect:(CGRect)rect completed:(bool)completed
{
    UIColor *fillColor = _theme.accentColor;
    UIColor *borderColor = [_theme.secondaryColor colorWithAlphaComponent:0.6f];
    [self addShapeInRect:rect drawing:^(CGContextRef context, CGRect controlRect)
    {
        if (completed)
        {
            CGContextSetFillColorWithColor(context, fillColor.CGColor);
            CGContextFillEllipseInRect(context, controlRect);
            [TGStructuredBubbleViewModel drawCheckmarkInContext:context rect:controlRect color:[UIColor whiteColor] lineWidth:1.5f];
        }
        else
        {
            CGContextSetStrokeColorWithColor(context, borderColor.CGColor);
            CGContextSetLineWidth(context, 1.0f);
            CGContextStrokeEllipseInRect(context, CGRectInset(controlRect, 0.5f, 0.5f));
        }
    }];
}

- (void)addIconInRect:(CGRect)rect completed:(bool)completed
{
    UIColor *color = completed ? _theme.accentColor : _theme.textColor;
    [self addShapeInRect:rect drawing:^(CGContextRef context, CGRect iconRect)
    {
        if (completed)
            [TGStructuredBubbleViewModel drawCheckmarkInContext:context rect:CGRectInset(iconRect, -4.0f, -4.0f) color:color lineWidth:1.5f];
        else
        {
            CGContextSetFillColorWithColor(context, color.CGColor);
            CGContextFillEllipseInRect(context, CGRectInset(iconRect, 2.5f, 2.5f));
        }
    }];
}

- (void)performAction:(NSString *)__unused action payload:(id)payload
{
    [_context.companionHandle requestAction:@"todoItemPressed" options:@{@"mid": @(_mid), @"peerId": @(_peerId), @"itemId": payload}];
}

- (NSDictionary *)selectionOptionsAtPoint:(CGPoint)point
{
    for (NSUInteger index = 0; index < _itemFrames.count && index < _todo.items.count; index++)
    {
        if (CGRectContainsPoint([_itemFrames[index] CGRectValue], point))
            return @{@"todoItem": @(((TGTodoItem *)_todo.items[index]).itemId)};
    }
    return nil;
}

@end
