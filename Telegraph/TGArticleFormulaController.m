#import "TGArticleFormulaController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGArticleFormulaImage.h"
#import "TGPresentation.h"

static const CGFloat TGArticleFormulaSideInset = 15.0f;
static const CGFloat TGArticleFormulaTitleHeight = 34.0f;
static const CGFloat TGArticleFormulaSourceHeight = 90.0f;
static const CGFloat TGArticleFormulaResultInset = 14.0f;
static const CGFloat TGArticleFormulaResultFontSize = 19.0f;

@interface TGArticleFormulaController () <UITextViewDelegate>
{
    NSString *_source;
    TGPresentation *_presentation;
    UIScrollView *_scrollView;
    UILabel *_sourceTitleLabel;
    UILabel *_resultTitleLabel;
    UITextView *_textView;
    UIView *_resultBackgroundView;
    UIImageView *_resultView;
}

@end

@implementation TGArticleFormulaController

- (instancetype)initWithSource:(NSString *)source presentation:(TGPresentation *)presentation
{
    self = [super init];
    if (self != nil)
    {
        _source = source ?: @"";
        _presentation = presentation;
        self.title = TGLocalized(source.length == 0 ? @"RichText.FormulaAdd" : @"RichText.FormulaEdit");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
    }
    return self;
}

- (void)dealloc
{
    _textView.delegate = nil;
}

- (UILabel *)addTitleLabelWithText:(NSString *)text
{
    UILabel *label = [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textColor = _presentation.pallete.secondaryTextColor;
    label.font = TGSystemFontOfSize(13.0f);
    label.text = text;
    [_scrollView addSubview:label];
    return label;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;

    _scrollView = [[UIScrollView alloc] init];
    _scrollView.backgroundColor = pallete.backgroundColor;
    _scrollView.alwaysBounceVertical = true;
    [self.view addSubview:_scrollView];

    _sourceTitleLabel = [self addTitleLabelWithText:TGLocalized(@"RichText.FormulaSectionSourceTitle")];
    _resultTitleLabel = [self addTitleLabelWithText:TGLocalized(@"RichText.FormulaSectionResultTitle")];

    UIColor *fieldColor = [pallete.secondaryTextColor colorWithAlphaComponent:0.12f];
    _textView = [[UITextView alloc] init];
    _textView.backgroundColor = fieldColor;
    _textView.layer.cornerRadius = 8.0f;
    _textView.font = TGFixedSystemFontOfSize(16.0f);
    _textView.textColor = pallete.textColor;
    _textView.autocorrectionType = UITextAutocorrectionTypeNo;
    _textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _textView.keyboardType = UIKeyboardTypeASCIICapable;
    _textView.keyboardAppearance = pallete.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    _textView.text = _source;
    _textView.delegate = self;
    [_scrollView addSubview:_textView];

    _resultBackgroundView = [[UIView alloc] init];
    _resultBackgroundView.backgroundColor = fieldColor;
    _resultBackgroundView.layer.cornerRadius = 8.0f;
    [_scrollView addSubview:_resultBackgroundView];
    _resultView = [[UIImageView alloc] init];
    [_resultBackgroundView addSubview:_resultView];
    [self updateResult];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_textView becomeFirstResponder];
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

- (void)layoutContent
{
    CGSize size = self.view.bounds.size;
    CGFloat top = self.controllerInset.top;
    _scrollView.frame = CGRectMake(0.0f, top, size.width, MAX(0.0f, size.height - top));
    CGFloat width = MAX(1.0f, size.width - 2.0f * TGArticleFormulaSideInset);
    _sourceTitleLabel.frame = CGRectMake(TGArticleFormulaSideInset, 8.0f, width, TGArticleFormulaTitleHeight - 8.0f);
    _textView.frame = CGRectMake(TGArticleFormulaSideInset, 8.0f + CGRectGetHeight(_sourceTitleLabel.frame), width, TGArticleFormulaSourceHeight);
    CGFloat resultTop = CGRectGetMaxY(_textView.frame) + 10.0f;
    _resultTitleLabel.frame = CGRectMake(TGArticleFormulaSideInset, resultTop, width, TGArticleFormulaTitleHeight - 8.0f);
    CGSize imageSize = _resultView.image.size;
    CGFloat resultHeight = MAX(44.0f, imageSize.height + 2.0f * TGArticleFormulaResultInset);
    _resultBackgroundView.frame = CGRectMake(TGArticleFormulaSideInset, CGRectGetMaxY(_resultTitleLabel.frame), width, resultHeight);
    _resultView.frame = CGRectMake(CGFloor((width - imageSize.width) / 2.0f), CGFloor((resultHeight - imageSize.height) / 2.0f), imageSize.width, imageSize.height);
    _scrollView.contentSize = CGSizeMake(size.width, CGRectGetMaxY(_resultBackgroundView.frame) + TGArticleFormulaSideInset);
}

- (NSString *)trimmedSource
{
    return [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (void)updateResult
{
    NSString *source = [self trimmedSource];
    self.navigationItem.rightBarButtonItem.enabled = source.length != 0;
    CGFloat maximumWidth = [UIScreen mainScreen].bounds.size.width - 2.0f * (TGArticleFormulaSideInset + TGArticleFormulaResultInset);
    _resultView.image = source.length == 0 ? nil : [[TGArticleFormulaImage alloc] initWithSource:source fontSize:TGArticleFormulaResultFontSize maximumWidth:maximumWidth display:true color:_presentation.pallete.textColor].image;
    [self layoutContent];
}

- (void)textViewDidChange:(UITextView *)__unused textView
{
    [self updateResult];
}

- (void)cancelPressed
{
    [_textView resignFirstResponder];
    TGDismissViewController(self, true, nil);
}

- (void)donePressed
{
    NSString *source = [self trimmedSource];
    void (^completion)(NSString *) = self.completion;
    if (source.length == 0)
        return;
    [_textView resignFirstResponder];
    TGDismissViewController(self, true, ^
    {
        if (completion != nil)
            completion(source);
    });
}

@end
