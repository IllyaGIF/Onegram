#import "TGScheduledMessageEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"

static const NSUInteger TGScheduledMessageEditMaximumLength = 4096;

@interface TGScheduledMessageEditController () <UITextViewDelegate>
{
    NSString *_text;
    bool _allowsEmptyText;
    UITextView *_textView;
    CGFloat _keyboardHeight;
}

@end

@implementation TGScheduledMessageEditController

- (instancetype)initWithText:(NSString *)text allowsEmptyText:(bool)allowsEmptyText
{
    self = [super init];
    if (self != nil)
    {
        _text = [text copy] ?: @"";
        _allowsEmptyText = allowsEmptyText;
        self.title = TGLocalized(@"Conversation.MessageDialogEdit");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillShowNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _textView.delegate = nil;
}

- (void)loadView
{
    [super loadView];
    
    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;
    
    _textView = [[UITextView alloc] init];
    _textView.delegate = self;
    _textView.font = TGSystemFontOfSize(17.0f);
    _textView.textColor = pallete.textColor;
    _textView.backgroundColor = pallete.backgroundColor;
    _textView.alwaysBounceVertical = true;
    _textView.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _textView.text = _text;
    [self.view addSubview:_textView];
    
    [self updateDoneButton];
    [self layoutContent];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_textView becomeFirstResponder];
}

- (void)layoutContent
{
    CGFloat top = self.controllerInset.top;
    CGSize size = self.view.bounds.size;
    CGFloat bottom = size.height - MAX(self.controllerInset.bottom, _keyboardHeight);
    _textView.frame = CGRectMake(8.0f, top, MAX(0.0f, size.width - 16.0f), MAX(0.0f, bottom - top));
}

- (void)viewWillLayoutSubviews
{
    [super viewWillLayoutSubviews];
    [self layoutContent];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)keyboardWillChange:(NSNotification *)notification
{
    NSValue *frameValue = notification.userInfo[@"UIKeyboardFrameEndUserInfoKey"];
    if (frameValue != nil)
    {
        CGRect keyboardFrame = [self.view convertRect:[frameValue CGRectValue] fromView:nil];
        _keyboardHeight = MAX(0.0f, self.view.bounds.size.height - keyboardFrame.origin.y);
    }
    else
    {
        NSValue *boundsValue = notification.userInfo[@"UIKeyboardBoundsUserInfoKey"];
        _keyboardHeight = boundsValue != nil ? [boundsValue CGRectValue].size.height : 0.0f;
    }
    if ([self isViewLoaded])
        [self layoutContent];
}

- (void)keyboardWillHide:(NSNotification *)__unused notification
{
    _keyboardHeight = 0.0f;
    if ([self isViewLoaded])
        [self layoutContent];
}

- (NSString *)trimmedText
{
    return [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)updateDoneButton
{
    NSString *text = [self trimmedText];
    self.navigationItem.rightBarButtonItem.enabled = text.length <= TGScheduledMessageEditMaximumLength && (text.length != 0 || _allowsEmptyText) && ![text isEqualToString:_text];
}

- (void)textViewDidChange:(UITextView *)__unused textView
{
    [self updateDoneButton];
}

- (void)dismiss
{
    [_textView resignFirstResponder];
    if (iosMajorVersion() <= 4)
        [self.navigationController dismissModalViewControllerAnimated:true];
    else
        [self.navigationController dismissViewControllerAnimated:true completion:nil];
}

- (void)cancelPressed
{
    self.completion = nil;
    [self dismiss];
}

- (void)donePressed
{
    NSString *text = [self trimmedText];
    void (^completion)(NSString *) = self.completion;
    self.completion = nil;
    [self dismiss];
    if (completion != nil)
        completion(text);
}

@end
