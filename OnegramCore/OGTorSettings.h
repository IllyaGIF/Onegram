#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, OGTorBridgeMode) {
    OGTorBridgeModeAutomatic,
    OGTorBridgeModeCustom
};

extern NSString * const OGTorSettingsDidChangeNotification;

@interface OGTorSettings : NSObject
+ (OGTorBridgeMode)bridgeMode;
+ (void)setBridgeMode:(OGTorBridgeMode)mode;
+ (BOOL)concealsTor;
+ (void)setConcealsTor:(BOOL)conceals;
+ (NSString *)exitCountry;
+ (void)setExitCountry:(NSString *)country;
+ (NSArray *)exitCountries;
+ (NSString *)entryNodes;
+ (BOOL)setEntryNodes:(NSString *)nodes;
+ (NSString *)excludedNodes;
+ (BOOL)setExcludedNodes:(NSString *)nodes;
+ (BOOL)strictNodes;
+ (void)setStrictNodes:(BOOL)strict;
+ (BOOL)isolatesDestinations;
+ (void)setIsolatesDestinations:(BOOL)isolates;
+ (NSString *)advancedOptions;
+ (BOOL)setAdvancedOptions:(NSString *)text invalidLine:(NSUInteger *)line;
+ (void)scheduleCacheClearing;
+ (BOOL)takeCacheClearing;
+ (NSArray *)advancedOptionPairs;
+ (NSString *)quoted:(NSString *)value;
+ (NSString *)configurationUsingBridges:(BOOL)bridges;
@end
