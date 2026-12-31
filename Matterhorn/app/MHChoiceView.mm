#import "MHChoiceView.h"

#import "MHSystemSupport.h"

#import <QuartzCore/QuartzCore.h>

namespace {

constexpr CGFloat kRowHeight = 44;
constexpr CGFloat kHeadingHeight = 32;
constexpr CGFloat kDoneHeight = 48;
constexpr CGFloat kCardMinimumWidth = 280;
constexpr CGFloat kCardMaximumWidth = 480;
constexpr CGFloat kCardMaximumHeight = 440;
constexpr CGFloat kCardMargin = 8;
constexpr CGFloat kSheetShare = 0.6f;
constexpr CGFloat kCornerRadius = 10;
constexpr CGFloat kFontSize = 17;
constexpr CGFloat kHeadingFontSize = 13;
constexpr CGFloat kMarkSize = 18;
struct Shade {
    CGFloat dark;
    CGFloat light;
};
constexpr Shade kPanelShade { 0.13f, 0.97f };
constexpr Shade kPressedShade { 0.25f, 0.84f };
constexpr Shade kSeparatorShade { 0.22f, 0.86f };
constexpr Shade kFaintShade { 0.55f, 0.45f };
constexpr Shade kTextShade { 1, 0 };
constexpr CGFloat kShadeAlpha = 0.5f;
constexpr NSTimeInterval kAnimationDuration = 0.2;

UIColor* colorOf(Shade shade, BOOL light)
{
    return [UIColor colorWithWhite:light ? shade.light : shade.dark alpha:1];
}

UIImage* chosenMark(UIColor* color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(kMarkSize, kMarkSize), NO, 0);
    UIBezierPath* path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(kMarkSize * 0.12f, kMarkSize * 0.52f)];
    [path addLineToPoint:CGPointMake(kMarkSize * 0.4f, kMarkSize * 0.8f)];
    [path addLineToPoint:CGPointMake(kMarkSize * 0.9f, kMarkSize * 0.2f)];
    path.lineWidth = 2;
    [color setStroke];
    [path stroke];
    UIImage* image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

}

@implementation MHChoice

@synthesize title = _title;
@synthesize heading = _heading;
@synthesize enabled = _enabled;
@synthesize chosen = _chosen;

+ (MHChoice*)choiceWithTitle:(NSString*)title heading:(BOOL)heading enabled:(BOOL)enabled chosen:(BOOL)chosen
{
    MHChoice* choice = [[[self alloc] init] autorelease];
    choice->_title = [title copy];
    choice->_heading = heading;
    choice->_enabled = enabled;
    choice->_chosen = chosen;
    return choice;
}

- (void)dealloc
{
    [_title release];
    [super dealloc];
}

@end

@interface MHChoiceView ()

- (CGFloat)listHeight;
- (CGRect)panelFrame;
- (void)revealChosenRow;
- (void)updateCell:(UITableViewCell*)cell choice:(MHChoice*)choice;
- (void)cancel;
- (void)accept;

@end

@implementation MHChoiceView

@synthesize delegate = _delegate;

- (id)initWithChoices:(NSArray*)choices multiple:(BOOL)multiple light:(BOOL)light
{
    self = [super initWithFrame:CGRectZero];
    if (!self)
        return nil;
    _choices = [choices copy];
    _multiple = multiple;
    _light = light;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _shade = [[UIControl alloc] initWithFrame:CGRectZero];
    _shade.backgroundColor = [UIColor colorWithWhite:0 alpha:kShadeAlpha];
    _shade.accessibilityLabel = NSLocalizedString(@"Close menu", nil);
    [_shade addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_shade];
    _panel = [[UIView alloc] initWithFrame:CGRectZero];
    _panel.backgroundColor = colorOf(kPanelShade, _light);
    _panel.clipsToBounds = YES;
    [self addSubview:_panel];
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.backgroundColor = _panel.backgroundColor;
    _table.separatorColor = colorOf(kSeparatorShade, _light);
    _table.indicatorStyle = _light ? UIScrollViewIndicatorStyleBlack : UIScrollViewIndicatorStyleWhite;
    _table.dataSource = self;
    _table.delegate = self;
    [_panel addSubview:_table];
    if (_multiple) {
        _doneButton = [[UIButton buttonWithType:UIButtonTypeCustom] retain];
        _doneButton.backgroundColor = colorOf(kSeparatorShade, _light);
        _doneButton.titleLabel.font = [UIFont boldSystemFontOfSize:kFontSize];
        [_doneButton setTitle:NSLocalizedString(@"Done", nil) forState:UIControlStateNormal];
        [_doneButton setTitleColor:colorOf(kTextShade, _light) forState:UIControlStateNormal];
        [_doneButton addTarget:self action:@selector(accept) forControlEvents:UIControlEventTouchUpInside];
        [_panel addSubview:_doneButton];
    }
    return self;
}

- (void)dealloc
{
    _table.dataSource = nil;
    _table.delegate = nil;
    [_doneButton release];
    [_table release];
    [_panel release];
    [_shade release];
    [_choices release];
    [super dealloc];
}

- (CGFloat)listHeight
{
    CGFloat height = 0;
    for (MHChoice* choice in _choices)
        height += choice.heading ? kHeadingHeight : kRowHeight;
    return MAX(kRowHeight, height);
}

- (CGRect)panelFrame
{
    const CGSize size = self.bounds.size;
    const CGFloat wanted = [self listHeight] + (_multiple ? kDoneHeight : 0);
    if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPad) {
        const CGFloat height = floorf(MIN(wanted, size.height * kSheetShare));
        return CGRectMake(0, size.height - height, size.width, height);
    }
    const CGFloat width = floorf(MIN(size.width - kCardMargin * 2, MAX(kCardMinimumWidth, MIN(kCardMaximumWidth, _anchor.size.width))));
    const CGFloat x = MAX(kCardMargin, MIN(_anchor.origin.x, size.width - kCardMargin - width));
    const CGFloat limit = MIN(wanted, kCardMaximumHeight);
    const CGFloat below = size.height - kCardMargin * 2 - CGRectGetMaxY(_anchor);
    const CGFloat above = CGRectGetMinY(_anchor) - kCardMargin * 2;
    CGFloat height = limit;
    CGFloat y = CGRectGetMaxY(_anchor) + kCardMargin;
    if (limit > below && above > below) {
        height = MIN(limit, above);
        y = CGRectGetMinY(_anchor) - kCardMargin - height;
    } else {
        height = MIN(limit, MAX(below, kRowHeight * 3));
    }
    y = MAX(kCardMargin, MIN(y, size.height - kCardMargin - height));
    return CGRectIntegral(CGRectMake(x, y, width, height));
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _shade.frame = self.bounds;
    roundCorners(_panel.layer, UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad ? kCornerRadius : 0);
    _panel.frame = [self panelFrame];
    const CGSize size = _panel.bounds.size;
    const CGFloat footer = _multiple ? kDoneHeight : 0;
    _table.frame = CGRectMake(0, 0, size.width, size.height - footer);
    _doneButton.frame = CGRectMake(0, size.height - footer, size.width, footer);
    _table.scrollEnabled = [self listHeight] > _table.frame.size.height;
}

- (void)revealChosenRow
{
    for (NSUInteger index = 0; index < [_choices count]; ++index) {
        if (![[_choices objectAtIndex:index] chosen])
            continue;
        [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
        return;
    }
}

- (void)presentInView:(UIView*)view anchor:(CGRect)anchor
{
    _anchor = anchor;
    self.frame = view.bounds;
    [view addSubview:self];
    [self layoutIfNeeded];
    [_table reloadData];
    [self revealChosenRow];
    self.alpha = 0;
    [UIView animateWithDuration:kAnimationDuration delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.alpha = 1; } completion:nil];
}

- (void)dismiss
{
    self.userInteractionEnabled = NO;
    [UIView animateWithDuration:kAnimationDuration animations:^{ self.alpha = 0; } completion:^(BOOL finished) { [self removeFromSuperview]; }];
}

- (void)cancel
{
    [_delegate choiceView:self didFinishAccepted:NO];
}

- (void)accept
{
    [_delegate choiceView:self didFinishAccepted:YES];
}

- (NSArray*)chosenPositions
{
    NSMutableArray* positions = [NSMutableArray array];
    for (NSUInteger index = 0; index < [_choices count]; ++index) {
        MHChoice* choice = [_choices objectAtIndex:index];
        if (choice.chosen && !choice.heading)
            [positions addObject:[NSNumber numberWithUnsignedInteger:index]];
    }
    return positions;
}

- (NSInteger)tableView:(UITableView*)tableView numberOfRowsInSection:(NSInteger)section
{
    return [_choices count];
}

- (CGFloat)tableView:(UITableView*)tableView heightForRowAtIndexPath:(NSIndexPath*)indexPath
{
    return [[_choices objectAtIndex:indexPath.row] heading] ? kHeadingHeight : kRowHeight;
}

- (void)updateCell:(UITableViewCell*)cell choice:(MHChoice*)choice
{
    const BOOL marked = choice.chosen && !choice.heading;
    if (marked && !cell.accessoryView)
        cell.accessoryView = [[[UIImageView alloc] initWithImage:chosenMark(colorOf(kTextShade, _light))] autorelease];
    else if (!marked)
        cell.accessoryView = nil;
    cell.accessibilityTraits = marked ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

- (UITableViewCell*)tableView:(UITableView*)tableView cellForRowAtIndexPath:(NSIndexPath*)indexPath
{
    UITableViewCell* cell = [tableView dequeueReusableCellWithIdentifier:@"choice"];
    if (!cell) {
        cell = [[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"choice"] autorelease];
        UIView* pressed = [[[UIView alloc] initWithFrame:CGRectZero] autorelease];
        pressed.backgroundColor = colorOf(kPressedShade, _light);
        cell.selectedBackgroundView = pressed;
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.highlightedTextColor = colorOf(kTextShade, _light);
    }
    MHChoice* choice = [_choices objectAtIndex:indexPath.row];
    cell.textLabel.text = choice.title;
    cell.textLabel.font = choice.heading ? [UIFont boldSystemFontOfSize:kHeadingFontSize] : [UIFont systemFontOfSize:kFontSize];
    cell.textLabel.textColor = choice.enabled && !choice.heading ? colorOf(kTextShade, _light) : colorOf(kFaintShade, _light);
    cell.selectionStyle = choice.enabled && !choice.heading ? UITableViewCellSelectionStyleGray : UITableViewCellSelectionStyleNone;
    [self updateCell:cell choice:choice];
    return cell;
}

- (void)tableView:(UITableView*)tableView willDisplayCell:(UITableViewCell*)cell forRowAtIndexPath:(NSIndexPath*)indexPath
{
    cell.backgroundColor = _panel.backgroundColor;
}

- (void)tableView:(UITableView*)tableView didSelectRowAtIndexPath:(NSIndexPath*)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:_multiple];
    MHChoice* choice = [_choices objectAtIndex:indexPath.row];
    if (choice.heading || !choice.enabled)
        return;
    if (_multiple) {
        choice.chosen = !choice.chosen;
        [self updateCell:[tableView cellForRowAtIndexPath:indexPath] choice:choice];
        return;
    }
    for (MHChoice* other in _choices)
        other.chosen = other == choice;
    [self accept];
}

@end
