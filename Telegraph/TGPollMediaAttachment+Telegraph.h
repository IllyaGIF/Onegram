#import "TGPollMediaAttachment.h"

#import "TL/TLMetaScheme.h"

@interface TGPollMediaAttachment (Telegraph)
+ (int64_t)peerIdWithTelegraphPeer:(TLPeer *)peer;

+ (TGPollMediaAttachment *)pollWithTelegraphPoll:(OGTLPollValue *)poll results:(OGTLPollResultsValue *)results;
+ (TGPollMediaAttachment *)pollWithTelegraphPoll:(OGTLPollValue *)poll results:(OGTLPollResultsValue *)results attachedMedia:(id)attachedMedia;
+ (TGPollResults *)pollResultsWithTelegraphResults:(OGTLPollResultsValue *)results;
+ (TGMediaAttachment *)pollMediaWithTelegraphMedia:(id)media;

- (OGTLPollValue *)telegraphPollForClosing;

@end
