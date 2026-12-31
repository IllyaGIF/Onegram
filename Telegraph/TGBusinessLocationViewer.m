#import "TGBusinessLocationViewer.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGLocationViewController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMenuSheetController.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGBusinessInfo.h"
#import "TGLegacyComponentsContext.h"
#import "TGPresentation.h"
#import "TGOpenInMenu.h"
#import "TGShareMenu.h"
#import "TGSendMessageSignals.h"

@implementation TGBusinessLocationViewer

+ (void)presentLocation:(TGBusinessLocation *)location user:(TGUser *)user fromController:(TGViewController *)parentController presentation:(TGPresentation *)presentation
{
    if (!location.hasCoordinate || parentController == nil)
        return;

    TGLocationMediaAttachment *locationAttachment = [[TGLocationMediaAttachment alloc] init];
    locationAttachment.latitude = location.latitude;
    locationAttachment.longitude = location.longitude;
    if (location.address.length != 0)
        locationAttachment.venue = [[TGVenueAttachment alloc] initWithTitle:user.displayName address:location.address provider:nil venueId:nil type:nil];
    [self presentLocationAttachment:locationAttachment peer:user fromController:parentController presentation:presentation];
}

+ (void)presentLocationAttachment:(TGLocationMediaAttachment *)locationAttachment peer:(id)peer fromController:(TGViewController *)parentController presentation:(TGPresentation *)presentation
{
    if (locationAttachment == nil || parentController == nil)
        return;

    TGLocationViewController *controller = [[TGLocationViewController alloc] initWithContext:[TGLegacyComponentsContext shared] locationAttachment:locationAttachment peer:peer];
    controller.pallete = presentation.locationPallete;
    controller.allowLiveLocationSharing = false;
    [controller setLiveLocationsSignal:[SSignal single:@[]]];

    __weak TGLocationViewController *weakController = controller;
    controller.presentShareMenu = ^bool(TGMenuSheetController *menuController, CLLocationCoordinate2D coordinate)
    {
        __strong TGLocationViewController *strongController = weakController;
        if (strongController == nil)
            return false;

        NSString *coordinatePair = [[NSString alloc] initWithFormat:@"%lf,%lf", coordinate.latitude, coordinate.longitude];
        NSURL *url = [NSURL URLWithString:[[NSString alloc] initWithFormat:@"https://maps.apple.com/maps?ll=%@&q=%@&t=m", coordinatePair, coordinatePair]];

        [TGShareMenu presentInParentController:nil menuController:menuController buttonTitle:TGLocalized(@"ShareMenu.CopyShareLink") buttonAction:^
        {
            [[UIPasteboard generalPasteboard] setString:url.absoluteString];
        } shareAction:^(NSArray *peerIds, NSString *caption)
        {
            __strong TGLocationViewController *strongController = weakController;
            if (strongController != nil && strongController.shareAction != nil)
                strongController.shareAction(peerIds, caption);
        } externalShareItemSignal:[SSignal single:url] sourceView:strongController.view sourceRect:nil barButtonItem:strongController.navigationItem.rightBarButtonItem];
        return true;
    };
    controller.presentOpenInMenu = ^bool(TGLocationViewController *locationController, TGLocationMediaAttachment *attachment, bool directions, void (^share)(TGMenuSheetController *))
    {
        if (![TGOpenInMenu hasThirdPartyAppsForLocationAttachment:attachment directions:directions])
            return false;

        CGRect (^sourceRect)(void) = ^CGRect
        {
            if (directions)
                return [locationController.directionsButton convertRect:locationController.directionsButton.bounds toView:locationController.view];
            return CGRectZero;
        };
        [TGOpenInMenu presentInParentController:locationController menuController:nil title:directions ? TGLocalized(@"Map.GetDirections") : TGLocalized(@"Map.OpenIn") locationAttachment:attachment directions:directions buttonTitle:directions ? nil : TGLocalized(@"Conversation.ContextMenuShare") buttonAction:^(TGMenuSheetController *menuController)
        {
            if (share != nil && menuController != nil)
                share(menuController);
        } sourceView:locationController.view sourceRect:sourceRect barButtonItem:directions ? nil : locationController.navigationItem.rightBarButtonItem];
        return true;
    };
    controller.shareAction = ^(NSArray *peerIds, NSString *caption)
    {
        [[TGShareSignals shareLocation:locationAttachment toPeerIds:peerIds caption:caption] startWithNext:nil];
        [[[TGProgressWindow alloc] init] dismissWithSuccess];
    };

    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPhone)
        [parentController.navigationController pushViewController:controller animated:true];
    else
    {
        TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[controller]];
        navigationController.presentationStyle = TGNavigationControllerPresentationStyleInFormSheet;
        navigationController.modalPresentationStyle = UIModalPresentationFormSheet;
        [parentController presentViewController:navigationController animated:true completion:nil];
    }
}

@end
