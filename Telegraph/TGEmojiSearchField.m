#import "TGEmojiSearchField.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGEmojiGroupsView.h"
#import "TGPresentation.h"

static const CGFloat TGEmojiSearchFieldHeight = 44.0f;
static const CGFloat TGEmojiSearchFieldBackgroundHeight = 36.0f;
static const CGFloat TGEmojiSearchFieldSideInset = 10.0f;
static const CGFloat TGEmojiSearchFieldIconWidth = 34.0f;

@interface TGEmojiSearchField () <UITextFieldDelegate>
{
    UIView *_backgroundView;
    UIButton *_iconButton;
    UITextField *_textField;
    UIButton *_cancelButton;
    TGEmojiGroupsView *_groupsView;
}

@end

@implementation TGEmojiSearchField

+ (CGFloat)height
{
    return TGEmojiSearchFieldHeight;
}

- (instancetype)initWithKind:(TGEmojiGroupsKind)kind
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _backgroundView = [[UIView alloc] init];
        _backgroundView.layer.cornerRadius = 10.0f;
        _backgroundView.clipsToBounds = true;
        [self addSubview:_backgroundView];

        _iconButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _iconButton.accessibilityLabel = TGLocalized(@"Common.Search");
        [_iconButton addTarget:self action:@selector(activate) forControlEvents:UIControlEventTouchUpInside];
        [_backgroundView addSubview:_iconButton];

        _textField = [[UITextField alloc] init];
        _textField.backgroundColor = [UIColor clearColor];
        _textField.font = TGSystemFontOfSize(16.0f);
        _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        _textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        _textField.autocorrectionType = UITextAutocorrectionTypeNo;
        _textField.returnKeyType = UIReturnKeySearch;
        _textField.delegate = self;
        _textField.hidden = true;
        [_textField addTarget:self action:@selector(textChanged) forControlEvents:UIControlEventEditingChanged];
        [_backgroundView addSubview:_textField];

        _cancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _cancelButton.titleLabel.font = TGSystemFontOfSize(16.0f);
        _cancelButton.hidden = true;
        [_cancelButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
        [_cancelButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_cancelButton];

        _groupsView = [[TGEmojiGroupsView alloc] initWithKind:kind];
        __weak TGEmojiSearchField *weakSelf = self;
        _groupsView.groupSelected = ^(TGEmojiGroup *group)
        {
            __strong TGEmojiSearchField *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_groupSelected != nil)
                strongSelf->_groupSelected(group);
        };
        [_backgroundView addSubview:_groupsView];
    }
    return self;
}

- (void)dealloc
{
    _textField.delegate = nil;
}

- (void)loadIfNeeded
{
    [_groupsView loadIfNeeded];
}

- (void)setPlaceholder:(NSString *)placeholder
{
    _placeholder = placeholder;
    _textField.placeholder = placeholder;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    TGPresentationPallete *pallete = presentation.pallete;
    UIColor *secondaryColor = pallete.chatInputKeyboardHeaderColor ?: UIColorRGB(0x949599);
    _backgroundView.backgroundColor = pallete.chatInputKeyboardSearchBarColor ?: pallete.searchBarBackgroundColor;
    _textField.textColor = pallete.chatInputKeyboardSearchBarTextColor ?: pallete.textColor;
    _groupsView.iconColor = secondaryColor;
    _groupsView.selectionColor = [secondaryColor colorWithAlphaComponent:0.25f];
    [_iconButton setImage:TGTintedImage(presentation.images.chatTitleSearchIcon, secondaryColor) forState:UIControlStateNormal];
    [_cancelButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
}

- (void)setActive:(bool)active
{
    if (_isActive == active)
        return;
    _isActive = active;
    _textField.hidden = !active;
    _cancelButton.hidden = !active;
    _groupsView.hidden = active;
    if (active)
        [_groupsView clearSelection];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    if (_activityChanged != nil)
        _activityChanged(active);
}

- (void)activate
{
    [self setActive:true];
    [_textField becomeFirstResponder];
}

- (void)deactivate
{
    [_textField resignFirstResponder];
    _textField.text = @"";
    [_groupsView clearSelection];
    [self setActive:false];
}

- (void)cancelPressed
{
    [self deactivate];
    if (_queryChanged != nil)
        _queryChanged(@"");
}

- (void)textChanged
{
    if (_queryChanged != nil)
        _queryChanged(_textField.text ?: @"");
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return false;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGSize cancelSize = [_cancelButton sizeThatFits:CGSizeMake(CGFLOAT_MAX, size.height)];
    CGFloat cancelWidth = _isActive ? CGCeil(cancelSize.width) + 20.0f : 0.0f;
    CGFloat backgroundWidth = MAX(0.0f, size.width - TGEmojiSearchFieldSideInset - (_isActive ? cancelWidth : TGEmojiSearchFieldSideInset));
    _backgroundView.frame = CGRectMake(TGEmojiSearchFieldSideInset, CGFloor((size.height - TGEmojiSearchFieldBackgroundHeight) / 2.0f), backgroundWidth, TGEmojiSearchFieldBackgroundHeight);
    _iconButton.frame = CGRectMake(0.0f, 0.0f, TGEmojiSearchFieldIconWidth, TGEmojiSearchFieldBackgroundHeight);
    CGRect contentFrame = CGRectMake(TGEmojiSearchFieldIconWidth, 0.0f, MAX(0.0f, backgroundWidth - TGEmojiSearchFieldIconWidth), TGEmojiSearchFieldBackgroundHeight);
    _textField.frame = contentFrame;
    _groupsView.frame = contentFrame;
    _cancelButton.frame = CGRectMake(size.width - cancelWidth, 0.0f, cancelWidth, size.height);
}

@end
