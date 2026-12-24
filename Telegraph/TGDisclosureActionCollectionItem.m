#import "TGDisclosureActionCollectionItem.h"

#import "TGDisclosureActionCollectionItemView.h"
#import "TGPresentation.h"
#import "../OnegramPlatform/OGPlatformInterfaceScale.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGFont.h"

@implementation TGDisclosureActionCollectionItem

- (instancetype)initWithTitle:(NSString *)title action:(SEL)action
{
    self = [super init];
    if (self != nil)
    {
        _title = title;
        _action = action;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGDisclosureActionCollectionItemView class];
}

- (bool)scalesWithInterface
{
    return _subtitle.length == 0 || ![TGPresentation currentStyle];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)inset
{
    if ([self scalesWithInterface])
        return [self itemSizeForContainerSize:containerSize];
    CGFloat width = MAX(1.0f, containerSize.width - inset.left - inset.right - (_icon == nil ? 15.0f : 59.0f) - 40.0f);
    UIFont *font = TGSystemFontOfSize(14.0f);
    CGFloat subtitleHeight = ceil(OGPlatformTextSize(_subtitle, font, CGSizeMake(width, CGFLOAT_MAX), UILineBreakModeWordWrap).height);
    CGFloat titleHeight = MAX(OGInterfaceMetric(24.0f), ceil(OGPlatformFontLineHeight(TGSystemFontOfSize(17.0f))));
    CGFloat height = MAX(OGInterfaceMetric(60.0f), titleHeight + subtitleHeight + OGInterfaceMetric(14.0f));
    return CGSizeMake(containerSize.width, height);
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    if (_subtitle.length != 0 && ![TGPresentation brandedIOS6Style])
        return CGSizeMake(containerSize.width, 60.0f);
    return CGSizeMake(containerSize.width, [TGPresentation brandedIOS6Style] && _brandedSettingsStyle ? 35.0f : ([TGPresentation brandedIOS6Style] && _brandedProfileMusic ? 40.0f : 44.0f));
}

- (void)itemSelected:(id)actionTarget
{
    if (_action != NULL && [actionTarget respondsToSelector:_action])
    {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [actionTarget performSelector:_action];
#pragma clang diagnostic pop
    }
}

- (void)bindView:(TGDisclosureActionCollectionItemView *)view
{
    if (![view isKindOfClass:[TGDisclosureActionCollectionItemView class]])
        return;
    
    [super bindView:view];
    
    [view setBrandedProfileMusic:_brandedProfileMusic];
    [view setTitle:_title];
    [view setSubtitle:_subtitle];
    [view setIcon:_icon];
    [view setBadge:_badge];
    [view setHideArrow:_hideArrow];
    [view setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)unbindView {
    [super unbindView];
}

- (void)setTitle:(NSString *)title
{
    _title = title;
    
    if (self.boundView != nil)
        [(TGDisclosureActionCollectionItemView *)self.view setTitle:title];
}

- (void)setSubtitle:(NSString *)subtitle
{
    _subtitle = subtitle;

    if (self.boundView != nil)
        [(TGDisclosureActionCollectionItemView *)self.view setSubtitle:subtitle];
}

- (void)setIcon:(UIImage *)icon
{
    _icon = icon;
    
    if (self.boundView != nil)
        [(TGDisclosureActionCollectionItemView *)self.view setIcon:icon];
}

- (void)setBadge:(NSString *)badge {
    _badge = badge;
    
    if (self.boundView != nil && [self.boundView respondsToSelector:@selector(setBadge:)])
        [(TGDisclosureActionCollectionItemView *)self.view setBadge:badge];
}

- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle
{
    if (_brandedSettingsStyle == brandedSettingsStyle)
        return;

    _brandedSettingsStyle = brandedSettingsStyle;
    if (self.boundView != nil)
        [(TGDisclosureActionCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)setBrandedSettingsIconName:(NSString *)brandedSettingsIconName
{
    if (_brandedSettingsIconName == brandedSettingsIconName || [_brandedSettingsIconName isEqualToString:brandedSettingsIconName])
        return;

    _brandedSettingsIconName = brandedSettingsIconName;
    if (self.boundView != nil)
        [(TGDisclosureActionCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

@end
