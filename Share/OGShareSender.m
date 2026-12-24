#import "OGShareSender.h"
#import "OGShareItem.h"

#import "../OnegramExtensions/OGExtensionMedia.h"
#import "../OnegramExtensions/OGExtensionSession.h"

static const NSUInteger OGShareTextLimit = 4096;

static NSArray *OGShareTextParts(NSString *text)
{
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    NSString *remaining = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    while (remaining.length > OGShareTextLimit)
    {
        NSUInteger end = [remaining rangeOfComposedCharacterSequenceAtIndex:OGShareTextLimit].location;
        [parts addObject:[remaining substringToIndex:end]];
        remaining = [remaining substringFromIndex:end];
    }
    if (remaining.length != 0)
        [parts addObject:remaining];
    return parts;
}

@implementation OGShareSender
{
    OGExtensionSession *_session;
    NSArray *_peers;
    NSMutableArray *_queue;
    NSUInteger _stepCount;
    NSUInteger _completedSteps;
    bool _isFinished;
}

- (instancetype)initWithAccount:(OGExtensionAccount *)account items:(NSArray *)items comment:(NSString *)comment peers:(NSArray *)peers
{
    self = [super init];
    if (self != nil)
    {
        _session = [[OGExtensionSession alloc] initWithAccount:account];
        _peers = peers;
        _queue = [OGShareTextParts(comment) mutableCopy];
        for (OGShareItem *item in items)
        {
            if (item.text != nil)
                [_queue addObjectsFromArray:OGShareTextParts(item.text)];
            else
                [_queue addObject:item];
        }
        _stepCount = _queue.count;
    }
    return self;
}

- (void)start
{
    [self performNextStep];
}

- (void)cancel
{
    _isFinished = true;
    _progress = nil;
    _completion = nil;
    [_session stop];
}

- (void)finishWithError:(NSError *)error
{
    if (_isFinished)
        return;
    void (^completion)(NSError *) = _completion;
    [self cancel];
    if (completion != nil)
        completion(error);
}

- (void)reportStepProgress:(float)stepProgress
{
    if (_progress != nil && _stepCount != 0)
        _progress(((float)_completedSteps + stepProgress) / (float)_stepCount);
}

- (void)performNextStep
{
    if (_isFinished)
        return;
    if (_queue.count == 0)
    {
        [self finishWithError:nil];
        return;
    }
    id step = _queue[0];
    [_queue removeObjectAtIndex:0];
    if ([step isKindOfClass:[OGShareItem class]])
        [self sendItem:step];
    else
        [self sendText:step];
}

- (void)completeStepWithError:(NSError *)error
{
    if (error != nil)
    {
        [self finishWithError:error];
        return;
    }
    _completedSteps++;
    [self reportStepProgress:0.0f];
    [self performNextStep];
}

- (void)sendToPeers:(void (^)(OGExtensionPeer *peer, void (^completion)(NSError *error)))send
{
    __block NSUInteger remaining = _peers.count;
    __block NSError *firstError = nil;
    for (OGExtensionPeer *peer in _peers)
    {
        send(peer, ^(NSError *error)
        {
            if (firstError == nil)
                firstError = error;
            remaining--;
            if (remaining == 0)
                [self completeStepWithError:firstError];
        });
    }
}

- (void)sendText:(NSString *)text
{
    [self sendToPeers:^(OGExtensionPeer *peer, void (^completion)(NSError *))
    {
        [self->_session sendText:text toPeer:peer completion:completion];
    }];
}

- (void)sendItem:(OGShareItem *)item
{
    [item prepareMediaWithCompletion:^(OGSharePreparedMedia *media)
    {
        if (self->_isFinished)
            return;
        if (media == nil)
        {
            [self finishWithError:[NSError errorWithDomain:OGExtensionErrorDomain code:OGExtensionErrorFileUnreadable userInfo:nil]];
            return;
        }
        if (media.thumbnailPath == nil)
        {
            [self uploadMedia:media inputThumbnail:nil];
            return;
        }
        [self->_session uploadFileAtPath:media.thumbnailPath fileName:media.thumbnailPath.lastPathComponent progress:nil completion:^(NSData *inputFile, NSError *error)
        {
            if (error != nil)
                [self finishWithError:error];
            else
                [self uploadMedia:media inputThumbnail:inputFile];
        }];
    }];
}

- (void)uploadMedia:(OGSharePreparedMedia *)media inputThumbnail:(NSData *)inputThumbnail
{
    if (_isFinished)
        return;
    [_session uploadFileAtPath:media.path fileName:media.fileName progress:^(float progress)
    {
        [self reportStepProgress:progress];
    } completion:^(NSData *inputFile, NSError *error)
    {
        if (self->_isFinished)
            return;
        if (error != nil)
        {
            [self finishWithError:error];
            return;
        }
        NSData *inputMedia = media.isPhoto ? OGExtensionPhotoMedia(inputFile) : OGExtensionDocumentMedia(inputFile, inputThumbnail, media.mimeType, media.attributes);
        [self sendToPeers:^(OGExtensionPeer *peer, void (^completion)(NSError *))
        {
            [self->_session sendMedia:inputMedia toPeer:peer completion:completion];
        }];
    }];
}

@end
