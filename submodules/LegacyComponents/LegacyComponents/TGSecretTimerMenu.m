#import "TGSecretTimerMenu.h"

#import "LegacyComponentsInternal.h"

#import "TGMenuSheetController.h"

#import "TGMenuSheetTitleItemView.h"
#import "TGMenuSheetButtonItemView.h"
#import "TGSecretTimerPickerItemView.h"

#import "TGMediaEditingContext.h"
#import "TGMessage.h"
#import "TGStringUtils.h"

@implementation TGSecretTimerMenu

+ (TGMenuSheetController *)presentInParentController:(TGViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark description:(NSString *)description values:(NSArray *)values value:(NSNumber *)value completed:(void (^)(NSNumber *))completed dismissed:(void (^)(void))dismissed sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect
{
    TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:context dark:dark];
    controller.dismissesByOutsideTap = true;
    controller.hasSwipeGesture = true;
    controller.narrowInLandscape = true;
    controller.sourceRect = sourceRect;
    controller.permittedArrowDirections = (UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown);
    controller.willDismiss = ^(__unused bool manual)
    {
        if (dismissed != nil)
            dismissed();
    };
    
    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    if (description.length > 0)
    {
        TGMenuSheetTitleItemView *titleItem = [[TGMenuSheetTitleItemView alloc] initWithTitle:nil subtitle:description];
        [itemViews addObject:titleItem];
    }
    
    TGSecretTimerPickerItemView *timerItem = [[TGSecretTimerPickerItemView alloc] initWithValues:values value:value];
    [itemViews addObject:timerItem];
    
    __weak TGMenuSheetController *weakController = controller;
    __weak TGSecretTimerPickerItemView *weakTimerItem = timerItem;
    TGMenuSheetButtonItemView *doneItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Done") type:TGMenuSheetButtonTypeSend action:^
    {
        __strong TGSecretTimerPickerItemView *strongTimerItem = weakTimerItem;
        if (strongTimerItem != nil)
        {
            NSNumber *value = strongTimerItem.value;
            completed(value);
        }
        
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true];
    }];
    [itemViews addObject:doneItem];
    
    [controller setItemViews:itemViews animated:false];
    [controller presentInViewController:(UIViewController *)parentController sourceView:sourceView animated:true];
    
    return controller;
}

+ (TGMenuSheetController *)presentMediaTimerInParentController:(TGViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark description:(NSString *)description value:(NSNumber *)value completed:(void (^)(NSNumber *))completed dismissed:(void (^)(void))dismissed sourceView:(UIView *)sourceView sourceRect:(CGRect (^)(void))sourceRect
{
    TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:context dark:dark];
    controller.dismissesByOutsideTap = true;
    controller.hasSwipeGesture = true;
    controller.narrowInLandscape = true;
    controller.sourceRect = sourceRect;
    controller.permittedArrowDirections = (UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown);
    controller.willDismiss = ^(__unused bool manual)
    {
        if (dismissed != nil)
            dismissed();
    };
    
    NSMutableArray *itemViews = [[NSMutableArray alloc] init];
    if (description.length > 0)
    {
        TGMenuSheetTitleItemView *titleItem = [[TGMenuSheetTitleItemView alloc] initWithTitle:nil subtitle:description];
        [itemViews addObject:titleItem];
    }
    
    __weak TGMenuSheetController *weakController = controller;
    int32_t currentValue = (int32_t)[value intValue];
    NSArray *options = @[ @(TGMessageViewOnceLifetime), @3, @10, @30, @0 ];
    for (NSNumber *option in options)
    {
        int32_t optionValue = (int32_t)[option intValue];
        NSString *title = nil;
        if (TGMessageLifetimeIsViewOnce(optionValue))
            title = TGLocalized(@"MediaPicker.Timer.ViewOnce");
        else if (optionValue == 0)
            title = TGLocalized(@"MediaPicker.Timer.DoNotDelete");
        else
            title = [TGStringUtils stringForMessageTimerSeconds:(NSUInteger)optionValue];
        
        TGMenuSheetButtonItemView *optionItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:title type:optionValue == currentValue ? TGMenuSheetButtonTypeSend : TGMenuSheetButtonTypeDefault action:^
        {
            completed(optionValue == 0 ? nil : @(optionValue));
            
            __strong TGMenuSheetController *strongController = weakController;
            [strongController dismissAnimated:true];
        }];
        [itemViews addObject:optionItem];
    }
    
    TGMenuSheetButtonItemView *cancelItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:^
    {
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true];
    }];
    [itemViews addObject:cancelItem];
    
    [controller setItemViews:itemViews animated:false];
    [controller presentInViewController:(UIViewController *)parentController sourceView:sourceView animated:true];
    
    return controller;
}

+ (TGMenuSheetController *)presentMediaSpoilerMenuInParentController:(UIViewController *)parentController context:(id<LegacyComponentsContext>)context dark:(bool)dark items:(NSArray *)items editingContext:(TGMediaEditingContext *)editingContext sourceView:(UIView *)sourceView
{
    if (!editingContext.spoilersAllowed || items.count == 0)
        return nil;
    
    bool allCovered = true;
    for (NSObject<TGMediaEditableItem> *item in items)
    {
        if (![editingContext hasSpoilerForItem:item])
        {
            allCovered = false;
            break;
        }
    }
    
    TGMenuSheetController *controller = [[TGMenuSheetController alloc] initWithContext:context dark:dark];
    controller.dismissesByOutsideTap = true;
    controller.hasSwipeGesture = true;
    controller.narrowInLandscape = true;
    controller.permittedArrowDirections = (UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown);
    __weak UIView *weakSourceView = sourceView;
    controller.sourceRect = ^CGRect
    {
        __strong UIView *strongSourceView = weakSourceView;
        return strongSourceView.bounds;
    };
    
    __weak TGMenuSheetController *weakController = controller;
    TGMenuSheetButtonItemView *spoilerItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(allCovered ? @"Attachment.DisableSpoiler" : @"Attachment.EnableSpoiler") type:TGMenuSheetButtonTypeDefault action:^
    {
        for (NSObject<TGMediaEditableItem> *item in items)
            [editingContext setHasSpoiler:!allCovered forItem:item];
        
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true];
    }];
    TGMenuSheetButtonItemView *cancelItem = [[TGMenuSheetButtonItemView alloc] initWithTitle:TGLocalized(@"Common.Cancel") type:TGMenuSheetButtonTypeCancel action:^
    {
        __strong TGMenuSheetController *strongController = weakController;
        [strongController dismissAnimated:true];
    }];
    
    [controller setItemViews:@[ spoilerItem, cancelItem ] animated:false];
    [controller presentInViewController:parentController sourceView:sourceView animated:true];
    
    return controller;
}

@end
