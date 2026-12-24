#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGDocumentMediaAttachment;

extern const NSInteger TGBusinessMinutesPerDay;
extern const NSInteger TGBusinessMinutesPerWeek;

typedef enum {
    TGBusinessDayStateClosed = 0,
    TGBusinessDayStateOpen = 1,
    TGBusinessDayStateIntervals = 2
} TGBusinessDayState;

@interface TGBusinessDayInterval : NSObject

@property (nonatomic, readonly) NSInteger startMinute;
@property (nonatomic, readonly) NSInteger endMinute;

@end

@interface TGBusinessDaySchedule : NSObject

@property (nonatomic, readonly) TGBusinessDayState state;
@property (nonatomic, strong, readonly) NSArray *intervals;

@end

@interface TGBusinessWorkHours : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSString *timezoneId;
@property (nonatomic, strong, readonly) NSArray *weeklyOpenMinutes;

- (instancetype)initWithTimezoneId:(NSString *)timezoneId weeklyOpenMinutes:(NSArray *)weeklyOpenMinutes;

- (bool)isAlwaysOpen;
- (bool)isOpenAtWeekMinute:(NSInteger)weekMinute;
- (NSInteger)minutesUntilOpenFromWeekMinute:(NSInteger)weekMinute;
- (NSArray *)weekScheduleWithOffsetMinutes:(NSInteger)offsetMinutes;

+ (NSInteger)weekMinuteForTimestamp:(NSTimeInterval)timestamp utcOffset:(NSInteger)utcOffset;

@end

@interface TGBusinessLocation : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, readonly) bool hasCoordinate;
@property (nonatomic, readonly) double latitude;
@property (nonatomic, readonly) double longitude;

- (instancetype)initWithAddress:(NSString *)address hasCoordinate:(bool)hasCoordinate latitude:(double)latitude longitude:(double)longitude;

@end

@interface TGBusinessIntro : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) TGDocumentMediaAttachment *sticker;

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text sticker:(TGDocumentMediaAttachment *)sticker;

@end

@interface TGBusinessInfo : NSObject <PSCoding>

@property (nonatomic, strong, readonly) TGBusinessWorkHours *workHours;
@property (nonatomic, strong, readonly) TGBusinessLocation *location;
@property (nonatomic, strong, readonly) TGBusinessIntro *intro;

- (instancetype)initWithWorkHours:(TGBusinessWorkHours *)workHours location:(TGBusinessLocation *)location intro:(TGBusinessIntro *)intro;

+ (TGBusinessInfo *)businessInfoWithWorkHoursDesc:(id)workHoursDesc locationDesc:(id)locationDesc introDesc:(id)introDesc;

@end
