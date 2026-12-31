#import "TGStructuredBubbleViewModel.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGDoubleTapGestureRecognizer.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLetteredAvatarView.h"
#import "../OnegramUI/Core/OGConversationAppearance.h"

#import "TGMessageCommentsFooterViewModel.h"
#import "TGModernColorView.h"
#import "TGModernFlatteningViewModel.h"
#import "TGModernTextViewModel.h"
#import "TGModernViewContext.h"
#import "TGPresentation.h"
#import "TGReplyHeaderModel.h"
#import "TGRichMessage.h"
#import "TGRichMessageEntityText.h"
#import "TGRichMessageInlineImageStore.h"
#import "TGRichMessageTextBuilder.h"
#import "TGTelegraphConversationMessageAssetsSource.h"
#import "TGTextMessageBackgroundViewModel.h"

@interface TGStructuredBubbleShape : NSObject

@property (nonatomic) CGRect rect;
@property (nonatomic, copy) TGStructuredBubbleShapeBlock drawing;

@end

@implementation TGStructuredBubbleShape

@end

@interface TGStructuredBubbleRegion : NSObject

@property (nonatomic) CGRect rect;
@property (nonatomic, strong) NSString *action;
@property (nonatomic, strong) id payload;

@end

@implementation TGStructuredBubbleRegion

@end

@interface TGStructuredBubbleShapesModel : TGModernViewModel

@property (nonatomic, strong) NSArray *shapes;

@end

@implementation TGStructuredBubbleShapesModel

- (instancetype)init
{
    self = [super init];
    if (self != nil)
        self.hasNoView = true;
    return self;
}

static void TGStructuredBubbleDrawShapes(CGContextRef context, TGModernDrawingOperation *operation)
{
    [(TGStructuredBubbleShapesModel *)operation.object drawInContext:context];
}

- (bool)recordDrawing:(TGModernDrawingRecording *)recording
{
    if (self.hidden || self.alpha < FLT_EPSILON)
        return true;
    TGStructuredBubbleShapesModel *snapshot = [[TGStructuredBubbleShapesModel alloc] init];
    snapshot.shapes = _shapes;
    [recording addOperationWithFunction:&TGStructuredBubbleDrawShapes rect:self.bounds object:snapshot secondaryObject:nil color:nil size:CGSizeZero value:1.0f flags:0];
    return true;
}

- (void)drawInContext:(CGContextRef)context
{
    if (self.hidden || self.alpha < FLT_EPSILON)
        return;
    CGRect clip = CGContextGetClipBoundingBox(context);
    for (TGStructuredBubbleShape *shape in _shapes)
    {
        if (!CGRectIntersectsRect(CGRectInset(shape.rect, -4.0f, -4.0f), clip))
            continue;
        CGContextSaveGState(context);
        shape.drawing(context, shape.rect);
        CGContextRestoreGState(context);
    }
}

@end

@interface TGStructuredBubbleAvatarView : TGModernColorView
{
    TGLetteredAvatarView *_avatarView;
    CAShapeLayer *_cutoutMask;
}

- (void)setReplier:(TGMessageCommentsFooterReplier *)replier size:(CGFloat)size cutout:(CGRect)cutout presentation:(TGPresentation *)presentation;

@end

@implementation TGStructuredBubbleAvatarView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        _avatarView = [[TGLetteredAvatarView alloc] initWithFrame:CGRectZero];
        _avatarView.userInteractionEnabled = false;
        _avatarView.clipsToBounds = true;
        [self addSubview:_avatarView];
    }
    return self;
}

- (void)setReplier:(TGMessageCommentsFooterReplier *)replier size:(CGFloat)size cutout:(CGRect)cutout presentation:(TGPresentation *)presentation
{
    _avatarView.frame = CGRectMake(0.0f, 0.0f, size, size);
    _avatarView.layer.cornerRadius = size / 2.0f;
    [_avatarView setSingleFontSize:CGFloor(size * 0.5f) doubleFontSize:CGFloor(size * 0.45f) useBoldFont:true];
    
    if (CGRectIsEmpty(cutout))
        self.layer.mask = nil;
    else
    {
        if (_cutoutMask == nil)
        {
            _cutoutMask = [[CAShapeLayer alloc] init];
            _cutoutMask.fillRule = kCAFillRuleEvenOdd;
        }
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathAddRect(path, NULL, CGRectMake(-size, -size, size * 3.0f, size * 3.0f));
        CGPathAddEllipseInRect(path, NULL, cutout);
        _cutoutMask.path = path;
        CGPathRelease(path);
        self.layer.mask = _cutoutMask;
    }
    
    UIImage *placeholder = [presentation.images avatarPlaceholderWithDiameter:size];
    NSString *filter = [[NSString alloc] initWithFormat:@"scale:%dx%d", (int)size, (int)size];
    if (replier.avatarUrl.length != 0)
    {
        if (![_avatarView.currentUrl isEqualToString:replier.avatarUrl])
            [_avatarView loadImage:replier.avatarUrl filter:filter placeholder:placeholder];
    }
    else if (replier.isUser)
        [_avatarView loadUserPlaceholderWithSize:CGSizeMake(size, size) uid:replier.peerId firstName:replier.firstName lastName:replier.lastName placeholder:placeholder];
    else
        [_avatarView loadGroupPlaceholderWithSize:CGSizeMake(size, size) conversationId:replier.peerId title:replier.firstName placeholder:placeholder];
}

@end

@interface TGStructuredBubbleAvatarModel : TGModernViewModel

@property (nonatomic, strong) NSString *avatarIdentifier;
@property (nonatomic, strong) TGMessageCommentsFooterReplier *replier;
@property (nonatomic) CGFloat size;
@property (nonatomic) CGRect cutout;
@property (nonatomic, strong) TGPresentation *presentation;

@end

@implementation TGStructuredBubbleAvatarModel

- (Class)viewClass
{
    return [TGStructuredBubbleAvatarView class];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    [(TGStructuredBubbleAvatarView *)[self boundView] setReplier:_replier size:_size cutout:_cutout presentation:_presentation];
}

- (void)drawInContext:(CGContextRef)__unused context
{
}

@end

@interface TGStructuredBubbleViewModel ()
{
    TGRichMessageTextEnvironment *_environment;
    NSSet *_inlineImageKeys;
    TGModernViewModel *_container;
    TGStructuredBubbleShapesModel *_shapesModel;
    NSMutableArray *_textModels;
    NSMutableArray *_avatarModels;
    NSMutableArray *_shapes;
    NSMutableArray *_regions;
    NSString *_displayedSignature;
    
    CGFloat _availableWidth;
    CGFloat _layoutWidth;
    CGFloat _layoutHeight;
    bool _layoutValid;
    
    bool _bound;
    __weak UIView *_avatarContainer;
    __weak TGModernViewStorage *_avatarViewStorage;
    CGPoint _avatarOffset;
    UIView *_selectionView;
}

@end

@implementation TGStructuredBubbleViewModel

- (instancetype)initWithMessage:(TGMessage *)message authorPeer:(id)authorPeer viaUser:(TGUser *)viaUser context:(TGModernViewContext *)context
{
    self = [super initWithMessage:message authorPeer:authorPeer viaUser:viaUser context:context];
    if (self != nil)
    {
        _authorPeerId = message.fromUid;
        _peerId = message.cid;
        _theme = [[TGRichMessageTheme alloc] initWithContext:context incoming:_incomingAppearance];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(inlineImageLoaded:) name:TGRichMessageInlineImageLoadedNotification object:nil];
        [self readMessage:message];
        [self rebuildWithViewStorage:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGRichMessageInlineImageLoadedNotification object:nil];
}

- (void)readMessage:(TGMessage *)__unused message
{
}

- (NSString *)contentSignature
{
    return @"";
}

- (void)buildContent
{
}

- (CGFloat)contentWidthForAvailableWidth:(CGFloat)availableWidth
{
    return availableWidth;
}

- (CGFloat)layoutContentWithWidth:(CGFloat)__unused width
{
    return 0.0f;
}

- (void)performAction:(NSString *)__unused action payload:(id)__unused payload
{
}

- (NSDictionary *)selectionOptionsAtPoint:(CGPoint)__unused point
{
    return nil;
}

- (bool)isCloudMessage
{
    return _mid > 0 && _mid < TGMessageLocalMidBaseline;
}

- (void)inlineImageLoaded:(NSNotification *)notification
{
    NSString *key = notification.userInfo[@"key"];
    NSSet *keys = _inlineImageKeys;
    if (key == nil || ![keys containsObject:key])
        return;
    [self redrawContent];
}

- (void)redrawContent
{
    [_contentModel setNeedsSubmodelContentsUpdate];
    [_contentModel updateSubmodelContentsIfNeeded];
}

#pragma mark - Building

- (void)rebuildWithViewStorage:(TGModernViewStorage *)viewStorage
{
    [self clearSelection];
    if (viewStorage != nil)
        _avatarViewStorage = viewStorage;
    [self unbindAvatarModels];
    if (_container != nil)
        [_contentModel removeSubmodel:_container viewStorage:viewStorage];
    
    _textModels = [[NSMutableArray alloc] init];
    _avatarModels = [[NSMutableArray alloc] init];
    _container = [[TGModernViewModel alloc] init];
    _container.hasNoView = true;
    _shapesModel = [[TGStructuredBubbleShapesModel alloc] init];
    [_container addSubmodel:_shapesModel];
    _environment = [[TGRichMessageTextEnvironment alloc] initWithTheme:_theme richMessage:nil spoilersRevealed:false];
    
    [self buildContent];
    
    for (TGModernTextViewModel *model in _textModels)
        [_container addSubmodel:model];
    [_contentModel addSubmodel:_container];
    _inlineImageKeys = [_environment.inlineImageKeys copy];
    _displayedSignature = [self contentSignature];
    _layoutValid = false;
}

- (TGModernTextViewModel *)addText:(NSString *)text size:(CGFloat)size bold:(bool)bold color:(TGRichMessageColorKind)color alignment:(NSTextAlignment)alignment lines:(NSUInteger)lines
{
    TGRichMessageTextStyle *style = [TGRichMessageTextStyle styleWithSize:size];
    style.bold = bold;
    style.colorKind = color;
    style.alignment = alignment;
    style.maxNumberOfLines = lines;
    TGModernTextViewModel *model = [_environment textModelWithString:text.length != 0 ? text : @" " style:style];
    [_textModels addObject:model];
    return model;
}

- (TGModernTextViewModel *)addText:(NSString *)text entities:(NSArray *)entities size:(CGFloat)size bold:(bool)bold strike:(bool)strike color:(TGRichMessageColorKind)color
{
    TGRichMessageTextStyle *style = [TGRichMessageTextStyle styleWithSize:size];
    style.bold = bold;
    style.strike = strike;
    style.colorKind = color;
    style.alignment = NSTextAlignmentLeft;
    TGModernTextViewModel *model = [_environment textModelWithText:TGRichMessageTextFromEntities(text, entities) style:style anchors:nil];
    [_textModels addObject:model];
    return model;
}

- (void)addAvatarForPeerId:(int64_t)peerId identifier:(NSString *)identifier size:(CGFloat)size cutout:(CGRect)cutout
{
    NSArray *repliers = peerId == 0 ? nil : [TGMessageCommentsFooterReplier repliersWithPeerIds:@[@(peerId)]];
    if (repliers.count == 0)
        return;
    TGStructuredBubbleAvatarModel *model = [[TGStructuredBubbleAvatarModel alloc] init];
    model.avatarIdentifier = identifier;
    model.replier = repliers[0];
    model.size = size;
    model.cutout = cutout;
    model.presentation = _context.presentation;
    model.viewUserInteractionDisabled = true;
    [_avatarModels addObject:model];
}

#pragma mark - Layout

- (void)placeAvatarWithIdentifier:(NSString *)identifier origin:(CGPoint)origin
{
    for (TGStructuredBubbleAvatarModel *model in _avatarModels)
    {
        if ([model.avatarIdentifier isEqualToString:identifier])
            model.frame = CGRectMake(origin.x, origin.y, model.size, model.size);
    }
}

- (CGSize)layoutText:(TGModernTextViewModel *)model width:(CGFloat)width
{
    [model layoutForContainerSize:CGSizeMake(MAX(1.0f, width), CGFLOAT_MAX)];
    return model.frame.size;
}

- (void)placeText:(TGModernTextViewModel *)model x:(CGFloat)x y:(CGFloat)y width:(CGFloat)width
{
    CGSize size = model.frame.size;
    CGFloat originX = x;
    if (model.alignment == NSTextAlignmentCenter)
        originX = x + CGFloor((width - size.width) / 2.0f);
    else if (model.alignment == NSTextAlignmentRight)
        originX = x + width - size.width;
    model.frame = CGRectMake(originX, y, size.width, size.height);
}

- (CGFloat)lineHeightForFontSize:(CGFloat)size
{
    UIFont *font = [_theme fontWithSize:size bold:false italic:false mono:false];
    return CGCeil(font.ascender - font.descender);
}

- (void)addShapeInRect:(CGRect)rect drawing:(TGStructuredBubbleShapeBlock)drawing
{
    TGStructuredBubbleShape *shape = [[TGStructuredBubbleShape alloc] init];
    shape.rect = rect;
    shape.drawing = drawing;
    [_shapes addObject:shape];
}

- (void)addSeparatorInRect:(CGRect)rect
{
    UIColor *color = [_theme.secondaryColor colorWithAlphaComponent:0.25f];
    UIColor *shadowColor = _theme.branded ? _theme.shadowColor : nil;
    [self addShapeInRect:rect drawing:^(CGContextRef context, CGRect separatorRect)
    {
        CGContextSetFillColorWithColor(context, color.CGColor);
        CGContextFillRect(context, separatorRect);
        if (shadowColor != nil)
        {
            CGContextSetFillColorWithColor(context, shadowColor.CGColor);
            CGContextFillRect(context, CGRectOffset(separatorRect, 0.0f, separatorRect.size.height));
        }
    }];
}

- (void)addRegion:(CGRect)rect action:(NSString *)action payload:(id)payload
{
    TGStructuredBubbleRegion *region = [[TGStructuredBubbleRegion alloc] init];
    region.rect = rect;
    region.action = action;
    region.payload = payload;
    [_regions addObject:region];
}

- (void)performLayoutForAvailableWidth:(CGFloat)availableWidth
{
    _shapes = [[NSMutableArray alloc] init];
    _regions = [[NSMutableArray alloc] init];
    _availableWidth = availableWidth;
    _layoutWidth = CGCeil(MIN(availableWidth, [self contentWidthForAvailableWidth:availableWidth]));
    _layoutHeight = CGCeil(MAX(1.0f, [self layoutContentWithWidth:_layoutWidth]));
    _layoutValid = true;
    _shapesModel.shapes = [_shapes copy];
    _shapesModel.frame = CGRectMake(0.0f, 0.0f, _layoutWidth, _layoutHeight);
    [self rebindAvatarModels];
}

- (CGSize)contentSizeForContainerSize:(CGSize)containerSize needsContentsUpdate:(bool *)needsContentsUpdate infoWidth:(CGFloat)__unused infoWidth
{
    CGFloat width = CGFloor(containerSize.width);
    if (!_layoutValid || ABS(width - _availableWidth) > FLT_EPSILON)
    {
        [self performLayoutForAvailableWidth:width];
        if (needsContentsUpdate != NULL)
            *needsContentsUpdate = true;
    }
    CGSize size = CGSizeMake(_layoutWidth, _layoutHeight);
    if (![self reactionsShareTimeRow])
        size.height += [TGPresentation brandedIOS6Style] ? [TGPresentation brandedIOS6ConversationAppearance].bubbleTimeRowHeight : 16.0f;
    size.height += 2.0f;
    return size;
}

- (void)layoutContentForHeaderHeight:(CGFloat)headerHeight containerSize:(CGSize)__unused containerSize
{
    _container.frame = CGRectMake(1.0f, headerHeight + TGGetMessageViewModelLayoutConstants()->textBubbleTextOffsetTop + 2.0f, _layoutWidth, _layoutHeight);
    [self rebindAvatarModels];
}

+ (void)drawCheckmarkInContext:(CGContextRef)context rect:(CGRect)rect color:(UIColor *)color lineWidth:(CGFloat)lineWidth
{
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineWidth(context, lineWidth);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, rect.origin.x + rect.size.width * 0.28f, rect.origin.y + rect.size.height * 0.52f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.44f, rect.origin.y + rect.size.height * 0.68f);
    CGContextAddLineToPoint(context, rect.origin.x + rect.size.width * 0.74f, rect.origin.y + rect.size.height * 0.34f);
    CGContextStrokePath(context);
}

#pragma mark - Binding

- (void)unbindAvatarModels
{
    TGModernViewStorage *viewStorage = _avatarViewStorage;
    for (TGStructuredBubbleAvatarModel *model in _avatarModels)
    {
        if (model.boundView != nil)
            [model unbindView:viewStorage];
    }
}

- (void)bindAvatarModelsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage offset:(CGPoint)offset
{
    if (container == nil)
        return;
    [self unbindAvatarModels];
    _avatarContainer = container;
    _avatarViewStorage = viewStorage;
    _avatarOffset = offset;
    CGPoint origin = CGPointMake(_container.frame.origin.x + offset.x, _container.frame.origin.y + offset.y);
    for (TGStructuredBubbleAvatarModel *model in _avatarModels)
    {
        if (CGRectIsEmpty(model.frame))
            continue;
        model.parentOffset = origin;
        [model bindViewToContainer:container viewStorage:viewStorage];
    }
}

- (void)rebindAvatarModels
{
    if (_bound)
        [self bindAvatarModelsToContainer:_avatarContainer viewStorage:_avatarViewStorage offset:_avatarOffset];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    if (_inlineImageKeys.count != 0)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [super bindViewToContainer:container viewStorage:viewStorage];
    _bound = true;
    [self bindAvatarModelsToContainer:[_contentModel boundView] viewStorage:viewStorage offset:CGPointZero];
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition
{
    if (_inlineImageKeys.count != 0)
        [_contentModel setNeedsSubmodelContentsUpdate];
    [super bindSpecialViewsToContainer:container viewStorage:viewStorage atItemPosition:itemPosition];
    _bound = true;
    [self bindAvatarModelsToContainer:container viewStorage:viewStorage offset:CGPointMake(itemPosition.x + _contentModel.frame.origin.x, itemPosition.y + _contentModel.frame.origin.y)];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    [self clearSelection];
    _bound = false;
    _avatarViewStorage = viewStorage;
    [self unbindAvatarModels];
    _avatarContainer = nil;
    [super unbindView:viewStorage];
}

#pragma mark - Updates

- (void)refreshMetrics
{
    _theme = [[TGRichMessageTheme alloc] initWithContext:_context incoming:_incomingAppearance];
    [self rebuildWithViewStorage:_avatarViewStorage];
}

- (void)updateAssets
{
    [super updateAssets];
    _theme = [[TGRichMessageTheme alloc] initWithContext:_context incoming:_incomingAppearance];
    [self reloadContent];
}

- (void)reloadContent
{
    CGRect containerFrame = _container.frame;
    CGFloat availableWidth = _availableWidth;
    [self rebuildWithViewStorage:_avatarViewStorage];
    if (availableWidth > FLT_EPSILON)
    {
        [self performLayoutForAvailableWidth:availableWidth];
        _container.frame = CGRectMake(containerFrame.origin.x, containerFrame.origin.y, _layoutWidth, _layoutHeight);
        [self rebindAvatarModels];
        [self redrawContent];
    }
}

- (void)updateMessage:(TGMessage *)message viewStorage:(TGModernViewStorage *)viewStorage sizeUpdated:(bool *)sizeUpdated
{
    [super updateMessage:message viewStorage:viewStorage sizeUpdated:sizeUpdated];
    _peerId = message.cid;
    [self readMessage:message];
    if (![[self contentSignature] isEqualToString:_displayedSignature])
    {
        [self rebuildWithViewStorage:viewStorage];
        [_contentModel setNeedsSubmodelContentsUpdate];
        if (sizeUpdated != NULL)
            *sizeUpdated = true;
    }
}

#pragma mark - Interaction

- (CGPoint)containerPointFromContentPoint:(CGPoint)point
{
    return CGPointMake(point.x - _container.frame.origin.x, point.y - _container.frame.origin.y);
}

- (TGStructuredBubbleRegion *)regionAtPoint:(CGPoint)point
{
    for (TGStructuredBubbleRegion *region in _regions)
    {
        if (CGRectContainsPoint(region.rect, point))
            return region;
    }
    return nil;
}

- (NSString *)linkAtContainerPoint:(CGPoint)point hidden:(bool *)hidden
{
    for (TGModernTextViewModel *model in _textModels)
    {
        CGRect frame = model.frame;
        if (!CGRectContainsPoint(frame, point))
            continue;
        NSString *link = [model linkAtPoint:CGPointMake(point.x - frame.origin.x, point.y - frame.origin.y) regionData:NULL hiddenLink:hidden];
        if (link.length != 0)
            return link;
    }
    return nil;
}

- (void)messageDoubleTapGesture:(TGDoubleTapGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        return;
    [self clearSelection];
    if (recognizer.state != UIGestureRecognizerStateRecognized)
        return;
    
    CGPoint point = [self containerPointFromContentPoint:[recognizer locationInView:[_contentModel boundView]]];
    if (recognizer.longTapped)
    {
        NSMutableDictionary *options = [[NSMutableDictionary alloc] initWithDictionary:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        NSDictionary *contentOptions = [self selectionOptionsAtPoint:point];
        if (contentOptions != nil)
            [options addEntriesFromDictionary:contentOptions];
        [_context.companionHandle requestAction:@"messageSelectionRequested" options:options];
        return;
    }
    if (recognizer.doubleTapped)
    {
        [_context.companionHandle requestAction:@"messageDoubleTapped" options:@{@"mid": @(_mid), @"peerId": @(_authorPeerId)}];
        return;
    }
    
    bool hidden = false;
    NSString *link = [self linkAtContainerPoint:point hidden:&hidden];
    TGStructuredBubbleRegion *region = [self regionAtPoint:point];
    if (link.length != 0)
        [_context.companionHandle requestAction:@"openLinkRequested" options:@{@"url": link, @"mid": @(_mid), @"hidden": @(hidden)}];
    else if (region != nil)
        [self performAction:region.action payload:region.payload];
    else
        [super messageDoubleTapGesture:recognizer];
}

- (int)gestureRecognizer:(TGDoubleTapGestureRecognizer *)recognizer shouldFailTap:(CGPoint)__unused point
{
    CGPoint contentPoint = [recognizer locationInView:[_contentModel boundView]];
    CGPoint containerPoint = [self containerPointFromContentPoint:contentPoint];
    if ([self regionAtPoint:containerPoint] != nil || [self linkAtContainerPoint:containerPoint hidden:NULL].length != 0)
        return 3;
    if ((_forwardedHeaderModel != nil && CGRectContainsPoint(_forwardedHeaderModel.frame, contentPoint)) || (_replyHeaderModel != nil && CGRectContainsPoint(_replyHeaderModel.frame, contentPoint)) || (_viaUserModel != nil && CGRectContainsPoint(_viaUserModel.frame, contentPoint)))
        return 3;
    return 0;
}

- (bool)gestureRecognizerShouldHandleLongTap:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    return true;
}

- (void)gestureRecognizer:(TGDoubleTapGestureRecognizer *)__unused recognizer didBeginAtPoint:(CGPoint)point
{
    UIView *contentView = [_contentModel boundView];
    if (contentView == nil)
        return;
    [self clearSelection];
    CGPoint contentPoint = CGPointMake(point.x - (_contentModel.frame.origin.x - _backgroundModel.frame.origin.x), point.y - (_contentModel.frame.origin.y - _backgroundModel.frame.origin.y));
    TGStructuredBubbleRegion *region = [self regionAtPoint:[self containerPointFromContentPoint:contentPoint]];
    if (region == nil)
        return;
    _selectionView = [[UIImageView alloc] initWithImage:[[TGTelegraphConversationMessageAssetsSource instance] messageLinkFull]];
    _selectionView.frame = CGRectOffset(region.rect, _container.frame.origin.x, _container.frame.origin.y);
    [contentView addSubview:_selectionView];
}

- (void)gestureRecognizerDidFail:(TGDoubleTapGestureRecognizer *)__unused recognizer
{
    [self clearSelection];
}

- (void)clearHighlights
{
    [self clearSelection];
}

- (void)clearSelection
{
    [_selectionView removeFromSuperview];
    _selectionView = nil;
}

@end
