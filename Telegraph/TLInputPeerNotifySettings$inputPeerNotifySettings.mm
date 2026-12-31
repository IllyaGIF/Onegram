#import "TLInputPeerNotifySettings$inputPeerNotifySettings.h"

#import "TLMetaClassStore.h"

static void TLWriteNotificationSound(NSOutputStream *os, NSString *sound, NSString *title, int64_t ringtoneId)
{
    if (ringtoneId != 0)
    {
        [os writeInt32:(int32_t)0xff6c8049];
        [os writeInt64:ringtoneId];
    }
    else if ([sound isEqualToString:@"default"])
        [os writeInt32:(int32_t)0x97e8bebe];
    else if (sound.length == 0)
        [os writeInt32:(int32_t)0x6f0c34df];
    else
    {
        [os writeInt32:(int32_t)0x830b9ae4];
        [os writeString:title.length != 0 ? title : sound];
        [os writeString:sound];
    }
}

@implementation TLInputPeerNotifySettings$inputPeerNotifySettings

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xcacb6ae2;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (void)TLserialize:(NSOutputStream *)__unused os
{
    [os writeInt32:self.flags];
    
    if (self.flags & (1 << 0)) {
        [os writeInt32:self.showPreviews ? TL_BOOL_TRUE_CONSTRUCTOR : TL_BOOL_FALSE_CONSTRUCTOR];
    }
    
    if (self.flags & (1 << 1)) {
        [os writeInt32:self.silent ? TL_BOOL_TRUE_CONSTRUCTOR : TL_BOOL_FALSE_CONSTRUCTOR];
    }
    
    if (self.flags & (1 << 2)) {
        [os writeInt32:self.mute_until];
    }
    
    if (self.flags & (1 << 3))
        TLWriteNotificationSound(os, self.sound, self.soundTitle, self.soundRingtoneId);
    
    if (self.flags & (1 << 6))
        [os writeInt32:self.storiesMuted ? TL_BOOL_TRUE_CONSTRUCTOR : TL_BOOL_FALSE_CONSTRUCTOR];
    
    if (self.flags & (1 << 7))
        [os writeInt32:self.storiesHideSender ? TL_BOOL_TRUE_CONSTRUCTOR : TL_BOOL_FALSE_CONSTRUCTOR];
    
    if (self.flags & (1 << 8))
        TLWriteNotificationSound(os, self.storiesSound, nil, self.storiesSoundRingtoneId);
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)__unused is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    return nil;
}

@end
