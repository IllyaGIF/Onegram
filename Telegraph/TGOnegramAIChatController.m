#import "TGOnegramAIChatController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGOnegramAI.h"
#import "TGOnegramSettings.h"
#import "TGPresentation.h"
#import "TGCustomActionSheet.h"
#import "TGCustomAlertView.h"

static const CGFloat TGOnegramAIChatInputHeight = 50.0f;
static const CGFloat TGOnegramAIChatBubbleInset = 12.0f;
static const NSUInteger TGOnegramAIChatContextLimit = 40;

@interface TGOnegramAIChatController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
{
    UITableView *_tableView;
    UIView *_inputBar;
    UITextField *_textField;
    UIButton *_sendButton;
    UIActivityIndicatorView *_activityIndicator;
    NSMutableArray *_messages;
    NSDictionary *_role;
    SMetaDisposable *_disposable;
    CGFloat _keyboardHeight;
    bool _waiting;
}

@end

@implementation TGOnegramAIChatController

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _messages = [[NSMutableArray alloc] init];
        _disposable = [[SMetaDisposable alloc] init];
        NSArray *roles = [TGOnegramAI roles];
        _role = roles.count != 0 ? roles[0] : nil;
        self.title = _role[@"title"] ?: TGLocalized(@"OnegramAI.Chat");
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"OnegramAI.Role") style:UIBarButtonItemStylePlain target:self action:@selector(rolePressed)]];
    }
    return self;
}

- (void)dealloc
{
    [_disposable dispose];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (TGPresentationPallete *)pallete
{
    return (self.presentation ?: [TGPresentation current]).pallete;
}

- (UIFont *)messageFont
{
    return TGSystemFontOfSize(16.0f);
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = [self pallete];
    self.view.backgroundColor = pallete.backgroundColor;

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.backgroundColor = pallete.backgroundColor;
    [self.view addSubview:_tableView];

    _inputBar = [[UIView alloc] init];
    _inputBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _inputBar.backgroundColor = pallete.barBackgroundColor;
    [self.view addSubview:_inputBar];

    _textField = [[UITextField alloc] init];
    _textField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _textField.borderStyle = UITextBorderStyleRoundedRect;
    _textField.font = [self messageFont];
    _textField.placeholder = TGLocalized(@"OnegramAI.Placeholder");
    _textField.returnKeyType = UIReturnKeySend;
    _textField.delegate = self;
    [_inputBar addSubview:_textField];

    _sendButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _sendButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_sendButton setTitle:TGLocalized(@"OnegramAI.Send") forState:UIControlStateNormal];
    [_sendButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
    [_sendButton setTitleColor:pallete.secondaryTextColor forState:UIControlStateDisabled];
    _sendButton.titleLabel.font = TGBoldSystemFontOfSize(16.0f);
    [_sendButton addTarget:self action:@selector(sendPressed) forControlEvents:UIControlEventTouchUpInside];
    [_inputBar addSubview:_sendButton];

    _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:pallete.isDark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
    _activityIndicator.hidesWhenStopped = true;
    _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_inputBar addSubview:_activityIndicator];

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillShowNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
    [self layoutViews];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutViews];
}

- (void)layoutViews
{
    CGRect bounds = self.view.bounds;
    CGFloat bottom = MAX(_keyboardHeight, self.controllerInset.bottom);
    CGFloat inputY = bounds.size.height - bottom - TGOnegramAIChatInputHeight;
    _inputBar.frame = CGRectMake(0.0f, inputY, bounds.size.width, TGOnegramAIChatInputHeight);
    _sendButton.frame = CGRectMake(bounds.size.width - 86.0f, 0.0f, 80.0f, TGOnegramAIChatInputHeight);
    _activityIndicator.center = _sendButton.center;
    _textField.frame = CGRectMake(8.0f, 9.0f, bounds.size.width - 100.0f, 32.0f);
    _tableView.frame = CGRectMake(0.0f, 0.0f, bounds.size.width, inputY);
    _tableView.contentInset = UIEdgeInsetsMake(self.controllerInset.top + 8.0f, 0.0f, 8.0f, 0.0f);
    _tableView.scrollIndicatorInsets = UIEdgeInsetsMake(self.controllerInset.top, 0.0f, 0.0f, 0.0f);
    _sendButton.hidden = _waiting;
    _sendButton.enabled = !_waiting;
}

- (void)keyboardWillChange:(NSNotification *)notification
{
    NSValue *endFrame = notification.userInfo[@"UIKeyboardFrameEndUserInfoKey"];
    if (endFrame != nil)
    {
        CGRect converted = [self.view convertRect:[endFrame CGRectValue] fromView:nil];
        _keyboardHeight = MAX(0.0f, self.view.bounds.size.height - converted.origin.y);
    }
    else
    {
        CGRect bounds = [notification.userInfo[@"UIKeyboardBoundsUserInfoKey"] CGRectValue];
        _keyboardHeight = bounds.size.height;
    }
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration animations:^
    {
        [self layoutViews];
    }];
    [self scrollToBottom];
}

- (void)keyboardWillHide:(NSNotification *)notification
{
    _keyboardHeight = 0.0f;
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration animations:^
    {
        [self layoutViews];
    }];
}

- (void)scrollToBottom
{
    if (_messages.count == 0)
        return;
    [_tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)_messages.count - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:true];
}

- (void)rolePressed
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    NSArray *roles = [TGOnegramAI roles];
    for (NSUInteger index = 0; index < roles.count; index++)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:roles[index][@"title"] action:[[NSString alloc] initWithFormat:@"%lu", (unsigned long)index]]];
    if (_messages.count != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramAI.Clear") action:@"clear" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak TGOnegramAIChatController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:TGLocalized(@"OnegramAI.RoleInfo") actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        __strong TGOnegramAIChatController *strongSelf = weakSelf;
        if (strongSelf == nil || [action isEqualToString:@"cancel"])
            return;
        if ([action isEqualToString:@"clear"])
        {
            [strongSelf->_disposable setDisposable:nil];
            strongSelf->_waiting = false;
            [strongSelf->_activityIndicator stopAnimating];
            [strongSelf->_messages removeAllObjects];
            [strongSelf->_tableView reloadData];
            [strongSelf layoutViews];
            return;
        }
        NSInteger index = [action integerValue];
        NSArray *currentRoles = [TGOnegramAI roles];
        if (index >= 0 && index < (NSInteger)currentRoles.count)
        {
            strongSelf->_role = currentRoles[(NSUInteger)index];
            strongSelf.title = strongSelf->_role[@"title"];
        }
    } target:self] showInView:self.view];
}

- (BOOL)textFieldShouldReturn:(UITextField *)__unused textField
{
    [self sendPressed];
    return false;
}

- (void)sendPressed
{
    NSString *text = [_textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0 || _waiting)
        return;
    _textField.text = @"";
    [_messages addObject:@{@"role": @"user", @"content": text}];
    [self requestReply];
}

- (void)requestReply
{
    _waiting = true;
    [_activityIndicator startAnimating];
    [self layoutViews];
    [_tableView reloadData];
    [self scrollToBottom];
    NSArray *context = _messages.count > TGOnegramAIChatContextLimit ? [_messages subarrayWithRange:NSMakeRange(_messages.count - TGOnegramAIChatContextLimit, TGOnegramAIChatContextLimit)] : [[NSArray alloc] initWithArray:_messages];
    __weak TGOnegramAIChatController *weakSelf = self;
    [_disposable setDisposable:[[TGOnegramAI completionWithSystemPrompt:_role[@"prompt"] messages:context] startWithNext:^(NSString *reply)
    {
        __strong TGOnegramAIChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf->_messages addObject:@{@"role": @"assistant", @"content": reply}];
        [strongSelf finishRequest];
    } error:^(NSError *error)
    {
        __strong TGOnegramAIChatController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf finishRequest];
        NSString *message = [error isKindOfClass:[NSError class]] ? error.localizedDescription : nil;
        [TGCustomAlertView presentAlertWithTitle:nil message:message.length != 0 ? message : TGLocalized(@"Translator.Error.Generic") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } completed:nil]];
}

- (void)finishRequest
{
    _waiting = false;
    [_activityIndicator stopAnimating];
    [self layoutViews];
    [_tableView reloadData];
    [self scrollToBottom];
}

- (CGSize)textSizeForMessage:(NSDictionary *)message width:(CGFloat)width
{
    NSString *text = message[@"content"];
    CGSize size = [text sizeWithFont:[self messageFont] constrainedToSize:CGSizeMake(width, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return CGSizeMake(ceil(size.width), ceil(size.height));
}

- (CGFloat)maximumTextWidth
{
    return floor(_tableView.bounds.size.width * 0.78f) - TGOnegramAIChatBubbleInset * 2.0f;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_messages.count;
}

- (CGFloat)tableView:(UITableView *)__unused tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    CGSize size = [self textSizeForMessage:_messages[(NSUInteger)indexPath.row] width:[self maximumTextWidth]];
    return size.height + TGOnegramAIChatBubbleInset * 2.0f + 8.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *identifier = @"OnegramAIMessage";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    UIView *bubble = nil;
    UILabel *label = nil;
    TGPresentationPallete *pallete = [self pallete];
    if (cell == nil)
    {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.backgroundColor = [UIColor clearColor];
        bubble = [[UIView alloc] init];
        bubble.tag = 1;
        bubble.layer.cornerRadius = 14.0f;
        [cell.contentView addSubview:bubble];
        label = [[UILabel alloc] init];
        label.tag = 2;
        label.numberOfLines = 0;
        label.backgroundColor = [UIColor clearColor];
        label.font = [self messageFont];
        [bubble addSubview:label];
    }
    else
    {
        bubble = [cell.contentView viewWithTag:1];
        label = (UILabel *)[bubble viewWithTag:2];
    }
    NSDictionary *message = _messages[(NSUInteger)indexPath.row];
    bool outgoing = [message[@"role"] isEqualToString:@"user"];
    CGSize size = [self textSizeForMessage:message width:[self maximumTextWidth]];
    CGFloat bubbleWidth = size.width + TGOnegramAIChatBubbleInset * 2.0f;
    CGFloat x = outgoing ? tableView.bounds.size.width - bubbleWidth - 10.0f : 10.0f;
    bubble.frame = CGRectMake(x, 4.0f, bubbleWidth, size.height + TGOnegramAIChatBubbleInset * 2.0f);
    bubble.backgroundColor = outgoing ? pallete.accentColor : pallete.barBackgroundColor;
    label.textColor = outgoing ? pallete.accentContrastColor : pallete.textColor;
    label.frame = CGRectMake(TGOnegramAIChatBubbleInset, TGOnegramAIChatBubbleInset, size.width, size.height);
    label.text = message[@"content"];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:false];
    NSString *text = _messages[(NSUInteger)indexPath.row][@"content"];
    NSArray *actions = @[
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Conversation.ContextMenuCopy") action:@"copy"],
        [[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]
    ];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action)
    {
        if ([action isEqualToString:@"copy"])
            [[UIPasteboard generalPasteboard] setString:text];
    } target:self] showInView:self.view];
}

@end

@implementation TGOnegramAIRolesController

- (instancetype)init
{
    return [super initWithTitle:TGLocalized(@"OnegramAI.Roles")];
}

- (bool)rebuildsForSettingKey:(NSString *)key
{
    return [key isEqualToString:TGOnegramSettingAIRoles];
}

- (void)updateRoleAtIndex:(NSInteger)index role:(NSDictionary *)role
{
    NSMutableArray *roles = [[NSMutableArray alloc] initWithArray:[TGOnegramAI roles]];
    if (index >= 0 && index < (NSInteger)roles.count)
    {
        if (role == nil)
            [roles removeObjectAtIndex:(NSUInteger)index];
        else
            roles[(NSUInteger)index] = role;
    }
    else if (role != nil)
        [roles addObject:role];
    [TGOnegramAI setRoles:roles];
}

- (void)editRoleAtIndex:(NSInteger)index
{
    NSArray *roles = [TGOnegramAI roles];
    NSDictionary *role = index >= 0 && index < (NSInteger)roles.count ? roles[(NSUInteger)index] : nil;
    __weak TGOnegramAIRolesController *weakSelf = self;
    [self pushTextInputWithTitle:TGLocalized(@"OnegramAI.RoleName") text:role[@"title"] ?: @"" placeholder:TGLocalized(@"OnegramAI.RoleName") secure:false footer:nil completion:^(NSString *title)
    {
        NSString *trimmedTitle = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        __strong TGOnegramAIRolesController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        if (trimmedTitle.length == 0)
        {
            if (role != nil)
                [strongSelf updateRoleAtIndex:index role:nil];
            return;
        }
        dispatch_async(dispatch_get_main_queue(), ^
        {
            [strongSelf pushTextInputWithTitle:TGLocalized(@"OnegramAI.RolePrompt") text:role[@"prompt"] ?: @"" placeholder:TGLocalized(@"OnegramAI.RolePromptPlaceholder") secure:false footer:TGLocalized(@"OnegramAI.RolePromptInfo") completion:^(NSString *prompt)
            {
                NSString *trimmedPrompt = [prompt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                [weakSelf updateRoleAtIndex:index role:@{@"title": trimmedTitle, @"prompt": trimmedPrompt}];
            }];
        });
    }];
}

- (NSArray *)buildSections
{
    __weak TGOnegramAIRolesController *weakSelf = self;
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSArray *roles = [TGOnegramAI roles];
    for (NSUInteger index = 0; index < roles.count; index++)
    {
        [items addObject:[self actionWithTitle:roles[index][@"title"] variant:nil description:roles[index][@"prompt"] pressed:^
        {
            [weakSelf editRoleAtIndex:(NSInteger)index];
        }]];
    }
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramAI.AddRole") variant:nil pressed:^
    {
        [weakSelf editRoleAtIndex:-1];
    }]];
    [items addObject:[self actionWithTitle:TGLocalized(@"OnegramAI.ResetRoles") variant:nil pressed:^
    {
        [TGOnegramAI setRoles:@[]];
    }]];
    return @[[self sectionWithHeader:nil items:items footer:TGLocalized(@"OnegramAI.RolesInfo")]];
}

@end
