#import "TGScheduleMessagePickerView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGMessageSendOptions.h"
#import "../OnegramRuntime/OGRemoteClock.h"

static const CGFloat TGScheduleMessagePickerHeaderHeight = 44.0f;
static const CGFloat TGScheduleMessagePickerWheelHeight = 216.0f;
static const CGFloat TGScheduleMessagePickerButtonHeight = 50.0f;
static const CGFloat TGScheduleMessagePickerSecondaryButtonHeight = 44.0f;
static const CGFloat TGScheduleMessagePickerInset = 16.0f;
static const CGFloat TGScheduleMessagePickerMaxWidth = 414.0f;
static const NSTimeInterval TGScheduleMessagePickerMaxInterval = 365.0 * 24.0 * 60.0 * 60.0;

@interface TGScheduleMessagePickerView ()
{
    bool _reminder;
    bool _allowsWhenOnline;
    bool _completed;
    bool _formatsDate;
    bool _editsFormattedDate;
    NSString *_deadlineTitle;
    
    UIButton *_dismissButton;
    UIView *_panelView;
    UILabel *_titleLabel;
    UIButton *_cancelButton;
    UIView *_separatorView;
    UIDatePicker *_datePicker;
    UIButton *_doneButton;
    UIButton *_onlineButton;
    UIButton *_removeButton;
}

@property (nonatomic, copy) void (^completion)(int32_t date);

@end

@implementation TGScheduleMessagePickerView

+ (void)presentInView:(UIView *)view reminder:(bool)reminder allowsWhenOnline:(bool)allowsWhenOnline currentDate:(int32_t)currentDate completion:(void (^)(int32_t date))completion
{
    if (view == nil)
        return;
    
    [view endEditing:true];
    
    [self presentPicker:[[TGScheduleMessagePickerView alloc] initWithFrame:view.bounds reminder:reminder allowsWhenOnline:allowsWhenOnline formatsDate:false currentDate:currentDate] inView:view completion:completion];
}

+ (void)presentDateFormatInView:(UIView *)view currentDate:(int32_t)currentDate completion:(void (^)(int32_t date))completion
{
    if (view == nil)
        return;
    
    [view endEditing:true];
    
    [self presentPicker:[[TGScheduleMessagePickerView alloc] initWithFrame:view.bounds reminder:false allowsWhenOnline:false formatsDate:true currentDate:currentDate] inView:view completion:completion];
}

+ (void)presentDeadlineInView:(UIView *)view title:(NSString *)title completion:(void (^)(int32_t date))completion
{
    if (view == nil)
        return;
    
    [view endEditing:true];
    
    TGScheduleMessagePickerView *pickerView = [[TGScheduleMessagePickerView alloc] initWithFrame:view.bounds reminder:false allowsWhenOnline:false formatsDate:false currentDate:0];
    [pickerView setDeadlineTitle:title];
    [self presentPicker:pickerView inView:view completion:completion];
}

+ (void)presentPicker:(TGScheduleMessagePickerView *)pickerView inView:(UIView *)view completion:(void (^)(int32_t date))completion
{
    pickerView.completion = completion;
    [view addSubview:pickerView];
    [pickerView animateIn];
}

+ (NSLocale *)pickerLocale
{
    NSString *code = effectiveLocalization().languageCode;
    return code.length != 0 ? [[NSLocale alloc] initWithLocaleIdentifier:code] : [NSLocale currentLocale];
}

+ (NSTimeInterval)clockOffset
{
    return OGRemoteClockTime() - [[NSDate date] timeIntervalSince1970];
}

+ (NSString *)dayTitleForDate:(int32_t)date
{
    NSDate *localDate = [NSDate dateWithTimeIntervalSince1970:date - [self clockOffset]];
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [self pickerLocale];
    formatter.dateStyle = NSDateFormatterLongStyle;
    formatter.timeStyle = NSDateFormatterNoStyle;
    return [formatter stringFromDate:localDate];
}

+ (NSInteger)dayDistanceForDate:(int32_t)date
{
    NSDate *localDate = [NSDate dateWithTimeIntervalSince1970:date - [self clockOffset]];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSUInteger units = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSDate *startOfToday = [calendar dateFromComponents:[calendar components:units fromDate:[NSDate date]]];
    NSDate *startOfDate = [calendar dateFromComponents:[calendar components:units fromDate:localDate]];
    return [calendar components:NSDayCalendarUnit fromDate:startOfToday toDate:startOfDate options:0].day;
}

+ (NSString *)actionTitleForDate:(int32_t)date reminder:(bool)reminder
{
    NSString *time = [TGDateUtils stringForShortTime:(int)(date - [self clockOffset])];
    NSInteger dayDistance = [self dayDistanceForDate:date];
    if (dayDistance == 0)
        return [[NSString alloc] initWithFormat:TGLocalized(reminder ? @"Conversation.SetReminder.RemindToday" : @"Conversation.ScheduleMessage.SendToday"), time];
    if (dayDistance == 1)
        return [[NSString alloc] initWithFormat:TGLocalized(reminder ? @"Conversation.SetReminder.RemindTomorrow" : @"Conversation.ScheduleMessage.SendTomorrow"), time];
    return [[NSString alloc] initWithFormat:TGLocalized(reminder ? @"Conversation.SetReminder.RemindOn" : @"Conversation.ScheduleMessage.SendOn"), [self dayTitleForDate:date], time];
}

- (instancetype)initWithFrame:(CGRect)frame reminder:(bool)reminder allowsWhenOnline:(bool)allowsWhenOnline formatsDate:(bool)formatsDate currentDate:(int32_t)currentDate
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _reminder = reminder;
        _allowsWhenOnline = allowsWhenOnline && !reminder;
        _formatsDate = formatsDate;
        _editsFormattedDate = formatsDate && currentDate != 0;
        
        TGPresentationPallete *pallete = [TGPresentation current].pallete;
        
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.4f];
        
        _dismissButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _dismissButton.frame = self.bounds;
        _dismissButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _dismissButton.accessibilityLabel = TGLocalized(@"Common.Cancel");
        [_dismissButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_dismissButton];
        
        _panelView = [[UIView alloc] init];
        _panelView.backgroundColor = pallete.backgroundColor;
        _panelView.clipsToBounds = true;
        [self addSubview:_panelView];
        
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGMediumSystemFontOfSize(17.0f);
        _titleLabel.textColor = pallete.textColor;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.text = TGLocalized(formatsDate ? @"Conversation.FormatDate.Title" : reminder ? @"Conversation.SetReminder.Title" : @"Conversation.ScheduleMessage.Title");
        [_panelView addSubview:_titleLabel];
        
        _cancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _cancelButton.titleLabel.font = TGSystemFontOfSize(17.0f);
        [_cancelButton setTitle:TGLocalized(@"Common.Cancel") forState:UIControlStateNormal];
        [_cancelButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
        [_cancelButton addTarget:self action:@selector(cancelPressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_cancelButton];
        
        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = pallete.separatorColor;
        [_panelView addSubview:_separatorView];
        
        _datePicker = [[UIDatePicker alloc] initWithFrame:CGRectMake(0.0f, 0.0f, frame.size.width, TGScheduleMessagePickerWheelHeight)];
        if (iosMajorVersion() >= 14 && [_datePicker respondsToSelector:NSSelectorFromString(@"setPreferredDatePickerStyle:")])
            [_datePicker setValue:@1 forKey:@"preferredDatePickerStyle"];
        _datePicker.datePickerMode = UIDatePickerModeDateAndTime;
        _datePicker.minuteInterval = 1;
        _datePicker.locale = [TGScheduleMessagePickerView pickerLocale];
        if (iosMajorVersion() >= 7)
            [_datePicker setValue:pallete.textColor forKey:@"textColor"];
        [_datePicker addTarget:self action:@selector(dateChanged) forControlEvents:UIControlEventValueChanged];
        [_panelView addSubview:_datePicker];
        
        _doneButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _doneButton.backgroundColor = pallete.accentColor;
        _doneButton.layer.cornerRadius = 10.0f;
        _doneButton.clipsToBounds = true;
        _doneButton.titleLabel.font = TGMediumSystemFontOfSize(17.0f);
        _doneButton.titleLabel.adjustsFontSizeToFitWidth = true;
        _doneButton.contentEdgeInsets = UIEdgeInsetsMake(0.0f, 8.0f, 0.0f, 8.0f);
        [_doneButton setTitleColor:pallete.accentContrastColor forState:UIControlStateNormal];
        [_doneButton addTarget:self action:@selector(donePressed) forControlEvents:UIControlEventTouchUpInside];
        [_panelView addSubview:_doneButton];
        
        if (_allowsWhenOnline)
        {
            _onlineButton = [UIButton buttonWithType:UIButtonTypeCustom];
            _onlineButton.titleLabel.font = TGSystemFontOfSize(17.0f);
            [_onlineButton setTitle:TGLocalized(@"Conversation.ScheduleMessage.SendWhenOnline") forState:UIControlStateNormal];
            [_onlineButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
            [_onlineButton addTarget:self action:@selector(onlinePressed) forControlEvents:UIControlEventTouchUpInside];
            [_panelView addSubview:_onlineButton];
        }
        
        if (_editsFormattedDate)
        {
            _removeButton = [UIButton buttonWithType:UIButtonTypeCustom];
            _removeButton.titleLabel.font = TGSystemFontOfSize(17.0f);
            [_removeButton setTitle:TGLocalized(@"Conversation.FormatDate.RemoveDate") forState:UIControlStateNormal];
            [_removeButton setTitleColor:pallete.accentColor forState:UIControlStateNormal];
            [_removeButton addTarget:self action:@selector(removePressed) forControlEvents:UIControlEventTouchUpInside];
            [_panelView addSubview:_removeButton];
        }
        
        [self resetDateLimitsWithCurrentDate:currentDate];
        [self updateDoneTitle];
    }
    return self;
}

- (void)resetDateLimitsWithCurrentDate:(int32_t)currentDate
{
    if (_formatsDate)
    {
        _datePicker.date = currentDate != 0 ? [NSDate dateWithTimeIntervalSince1970:currentDate] : [NSDate date];
        return;
    }
    
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    NSTimeInterval currentMinute = floor(now / 60.0) * 60.0;
    NSDate *minimumDate = [NSDate dateWithTimeIntervalSince1970:currentMinute + 60.0];
    NSTimeInterval fiveMinutes = 5.0 * 60.0;
    NSDate *defaultDate = [NSDate dateWithTimeIntervalSince1970:(floor(currentMinute / fiveMinutes) + 1.0) * fiveMinutes];
    
    _datePicker.minimumDate = minimumDate;
    _datePicker.maximumDate = [NSDate dateWithTimeIntervalSince1970:now + TGScheduleMessagePickerMaxInterval];
    
    NSTimeInterval localCurrentDate = currentDate - [TGScheduleMessagePickerView clockOffset];
    if (currentDate != 0 && currentDate != TGMessageSendOptionsWhenOnlineDate && localCurrentDate > [minimumDate timeIntervalSince1970])
        _datePicker.date = [NSDate dateWithTimeIntervalSince1970:localCurrentDate];
    else
        _datePicker.date = defaultDate;
}

- (int32_t)selectedDate
{
    if (_formatsDate)
        return (int32_t)MAX(1.0, MIN((NSTimeInterval)INT32_MAX, floor([_datePicker.date timeIntervalSince1970] / 60.0) * 60.0));
    NSTimeInterval localDate = floor([_datePicker.date timeIntervalSince1970] / 60.0) * 60.0;
    return (int32_t)(localDate + [TGScheduleMessagePickerView clockOffset]);
}

- (void)setDeadlineTitle:(NSString *)deadlineTitle
{
    _deadlineTitle = deadlineTitle;
    _titleLabel.text = deadlineTitle;
    [self updateDoneTitle];
}

- (void)updateDoneTitle
{
    if (_deadlineTitle != nil)
    {
        [_doneButton setTitle:_deadlineTitle forState:UIControlStateNormal];
        return;
    }
    if (_formatsDate)
    {
        [_doneButton setTitle:TGLocalized(_editsFormattedDate ? @"Conversation.FormatDate.EditDate" : @"Conversation.FormatDate.AddDate") forState:UIControlStateNormal];
        return;
    }
    [_doneButton setTitle:[TGScheduleMessagePickerView actionTitleForDate:[self selectedDate] reminder:_reminder] forState:UIControlStateNormal];
}

- (void)dateChanged
{
    [self updateDoneTitle];
}

- (UIEdgeInsets)effectiveSafeAreaInset
{
    if (iosMajorVersion() >= 11 && [self respondsToSelector:NSSelectorFromString(@"safeAreaInsets")])
        return [[self valueForKey:@"safeAreaInsets"] UIEdgeInsetsValue];
    return UIEdgeInsetsZero;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    UIEdgeInsets safeAreaInset = [self effectiveSafeAreaInset];
    bool floating = TGIsPad() || size.width > TGScheduleMessagePickerMaxWidth + TGScheduleMessagePickerInset * 2.0f;
    
    CGFloat panelWidth = floating ? TGScheduleMessagePickerMaxWidth : size.width;
    CGFloat contentHeight = TGScheduleMessagePickerHeaderHeight + TGScheduleMessagePickerWheelHeight + TGScheduleMessagePickerInset + TGScheduleMessagePickerButtonHeight + TGScheduleMessagePickerInset;
    UIButton *secondaryButton = _onlineButton ?: _removeButton;
    if (secondaryButton != nil)
        contentHeight += TGScheduleMessagePickerSecondaryButtonHeight;
    CGFloat bottomInset = floating ? 0.0f : safeAreaInset.bottom;
    CGFloat panelHeight = contentHeight + bottomInset;
    
    CGFloat panelX = CGFloor((size.width - panelWidth) / 2.0f);
    CGFloat panelY = floating ? MAX(safeAreaInset.top, CGFloor((size.height - panelHeight) / 2.0f)) : size.height - panelHeight;
    _panelView.frame = CGRectMake(panelX, panelY, panelWidth, panelHeight);
    _panelView.layer.cornerRadius = floating ? 12.0f : 0.0f;
    
    CGFloat sideInset = floating ? 0.0f : MAX(safeAreaInset.left, safeAreaInset.right);
    CGFloat contentWidth = panelWidth - sideInset * 2.0f;
    
    [_cancelButton sizeToFit];
    CGFloat cancelWidth = MIN(_cancelButton.frame.size.width + 8.0f, contentWidth / 3.0f);
    bool rightToLeft = TGIsRTL();
    _cancelButton.frame = CGRectMake(rightToLeft ? sideInset + contentWidth - cancelWidth - TGScheduleMessagePickerInset + 4.0f : sideInset + TGScheduleMessagePickerInset - 4.0f, 0.0f, cancelWidth, TGScheduleMessagePickerHeaderHeight);
    _titleLabel.frame = CGRectMake(sideInset + cancelWidth + TGScheduleMessagePickerInset, 0.0f, MAX(0.0f, contentWidth - (cancelWidth + TGScheduleMessagePickerInset) * 2.0f), TGScheduleMessagePickerHeaderHeight);
    
    CGFloat separatorHeight = TGScreenPixel;
    _separatorView.frame = CGRectMake(0.0f, TGScheduleMessagePickerHeaderHeight - separatorHeight, panelWidth, separatorHeight);
    
    _datePicker.frame = CGRectMake(sideInset, TGScheduleMessagePickerHeaderHeight, contentWidth, TGScheduleMessagePickerWheelHeight);
    
    CGFloat buttonY = TGScheduleMessagePickerHeaderHeight + TGScheduleMessagePickerWheelHeight + TGScheduleMessagePickerInset;
    _doneButton.frame = CGRectMake(sideInset + TGScheduleMessagePickerInset, buttonY, contentWidth - TGScheduleMessagePickerInset * 2.0f, TGScheduleMessagePickerButtonHeight);
    if (secondaryButton != nil)
        secondaryButton.frame = CGRectMake(sideInset + TGScheduleMessagePickerInset, buttonY + TGScheduleMessagePickerButtonHeight + 6.0f, contentWidth - TGScheduleMessagePickerInset * 2.0f, TGScheduleMessagePickerSecondaryButtonHeight);
}

- (void)animateIn
{
    if (iosMajorVersion() < 4)
        return;
    
    [self layoutIfNeeded];
    CGRect panelFrame = _panelView.frame;
    self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.0f];
    _panelView.frame = CGRectOffset(panelFrame, 0.0f, self.bounds.size.height - panelFrame.origin.y);
    [UIView animateWithDuration:0.25 animations:^
    {
        self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.4f];
        _panelView.frame = panelFrame;
    }];
}

- (void)dismiss
{
    self.userInteractionEnabled = false;
    if (iosMajorVersion() >= 4)
    {
        CGRect panelFrame = _panelView.frame;
        [UIView animateWithDuration:0.2 animations:^
        {
            self.backgroundColor = [UIColor colorWithWhite:0.0f alpha:0.0f];
            _panelView.frame = CGRectOffset(panelFrame, 0.0f, self.bounds.size.height - panelFrame.origin.y);
        } completion:^(__unused BOOL finished)
        {
            [self removeFromSuperview];
        }];
    }
    else
        [self removeFromSuperview];
}

- (void)completeWithDate:(int32_t)date
{
    if (_completed)
        return;
    _completed = true;
    
    void (^completion)(int32_t) = self.completion;
    self.completion = nil;
    [self dismiss];
    if (completion != nil)
        completion(date);
}

- (void)cancelPressed
{
    if (_completed)
        return;
    _completed = true;
    self.completion = nil;
    [self dismiss];
}

- (void)shakePicker
{
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    animation.values = @[@0.0f, @(-8.0f), @8.0f, @(-5.0f), @5.0f, @0.0f];
    animation.duration = 0.35;
    [_datePicker.layer addAnimation:animation forKey:@"shake"];
}

- (void)donePressed
{
    if (!_formatsDate && [_datePicker.date timeIntervalSince1970] < [[NSDate date] timeIntervalSince1970])
    {
        [self resetDateLimitsWithCurrentDate:0];
        [self updateDoneTitle];
        [self shakePicker];
        return;
    }
    [self completeWithDate:[self selectedDate]];
}

- (void)removePressed
{
    [self completeWithDate:0];
}

- (void)onlinePressed
{
    [self completeWithDate:TGMessageSendOptionsWhenOnlineDate];
}

@end
