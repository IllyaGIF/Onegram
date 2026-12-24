#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@interface TGPeerColorOption : NSObject

@property (nonatomic, readonly) int32_t colorId;
@property (nonatomic, readonly) bool hidden;
@property (nonatomic, strong, readonly) NSArray *colors;
@property (nonatomic, strong, readonly) NSArray *darkColors;
@property (nonatomic, readonly) int32_t channelMinLevel;
@property (nonatomic, readonly) int32_t groupMinLevel;

- (instancetype)initWithColorId:(int32_t)colorId hidden:(bool)hidden colors:(NSArray *)colors darkColors:(NSArray *)darkColors channelMinLevel:(int32_t)channelMinLevel groupMinLevel:(int32_t)groupMinLevel;

- (NSArray *)colorsForDark:(bool)dark;
- (int32_t)minLevelForBroadcast:(bool)broadcast;

@end

@interface TGPeerAppearanceSignals : NSObject

+ (SSignal *)nameColors;
+ (SSignal *)profileColors;
+ (SSignal *)channelDefaultEmojiStatusIds;

@end
