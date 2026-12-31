#import "TGCloudToneCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCollectionItemDescription.h"
#import "TGEditableCollectionItemView.h"
#import "TGPresentation.h"

@interface TGCloudToneCollectionItemView : TGEditableCollectionItemView
{
    UILabel *_titleLabel;
    UIImageView *_checkView;
    bool _isChecked;
}

@property (nonatomic, copy) void (^requestDelete)(void);

- (void)setTitle:(NSString *)title;
- (void)setIsChecked:(bool)isChecked;

@end

@implementation TGCloudToneCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.optionText = TGLocalized(@"Common.Delete");
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
        self.separatorInset = 44.0f;
#endif
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        [self.editingContentView addSubview:_titleLabel];
        
        _checkView = [[UIImageView alloc] init];
        [self.editingContentView addSubview:_checkView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    
    _titleLabel.font = TGCollectionItemTitleFont();
    if ([TGPresentation classicTelegramStyle])
    {
        _checkView.image = [TGPresentation classicIOS6ThemedImage:[TGPresentation classicIOS6ResourceImage:@"ListCheck"] tintColor:presentation.pallete.collectionMenuAccentColor];
        _checkView.highlightedImage = [TGPresentation classicIOS6ResourceImage:@"ListCheck_Highlighted"];
        _titleLabel.highlightedTextColor = [UIColor whiteColor];
    }
    else
    {
        _checkView.image = presentation.images.collectionMenuCheckImage;
        _checkView.highlightedImage = nil;
        _titleLabel.highlightedTextColor = nil;
    }
    [self updateTitleColor];
    [self setNeedsLayout];
}

- (void)updateTitleColor
{
    if (_isChecked && [TGPresentation classicTelegramStyle])
        _titleLabel.textColor = [TGPresentation classicTelegramArtworkStyle] ? UIColorRGB(0x516691) : self.presentation.pallete.collectionMenuAccentColor;
    else
        _titleLabel.textColor = self.presentation.pallete.collectionMenuTextColor;
}

- (void)setTitle:(NSString *)title
{
    _titleLabel.text = title;
}

- (void)setIsChecked:(bool)isChecked
{
    _isChecked = isChecked;
    _checkView.hidden = !isChecked;
    [self updateTitleColor];
}

- (void)deleteAction
{
    if (_requestDelete != nil)
        _requestDelete();
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    CGSize checkSize = _checkView.image.size;
    CGFloat inset = TGCollectionItemDescriptionHorizontalInset();
    CGFloat titleWidth = size.width - 60.0f - inset * 2.0f - self.safeAreaInset.left - self.safeAreaInset.right;
    CGFloat titleTop = CGFloor((size.height - 26.0f) / 2.0f);
    CGFloat checkTop = CGFloor((size.height - checkSize.height) / 2.0f);
    if ([TGPresentation classicTelegramStyle])
    {
        _titleLabel.frame = CGRectMake(15.0f + inset + self.safeAreaInset.left, titleTop, titleWidth, 26.0f);
        _checkView.frame = CGRectMake(size.width - 18.0f - checkSize.width - self.safeAreaInset.right, checkTop, checkSize.width, checkSize.height);
    }
    else
    {
        _titleLabel.frame = CGRectMake(44.0f + inset + self.safeAreaInset.left, titleTop, titleWidth, 26.0f);
        _checkView.frame = CGRectMake(15.0f + inset + self.safeAreaInset.left, checkTop, checkSize.width, checkSize.height);
    }
}

@end

@implementation TGCloudToneCollectionItem

- (instancetype)initWithTitle:(NSString *)title
{
    self = [super init];
    if (self != nil)
    {
        _title = title;
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGCloudToneCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 44.0f);
}

- (void)bindView:(TGCloudToneCollectionItemView *)view
{
    [super bindView:view];
    
    [view setTitle:_title];
    [view setIsChecked:_isChecked];
    __weak TGCloudToneCollectionItem *weakSelf = self;
    view.requestDelete = ^
    {
        __strong TGCloudToneCollectionItem *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf.requestDelete != nil)
            strongSelf.requestDelete(strongSelf);
    };
}

- (void)unbindView
{
    ((TGCloudToneCollectionItemView *)self.boundView).requestDelete = nil;
    [super unbindView];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_selected != nil)
        _selected(self);
}

- (void)setIsChecked:(bool)isChecked
{
    _isChecked = isChecked;
    [(TGCloudToneCollectionItemView *)self.boundView setIsChecked:isChecked];
}

@end
