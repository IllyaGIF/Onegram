#import "TGFormattedDateMenu.h"

#if !defined(ONEGRAM_ARMV6)
#import <EventKit/EventKit.h>
#import <EventKitUI/EventKitUI.h>
#endif
#import <objc/runtime.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"

#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"
#import "TGFormattedDate.h"
#import "TGScheduleMessagePickerView.h"
#import "TGScheduledMessages.h"

#if !defined(ONEGRAM_ARMV6)

static const char TGFormattedDateCalendarEditorKey = 0;

@interface TGFormattedDateCalendarEditor : NSObject

@property (nonatomic, strong) EKEventStore *eventStore;

@end

@implementation TGFormattedDateCalendarEditor

+ (bool)loadFrameworks
{
    if (iosMajorVersion() < 4)
        return false;
    [[NSBundle bundleWithPath:@"/System/Library/Frameworks/EventKit.framework"] load];
    [[NSBundle bundleWithPath:@"/System/Library/Frameworks/EventKitUI.framework"] load];
    return NSClassFromString(@"EKEventStore") != nil && NSClassFromString(@"EKEventEditViewController") != nil;
}

- (void)presentForDate:(int32_t)date inController:(UIViewController *)controller
{
    self.eventStore = [[NSClassFromString(@"EKEventStore") alloc] init];
    if (iosMajorVersion() < 6 || iosMajorVersion() >= 17)
    {
        [self presentEditorForDate:date inController:controller];
        return;
    }
    __weak UIViewController *weakController = controller;
    [self.eventStore requestAccessToEntityType:EKEntityTypeEvent completion:^(BOOL granted, __unused NSError *error)
    {
        TGDispatchOnMainThread(^
        {
            __strong UIViewController *strongController = weakController;
            if (granted && strongController != nil)
                [self presentEditorForDate:date inController:strongController];
        });
    }];
}

- (void)presentEditorForDate:(int32_t)date inController:(UIViewController *)controller
{
    EKEvent *event = [NSClassFromString(@"EKEvent") eventWithEventStore:self.eventStore];
    event.startDate = [NSDate dateWithTimeIntervalSince1970:date];
    event.endDate = [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)date + 60.0 * 60.0];
    EKEventEditViewController *editController = [[NSClassFromString(@"EKEventEditViewController") alloc] init];
    editController.eventStore = self.eventStore;
    editController.event = event;
    editController.editViewDelegate = (id<EKEventEditViewDelegate>)self;
    if (TGIsPad())
        editController.modalPresentationStyle = UIModalPresentationFormSheet;
    objc_setAssociatedObject(editController, &TGFormattedDateCalendarEditorKey, self, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [controller presentModalViewController:editController animated:true];
}

- (void)eventEditViewController:(EKEventEditViewController *)controller didCompleteWithAction:(EKEventEditViewAction)__unused action
{
    [controller dismissModalViewControllerAnimated:true];
}

@end

#endif

@implementation TGFormattedDateMenu

+ (void)presentForDate:(int32_t)date messageId:(int32_t)messageId peerId:(int64_t)peerId inController:(UIViewController *)controller
{
    if (controller == nil)
        return;
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Chat.Context.Date.Copy") action:@"copy"]];
#if !defined(ONEGRAM_ARMV6)
    if ([TGFormattedDateCalendarEditor loadFrameworks])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Chat.Context.Date.AddToCalendar") action:@"calendar"]];
#endif
    if (messageId > 0 && messageId < TGMessageLocalMidBaseline && [TGScheduledMessages supportsPeerId:peerId])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Chat.Context.Date.SetReminder") action:@"reminder"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    
    __weak UIViewController *weakController = controller;
    [[[TGCustomActionSheet alloc] initWithTitle:[TGFormattedDate fullStringForDate:date] actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong UIViewController *strongController = weakController;
        if (strongController == nil)
            return;
        if ([action isEqualToString:@"copy"])
        {
            [[UIPasteboard generalPasteboard] setString:[TGFormattedDate fullStringForDate:date]];
            [[[TGProgressWindow alloc] init] dismissWithSuccess];
        }
#if !defined(ONEGRAM_ARMV6)
        else if ([action isEqualToString:@"calendar"])
            [[[TGFormattedDateCalendarEditor alloc] init] presentForDate:date inController:strongController];
#endif
        else if ([action isEqualToString:@"reminder"])
            [self requestReminderForDate:date messageId:messageId peerId:peerId inView:strongController.view];
    } target:controller] showInView:controller.view];
}

+ (void)requestReminderForDate:(int32_t)date messageId:(int32_t)messageId peerId:(int64_t)peerId inView:(UIView *)view
{
    [TGScheduleMessagePickerView presentInView:view reminder:true allowsWhenOnline:false currentDate:date completion:^(int32_t reminderDate)
    {
        [TGScheduledMessages presentReminderRequestForMessageIds:@[@(messageId)] fromPeerId:peerId date:reminderDate];
    }];
}

@end
