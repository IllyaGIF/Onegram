#import "TGTextFormatMenu.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPGrowingTextView.h"
#import "../submodules/LegacyComponents/LegacyComponents/HPTextViewInternal.h"

#import "TGCustomActionSheet.h"
#import "TGModernConversationInputTextPanel.h"
#import "TGOnegramTextPrompt.h"

static NSString *const TGTextFormatLink = @"url:";
static NSString *const TGTextFormatCancel = @"cancel";

@implementation TGTextFormatMenu

+ (UIView *)controllerViewForView:(UIView *)view
{
    UIResponder *responder = view;
    while (responder != nil && ![responder isKindOfClass:[UIViewController class]])
        responder = [responder nextResponder];
    return ((UIViewController *)responder).view;
}

+ (void)presentForInputField:(HPGrowingTextView *)inputField
{
    NSRange range = ((UITextView *)inputField.internalTextView).selectedRange;
    UIView *hostView = [self controllerViewForView:inputField];
    if (range.length == 0 || hostView == nil || iosMajorVersion() < 6)
        return;
    
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Spoiler") action:@"spoiler"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Monospace") action:@"code"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Link") action:TGTextFormatLink],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Strikethrough") action:@"strike"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Underline") action:@"underline"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramFormat.Clear") action:@"clear" type:TGActionSheetActionTypeDestructive],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:TGTextFormatCancel type:TGActionSheetActionTypeCancel]
    ];
    __weak HPGrowingTextView *weakField = inputField;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:TGTextFormatCancel])
            return;
        if ([action isEqualToString:TGTextFormatLink])
            [self requestLinkForInputField:weakField range:range];
        else
            [self applyFormat:action toInputField:weakField range:range];
    } target:self] showInView:hostView];
}

+ (void)requestLinkForInputField:(HPGrowingTextView *)inputField range:(NSRange)range
{
    __weak HPGrowingTextView *weakField = inputField;
    [TGOnegramTextPrompt presentWithTitle:TGLocalized(@"OnegramFormat.LinkPrompt") placeholder:@"https://" text:nil completion:^(NSString *value)
    {
        NSString *link = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (link.length == 0)
            return;
        if ([link rangeOfString:@"://"].location == NSNotFound && ![link hasPrefix:@"mailto:"] && ![link hasPrefix:@"tg:"])
            link = [@"https://" stringByAppendingString:link];
        [self applyFormat:[TGTextFormatLink stringByAppendingString:link] toInputField:weakField range:range];
    }];
}

+ (void)applyFormat:(NSString *)format toInputField:(HPGrowingTextView *)inputField range:(NSRange)range
{
    NSAttributedString *current = inputField.attributedText;
    if (current == nil || NSMaxRange(range) > current.length)
        return;
    [inputField setAttributedText:[TGMessageEditingContext attributedString:current byApplyingFormat:format range:range font:inputField.font] keepFormatting:true animated:false];
    [inputField selectRange:NSMakeRange(NSMaxRange(range), 0) force:true];
}

@end
