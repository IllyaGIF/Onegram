#import "TGMaterialColorChoicesItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionItemView.h"
#import "TGPresentation.h"
#import "TGPresentationPallete.h"

static const CGFloat TGMaterialColorChoiceImageSide = 56.0f;
static const CGFloat TGMaterialColorChoiceTilePadding = 8.0f;
static const CGFloat TGMaterialColorChoiceTileRadius = 20.0f;
static const CGFloat TGMaterialColorChoiceTitleHeight = 16.0f;
static const CGFloat TGMaterialColorChoiceTitleSpacing = 6.0f;
static const CGFloat TGMaterialColorChoiceSpacing = 8.0f;
static const CGFloat TGMaterialColorChoicesVerticalInset = 12.0f;
static const CGFloat TGMaterialColorChoicesHorizontalInset = 12.0f;

static CGFloat TGMaterialColorChoiceTileSide(void)
{
    return TGMaterialColorChoiceImageSide + TGMaterialColorChoiceTilePadding * 2.0f;
}

@implementation TGMaterialColorChoice

- (instancetype)initWithImage:(UIImage *)image title:(NSString *)title
{
    self = [super init];
    if (self != nil)
    {
        _image = image;
        _title = title;
    }
    return self;
}

@end

@interface TGMaterialColorChoiceView : UIControl
{
    UIView *_tileView;
    UIImageView *_imageView;
    UILabel *_titleLabel;
}

- (void)setChoice:(TGMaterialColorChoice *)choice selected:(bool)selected pallete:(TGPresentationPallete *)pallete;

@end

@implementation TGMaterialColorChoiceView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        CGFloat tileSide = TGMaterialColorChoiceTileSide();
        _tileView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, tileSide, tileSide)];
        _tileView.userInteractionEnabled = false;
        _tileView.layer.cornerRadius = TGMaterialColorChoiceTileRadius;
        [self addSubview:_tileView];

        _imageView = [[UIImageView alloc] initWithFrame:CGRectMake(TGMaterialColorChoiceTilePadding, TGMaterialColorChoiceTilePadding, TGMaterialColorChoiceImageSide, TGMaterialColorChoiceImageSide)];
        [self addSubview:_imageView];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0.0f, tileSide + TGMaterialColorChoiceTitleSpacing, tileSide, TGMaterialColorChoiceTitleHeight)];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        self.isAccessibilityElement = true;
    }
    return self;
}

- (void)setChoice:(TGMaterialColorChoice *)choice selected:(bool)selected pallete:(TGPresentationPallete *)pallete
{
    _imageView.image = choice.image;
    _titleLabel.text = choice.title;
    _titleLabel.font = selected ? TGMediumSystemFontOfSize(12.0f) : TGSystemFontOfSize(12.0f);
    _titleLabel.textColor = selected ? pallete.collectionMenuAccentColor : pallete.collectionMenuVariantColor;
    _tileView.backgroundColor = selected ? pallete.accentContainerColor : [UIColor clearColor];
    self.accessibilityLabel = choice.title;
    self.accessibilityTraits = selected ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

- (void)setHighlighted:(BOOL)highlighted
{
    [super setHighlighted:highlighted];
    _imageView.alpha = highlighted ? 0.7f : 1.0f;
}

@end

@interface TGMaterialColorChoicesItemView : TGCollectionItemView
{
    UIScrollView *_scrollView;
    NSMutableArray *_choiceViews;
    NSArray *_choices;
    NSInteger _selectedIndex;
}

@property (nonatomic, copy) void (^choicePressed)(NSUInteger index);

- (void)setChoices:(NSArray *)choices selectedIndex:(NSInteger)selectedIndex;

@end

@implementation TGMaterialColorChoicesItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _choiceViews = [[NSMutableArray alloc] init];
        _scrollView = [[UIScrollView alloc] init];
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.showsVerticalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        _scrollView.backgroundColor = [UIColor clearColor];
        [self addSubview:_scrollView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    [self updateChoiceViews];
}

- (void)setChoices:(NSArray *)choices selectedIndex:(NSInteger)selectedIndex
{
    _choices = choices;
    _selectedIndex = selectedIndex;
    [self updateChoiceViews];
    [self setNeedsLayout];
}

- (void)updateChoiceViews
{
    while (_choiceViews.count > _choices.count)
    {
        [_choiceViews.lastObject removeFromSuperview];
        [_choiceViews removeLastObject];
    }
    while (_choiceViews.count < _choices.count)
    {
        TGMaterialColorChoiceView *choiceView = [[TGMaterialColorChoiceView alloc] init];
        [choiceView addTarget:self action:@selector(choiceViewPressed:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:choiceView];
        [_choiceViews addObject:choiceView];
    }
    for (NSUInteger index = 0; index < _choices.count; index++)
        [(TGMaterialColorChoiceView *)_choiceViews[index] setChoice:_choices[index] selected:(NSInteger)index == _selectedIndex pallete:self.presentation.pallete];
}

- (void)choiceViewPressed:(TGMaterialColorChoiceView *)choiceView
{
    NSUInteger index = [_choiceViews indexOfObject:choiceView];
    if (index != NSNotFound && _choicePressed != nil)
        _choicePressed(index);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat left = self.safeAreaInset.left;
    _scrollView.frame = CGRectMake(left, 0.0f, MAX(0.0f, size.width - left - self.safeAreaInset.right), size.height);
    CGFloat tileSide = TGMaterialColorChoiceTileSide();
    CGFloat height = tileSide + TGMaterialColorChoiceTitleSpacing + TGMaterialColorChoiceTitleHeight;
    CGFloat x = TGMaterialColorChoicesHorizontalInset;
    for (TGMaterialColorChoiceView *choiceView in _choiceViews)
    {
        choiceView.frame = CGRectMake(x, TGMaterialColorChoicesVerticalInset, tileSide, height);
        x += tileSide + TGMaterialColorChoiceSpacing;
    }
    _scrollView.contentSize = CGSizeMake(x - TGMaterialColorChoiceSpacing + TGMaterialColorChoicesHorizontalInset, size.height);
}

@end

@interface TGMaterialColorChoicesItem ()
{
    NSArray *_choices;
}

@end

@implementation TGMaterialColorChoicesItem

+ (CGFloat)imageSide
{
    return TGMaterialColorChoiceImageSide;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
        _selectedIndex = -1;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGMaterialColorChoicesItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGMaterialColorChoiceTileSide() + TGMaterialColorChoiceTitleSpacing + TGMaterialColorChoiceTitleHeight + TGMaterialColorChoicesVerticalInset * 2.0f);
}

- (bool)scalesWithInterface
{
    return false;
}

- (void)setChoices:(NSArray *)choices selectedIndex:(NSInteger)selectedIndex
{
    _choices = choices;
    _selectedIndex = selectedIndex;
    [(TGMaterialColorChoicesItemView *)[self boundView] setChoices:choices selectedIndex:selectedIndex];
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    TGMaterialColorChoicesItemView *itemView = (TGMaterialColorChoicesItemView *)view;
    itemView.choicePressed = _choicePressed;
    [itemView setChoices:_choices selectedIndex:_selectedIndex];
}

- (void)unbindView
{
    ((TGMaterialColorChoicesItemView *)[self boundView]).choicePressed = nil;
    [super unbindView];
}

@end
