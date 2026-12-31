#import "TGMaterialFormView.h"

#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialBundle.h"
#import "TGMaterialDesign.h"
#import "TGOnegramSettings.h"
#import "TGMaterialTheme.h"
#import "TGMaterialColors.h"
#import "TGMaterialPersonalColors.h"
#import "TGGroupInfoCollectionItem.h"
#import "TGUserInfoCollectionItem.h"
#import "TGMaterialFormRows.h"
#import "TGMaterialImageSource.h"
#import "TGCollectionMenuController.h"
#import "TGCollectionItem.h"
#import "TGEditableCollectionItemView.h"
#import "TGCustomActionSheet.h"
#import "TGPresentation.h"
#import "../OnegramUI/Core/OGTheme.h"
#import "../OnegramPlatform/OGPlatformUIKit.h"

static const CGFloat TGMaterialFormCardInset = 16.0f;
static const CGFloat TGMaterialFormCardRadius = 24.0f;
static const CGFloat TGMaterialFormInnerRadius = 8.0f;
static const CGFloat TGMaterialFormSectionGap = 16.0f;
static const CGFloat TGMaterialFormSectionSpacingThreshold = 4.0f;
static const CGFloat TGMaterialFormMaximumItemHeight = 4096.0f;

static char TGMaterialFormObservationContext;
static char TGMaterialFormItemKey;

static NSString *TGMaterialFormKeyForItem(TGCollectionItem *item)
{
    static NSUInteger counter = 0;
    NSString *key = objc_getAssociatedObject(item, &TGMaterialFormItemKey);
    if (key == nil)
    {
        key = [[NSString alloc] initWithFormat:@"%lu", (unsigned long)++counter];
        objc_setAssociatedObject(item, &TGMaterialFormItemKey, key, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return key;
}

static NSArray *TGMaterialFormObservedProperties(Class itemClass)
{
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    NSString *className = NSStringFromClass(itemClass);
    NSArray *cached = cache[className];
    if (cached != nil)
        return cached;

    NSMutableSet *names = [[NSMutableSet alloc] init];
    for (Class current = itemClass; current != Nil && current != [TGCollectionItem class]; current = class_getSuperclass(current))
    {
        unsigned int count = 0;
        objc_property_t *properties = class_copyPropertyList(current, &count);
        for (unsigned int index = 0; index < count; index++)
        {
            NSString *attributes = [[NSString alloc] initWithUTF8String:property_getAttributes(properties[index])];
            NSArray *components = [attributes componentsSeparatedByString:@","];
            NSString *type = components[0];
            if ([components containsObject:@"R"] || [components containsObject:@"W"] || [type hasPrefix:@"T@?"] || [type hasPrefix:@"T:"] || [type hasPrefix:@"T@\"ASHandle\""])
                continue;
            [names addObject:[[NSString alloc] initWithUTF8String:property_getName(properties[index])]];
        }
        free(properties);
    }
    [names addObject:@"selectable"];
    NSArray *result = [names allObjects];
    cache[className] = result;
    return result;
}

static CGRect TGMaterialFormRect(NSDictionary *frame)
{
    return CGRectMake([frame[@"x"] floatValue], [frame[@"y"] floatValue], [frame[@"width"] floatValue], [frame[@"height"] floatValue]);
}

@interface TGMaterialFormNativeContainer : UIView

@end

@implementation TGMaterialFormNativeContainer

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *result = [super hitTest:point withEvent:event];
    return result == self ? nil : result;
}

@end

@interface TGMaterialFormNativeRow : UIView

@property (nonatomic, strong) TGCollectionItem *item;
@property (nonatomic, strong) TGCollectionItemView *itemView;
@property (nonatomic) CGFloat rowHeight;

@end

@implementation TGMaterialFormNativeRow
{
    CAShapeLayer *_maskLayer;
    CGSize _maskSize;
    CGFloat _topRadius;
    CGFloat _bottomRadius;
}

- (void)setTopRadius:(CGFloat)topRadius bottomRadius:(CGFloat)bottomRadius
{
    if (_topRadius == topRadius && _bottomRadius == bottomRadius)
        return;
    _topRadius = topRadius;
    _bottomRadius = bottomRadius;
    _maskSize = CGSizeZero;
    [self setNeedsLayout];
}

- (void)setScrolling:(bool)scrolling
{
    self.layer.rasterizationScale = [UIScreen mainScreen].scale;
    self.layer.shouldRasterize = scrolling && self.layer.mask != nil;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _itemView.frame = self.bounds;
    if (_topRadius <= FLT_EPSILON && _bottomRadius <= FLT_EPSILON)
    {
        self.layer.mask = nil;
        return;
    }
    if (CGSizeEqualToSize(size, _maskSize) && self.layer.mask != nil)
        return;
    _maskSize = size;
    CGFloat top = MIN(_topRadius, size.height / 2.0f);
    CGFloat bottom = MIN(_bottomRadius, size.height / 2.0f);
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 0.0f, top);
    CGPathAddArcToPoint(path, NULL, 0.0f, 0.0f, top, 0.0f, top);
    CGPathAddArcToPoint(path, NULL, size.width, 0.0f, size.width, top, top);
    CGPathAddArcToPoint(path, NULL, size.width, size.height, size.width - bottom, size.height, bottom);
    CGPathAddArcToPoint(path, NULL, 0.0f, size.height, 0.0f, size.height - bottom, bottom);
    CGPathCloseSubpath(path);
    if (_maskLayer == nil)
        _maskLayer = [[CAShapeLayer alloc] init];
    _maskLayer.path = path;
    CGPathRelease(path);
    self.layer.mask = _maskLayer;
}

@end

@interface TGMaterialFormView () <OGMaterialShellDelegate, TGCollectionItemContentObserver, UIGestureRecognizerDelegate>
{
    __weak TGCollectionMenuController *_controller;
    __weak TGCollectionMenuView *_collectionView;

    UIView<OGMaterialShell> *_pageView;
    TGMaterialFormNativeContainer *_nativeContainer;
    UIView *_anchorContainer;

    NSArray *_rows;
    NSArray *_observedItems;
    NSDictionary *_itemsByKey;
    NSMutableDictionary *_nativeRows;
    NSDictionary *_nativeFrames;
    NSMutableDictionary *_rowFrames;

    TGCollectionItem *_anchoredItem;
    TGCollectionItemView *_anchorView;

    CGFloat _insetTop;
    CGFloat _insetBottom;
    CGFloat _contentWidth;
    UIEdgeInsets _sideInset;
    NSUInteger _revision;
    bool _editing;
    bool _refreshScheduled;
    bool _refreshing;
    bool _invalidated;
    bool _headerVisible;
    UIColor *_profileSeedColor;
    NSString *_profileColorsKey;
    TGPresentation *_profilePresentation;
}

@end

@implementation TGMaterialFormView

+ (bool)available
{
    if (![TGPresentation materialStyle])
        return false;
    Class<OGMaterialRuntime> runtime = [TGMaterialBundle runtime];
    return runtime != nil && [(id)runtime respondsToSelector:@selector(pageViewWithFrame:component:lists:)];
}

- (instancetype)initWithController:(TGCollectionMenuController *)controller collectionView:(TGCollectionMenuView *)collectionView
{
    self = [super initWithFrame:collectionView.bounds];
    if (self != nil)
    {
        _controller = controller;
        _collectionView = collectionView;
        _nativeRows = [[NSMutableDictionary alloc] init];
        _rowFrames = [[NSMutableDictionary alloc] init];
        _insetTop = -1.0f;
        _insetBottom = -1.0f;
        self.opaque = false;

        [[TGMaterialBundle runtime] setImageSource:[TGMaterialImageSource sharedSource]];
        NSDictionary *lists = @{OGMaterialListRows: [[TGMaterialFormRows defaults] allKeys]};
        _pageView = [[TGMaterialBundle runtime] pageViewWithFrame:self.bounds component:OGMaterialPageForm lists:lists];
        _pageView.delegate = self;
        [self addSubview:_pageView];

        _nativeContainer = [[TGMaterialFormNativeContainer alloc] initWithFrame:self.bounds];
        _nativeContainer.clipsToBounds = true;
        [self addSubview:_nativeContainer];

        UIPanGestureRecognizer *panRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(nativePan:)];
        panRecognizer.delegate = self;
        [_nativeContainer addGestureRecognizer:panRecognizer];

        _anchorContainer = [[UIView alloc] initWithFrame:self.bounds];
        _anchorContainer.hidden = true;
        _anchorContainer.userInteractionEnabled = false;
        [self addSubview:_anchorContainer];

        IMP displayImplementation = [controller methodForSelector:@selector(willDisplayItem:)];
        bool reportsDisplay = displayImplementation != [TGCollectionMenuController instanceMethodForSelector:@selector(willDisplayItem:)];
        [_pageView setStateValue:@(reportsDisplay) forKey:OGMaterialStateReportsDisplay];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(updateAvatarRotation) name:TGOnegramSettingsDidChangeNotification object:nil];
        [self updateAvatarRotation];
        [self updatePresentation];
        [self setNeedsRefresh];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self invalidate];
}

- (void)updateAvatarRotation
{
    [_pageView setStateValue:@([TGMaterialDesign rotatesAvatars]) forKey:OGMaterialStateAvatarRotation];
}

- (void)invalidate
{
    if (_invalidated)
        return;
    _invalidated = true;
    _pageView.delegate = nil;
    [self observeItems:@[]];
    [self releaseAnchor];
    for (NSString *key in [_nativeRows allKeys])
        [self removeNativeRowForKey:key];
}

- (TGPresentation *)contentPresentation
{
    return _profilePresentation ?: _controller.presentation;
}

- (TGPresentationPallete *)contentPallete
{
    return ([self contentPresentation] ?: [TGPresentation current]).pallete;
}

- (bool)displaysProfileHeader
{
    return _headerVisible;
}

- (void)updateProfilePresentation
{
    TGPresentation *base = _controller.presentation ?: [TGPresentation current];
    if (_profileSeedColor == nil || base == nil)
    {
        _profilePresentation = nil;
        return;
    }
    TGPresentationPallete *pallete = [TGMaterialColors palleteWithSeedColor:_profileSeedColor basePallete:base.pallete];
    if (_profilePresentation.pallete != pallete)
        _profilePresentation = [TGPresentation presentationWithPallete:pallete];
}

- (void)setProfileSeedColor:(UIColor *)seedColor
{
    if (_profileSeedColor == seedColor || [_profileSeedColor isEqual:seedColor])
        return;
    _profileSeedColor = seedColor;
    [self updatePresentation];
    [self updateNavigationBar];
}

- (void)updateNavigationBar
{
    [_controller.navigationController.navigationBar setNeedsLayout];
}

- (void)loadProfileColorsForItem:(TGCollectionItem *)item
{
    int64_t peerId = 0;
    NSString *avatarUrl = nil;
    if ([item isKindOfClass:[TGGroupInfoCollectionItem class]])
    {
        TGConversation *conversation = ((TGGroupInfoCollectionItem *)item).conversation;
        peerId = conversation.conversationId;
        avatarUrl = conversation.chatPhotoFullSmall;
    }
    else if ([item isKindOfClass:[TGUserInfoCollectionItem class]])
    {
        TGUser *user = ((TGUserInfoCollectionItem *)item).user;
        peerId = user.uid;
        avatarUrl = user.photoFullUrlSmall;
    }
    NSString *key = peerId == 0 ? nil : [[NSString alloc] initWithFormat:@"%lld:%@", (long long)peerId, avatarUrl ?: @""];
    if (_profileColorsKey == key || [_profileColorsKey isEqualToString:key])
        return;
    _profileColorsKey = key;
    if (key == nil)
    {
        [self setProfileSeedColor:nil];
        return;
    }
    UIColor *seedColor = [TGMaterialPersonalColors storedSeedColorForPeerId:peerId avatarUrl:avatarUrl];
    if (seedColor != nil)
    {
        [self setProfileSeedColor:seedColor];
        return;
    }
    [self setProfileSeedColor:[TGMaterialPersonalColors defaultSeedColorForPeerId:peerId]];
    __weak TGMaterialFormView *weakSelf = self;
    [TGMaterialPersonalColors loadSeedColorForAvatarUrl:avatarUrl completion:^(UIColor *loadedColor)
    {
        __strong TGMaterialFormView *strongSelf = weakSelf;
        if (strongSelf != nil && [strongSelf->_profileColorsKey isEqualToString:key])
            [strongSelf setProfileSeedColor:loadedColor];
    }];
}

- (void)updatePresentation
{
    [self updateProfilePresentation];
    TGPresentationPallete *pallete = [self contentPallete];
    if (pallete != nil)
        [_pageView setStateValue:[TGMaterialTheme themeForPallete:pallete] forKey:OGMaterialStateTheme];
    [self setNeedsRefresh];
}

- (void)setEditing:(bool)editing
{
    if (_editing == editing)
        return;
    _editing = editing;
    [_pageView setStateValue:@(editing) forKey:OGMaterialStateEditing];
    for (NSString *key in _nativeRows)
        [_collectionView setupCellForEditing:((TGMaterialFormNativeRow *)_nativeRows[key]).itemView];
    [self setNeedsRefresh];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    if (!CGRectEqualToRect(_pageView.frame, bounds))
        _pageView.frame = bounds;
    _anchorContainer.frame = bounds;
    _nativeContainer.frame = CGRectMake(0.0f, MAX(0.0f, _insetTop), bounds.size.width, MAX(0.0f, bounds.size.height - MAX(0.0f, _insetTop)));
    UIEdgeInsets safeAreaInset = OGPlatformSafeAreaInsets(self);
    if (ABS(_sideInset.left - safeAreaInset.left) > FLT_EPSILON || ABS(_sideInset.right - safeAreaInset.right) > FLT_EPSILON)
    {
        _sideInset = UIEdgeInsetsMake(0.0f, safeAreaInset.left, 0.0f, safeAreaInset.right);
        [_pageView setStateValue:@(_sideInset.left) forKey:OGMaterialStateInsetLeft];
        [_pageView setStateValue:@(_sideInset.right) forKey:OGMaterialStateInsetRight];
    }
    CGFloat contentWidth = MAX(0.0f, bounds.size.width - _sideInset.left - _sideInset.right);
    if (ABS(_contentWidth - contentWidth) > FLT_EPSILON)
    {
        _contentWidth = contentWidth;
        if (_rows != nil)
            [self refresh];
        else
            [self setNeedsRefresh];
    }
    [self layoutNativeRows];
}

- (void)setNeedsRefresh
{
    if (_refreshScheduled || _invalidated)
        return;
    _refreshScheduled = true;
    __weak TGMaterialFormView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGMaterialFormView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_refreshScheduled)
            [strongSelf refresh];
    });
}

- (void)refresh
{
    _refreshScheduled = false;
    if (_refreshing || _invalidated || _contentWidth <= FLT_EPSILON)
        return;
    _refreshing = true;

    TGCollectionMenuController *controller = _controller;
    TGPresentation *presentation = [self contentPresentation];
    TGCollectionItem *profileItem = nil;
    bool allowsEditing = _collectionView.allowEditingCells;
    NSMutableArray *rows = [[NSMutableArray alloc] init];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSMutableDictionary *itemsByKey = [[NSMutableDictionary alloc] init];
    NSMutableSet *nativeKeys = [[NSMutableSet alloc] init];
    CGFloat previousInset = 0.0f;

    for (TGCollectionMenuSection *section in [controller.menuSections.sections copy])
    {
        bool startsSection = true;
        bool spaced = previousInset + section.insets.top > TGMaterialFormSectionSpacingThreshold;
        for (TGCollectionItem *item in [section.items copy])
        {
            NSString *key = TGMaterialFormKeyForItem(item);
            if (itemsByKey[key] != nil)
                continue;
            if (item.presentation != presentation)
                item.presentation = presentation;
            itemsByKey[key] = item;
            [items addObject:item];

            NSMutableDictionary *row = [TGMaterialFormRows rowForItem:item];
            if (row == nil)
                continue;
            row[TGMaterialFormRowKey] = key;
            if (!allowsEditing)
                row[TGMaterialFormRowRemovable] = @false;
            bool card = [row[TGMaterialFormRowCard] boolValue];
            NSString *kind = row[TGMaterialFormRowKind];
            if ([kind isEqualToString:TGMaterialFormKindNative])
            {
                CGFloat height = [self heightForItem:item card:card];
                if (height <= 1.0f)
                    continue;
                row[TGMaterialFormRowContentHeight] = @(height);
                [nativeKeys addObject:key];
                [self prepareNativeRowForItem:item key:key height:height];
            }
            if (profileItem == nil && [kind isEqualToString:TGMaterialFormKindProfile])
                profileItem = item;
            bool header = [kind isEqualToString:TGMaterialFormKindHeader];
            if (rows.count != 0 && ((startsSection && spaced) || header))
                row[TGMaterialFormRowGap] = @(TGMaterialFormSectionGap);
            startsSection = false;
            [rows addObject:row];
        }
        previousInset = section.insets.bottom + (startsSection ? previousInset + section.insets.top : 0.0f);
    }

    [TGMaterialFormRows groupRows:rows];
    for (NSDictionary *row in rows)
    {
        TGMaterialFormNativeRow *nativeRow = _nativeRows[row[TGMaterialFormRowKey]];
        if (nativeRow == nil)
            continue;
        bool card = [row[TGMaterialFormRowCard] boolValue];
        CGFloat topRadius = [row[TGMaterialFormRowFirst] boolValue] ? TGMaterialFormCardRadius : TGMaterialFormInnerRadius;
        CGFloat bottomRadius = [row[TGMaterialFormRowLast] boolValue] ? TGMaterialFormCardRadius : TGMaterialFormInnerRadius;
        [nativeRow setTopRadius:card ? topRadius : 0.0f bottomRadius:card ? bottomRadius : 0.0f];
    }

    for (NSString *key in [_nativeRows allKeys])
    {
        if (![nativeKeys containsObject:key])
            [self removeNativeRowForKey:key];
    }
    for (NSString *key in [_rowFrames allKeys])
    {
        if (itemsByKey[key] == nil)
            [_rowFrames removeObjectForKey:key];
    }

    _rows = rows;
    _itemsByKey = itemsByKey;
    [self observeItems:items];
    if (_anchoredItem != nil && itemsByKey[TGMaterialFormKeyForItem(_anchoredItem)] == nil)
        [self releaseAnchor];
    [_pageView setRows:rows forList:OGMaterialListRows];
    _refreshing = false;
    [self loadProfileColorsForItem:profileItem];
}

- (CGFloat)heightForItem:(TGCollectionItem *)item card:(bool)card
{
    CGSize containerSize = CGSizeMake(_contentWidth - (card ? TGMaterialFormCardInset * 2.0f : 0.0f), self.bounds.size.height);
    CGFloat height = [item itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero].height;
    if ([item scalesWithInterface] && height > FLT_EPSILON)
        height = OGInterfaceMetric(height);
    return MIN(TGMaterialFormMaximumItemHeight, CGCeil(height));
}

- (void)observeItems:(NSArray *)items
{
    NSMutableSet *currentItems = [[NSMutableSet alloc] init];
    for (TGCollectionItem *item in items)
        [currentItems addObject:[NSValue valueWithNonretainedObject:item]];
    NSMutableSet *previousItems = [[NSMutableSet alloc] init];
    for (TGCollectionItem *item in _observedItems)
    {
        NSValue *reference = [NSValue valueWithNonretainedObject:item];
        [previousItems addObject:reference];
        if ([currentItems containsObject:reference])
            continue;
        for (NSString *name in TGMaterialFormObservedProperties([item class]))
            [item removeObserver:self forKeyPath:name context:&TGMaterialFormObservationContext];
        if (item.contentObserver == self)
            item.contentObserver = nil;
    }
    for (TGCollectionItem *item in items)
    {
        if ([previousItems containsObject:[NSValue valueWithNonretainedObject:item]])
            continue;
        item.contentObserver = self;
        for (NSString *name in TGMaterialFormObservedProperties([item class]))
            [item addObserver:self forKeyPath:name options:0 context:&TGMaterialFormObservationContext];
    }
    _observedItems = items;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    if (context != &TGMaterialFormObservationContext)
    {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    if ([NSThread isMainThread])
    {
        if (!_refreshing)
            [self setNeedsRefresh];
    }
    else
    {
        __weak TGMaterialFormView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [weakSelf setNeedsRefresh];
        });
    }
}

- (void)collectionItemContentChanged:(TGCollectionItem *)__unused item
{
    [self setNeedsRefresh];
}

- (TGCollectionItemView *)createViewForItem:(TGCollectionItem *)item size:(CGSize)size
{
    if (item.boundView != nil)
        [item unbindView];
    TGCollectionItemView *itemView = [(TGCollectionItemView *)[[item itemViewClass] alloc] initWithFrame:CGRectMake(0.0f, 0.0f, size.width, size.height)];
    itemView.safeAreaInset = UIEdgeInsetsZero;
    [itemView setItemPosition:0];
    [item bindView:itemView];
    itemView.backgroundColor = [UIColor clearColor];
    return itemView;
}

- (void)prepareNativeRowForItem:(TGCollectionItem *)item key:(NSString *)key height:(CGFloat)height
{
    TGMaterialFormNativeRow *row = _nativeRows[key];
    if (row != nil && item.boundView == row.itemView)
    {
        if (ABS(row.rowHeight - height) > FLT_EPSILON)
        {
            row.rowHeight = height;
            [row.itemView setNeedsLayout];
        }
        return;
    }
    if (_anchoredItem == item)
        [self releaseAnchor];
    if (row != nil)
        [self removeNativeRowForKey:key];

    row = [[TGMaterialFormNativeRow alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _contentWidth, height)];
    row.hidden = true;
    row.item = item;
    row.rowHeight = height;
    row.itemView = [self createViewForItem:item size:row.bounds.size];
    [_collectionView setupCellForEditing:row.itemView];
    [row addSubview:row.itemView];

    UITapGestureRecognizer *tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(nativeTap:)];
    tapRecognizer.cancelsTouchesInView = false;
    tapRecognizer.delegate = self;
    [row addGestureRecognizer:tapRecognizer];

    _nativeRows[key] = row;
    [_nativeContainer addSubview:row];
    [self layoutNativeRows];
}

- (void)removeNativeRowForKey:(NSString *)key
{
    TGMaterialFormNativeRow *row = _nativeRows[key];
    if (row == nil)
        return;
    if (row.item.boundView == row.itemView)
        [row.item unbindView];
    [row removeFromSuperview];
    [_nativeRows removeObjectForKey:key];
}

- (void)setNativeScrollOffset:(CGFloat)offset
{
    CGFloat scale = [UIScreen mainScreen].scale;
    CGRect bounds = _nativeContainer.bounds;
    bounds.origin.y = CGRound(offset * scale) / scale;
    if (!CGRectEqualToRect(bounds, _nativeContainer.bounds))
        _nativeContainer.bounds = bounds;
}

- (void)setNativeRowsScrolling:(bool)scrolling
{
    for (NSString *key in _nativeRows)
        [(TGMaterialFormNativeRow *)_nativeRows[key] setScrolling:scrolling];
}

- (void)layoutNativeRows
{
    CGFloat offset = _nativeContainer.frame.origin.y;
    for (NSString *key in _nativeRows)
    {
        TGMaterialFormNativeRow *row = _nativeRows[key];
        NSDictionary *frame = _nativeFrames[key];
        if (frame == nil)
        {
            if ([self containsFirstResponder:row])
                row.alpha = 0.0f;
            else
                row.hidden = true;
            continue;
        }
        CGRect rect = CGRectOffset(TGMaterialFormRect(frame), 0.0f, -offset);
        row.hidden = false;
        row.alpha = 1.0f;
        if (!CGRectEqualToRect(row.frame, rect))
            row.frame = rect;
    }
}

- (bool)containsFirstResponder:(UIView *)view
{
    if ([view isFirstResponder])
        return true;
    for (UIView *subview in view.subviews)
    {
        if ([self containsFirstResponder:subview])
            return true;
    }
    return false;
}

- (void)releaseAnchor
{
    if (_anchoredItem != nil && _anchoredItem.boundView == _anchorView)
        [_anchoredItem unbindView];
    [_anchorView removeFromSuperview];
    _anchorView = nil;
    _anchoredItem = nil;
}

- (void)anchorItem:(TGCollectionItem *)item frame:(CGRect)frame
{
    TGCollectionItemView *boundView = item.boundView;
    if (boundView != nil && boundView != _anchorView)
        return;
    if (_anchoredItem != item || boundView == nil)
    {
        [self releaseAnchor];
        if ([item itemViewClass] == Nil)
            return;
        _anchoredItem = item;
        _anchorView = [self createViewForItem:item size:frame.size];
        [_anchorContainer addSubview:_anchorView];
    }
    _anchorView.frame = frame;
    [_anchorView layoutIfNeeded];
}

- (void)alignView:(UIView *)view ofItem:(TGCollectionItem *)item payload:(NSDictionary *)payload
{
    if (view == nil || payload[@"source"] == nil || item.boundView != _anchorView)
        return;
    CGRect source = TGMaterialFormRect(payload[@"source"]);
    CGRect current = [view convertRect:view.bounds toView:_anchorContainer];
    CGRect frame = _anchorView.frame;
    frame.origin.x += CGRectGetMidX(source) - CGRectGetMidX(current);
    frame.origin.y += CGRectGetMidY(source) - CGRectGetMidY(current);
    _anchorView.frame = frame;
}

- (CGRect)frameForKey:(NSString *)key
{
    NSValue *frame = _rowFrames[key];
    if (frame != nil)
        return [frame CGRectValue];
    return CGRectMake(_sideInset.left + TGMaterialFormCardInset, self.bounds.size.height / 2.0f, MAX(1.0f, _contentWidth - TGMaterialFormCardInset * 2.0f), 56.0f);
}

- (TGCollectionItem *)itemAtIndexPath:(NSIndexPath *)indexPath
{
    NSArray *sections = _controller.menuSections.sections;
    if (indexPath == nil || indexPath.section < 0 || indexPath.section >= (NSInteger)sections.count)
        return nil;
    NSArray *items = ((TGCollectionMenuSection *)sections[indexPath.section]).items;
    return indexPath.item < 0 || indexPath.item >= (NSInteger)items.count ? nil : items[indexPath.item];
}

- (void)materialShell:(UIView<OGMaterialShell> *)__unused shell performAction:(NSString *)action payload:(NSDictionary *)payload
{
    if (_invalidated)
        return;
    if ([action isEqualToString:@"nativeLayout"])
    {
        NSMutableDictionary *frames = [[NSMutableDictionary alloc] init];
        for (NSDictionary *frame in payload[@"frames"])
            frames[frame[TGMaterialFormRowKey]] = frame;
        _nativeFrames = frames;
        [self setNativeScrollOffset:[payload[@"offset"] floatValue]];
        [self layoutNativeRows];
        return;
    }
    if ([action isEqualToString:@"nativeScroll"])
    {
        [self setNativeScrollOffset:[payload[@"offset"] floatValue]];
        return;
    }
    if ([action isEqualToString:@"headerVisible"])
    {
        _headerVisible = [payload[@"visible"] boolValue];
        [self updateNavigationBar];
        return;
    }
    if ([action isEqualToString:@"loadMore"])
    {
        [_controller loadMore];
        return;
    }
    if ([action isEqualToString:@"scrollStarted"])
    {
        [_nativeContainer endEditing:true];
        [self setNativeRowsScrolling:true];
        return;
    }
    if ([action isEqualToString:@"scrollEnded"])
    {
        [self setNativeRowsScrolling:false];
        return;
    }

    NSString *key = payload[TGMaterialFormRowKey];
    TGCollectionItem *item = key == nil ? nil : _itemsByKey[key];
    if (item == nil)
        return;
    if ([action isEqualToString:@"display"])
    {
        __weak TGMaterialFormView *weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^
        {
            __strong TGMaterialFormView *strongSelf = weakSelf;
            if (strongSelf != nil && !strongSelf->_invalidated)
                [strongSelf->_controller willDisplayItem:item];
        });
        return;
    }
    if ([action isEqualToString:@"move"])
    {
        [self moveItem:item toItem:_itemsByKey[payload[@"target"]]];
        return;
    }
    if ([action isEqualToString:@"adjust"])
    {
        [TGMaterialFormRows adjustItem:item value:lround([payload[@"value"] doubleValue]) finished:[payload[@"finished"] boolValue]];
        [self setNeedsRefresh];
        return;
    }
    if ([action isEqualToString:@"moveFinished"])
    {
        NSIndexPath *indexPath = [_controller indexPathForItem:item];
        id<TGCollectionMenuLayoutDataSource> dataSource = (id<TGCollectionMenuLayoutDataSource>)_controller;
        if (indexPath != nil && [dataSource respondsToSelector:@selector(collectionView:itemAtIndexPath:didMoveToIndexPath:)])
            [dataSource collectionView:_collectionView itemAtIndexPath:indexPath didMoveToIndexPath:indexPath];
        [self setNeedsRefresh];
        return;
    }

    NSDictionary *frame = payload[@"frame"];
    if (frame != nil)
        _rowFrames[key] = [NSValue valueWithCGRect:TGMaterialFormRect(frame)];
    __weak TGMaterialFormView *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        [weakSelf performAction:action payload:payload item:item key:key];
    });
}

- (void)performAction:(NSString *)action payload:(NSDictionary *)payload item:(TGCollectionItem *)item key:(NSString *)key
{
    TGCollectionMenuController *controller = _controller;
    if (_invalidated || controller == nil || _itemsByKey[key] != item)
        return;
    [self anchorItem:item frame:[self frameForKey:key]];

    if ([action isEqualToString:@"select"])
        [TGMaterialFormRows selectItem:item target:controller];
    else if ([action isEqualToString:@"toggle"])
        [TGMaterialFormRows toggleItem:item];
    else if ([action isEqualToString:@"remove"])
        [TGMaterialFormRows removeItem:item];
    else if ([action isEqualToString:@"accessory"])
        [TGMaterialFormRows performAccessoryForItem:item];
    else if ([action isEqualToString:@"action"])
    {
        [self alignView:[TGMaterialFormRows viewOfAction:payload[@"action"] forItem:item] ofItem:item payload:payload];
        [TGMaterialFormRows performAction:payload[@"action"] forItem:item];
    }
    else if ([action isEqualToString:@"avatar"])
    {
        [self alignView:[TGMaterialFormRows avatarViewOfItem:item] ofItem:item payload:payload];
        [TGMaterialFormRows tapAvatarOfItem:item target:controller];
    }
    else if ([action isEqualToString:@"link"])
        [TGMaterialFormRows openLink:payload[@"link"] forItem:item held:false];
    else if ([action isEqualToString:@"holdLink"])
        [TGMaterialFormRows openLink:payload[@"link"] forItem:item held:true];
    else if ([action isEqualToString:@"hold"])
        [self presentMenuForItem:item key:key];
    [self setNeedsRefresh];
}

- (void)presentMenuForItem:(TGCollectionItem *)item key:(NSString *)key
{
    NSArray *menuActions = [TGMaterialFormRows menuActionsForItem:item];
    if (menuActions.count == 0)
        return;
    NSArray *actions = [menuActions arrayByAddingObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    TGCustomActionSheet *actionSheet = [[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGMaterialFormView *target, NSString *action)
    {
        if ([action isEqualToString:@"cancel"] || target->_itemsByKey[key] != item)
            return;
        [target anchorItem:item frame:[target frameForKey:key]];
        [TGMaterialFormRows performMenuAction:action forItem:item];
        [target setNeedsRefresh];
    } target:self];
    UIView *view = _controller.view;
    [actionSheet showFromRect:[self convertRect:[self frameForKey:key] toView:view] inView:view animated:true];
}

- (void)moveItem:(TGCollectionItem *)item toItem:(TGCollectionItem *)target
{
    TGCollectionMenuController *controller = _controller;
    TGCollectionMenuView *collectionView = _collectionView;
    NSIndexPath *sourcePath = [controller indexPathForItem:item];
    NSIndexPath *targetPath = target == nil ? nil : [controller indexPathForItem:target];
    if (sourcePath == nil || targetPath == nil || [sourcePath isEqual:targetPath])
        return;
    id<TGCollectionMenuLayoutDataSource> dataSource = (id<TGCollectionMenuLayoutDataSource>)controller;
    if (![dataSource collectionView:collectionView canMoveItemAtIndexPath:sourcePath] || ![dataSource collectionView:collectionView itemAtIndexPath:sourcePath canMoveToIndexPath:targetPath])
        return;
    [dataSource collectionView:collectionView itemAtIndexPath:sourcePath willMoveToIndexPath:targetPath];
    [self refresh];
}

- (void)nativeTap:(UITapGestureRecognizer *)recognizer
{
    TGMaterialFormNativeRow *row = (TGMaterialFormNativeRow *)recognizer.view;
    if (recognizer.state != UIGestureRecognizerStateRecognized || !row.item.selectable)
        return;
    [row.item itemSelected:_controller];
    [self setNeedsRefresh];
}

- (void)nativePan:(UIPanGestureRecognizer *)recognizer
{
    if (recognizer.state == UIGestureRecognizerStateBegan)
        [_nativeContainer endEditing:true];
    bool finished = recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled;
    CGFloat delta = [recognizer translationInView:self].y;
    CGFloat velocity = recognizer.state == UIGestureRecognizerStateEnded ? [recognizer velocityInView:self].y : 0.0f;
    [recognizer setTranslation:CGPointZero inView:self];
    [_pageView setStateValue:@{@"delta": @(delta), @"velocity": @(velocity), @"finished": @(finished), @"revision": @(++_revision)} forKey:OGMaterialStatePan];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]])
        return true;
    CGPoint translation = [(UIPanGestureRecognizer *)gestureRecognizer translationInView:self];
    return ABS(translation.y) > ABS(translation.x);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch
{
    if (![gestureRecognizer isKindOfClass:[UITapGestureRecognizer class]])
        return true;
    if (!((TGMaterialFormNativeRow *)gestureRecognizer.view).item.selectable)
        return false;
    for (UIView *view = touch.view; view != nil && view != gestureRecognizer.view; view = view.superview)
    {
        if ([view isKindOfClass:[UIControl class]] || [view isKindOfClass:[UITextView class]])
            return false;
    }
    return true;
}

- (void)collectionMenuViewContentChanged:(TGCollectionMenuView *)__unused collectionMenuView
{
    [self setNeedsRefresh];
}

- (void)collectionMenuViewLayoutChanged:(TGCollectionMenuView *)collectionMenuView
{
    UIEdgeInsets inset = collectionMenuView.contentInset;
    CGFloat top = MAX(0.0f, CGFloor(inset.top + 0.99f));
    CGFloat bottom = MAX(0.0f, inset.bottom);
    if (ABS(top - _insetTop) > FLT_EPSILON)
    {
        _insetTop = top;
        [_pageView setStateValue:@(top) forKey:OGMaterialStateInsetTop];
        [self setNeedsLayout];
    }
    if (ABS(bottom - _insetBottom) > FLT_EPSILON)
    {
        bool grows = bottom > _insetBottom;
        _insetBottom = bottom;
        [_pageView setStateValue:@(bottom) forKey:OGMaterialStateInsetBottom];
        if (grows)
            [self revealFirstResponder];
    }
}

- (void)revealFirstResponder
{
    for (NSString *key in _nativeRows)
    {
        if ([self containsFirstResponder:_nativeRows[key]])
        {
            [self revealKey:key top:false highlighted:false];
            return;
        }
    }
}

- (void)revealKey:(NSString *)key top:(bool)top highlighted:(bool)highlighted
{
    [_pageView setStateValue:@{TGMaterialFormRowKey: key, @"top": @(top), @"highlighted": @(highlighted), @"revision": @(++_revision)} forKey:OGMaterialStateReveal];
}

- (void)collectionMenuViewEditingChanged:(TGCollectionMenuView *)collectionMenuView
{
    [self setEditing:collectionMenuView.editing];
    [self setNeedsRefresh];
}

- (void)collectionMenuView:(TGCollectionMenuView *)__unused collectionMenuView revealItemAtIndexPath:(NSIndexPath *)indexPath top:(bool)top
{
    if (_contentWidth > FLT_EPSILON)
        [self refresh];
    TGCollectionItem *item = [self itemAtIndexPath:indexPath];
    [self revealKey:item == nil ? @"" : TGMaterialFormKeyForItem(item) top:top highlighted:false];
}

- (void)collectionMenuView:(TGCollectionMenuView *)__unused collectionMenuView focusItemAtIndexPath:(NSIndexPath *)indexPath
{
    if (_contentWidth > FLT_EPSILON)
        [self refresh];
    TGCollectionItem *item = [self itemAtIndexPath:indexPath];
    if (item != nil)
        [self revealKey:TGMaterialFormKeyForItem(item) top:false highlighted:true];
}

- (PSUICollectionViewCell *)collectionMenuView:(TGCollectionMenuView *)__unused collectionMenuView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    TGCollectionItem *item = [self itemAtIndexPath:indexPath];
    if (item == nil || _invalidated)
        return nil;
    if (_itemsByKey[TGMaterialFormKeyForItem(item)] != item)
        [self refresh];
    [self anchorItem:item frame:[self frameForKey:TGMaterialFormKeyForItem(item)]];
    return item.boundView;
}

- (NSArray *)visibleCellsInCollectionMenuView:(TGCollectionMenuView *)__unused collectionMenuView
{
    NSMutableArray *cells = [[NSMutableArray alloc] init];
    for (NSString *key in _nativeRows)
    {
        TGCollectionItemView *itemView = ((TGMaterialFormNativeRow *)_nativeRows[key]).itemView;
        if (itemView != nil)
            [cells addObject:itemView];
    }
    if (_anchorView != nil)
        [cells addObject:_anchorView];
    return cells;
}

- (NSArray *)indexPathsForVisibleItemsInCollectionMenuView:(TGCollectionMenuView *)__unused collectionMenuView
{
    NSMutableArray *indexPaths = [[NSMutableArray alloc] init];
    for (NSString *key in _nativeRows)
    {
        TGMaterialFormNativeRow *row = _nativeRows[key];
        if (_nativeFrames[key] == nil || !CGRectIntersectsRect(row.frame, _nativeContainer.bounds))
            continue;
        NSIndexPath *indexPath = [_controller indexPathForItem:row.item];
        if (indexPath != nil)
            [indexPaths addObject:indexPath];
    }
    return indexPaths;
}

@end
