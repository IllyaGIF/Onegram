#import "TGAlertCheckboxView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGCheckButtonView.h"

#import "TGPresentation.h"

static const CGFloat TGAlertCheckboxSpacing = 6.0f;
static const CGFloat TGAlertCheckboxMinimumHeight = 32.0f;

@interface TGAlertCheckboxView ()
{
    TGCheckButtonView *_checkView;
}

@end

@implementation TGAlertCheckboxView

- (instancetype)initWithTitle:(NSString *)title width:(CGFloat)width
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, width, TGAlertCheckboxMinimumHeight)];
    if (self != nil)
    {
        self.isAccessibilityElement = true;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _checkView = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleDefaultBlue];
        _checkView.userInteractionEnabled = false;
        [self addSubview:_checkView];

        UILabel *titleLabel = [[UILabel alloc] init];
        titleLabel.backgroundColor = [UIColor clearColor];
        titleLabel.font = TGSystemFontOfSize(14.0f);
        titleLabel.textColor = TGPresentation.current.pallete.menuTextColor;
        titleLabel.numberOfLines = 0;
        titleLabel.text = title;
        [self addSubview:titleLabel];

        CGFloat titleX = _checkView.frame.size.width + TGAlertCheckboxSpacing;
        CGSize titleSize = [titleLabel sizeThatFits:CGSizeMake(width - titleX, CGFLOAT_MAX)];
        titleSize = CGSizeMake(MIN(CGCeil(titleSize.width), width - titleX), CGCeil(titleSize.height));
        CGFloat height = MAX(TGAlertCheckboxMinimumHeight, titleSize.height);
        CGFloat originX = MAX(0.0f, CGFloor((width - titleX - titleSize.width) / 2.0f));
        self.frame = CGRectMake(0.0f, 0.0f, width, height);
        _checkView.frame = CGRectMake(originX, CGFloor((height - _checkView.frame.size.height) / 2.0f), _checkView.frame.size.width, _checkView.frame.size.height);
        titleLabel.frame = CGRectMake(originX + titleX, CGFloor((height - titleSize.height) / 2.0f), titleSize.width, titleSize.height);

        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
    }
    return self;
}

- (void)tapped
{
    _isChecked = !_isChecked;
    [_checkView setSelected:_isChecked animated:true];
    self.accessibilityTraits = _isChecked ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
}

@end
