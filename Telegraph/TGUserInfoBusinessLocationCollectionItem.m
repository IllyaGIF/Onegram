#import "TGUserInfoBusinessLocationCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocationUtils.h"

#import "TGUserInfoBusinessLocationCollectionItemView.h"
#import "TGBusinessInfo.h"

static const CGFloat TGUserInfoBusinessLocationMapHeight = 108.0f;

@implementation TGUserInfoBusinessLocationCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.deselectAutomatically = true;
        self.title = TGLocalized(@"OnegramProfile.BusinessLocation");
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGUserInfoBusinessLocationCollectionItemView class];
}

- (void)setLocation:(TGBusinessLocation *)location
{
    _location = location;
    self.selectable = location.hasCoordinate;
    self.highlightable = location.hasCoordinate;
    if (location.address.length != 0)
        self.text = location.address;
    else if (location.hasCoordinate)
    {
        CLLocationCoordinate2D coordinate = {location.latitude, location.longitude};
        self.text = [TGLocationUtils stringForCoordinate:coordinate];
    }
    else
        self.text = @"";
    [(TGUserInfoBusinessLocationCollectionItemView *)self.boundView setLocation:location];
}

- (CGFloat)maximumWidth
{
    return [super maximumWidth] - (_location.hasCoordinate ? 100.0f : 0.0f);
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    CGSize size = [super itemSizeForContainerSize:containerSize safeAreaInset:safeAreaInset];
    if (_location.hasCoordinate)
        size.height = MAX(size.height, TGUserInfoBusinessLocationMapHeight);
    return size;
}

- (void)bindView:(TGUserInfoBusinessLocationCollectionItemView *)view
{
    [super bindView:view];

    [view setLocation:_location];
}

- (void)itemSelected:(id)actionTarget
{
    if (!_location.hasCoordinate || _action == NULL || ![actionTarget respondsToSelector:_action])
        return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    [actionTarget performSelector:_action];
#pragma clang diagnostic pop
}

@end
