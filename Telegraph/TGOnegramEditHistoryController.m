#import "TGOnegramEditHistoryController.h"
#import "TGCustomActionSheet.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramMessageHistory.h"

@interface TGOnegramEditHistoryController ()
{
    TGMessage *_message;
    int64_t _peerId;
}

@end

@implementation TGOnegramEditHistoryController

- (instancetype)initWithMessage:(TGMessage *)message peerId:(int64_t)peerId
{
    self = [super initWithTitle:TGLocalized(@"OnegramHistory.EditsTitle")];
    if (self != nil)
    {
        _message = message;
        _peerId = peerId;
    }
    return self;
}

- (NSString *)dateString:(NSTimeInterval)date
{
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateStyle = NSDateFormatterMediumStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]];
}

- (TGOnegramActionCollectionItem *)itemWithTitle:(NSString *)title text:(NSString *)text entities:(NSArray *)entities mediaDescription:(NSString *)mediaDescription
{
    NSString *displayText = text ?: @"";
    if (mediaDescription.length != 0)
        displayText = displayText.length == 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.MediaReplaced"), mediaDescription] : [[NSString alloc] initWithFormat:@"%@\n%@", [[NSString alloc] initWithFormat:TGLocalized(@"OnegramHistory.MediaReplaced"), mediaDescription], displayText];
    NSString *copyText = text ?: @"";
    __weak TGOnegramEditHistoryController *weakSelf = self;
    return [self actionWithTitle:title variant:entities.count != 0 ? TGLocalized(@"OnegramHistory.Formatted") : nil description:displayText pressed:^
    {
        if (entities.count == 0)
        {
            [[UIPasteboard generalPasteboard] setString:copyText];
            return;
        }
        __strong TGOnegramEditHistoryController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSArray *actions = @[
            [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramHistory.CopyPlain") action:@"plain"],
            [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramHistory.CopyMarkdown") action:@"markdown"],
            [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
        ];
        [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
        {
            if ([action isEqualToString:@"plain"])
                [[UIPasteboard generalPasteboard] setString:copyText];
            else if ([action isEqualToString:@"markdown"])
                [[UIPasteboard generalPasteboard] setString:[TGOnegramMessageHistory markdownForText:copyText entities:entities]];
        } target:strongSelf] showInView:strongSelf.view];
    }];
}

- (NSArray *)buildSections
{
    NSMutableArray *sections = [[NSMutableArray alloc] init];
    NSString *currentText = _message.caption.length != 0 ? _message.caption : (_message.text ?: @"");
    [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramHistory.Current") items:@[[self itemWithTitle:[self dateString:_message.editDate > 0 ? _message.editDate : _message.date] text:currentText entities:_message.entities mediaDescription:nil]] footer:nil]];

    NSMutableArray *items = [[NSMutableArray alloc] init];
    for (TGOnegramMessageEdit *edit in [[TGOnegramMessageHistory editsForMessageId:_message.mid peerId:_peerId] reverseObjectEnumerator])
        [items addObject:[self itemWithTitle:[self dateString:edit.date] text:edit.text entities:edit.entities mediaDescription:edit.mediaDescription]];
    if (items.count != 0)
        [sections addObject:[self sectionWithHeader:TGLocalized(@"OnegramHistory.Previous") items:items footer:TGLocalized(@"OnegramDetails.CopyInfo")]];
    return sections;
}

@end
