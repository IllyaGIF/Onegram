#import "TGDialogFilterCategoryCollectionItem.h"

#import "TGDialogFilter.h"
#import "TGDialogFilterIcons.h"
#import "TGDialogFilterCategoryCollectionItemView.h"

@interface TGDialogFilterCategoryCollectionItem ()
{
    NSString *_customTitle;
    UIImage *_customIcon;
}

@end

@implementation TGDialogFilterCategoryCollectionItem

- (instancetype)initWithCategory:(int32_t)category
{
    self = [super init];
    if (self != nil)
    {
        _category = category;
        self.deselectAutomatically = true;
        self.highlightable = true;
        self.selectable = true;
    }
    return self;
}

- (instancetype)initWithTitle:(NSString *)title icon:(UIImage *)icon iconName:(NSString *)iconName
{
    self = [self initWithCategory:0];
    if (self != nil)
    {
        _customTitle = title;
        _customIcon = icon;
        _iconName = iconName;
    }
    return self;
}

- (NSString *)displayTitle
{
    return _customTitle ?: [TGDialogFilter titleForCategory:(TGDialogFilterCategory)_category];
}

- (Class)itemViewClass
{
    return [TGDialogFilterCategoryCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, 48.0f);
}

- (void)bindView:(TGDialogFilterCategoryCollectionItemView *)view
{
    [super bindView:view];

    [view setTitle:[self displayTitle] icon:_customIcon ?: TGDialogFilterCategoryIcon(_category)];
    [view setDisplayCheck:_displayCheck checkIsOn:_checkIsOn];
    [view setEnableEditing:_canDelete animated:false];
    view.deletePressed = _deletePressed;
}

- (void)unbindView
{
    ((TGDialogFilterCategoryCollectionItemView *)[self boundView]).deletePressed = nil;
    [super unbindView];
}

- (void)itemSelected:(id)__unused actionTarget
{
    if (_pressed)
        _pressed();
}

- (void)setCheckIsOn:(bool)checkIsOn
{
    _checkIsOn = checkIsOn;
    [(TGDialogFilterCategoryCollectionItemView *)[self boundView] setDisplayCheck:_displayCheck checkIsOn:_checkIsOn];
}

@end
