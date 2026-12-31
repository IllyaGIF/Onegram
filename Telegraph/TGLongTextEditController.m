#import "TGLongTextEditController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGCollectionMultilineInputItem.h"

static const CGFloat TGLongTextEditMinimumHeight = 120.0f;

@interface TGLongTextEditController ()
{
    NSString *_placeholder;
    NSString *_initialText;
    NSUInteger _maximumLength;
    TGCollectionMultilineInputItem *_inputItem;
    UIBarButtonItem *_doneItem;
}

@end

@implementation TGLongTextEditController

- (instancetype)initWithTitle:(NSString *)title placeholder:(NSString *)placeholder text:(NSString *)text maximumLength:(NSUInteger)maximumLength
{
    self = [super init];
    if (self != nil)
    {
        self.title = title;
        _placeholder = placeholder;
        _initialText = text ?: @"";
        _maximumLength = maximumLength;
        _doneItem = [[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        [self setRightBarButtonItem:_doneItem];
    }
    return self;
}

- (NSArray *)contentSections
{
    if (_inputItem == nil)
    {
        _inputItem = [[TGCollectionMultilineInputItem alloc] init];
        _inputItem.placeholder = _placeholder;
        _inputItem.maxLength = _maximumLength;
        _inputItem.minHeight = TGLongTextEditMinimumHeight;
        _inputItem.text = _initialText;
        __weak TGLongTextEditController *weakSelf = self;
        _inputItem.textChanged = ^(__unused NSString *text)
        {
            __strong TGLongTextEditController *strongSelf = weakSelf;
            [strongSelf updateDoneButton];
        };
        _inputItem.heightChanged = ^
        {
            __strong TGLongTextEditController *strongSelf = weakSelf;
            [strongSelf.collectionLayout invalidateLayout];
            [strongSelf.collectionView layoutSubviews];
        };
    }
    [self updateDoneButton];
    return @[[self sectionWithHeader:nil items:@[_inputItem] comment:_comment]];
}

- (NSString *)enteredText
{
    return [_inputItem.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)updateDoneButton
{
    _doneItem.enabled = _allowsEmptyText || [self enteredText].length != 0;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_initialText.length == 0)
        [_inputItem becomeFirstResponder];
}

- (void)donePressed
{
    NSString *text = [self enteredText];
    if (text.length == 0 && !_allowsEmptyText)
        return;
    [self.view endEditing:true];
    if ([text isEqualToString:_initialText])
    {
        [self.navigationController popViewControllerAnimated:true];
        return;
    }
    __weak TGLongTextEditController *weakSelf = self;
    [self performRequest:_saveText(text) completion:^(__unused id result)
    {
        __strong TGLongTextEditController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        [strongSelf.navigationController popViewControllerAnimated:true];
        if (strongSelf->_saved != nil)
            strongSelf->_saved(text);
    }];
}

@end
