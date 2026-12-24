#import "OGPlugins.h"
#import "OGPluginChatListLoadPanel.h"
#import "OGPluginStyle.h"

#if OG_PLUGINS_AVAILABLE

#import <QuartzCore/QuartzCore.h>

@class OGPluginChatListLoadPanel;

@interface OGPluginChatListLoadTicker : NSObject

@property (nonatomic, weak) OGPluginChatListLoadPanel *panel;

- (void)tick:(CADisplayLink *)link;

@end

@interface OGPluginChatListLoadPanel ()
{
    NSTimeInterval _lastFrame;
    NSTimeInterval _started;
    NSTimeInterval _lastReport;
    NSTimeInterval _total;
    NSTimeInterval _peak;
    NSTimeInterval _runPeak;
    NSUInteger _frames;
    NSUInteger _slow;
}

@property (nonatomic, strong) UILabel *headingText;
@property (nonatomic, strong) UITextView *body;
@property (nonatomic, strong) UIButton *headingButton;
@property (nonatomic, strong) NSArray *buttons;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, strong) OGPluginChatListLoadTicker *ticker;
@property (nonatomic, weak) UITableView *trackedList;
@property (nonatomic, copy) NSString *report;
@property (nonatomic, copy) NSDictionary *labels;
@property (nonatomic, copy) void (^action)(NSString *);
@property (nonatomic, assign) BOOL collapsed;
@property (nonatomic, assign) CGPoint dragOrigin;
@property (nonatomic, assign) CGRect dragFrame;

- (void)sampleFrame:(CADisplayLink *)link;

@end

@implementation OGPluginChatListLoadTicker

- (void)tick:(CADisplayLink *)link
{
    [self.panel sampleFrame:link];
}

@end

@implementation OGPluginChatListLoadPanel

- (instancetype)initWithTitle:(NSString *)title labels:(NSDictionary *)labels action:(void (^)(NSString *))action
{
    self = [super initWithFrame:CGRectMake(12, 12, 300, 244)];
    if (self == nil)
        return nil;
    self.action = action;
    self.labels = labels;
    self.backgroundColor = [UIColor colorWithWhite:0.12f alpha:0.96f];
    self.layer.cornerRadius = 10.0f;
    UIColor *__attribute__((objc_precise_lifetime)) shadow = [UIColor blackColor];
    self.layer.shadowColor = shadow.CGColor;
    self.layer.shadowOpacity = 0.28f;
    self.layer.shadowRadius = 8.0f;
    self.layer.shadowOffset = CGSizeMake(0, 3);
    self.autoresizingMask = UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;

    _headingButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_headingButton addTarget:self action:@selector(toggle:) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    [_headingButton addGestureRecognizer:drag];
    [self addSubview:_headingButton];

    _headingText = [[UILabel alloc] init];
    _headingText.backgroundColor = [UIColor clearColor];
    _headingText.textColor = [UIColor whiteColor];
    _headingText.font = [UIFont boldSystemFontOfSize:13.0f];
    [self addSubview:_headingText];

    _body = [[UITextView alloc] init];
    _body.backgroundColor = [UIColor clearColor];
    _body.textColor = [UIColor whiteColor];
    _body.font = [UIFont fontWithName:@"Courier" size:11.0f];
    _body.editable = NO;
    [self addSubview:_body];

    NSMutableArray *buttons = [[NSMutableArray alloc] init];
    for (NSUInteger index = 0; index < 3; index++)
    {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.titleLabel.font = [UIFont boldSystemFontOfSize:12.0f];
        [OGPluginStyle applyActionStyleToButton:button];
        button.layer.cornerRadius = [OGPluginStyle noticeCornerRadius];
        SEL selector = index == 0 ? @selector(reset:) : index == 1 ? @selector(copyReport:) : @selector(close:);
        [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
        [buttons addObject:button];
        [self addSubview:button];
    }
    self.buttons = buttons;
    [self updateTitle:title labels:labels];
    [self reset:nil];
    return self;
}

- (void)dealloc
{
    [_link invalidate];
}

- (NSString *)label:(NSString *)key fallback:(NSString *)fallback
{
    id value = self.labels[key];
    return [value isKindOfClass:[NSString class]] && [value length] != 0 ? value : fallback;
}

- (void)updateTitle:(NSString *)title labels:(NSDictionary *)labels
{
    self.labels = labels;
    self.headingText.text = [NSString stringWithFormat:@"%@ ▾", title];
    NSArray *names = @[@"reset", @"copy", @"close"];
    NSArray *fallbacks = @[@"Reset", @"Copy", @"Close"];
    for (NSUInteger index = 0; index < self.buttons.count; index++)
        [self.buttons[index] setTitle:[self label:names[index] fallback:fallbacks[index]] forState:UIControlStateNormal];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    self.headingButton.frame = CGRectMake(0, 0, width, 42);
    self.headingText.frame = CGRectMake(10, 6, width - 20, 30);
    self.body.frame = CGRectMake(7, 44, width - 14, 150);
    for (NSUInteger index = 0; index < self.buttons.count; index++)
        [self.buttons[index] setFrame:CGRectMake(8 + (width - 16) * index / 3.0f, 200, (width - 28) / 3.0f, 36)];
}

- (void)notify:(NSString *)action
{
    if (self.action != nil)
        self.action(action);
}

- (void)reset:(id)sender
{
    _lastFrame = 0;
    _started = 0;
    _lastReport = 0;
    _total = 0;
    _peak = 0;
    _runPeak = 0;
    _frames = 0;
    _slow = 0;
    self.report = @"";
    self.body.text = @"";
    if (sender != nil)
        [self notify:@"reset"];
}

- (void)copyReport:(id)sender
{
    if (self.report.length != 0)
        [UIPasteboard generalPasteboard].string = self.report;
    [self notify:@"copy"];
}

- (void)close:(id)sender
{
    [self notify:@"close"];
}

- (void)toggle:(id)sender
{
    self.collapsed = !self.collapsed;
    CGRect frame = self.frame;
    frame.size.height = self.collapsed ? 44.0f : 244.0f;
    self.frame = frame;
    self.body.hidden = self.collapsed;
    for (UIButton *button in self.buttons)
        button.hidden = self.collapsed;
    [self notify:@"collapse"];
}

- (void)drag:(UIPanGestureRecognizer *)recognizer
{
    UIView *parent = self.superview;
    if (parent == nil)
        return;
    if (recognizer.state == UIGestureRecognizerStateBegan)
    {
        self.dragOrigin = [recognizer locationInView:parent];
        self.dragFrame = self.frame;
    }
    else if (recognizer.state == UIGestureRecognizerStateChanged)
    {
        CGPoint point = [recognizer locationInView:parent];
        CGRect frame = self.dragFrame;
        frame.origin.x = MAX(0.0f, MIN(parent.bounds.size.width - frame.size.width, frame.origin.x + point.x - self.dragOrigin.x));
        frame.origin.y = MAX(0.0f, MIN(parent.bounds.size.height - frame.size.height, frame.origin.y + point.y - self.dragOrigin.y));
        self.frame = frame;
    }
}

- (BOOL)visibleInWindow
{
    UIView *list = self.trackedList;
    UIWindow *window = list.window;
    if (self.hidden || window == nil || self.window != window)
        return NO;
    CGRect visible = [list convertRect:list.bounds toView:window];
    for (UIView *view = list; view != nil && view != window; view = view.superview)
    {
        if (view.hidden || view.alpha <= 0.01f)
            return NO;
        visible = CGRectIntersection(visible, [view convertRect:view.bounds toView:window]);
        if (CGRectIsNull(visible) || CGRectIsEmpty(visible))
            return NO;
    }
    visible = CGRectIntersection(visible, window.bounds);
    return !CGRectIsNull(visible) && !CGRectIsEmpty(visible);
}

- (void)setActive:(BOOL)active tableView:(UITableView *)tableView
{
    self.trackedList = tableView;
    if (active && self.link == nil)
    {
        OGPluginChatListLoadTicker *ticker = [[OGPluginChatListLoadTicker alloc] init];
        ticker.panel = self;
        self.ticker = ticker;
        self.link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
        [self.link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    self.link.paused = !active || ![self visibleInWindow];
}

- (void)sampleFrame:(CADisplayLink *)link
{
    NSTimeInterval now = link.timestamp;
    if (_started == 0)
    {
        _started = now;
        _lastReport = now;
    }
    if (_lastFrame > 0)
    {
        NSTimeInterval delta = now - _lastFrame;
        if (delta > 0 && delta < 1)
        {
            _total += delta;
            _peak = MAX(_peak, delta);
            _runPeak = MAX(_runPeak, delta);
            _frames++;
            NSTimeInterval budget = link.duration > 0 ? link.duration : 1.0 / 60.0;
            if (delta > budget * 1.25)
                _slow++;
        }
    }
    _lastFrame = now;
    NSTimeInterval interval = now - _lastReport;
    if (interval < 1.0)
        return;
    if (![self visibleInWindow])
    {
        _frames = 0;
        _slow = 0;
        _total = 0;
        _peak = 0;
        _lastReport = now;
        _lastFrame = 0;
        return;
    }
    double average = _frames == 0 ? 0 : _total * 1000.0 / _frames;
    double rate = _frames / MAX(0.001, interval);
    self.report = [NSString stringWithFormat:@"%@: %.1f\n%@ %.2f · %@ %.2f ms\n%@: %lu/%lu\n%@: %.1f s · %@ %.2f ms\n\n%@",
                   [self label:@"fps" fallback:@"Display intervals/s"], rate,
                   [self label:@"average" fallback:@"avg"], average,
                   [self label:@"peak" fallback:@"peak"], _peak * 1000.0,
                   [self label:@"slow" fallback:@"Over budget"], (unsigned long)_slow,
                   (unsigned long)_frames, [self label:@"run" fallback:@"Run"],
                   now - _started, [self label:@"peak" fallback:@"peak"],
                   _runPeak * 1000.0,
                   [self label:@"intervals" fallback:@"Display-link timing is not GPU or per-cell UI profiling."]];
    if (!self.collapsed)
        self.body.text = self.report;
    _frames = 0;
    _slow = 0;
    _total = 0;
    _peak = 0;
    _lastReport = now;
}

@end

#endif
