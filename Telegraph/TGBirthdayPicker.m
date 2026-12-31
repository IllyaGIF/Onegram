#import "TGBirthdayPicker.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGCustomAlertView.h"

static const NSInteger TGBirthdayOldestAge = 150;
static const NSInteger TGBirthdayLeapYear = 2000;
static const CGFloat TGBirthdayPickerWidth = 250.0f;
static const CGFloat TGBirthdayPickerHeight = 162.0f;

typedef enum {
    TGBirthdayComponentDay = 0,
    TGBirthdayComponentMonth = 1,
    TGBirthdayComponentYear = 2,
    TGBirthdayComponentCount = 3
} TGBirthdayComponent;

@interface TGBirthdayPicker () <UIPickerViewDataSource, UIPickerViewDelegate>
{
    UIView *_containerView;
    UIPickerView *_pickerView;
    NSArray *_monthTitles;
    NSDateComponents *_today;
}

@end

@implementation TGBirthdayPicker

+ (void)presentWithCompletion:(void (^)(int32_t day, int32_t month, int32_t year))completion
{
    [self presentWithDay:0 month:0 year:0 completion:completion];
}

+ (void)presentWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year completion:(void (^)(int32_t day, int32_t month, int32_t year))completion
{
    TGBirthdayPicker *picker = [[TGBirthdayPicker alloc] init];
    if (day > 0 && month > 0)
        [picker selectDay:day month:month year:year];
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Privacy.Birthday") customView:[picker containerView] cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Done") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed && completion != nil)
            completion([picker selectedDay], [picker selectedMonth], [picker selectedYear]);
    } disableKeyboardWorkaround:true];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _today = [[[NSCalendar alloc] initWithCalendarIdentifier:NSGregorianCalendar] components:NSDayCalendarUnit | NSMonthCalendarUnit | NSYearCalendarUnit fromDate:[NSDate date]];
        _monthTitles = @[TGLocalized(@"Month.GenJanuary"), TGLocalized(@"Month.GenFebruary"), TGLocalized(@"Month.GenMarch"), TGLocalized(@"Month.GenApril"), TGLocalized(@"Month.GenMay"), TGLocalized(@"Month.GenJune"), TGLocalized(@"Month.GenJuly"), TGLocalized(@"Month.GenAugust"), TGLocalized(@"Month.GenSeptember"), TGLocalized(@"Month.GenOctober"), TGLocalized(@"Month.GenNovember"), TGLocalized(@"Month.GenDecember")];

        _containerView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGBirthdayPickerWidth, TGBirthdayPickerHeight)];
        _containerView.clipsToBounds = true;
        _pickerView = [[UIPickerView alloc] initWithFrame:_containerView.bounds];
        _pickerView.dataSource = self;
        _pickerView.delegate = self;
        _pickerView.showsSelectionIndicator = true;
        [_containerView addSubview:_pickerView];
        [_pickerView selectRow:_today.day - 1 inComponent:TGBirthdayComponentDay animated:false];
        [_pickerView selectRow:_today.month - 1 inComponent:TGBirthdayComponentMonth animated:false];
        [_pickerView selectRow:[self yearCount] inComponent:TGBirthdayComponentYear animated:false];
    }
    return self;
}

- (void)dealloc
{
    _pickerView.dataSource = nil;
    _pickerView.delegate = nil;
}

- (void)selectDay:(int32_t)day month:(int32_t)month year:(int32_t)year
{
    NSInteger oldestYear = _today.year - TGBirthdayOldestAge;
    NSInteger yearRow = year < oldestYear || year > _today.year ? [self yearCount] : year - oldestYear;
    [_pickerView selectRow:yearRow inComponent:TGBirthdayComponentYear animated:false];
    [_pickerView selectRow:MIN(month, 12) - 1 inComponent:TGBirthdayComponentMonth animated:false];
    [_pickerView reloadComponent:TGBirthdayComponentDay];
    [_pickerView selectRow:MIN(day, [self dayCount]) - 1 inComponent:TGBirthdayComponentDay animated:false];
}

- (UIView *)containerView
{
    return _containerView;
}

- (NSInteger)yearCount
{
    return TGBirthdayOldestAge + 1;
}

- (int32_t)selectedDay
{
    return (int32_t)MIN([_pickerView selectedRowInComponent:TGBirthdayComponentDay] + 1, [self dayCount]);
}

- (int32_t)selectedMonth
{
    return (int32_t)[_pickerView selectedRowInComponent:TGBirthdayComponentMonth] + 1;
}

- (int32_t)selectedYear
{
    NSInteger row = [_pickerView selectedRowInComponent:TGBirthdayComponentYear];
    return row >= [self yearCount] ? 0 : (int32_t)(_today.year - TGBirthdayOldestAge + row);
}

- (NSInteger)dayCount
{
    NSInteger month = [self selectedMonth];
    NSInteger year = [self selectedYear] == 0 ? TGBirthdayLeapYear : [self selectedYear];
    if (month == 2)
        return ((year % 4 == 0 && year % 100 != 0) || year % 400 == 0) ? 29 : 28;
    return month == 4 || month == 6 || month == 9 || month == 11 ? 30 : 31;
}

- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)__unused pickerView
{
    return TGBirthdayComponentCount;
}

- (NSInteger)pickerView:(UIPickerView *)__unused pickerView numberOfRowsInComponent:(NSInteger)component
{
    if (component == TGBirthdayComponentDay)
        return _pickerView == nil ? 31 : [self dayCount];
    return component == TGBirthdayComponentMonth ? (NSInteger)_monthTitles.count : [self yearCount] + 1;
}

- (CGFloat)pickerView:(UIPickerView *)__unused pickerView widthForComponent:(NSInteger)component
{
    if (component == TGBirthdayComponentDay)
        return 45.0f;
    return component == TGBirthdayComponentMonth ? 120.0f : 65.0f;
}

- (NSString *)titleForRow:(NSInteger)row component:(NSInteger)component
{
    if (component == TGBirthdayComponentDay)
        return [[NSString alloc] initWithFormat:@"%d", (int)row + 1];
    if (component == TGBirthdayComponentMonth)
        return _monthTitles[(NSUInteger)row];
    return row >= [self yearCount] ? @"—" : [[NSString alloc] initWithFormat:@"%d", (int)(_today.year - TGBirthdayOldestAge + row)];
}

- (UIView *)pickerView:(UIPickerView *)__unused pickerView viewForRow:(NSInteger)row forComponent:(NSInteger)component reusingView:(UIView *)view
{
    UILabel *label = [view isKindOfClass:[UILabel class]] ? (UILabel *)view : [[UILabel alloc] init];
    label.backgroundColor = [UIColor clearColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.font = TGSystemFontOfSize(17.0f);
    label.textColor = iosMajorVersion() >= 7 ? TGPresentation.current.pallete.menuTextColor : [UIColor blackColor];
    label.text = [self titleForRow:row component:component];
    CGFloat width = [self pickerView:_pickerView widthForComponent:component];
    label.frame = CGRectMake(0.0f, 0.0f, width - 8.0f, 32.0f);
    label.adjustsFontSizeToFitWidth = true;
    return label;
}

- (void)clampToToday
{
    if ([self selectedYear] != _today.year)
        return;
    bool isFuture = [self selectedMonth] > _today.month || ([self selectedMonth] == _today.month && [self selectedDay] > _today.day);
    if (!isFuture)
        return;
    [_pickerView selectRow:_today.month - 1 inComponent:TGBirthdayComponentMonth animated:true];
    [_pickerView selectRow:_today.day - 1 inComponent:TGBirthdayComponentDay animated:true];
}

- (void)pickerView:(UIPickerView *)pickerView didSelectRow:(NSInteger)__unused row inComponent:(NSInteger)component
{
    [self clampToToday];
    if (component != TGBirthdayComponentDay)
        [pickerView reloadComponent:TGBirthdayComponentDay];
}

@end
