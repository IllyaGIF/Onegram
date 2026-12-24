#import "TGScheduledStoriesController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGCustomActionSheet.h"
#import "TGPickerSheet.h"
#import "TGStoryScheduler.h"

static const CGFloat TGScheduledStoryIconSide = 29.0f;

@interface TGScheduledStoriesController ()
{
    TGPickerSheet *_pickerSheet;
}

@end

@implementation TGScheduledStoriesController

- (instancetype)init
{
    self = [super initWithTitle:TGLocalized(@"OnegramStories.Scheduled")];
    if (self != nil)
    {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(rebuild) name:TGStorySchedulerDidChangeNotification object:nil];
        [self rebuild];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self name:TGStorySchedulerDidChangeNotification object:nil];
}

- (NSArray *)buildSections
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSDateFormatter *dateFormatter = [[NSDateFormatter alloc] init];
    dateFormatter.dateStyle = NSDateFormatterMediumStyle;
    dateFormatter.timeStyle = NSDateFormatterShortStyle;
    __weak TGScheduledStoriesController *weakSelf = self;
    for (TGScheduledStory *story in [[TGStoryScheduler instance] stories])
    {
        NSString *status = TGLocalized(story.video ? @"OnegramStories.ScheduledVideo" : @"OnegramStories.ScheduledPhoto");
        if ([[TGStoryScheduler instance] isPublishingStory:story])
            status = TGLocalized(@"OnegramStories.ScheduledPublishing");
        else if (story.failed)
            status = TGLocalized(@"OnegramStories.ScheduledNotPublished");
        NSString *title = [dateFormatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:story.date]];
        TGOnegramActionCollectionItem *item = [self actionWithTitle:title variant:status pressed:^
        {
            [weakSelf presentActionsForStory:story];
        }];
        UIImage *preview = [[TGStoryScheduler instance] previewImageForStory:story];
        if (preview != nil)
            item.icon = [self iconWithPreview:preview];
        [items addObject:item];
    }
    return @[[self sectionWithHeader:nil items:items footer:TGLocalized(items.count != 0 ? @"OnegramStories.ScheduledInfo" : @"OnegramStories.ScheduledEmpty")]];
}

- (UIImage *)iconWithPreview:(UIImage *)preview
{
    CGRect bounds = CGRectMake(0.0f, 0.0f, TGScheduledStoryIconSide, TGScheduledStoryIconSide);
    CGSize size = TGScaleToFill(preview.size, bounds.size);
    UIGraphicsBeginImageContextWithOptions(bounds.size, false, 0.0f);
    [[UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:6.0f] addClip];
    [preview drawInRect:CGRectMake((bounds.size.width - size.width) / 2.0f, (bounds.size.height - size.height) / 2.0f, size.width, size.height)];
    UIImage *icon = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return icon;
}

- (void)presentActionsForStory:(TGScheduledStory *)story
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (![[TGStoryScheduler instance] isPublishingStory:story])
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramStories.PublishNow") action:@"publish"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramStories.ChangeTime") action:@"reschedule"]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Delete") action:@"delete" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:story.caption.length != 0 ? story.caption : nil actions:actions actionBlock:^(TGScheduledStoriesController *controller, NSString *action)
    {
        if ([action isEqualToString:@"publish"])
            [[TGStoryScheduler instance] publishStory:story];
        else if ([action isEqualToString:@"reschedule"])
            [controller rescheduleStory:story];
        else if ([action isEqualToString:@"delete"])
            [[TGStoryScheduler instance] removeStory:story];
    } target:self] showInView:self.view];
}

- (void)rescheduleStory:(TGScheduledStory *)story
{
    _pickerSheet = [[TGPickerSheet alloc] initWithDateSelection:^(NSTimeInterval date)
    {
        if (date > [[NSDate date] timeIntervalSince1970])
            [[TGStoryScheduler instance] rescheduleStory:story date:date];
    } banTimeout:true];
    _pickerSheet.emptyValue = @"";
    [_pickerSheet show];
}

@end
