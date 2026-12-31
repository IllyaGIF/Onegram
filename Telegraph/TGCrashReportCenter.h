#import <UIKit/UIKit.h>

@class SSignal;

@interface TGCrashReportCenter : NSObject

+ (bool)reportsEnabled;
+ (void)setReportsEnabled:(bool)enabled;
+ (NSString *)pendingReportPath;
+ (void)startMonitoring;
+ (void)prepareForExpectedTermination;
+ (void)recordTouchesInEvent:(UIEvent *)event;
+ (void)recordAction:(SEL)action target:(id)target sender:(id)sender;

+ (void)archiveDidFinish;
+ (void)mainInterfaceDidAppear;

+ (int64_t)developerUserId;
+ (SSignal *)developerUser;
+ (SSignal *)sendText:(NSString *)text fileName:(NSString *)fileName;

@end
