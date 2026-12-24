/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGVariantCollectionItem.h"

#import "TGVariantCollectionItemView.h"
#import "TGPresentation.h"
#import "TGCollectionItemDescription.h"

@interface TGVariantCollectionItem ()

@end

@implementation TGVariantCollectionItem


- (bool)scalesWithInterface
{
    return [TGPresentation brandedIOS6Style] && _brandedSettingsStyle;
}
- (instancetype)initWithTitle:(NSString *)title action:(SEL)action
{
    return [self initWithTitle:title variant:nil action:action];
}

- (instancetype)initWithTitle:(NSString *)title variant:(NSString *)variant action:(SEL)action
{
    self = [super init];
    if (self != nil)
    {
        _title = title;
        _variant = variant;
        _action = action;
        _enabled = true;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGVariantCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return [self itemSizeForContainerSize:containerSize safeAreaInset:UIEdgeInsetsZero];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)safeAreaInset
{
    if ([TGPresentation brandedIOS6Style] && _brandedSettingsStyle)
        return CGSizeMake(containerSize.width, 35.0f);
    return CGSizeMake(containerSize.width, TGCollectionItemVariantHeightWithDescription(_flexibleLayout || _minLeftPadding > FLT_EPSILON ? nil : _title, _variant, _descriptionText, TGCollectionItemDescriptionContentWidth(containerSize, safeAreaInset, self.transparent), _icon != nil, !_hideArrow));
}

- (void)bindView:(TGCollectionItemView *)view
{
    [super bindView:view];
    
    [((TGVariantCollectionItemView *)view) setTitle:_title];
    [((TGVariantCollectionItemView *)view) setTitleColor:_titleColor];
    [((TGVariantCollectionItemView *)view) setVariant:_variant variantColor:_variantColor];
    [((TGVariantCollectionItemView *)view) setDescriptionText:_descriptionText];
    [((TGVariantCollectionItemView *)view) setIcon:_icon];
    [((TGVariantCollectionItemView *)view) setVariantIcon:_variantIcon];
    [((TGVariantCollectionItemView *)view) setEnabled:_enabled];
    [((TGVariantCollectionItemView *)view) setHideArrow:_hideArrow];
    [((TGVariantCollectionItemView *)view) setMinLeftPadding:_minLeftPadding];
    [((TGVariantCollectionItemView *)view) setFlexibleLayout:_flexibleLayout];
    [((TGVariantCollectionItemView *)view) setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)setDescriptionText:(NSString *)descriptionText
{
    if (!TGStringCompare(_descriptionText, descriptionText))
    {
        _descriptionText = descriptionText;
        [((TGVariantCollectionItemView *)[self boundView]) setDescriptionText:_descriptionText];
    }
}

- (void)itemSelected:(id)actionTarget
{
    if (_action != NULL && [actionTarget respondsToSelector:_action] && _enabled)
    {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [actionTarget performSelector:_action];
#pragma clang diagnostic pop
    }
}

- (void)setTitle:(NSString *)title
{
    if (!TGStringCompare(_title, title))
    {
        _title = title;
        
        if ([self boundView] != nil)
            [((TGVariantCollectionItemView *)[self boundView]) setTitle:_title];
    }
}

- (void)setTitleColor:(UIColor *)titleColor
{
    _titleColor = titleColor;
    [((TGVariantCollectionItemView *)[self boundView]) setTitleColor:_titleColor];
}

- (void)setVariant:(NSString *)variant
{
    if (!TGStringCompare(_variant, variant))
    {
        _variant = variant;
        
        if ([self boundView] != nil)
            [((TGVariantCollectionItemView *)[self boundView]) setVariant:_variant variantColor:_variantColor];
    }
}

- (void)setVariantColor:(UIColor *)variantColor
{
    _variantColor = variantColor;
    [((TGVariantCollectionItemView *)[self boundView]) setVariant:_variant variantColor:_variantColor];
}

- (void)setIcon:(UIImage *)icon
{
    _icon = icon;
    
    if (self.view != nil)
        [(TGVariantCollectionItemView *)self.view setIcon:icon];
}

- (void)setVariantIcon:(UIImage *)variantIcon
{
    _variantIcon = variantIcon;
    
    if (self.view != nil)
        [(TGVariantCollectionItemView *)self.view setVariantIcon:variantIcon];
}

- (void)setEnabled:(bool)enabled {
    _enabled = enabled;
    [((TGVariantCollectionItemView *)[self boundView]) setEnabled:enabled];
}

- (void)setBrandedSettingsStyle:(bool)brandedSettingsStyle
{
    if (_brandedSettingsStyle == brandedSettingsStyle)
        return;

    _brandedSettingsStyle = brandedSettingsStyle;
    if (self.boundView != nil)
        [(TGVariantCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

- (void)setBrandedSettingsIconName:(NSString *)brandedSettingsIconName
{
    if (_brandedSettingsIconName == brandedSettingsIconName || [_brandedSettingsIconName isEqualToString:brandedSettingsIconName])
        return;

    _brandedSettingsIconName = brandedSettingsIconName;
    if (self.boundView != nil)
        [(TGVariantCollectionItemView *)self.boundView setBrandedSettingsStyle:_brandedSettingsStyle iconName:_brandedSettingsIconName];
}

@end
