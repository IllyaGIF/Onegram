#import "TGStoryCaptionView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGFormattedCaption.h"
#import "TGModernTextViewModel.h"
#import "TGReusableLabel.h"

static const NSUInteger TGStoryCaptionCollapsedLines = 4;
static const CGFloat TGStoryCaptionFontSize = 15.0f;
static const CGFloat TGStoryCaptionLineHeight = 20.0f;

@interface TGStoryCaptionView ()
{
    NSString *_text;
    NSArray *_textCheckingResults;
    TGModernTextViewModel *_textModel;
    bool _spoilersRevealed;
    bool _truncated;
}

@end

@implementation TGStoryCaptionView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.opaque = false;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    }
    return self;
}

- (void)setText:(NSString *)text entities:(NSArray *)entities
{
    _text = text;
    _textCheckingResults = [TGFormattedCaption textCheckingResultsForText:text entities:entities];
    _spoilersRevealed = false;
    _expanded = false;
    _truncated = false;
    _textModel = nil;
    [self setNeedsDisplay];
}

- (void)setExpanded:(bool)expanded
{
    _expanded = expanded;
}

- (TGModernTextViewModel *)textModelForWidth:(CGFloat)width maxNumberOfLines:(NSUInteger)maxNumberOfLines
{
    TGModernTextViewModel *model = [[TGModernTextViewModel alloc] initWithText:_text font:TGCoreTextSystemFontOfSize(TGStoryCaptionFontSize)];
    model.textColor = [UIColor whiteColor];
    model.linkColor = [UIColor whiteColor];
    model.underlineAllLinks = true;
    model.textCheckingResults = _textCheckingResults;
    model.maxNumberOfLines = maxNumberOfLines;
    int flags = TGReusableLabelLayoutMultiline | TGReusableLabelLayoutHighlightLinks;
    if (!_spoilersRevealed)
        flags |= TGReusableLabelLayoutCoverSpoilers;
    model.layoutFlags = flags;
    [model layoutForContainerSize:CGSizeMake(width, CGFLOAT_MAX)];
    return model;
}

- (CGSize)sizeForWidth:(CGFloat)width maxHeight:(CGFloat)maxHeight
{
    if (_text.length == 0 || width < 1.0f)
    {
        _textModel = nil;
        return CGSizeZero;
    }
    NSUInteger expandedLines = MAX(TGStoryCaptionCollapsedLines, (NSUInteger)(MAX(0.0f, maxHeight) / TGStoryCaptionLineHeight));
    TGModernTextViewModel *expandedModel = [self textModelForWidth:width maxNumberOfLines:expandedLines];
    _truncated = [expandedModel measuredNumberOfLines] > TGStoryCaptionCollapsedLines;
    _textModel = _expanded || !_truncated ? expandedModel : [self textModelForWidth:width maxNumberOfLines:TGStoryCaptionCollapsedLines];
    [self setNeedsDisplay];
    return CGSizeMake(width, CGCeil(_textModel.frame.size.height));
}

- (void)drawRect:(CGRect)__unused rect
{
    [_textModel drawInContext:UIGraphicsGetCurrentContext()];
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event
{
    if (![super pointInside:point withEvent:event])
        return false;
    return _truncated || [_textModel linkAtPoint:point regionData:NULL] != nil;
}

- (void)tapped:(UITapGestureRecognizer *)recognizer
{
    if (recognizer.state != UIGestureRecognizerStateEnded)
        return;
    NSString *link = [_textModel linkAtPoint:[recognizer locationInView:self] regionData:NULL];
    if ([link isEqualToString:TGReusableLabelSpoilerLink])
    {
        _spoilersRevealed = true;
        CGFloat width = self.bounds.size.width;
        _textModel = [self textModelForWidth:width maxNumberOfLines:_textModel.maxNumberOfLines];
        [self setNeedsDisplay];
    }
    else if (link != nil)
    {
        if (_linkSelected != nil)
            _linkSelected(link);
    }
    else if (_truncated && _expansionRequested != nil)
        _expansionRequested(!_expanded);
}

@end
