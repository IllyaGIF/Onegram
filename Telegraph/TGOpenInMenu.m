#import "TGOpenInMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"

#import "TGOpenInCarouselItemView.h"
#import "TGOpenInAppItem.h"

#import "TGLegacyComponentsContext.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocationUtils.h"

@implementation TGOpenInMenu

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController menuController:(TGMenuSheetController *)menuController title:(NSString *)title url:(NSURL *)url buttonTitle:(NSString *)buttonTitle buttonAction:(void (^)(TGMenuSheetController *))buttonAction sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect barButtonItem:(UIBarButtonItem *)barButtonItem
{
    TGWebPageMediaAttachment *attachment = [[TGWebPageMediaAttachment alloc] init];
    attachment.url = url.absoluteString;
    
    return [self presentInParentController:parentController menuController:menuController title:title webPageAttachment:attachment buttonTitle:buttonTitle buttonAction:buttonAction sourceView:sourceView sourceRect:sourceRect barButtonItem:barButtonItem];
}

+ (bool)hasThirdPartyAppsForURL:(NSURL *)url
{
    TGWebPageMediaAttachment *attachment = [[TGWebPageMediaAttachment alloc] init];
    attachment.url = url.absoluteString;
    
    return [self hasThirdPartyAppsForWebPageAttachment:attachment];
}

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController menuController:(TGMenuSheetController *)menuController title:(NSString *)title webPageAttachment:(TGWebPageMediaAttachment *)attachment buttonTitle:(NSString *)buttonTitle buttonAction:(void (^)(TGMenuSheetController *))buttonAction sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect barButtonItem:(UIBarButtonItem *)barButtonItem
{
    return [self presentInParentController:parentController menuController:menuController title:title webPageAttachment:attachment locationAttachment:nil directions:false buttonTitle:buttonTitle buttonAction:buttonAction sourceView:sourceView sourceRect:sourceRect barButtonItem:barButtonItem];
}

+ (bool)hasThirdPartyAppsForWebPageAttachment:(TGWebPageMediaAttachment *)attachment
{
    return ([TGOpenInAppItem appItemsForWebPageAttachment:attachment].count > 1);
}

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController menuController:(TGMenuSheetController *)menuController title:(NSString *)title locationAttachment:(TGLocationMediaAttachment *)attachment directions:(bool)directions buttonTitle:(NSString *)buttonTitle buttonAction:(void (^)(TGMenuSheetController *))buttonAction sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect barButtonItem:(UIBarButtonItem *)barButtonItem
{
    return [self presentInParentController:parentController menuController:menuController title:title webPageAttachment:nil locationAttachment:attachment directions:directions buttonTitle:buttonTitle buttonAction:buttonAction sourceView:sourceView sourceRect:sourceRect barButtonItem:barButtonItem];
}

+ (bool)hasThirdPartyAppsForLocationAttachment:(TGLocationMediaAttachment *)attachment directions:(bool)directions
{
    return ([TGOpenInAppItem appItemsForLocationAttachment:attachment directions:directions].count > 1);
}

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController menuController:(TGMenuSheetController *)menuController title:(NSString *)title webPageAttachment:(TGWebPageMediaAttachment *)webPage locationAttachment:(TGLocationMediaAttachment *)location directions:(bool)directions buttonTitle:(NSString *)buttonTitle buttonAction:(void (^)(TGMenuSheetController *))buttonAction sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect barButtonItem:(UIBarButtonItem *)barButtonItem
{
    TGMenuSheetController *controller = nil;
    if (menuController == nil)
    {
        controller = [[TGMenuSheetController alloc] initWithContext:[TGLegacyComponentsContext shared] dark:false];
        controller.dismissesByOutsideTap = true;
        controller.hasSwipeGesture = true;
        controller.narrowInLandscape = true;
        controller.barButtonItem = barButtonItem;
    }
    else
    {
        controller = menuController;
    }
    
    if (sourceRect == nil)
    {
        controller.permittedArrowDirections = 0;
        sourceRect = ^CGRect
        {
            return CGRectMake(CGRectGetMidX(sourceView.frame), CGRectGetMidY(sourceView.frame), 0, 0);
        };
    }
    controller.sourceRect = sourceRect;
    
    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    
    NSArray *appItems = nil;
    if (webPage != nil)
        appItems = [TGOpenInAppItem appItemsForWebPageAttachment:webPage];
    else if (location != nil)
        appItems = [TGOpenInAppItem appItemsForLocationAttachment:location directions:directions];
    
    __weak TGMenuSheetController *weakController = controller;
    void (^dismiss)(void) = ^
    {
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true manual:true];
    };
    if (iosMajorVersion() > 6)
    {
        TGOpenInCarouselItemView *carouselItem = [[TGOpenInCarouselItemView alloc] initWithAppItems:appItems title:title];
        carouselItem.itemPressed = dismiss;
        [itemViews addObject:carouselItem];
    }
    else
    {
        if (title.length != 0)
            [itemViews addObject:[[TGMenuSheetTitleItemView alloc] initWithTitle:title subtitle:nil]];
        for (TGOpenInAppItem *appItem in appItems)
        {
            [itemViews addObject:[[TGMenuSheetButtonItemView alloc] initWithTitle:appItem.title type:TGMenuSheetButtonTypeDefault action:^
            {
                dismiss();
                [appItem performOpenIn];
            }]];
        }
    }
    
    if (buttonTitle.length > 0)
    {
        TGMenuSheetButtonItemView *actionButton = [[TGMenuSheetButtonItemView alloc] initWithTitle:buttonTitle type:TGMenuSheetButtonTypeDefault action:^
        {
            __strong TGMenuSheetController *strongController = weakController;
            if (buttonAction != nil)
                buttonAction(strongController);
        }];
        [itemViews addObject:actionButton];
    }
    
    if (location != nil && !directions)
    {
        [itemViews addObject:[[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Map.CopyCoordinates") type:TGMenuSheetButtonTypeDefault action:^
        {
            dismiss();
            [TGLocationUtils copyCoordinate:CLLocationCoordinate2DMake(location.latitude, location.longitude)];
        }]];
    }
    
    [itemViews addObject:[[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:dismiss]];
    
    if (menuController == nil)
    {
        [controller setItemViews:itemViews];
        [controller presentInViewController:parentController sourceView:sourceView animated:true];
    }
    else
    {
        [controller setItemViews:itemViews animated:true];
    }
    
    return controller;
}

@end
