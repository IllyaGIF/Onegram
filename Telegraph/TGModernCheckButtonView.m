#import "TGModernCheckButtonView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"

#import "TGPresentation.h"
#import "TGGlossyMessagesStyle.h"

@interface TGModernCheckButtonView ()
{
    TGCheckButtonView *_checkButton;
    UIButton *_glossyMarkButton;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGModernCheckButtonView

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        [self _commonInit];
    }
    return self;
}

- (void)_commonInit
{
    self.exclusiveTouch = true;
    
    if ([TGPresentation glossyMessagesStyle])
    {
        _glossyMarkButton = [[UIButton alloc] initWithFrame:self.bounds];
        _glossyMarkButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _glossyMarkButton.adjustsImageWhenHighlighted = false;
        [_glossyMarkButton setImage:[TGGlossyMessagesStyle selectionMarkImageChecked:false] forState:UIControlStateNormal];
        [_glossyMarkButton setImage:[TGGlossyMessagesStyle selectionMarkImageChecked:true] forState:UIControlStateSelected];
        [_glossyMarkButton setImage:[TGGlossyMessagesStyle selectionMarkImageChecked:true] forState:UIControlStateSelected | UIControlStateHighlighted];
        [self addSubview:_glossyMarkButton];
        return;
    }
    
    _checkButton = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleChat];
    _checkButton.frame = CGRectOffset(_checkButton.frame, -1.0f, -1.0f);
    [self addSubview:_checkButton];
}

- (UIControl *)markControl
{
    return _glossyMarkButton != nil ? _glossyMarkButton : _checkButton;
}

- (void)addTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)controlEvents
{
    [[self markControl] addTarget:target action:action forControlEvents:controlEvents];
}

- (void)removeTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)controlEvents
{
    [[self markControl] removeTarget:target action:action forControlEvents:controlEvents];
}

- (void)willBecomeRecycled
{
}

- (void)setChecked:(bool)checked animated:(bool)animated
{
    if (_glossyMarkButton != nil)
        _glossyMarkButton.selected = checked;
    else
        [_checkButton setSelected:checked animated:animated];
}


@end
