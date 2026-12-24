/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGModernConversationTitlePanel.h"

#import "TGCurrentStyle.h"
#import "TGPresentation.h"

static const CGFloat TGModernConversationTitlePanelCurrentMaxRadius = 24.0f;

@interface TGModernConversationTitlePanel ()
{
    OGCurrentGlassView *_currentGlassView;
}

@end

@implementation TGModernConversationTitlePanel

+ (UIEdgeInsets)currentStyleMargins
{
    if (![TGPresentation currentStyle])
        return UIEdgeInsetsZero;
    return UIEdgeInsetsMake(6.0f, 8.0f, 6.0f, 8.0f);
}

- (id)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self)
    {
    }
    return self;
}

- (void)viewWillAppear
{
    
}

- (void)viewDidDisappear
{
    
}

- (bool)usesCurrentGlass
{
    return [TGPresentation currentStyle];
}

- (CGRect)currentGlassFrame
{
    return self.bounds;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self updateCurrentGlass];
}

- (void)updateCurrentGlass
{
    if (![self usesCurrentGlass])
    {
        _currentGlassView.hidden = true;
        return;
    }
    if (_currentGlassView == nil)
    {
        _currentGlassView = [[OGCurrentGlassView alloc] init];
        _currentGlassView.userInteractionEnabled = false;
    }
    if (_currentGlassView.superview != self)
        [self insertSubview:_currentGlassView atIndex:0];
    _currentGlassView.hidden = false;
    [TGCurrentStyle configureGlassView:_currentGlassView dark:(_presentation ?: TGPresentation.current).pallete.isDark];
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (_currentGlassView == nil || _currentGlassView.hidden)
        return;
    CGRect frame = [self currentGlassFrame];
    if (!CGRectEqualToRect(_currentGlassView.frame, frame))
        _currentGlassView.frame = frame;
    _currentGlassView.cornerRadius = MIN(TGModernConversationTitlePanelCurrentMaxRadius, (CGFloat)floor(frame.size.height / 2.0f));
    if (self.subviews.count != 0 && [self.subviews objectAtIndex:0] != _currentGlassView)
        [self sendSubviewToBack:_currentGlassView];
}

- (void)setSafeAreaInset:(UIEdgeInsets)safeAreaInset
{
    _safeAreaInset = safeAreaInset;
    [self layoutSubviews];
}

@end
