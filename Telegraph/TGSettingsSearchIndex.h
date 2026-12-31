#import <UIKit/UIKit.h>

@interface TGSettingsSearchEntry : NSObject

@property (nonatomic, strong, readonly) NSString *identifier;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *path;

- (void)openFromController:(UIViewController *)controller;

@end

@interface TGSettingsSearchIndex : NSObject

@property (nonatomic, copy) void (^updated)(void);
@property (nonatomic, readonly) bool isComplete;

- (void)startLoading;
- (NSArray *)entriesMatchingQuery:(NSString *)query;

- (NSArray *)recentEntries;
- (void)addRecentEntry:(TGSettingsSearchEntry *)entry;
- (void)clearRecentEntries;

@end
