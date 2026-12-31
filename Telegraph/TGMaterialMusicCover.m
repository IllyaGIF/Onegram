#import "TGMaterialMusicCover.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMaterialColors.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGPresentation.h"

const CGFloat TGMaterialMusicCoverSide = 40.0f;

static const CGFloat TGMaterialMusicCoverRadius = 10.0f;
static const NSUInteger TGMaterialMusicCoverLimit = 16;

@implementation TGMaterialMusicCover
{
    UIColor *_seedColor;
}

+ (NSCache *)covers
{
    static NSCache *covers = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        covers = [[NSCache alloc] init];
        covers.countLimit = TGMaterialMusicCoverLimit;
    });
    return covers;
}

+ (NSMutableDictionary *)disposables
{
    static NSMutableDictionary *disposables = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        disposables = [[NSMutableDictionary alloc] init];
    });
    return disposables;
}

+ (NSMutableDictionary *)waitingBlocks
{
    static NSMutableDictionary *waitingBlocks = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        waitingBlocks = [[NSMutableDictionary alloc] init];
    });
    return waitingBlocks;
}

+ (NSMutableSet *)unavailableKeys
{
    static NSMutableSet *unavailableKeys = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        unavailableKeys = [[NSMutableSet alloc] init];
    });
    return unavailableKeys;
}

+ (void)finishRequestForKey:(NSNumber *)key cover:(TGMaterialMusicCover *)cover
{
    NSArray *blocks = [self waitingBlocks][key];
    [[self waitingBlocks] removeObjectForKey:key];
    [[self disposables] removeObjectForKey:key];
    if (cover == nil)
    {
        [[self unavailableKeys] addObject:key];
        return;
    }
    [[self covers] setObject:cover forKey:key];
    for (void (^block)(void) in blocks)
        block();
}

+ (TGMaterialMusicCover *)coverForDocument:(TGDocumentMediaAttachment *)document loaded:(void (^)(void))loaded
{
    if (document == nil)
        return nil;
    NSNumber *key = @(document.documentId);
    TGMaterialMusicCover *cover = [[self covers] objectForKey:key];
    if (cover != nil || [[self unavailableKeys] containsObject:key])
        return cover;
    if ([self waitingBlocks][key] != nil)
    {
        [[self waitingBlocks][key] addObject:[loaded copy]];
        return nil;
    }

    [self waitingBlocks][key] = [[NSMutableArray alloc] initWithObjects:[loaded copy], nil];
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    [self disposables][key] = disposable;
    __block bool received = false;
    [disposable setDisposable:[[[TGMusicPlayerItemSignals albumArtForDocument:document messageId:0 thumbnail:true] deliverOn:[SQueue mainQueue]] startWithNext:^(id image)
    {
        if (![image isKindOfClass:[UIImage class]])
            return;
        received = true;
        [TGMaterialColors loadSeedsForImage:image completion:^(NSArray *seeds)
        {
            TGMaterialMusicCover *loadedCover = [[TGMaterialMusicCover alloc] initWithArtwork:image seedColor:seeds.count != 0 ? seeds[0] : nil];
            [self finishRequestForKey:key cover:loadedCover];
        }];
    } error:^(__unused id error)
    {
        if (!received)
            [self finishRequestForKey:key cover:nil];
    } completed:^
    {
        if (!received)
            [self finishRequestForKey:key cover:nil];
    }]];
    return nil;
}

- (instancetype)initWithArtwork:(UIImage *)artwork seedColor:(UIColor *)seedColor
{
    self = [super init];
    if (self != nil)
    {
        _seedColor = seedColor;
        CGFloat side = TGMaterialMusicCoverSide;
        CGFloat scale = side / MAX(1.0f, MIN(artwork.size.width, artwork.size.height));
        CGSize size = CGSizeMake(artwork.size.width * scale, artwork.size.height * scale);
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, side, side) cornerRadius:TGMaterialMusicCoverRadius] addClip];
        [artwork drawInRect:CGRectMake((side - size.width) / 2.0f, (side - size.height) / 2.0f, size.width, size.height)];
        _image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    return self;
}

- (TGPresentationPallete *)pallete
{
    TGPresentationPallete *basePallete = [TGPresentation current].pallete;
    TGPresentationPallete *pallete = [TGMaterialColors palleteWithSeedColor:_seedColor basePallete:basePallete];
    return pallete == basePallete ? nil : pallete;
}

@end
