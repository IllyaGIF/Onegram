#import "TGEmojiGroupsView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCustomEmojiSignals.h"

static const CGFloat TGEmojiGroupButtonSide = 34.0f;
static const CGFloat TGEmojiGroupIconSide = 24.0f;

@interface TGEmojiGroupsView ()
{
    TGEmojiGroupsKind _kind;
    UIScrollView *_scrollView;
    NSArray *_groups;
    NSArray *_buttons;
    NSMutableDictionary *_images;
    SMetaDisposable *_groupsDisposable;
    SDisposableSet *_iconDisposables;
    bool _requested;
}

@end

@implementation TGEmojiGroupsView

- (instancetype)initWithKind:(TGEmojiGroupsKind)kind
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _kind = kind;
        _images = [[NSMutableDictionary alloc] init];
        _groupsDisposable = [[SMetaDisposable alloc] init];
        _iconDisposables = [[SDisposableSet alloc] init];
        _scrollView = [[UIScrollView alloc] init];
        if (iosMajorVersion() >= 11)
            _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        [self addSubview:_scrollView];
    }
    return self;
}

- (void)dealloc
{
    [_groupsDisposable dispose];
    [_iconDisposables dispose];
}

- (void)loadIfNeeded
{
    if (_requested)
        return;
    _requested = true;
    __weak TGEmojiGroupsView *weakSelf = self;
    [_groupsDisposable setDisposable:[[[TGEmojiGroupsSignals groupsForKind:_kind] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *groups)
    {
        __strong TGEmojiGroupsView *strongSelf = weakSelf;
        [strongSelf applyGroups:groups];
    } error:^(__unused id error)
    {
        __strong TGEmojiGroupsView *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf->_requested = false;
    } completed:nil]];
}

- (void)applyGroups:(NSArray *)groups
{
    for (UIButton *button in _buttons)
        [button removeFromSuperview];
    _groups = groups;
    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    __weak TGEmojiGroupsView *weakSelf = self;
    for (TGEmojiGroup *group in groups)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.tag = (NSInteger)buttons.count;
        button.layer.cornerRadius = TGEmojiGroupButtonSide / 2.0f;
        button.accessibilityLabel = group.title;
        button.imageView.contentMode = UIViewContentModeScaleAspectFit;
        CGFloat iconInset = (TGEmojiGroupButtonSide - TGEmojiGroupIconSide) / 2.0f;
        button.imageEdgeInsets = UIEdgeInsetsMake(iconInset, iconInset, iconInset, iconInset);
        [button addTarget:self action:@selector(groupPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:button];
        [buttons addObject:button];

        TGCustomEmojiItem *icon = [[TGCustomEmojiItem alloc] initWithDocumentId:group.iconDocumentId alt:@"" thumbnailUri:nil];
        NSNumber *iconKey = @(group.iconDocumentId);
        [_iconDisposables add:[[[TGCustomEmojiSignals imageSignalForItem:icon] deliverOn:[SQueue mainQueue]] startWithNext:^(UIImage *image)
        {
            __strong TGEmojiGroupsView *strongSelf = weakSelf;
            if (strongSelf == nil || ![image isKindOfClass:[UIImage class]])
                return;
            strongSelf->_images[iconKey] = image;
            [strongSelf updateIcons];
        }]];
    }
    _buttons = buttons;
    [self updateIcons];
    [self setNeedsLayout];
}

- (void)updateIcons
{
    [_buttons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, __unused BOOL *stop)
    {
        TGEmojiGroup *group = _groups[index];
        UIImage *image = _images[@(group.iconDocumentId)];
        if (image != nil)
            [button setImage:_iconColor != nil ? TGTintedImage(image, _iconColor) : image forState:UIControlStateNormal];
        button.backgroundColor = group == _selectedGroup ? _selectionColor : [UIColor clearColor];
    }];
}

- (void)setIconColor:(UIColor *)iconColor
{
    _iconColor = iconColor;
    [self updateIcons];
}

- (void)setSelectionColor:(UIColor *)selectionColor
{
    _selectionColor = selectionColor;
    [self updateIcons];
}

- (void)groupPressed:(UIButton *)button
{
    TGEmojiGroup *group = _groups[button.tag];
    _selectedGroup = group == _selectedGroup ? nil : group;
    [self updateIcons];
    if (_groupSelected != nil)
        _groupSelected(_selectedGroup);
}

- (void)clearSelection
{
    _selectedGroup = nil;
    [self updateIcons];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    _scrollView.frame = self.bounds;
    CGFloat originX = 4.0f;
    for (UIButton *button in _buttons)
    {
        button.frame = CGRectMake(originX, CGFloor((size.height - TGEmojiGroupButtonSide) / 2.0f), TGEmojiGroupButtonSide, TGEmojiGroupButtonSide);
        originX += TGEmojiGroupButtonSide + 4.0f;
    }
    _scrollView.contentSize = CGSizeMake(originX, size.height);
}

@end
