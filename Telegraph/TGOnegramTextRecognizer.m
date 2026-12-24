#import "TGOnegramTextRecognizer.h"

#import <dlfcn.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@protocol TGOnegramVisionTextRequest <NSObject>
- (id)initWithCompletionHandler:(id)completionHandler;
- (void)setRecognitionLevel:(NSInteger)recognitionLevel;
- (void)setUsesLanguageCorrection:(BOOL)usesLanguageCorrection;
- (void)setAutomaticallyDetectsLanguage:(BOOL)automaticallyDetectsLanguage;
- (void)setRecognitionLanguages:(NSArray *)recognitionLanguages;
- (NSArray *)supportedRecognitionLanguagesAndReturnError:(NSError **)error;
- (NSArray *)results;
@end

@protocol TGOnegramVisionImageHandler <NSObject>
- (id)initWithCGImage:(CGImageRef)image options:(NSDictionary *)options;
- (BOOL)performRequests:(NSArray *)requests error:(NSError **)error;
@end

@protocol TGOnegramVisionTextObservation <NSObject>
- (NSArray *)topCandidates:(NSUInteger)maxCandidateCount;
@end

@protocol TGOnegramVisionRecognizedText <NSObject>
- (NSString *)string;
@end

static NSString *const TGOnegramTextRecognizerErrorDomain = @"TGOnegramTextRecognizer";

@implementation TGOnegramTextRecognizer

+ (void)loadFramework
{
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (iosMajorVersion() >= 13)
            dlopen("/System/Library/Frameworks/Vision.framework/Vision", RTLD_LAZY);
    });
}

+ (bool)available
{
    if (iosMajorVersion() < 13)
        return false;
    [self loadFramework];
    return NSClassFromString(@"VNRecognizeTextRequest") != Nil && NSClassFromString(@"VNImageRequestHandler") != Nil;
}

+ (NSArray *)preferredLanguagesForRequest:(id<TGOnegramVisionTextRequest>)request
{
    if (![request respondsToSelector:@selector(supportedRecognitionLanguagesAndReturnError:)])
        return nil;
    NSArray *supported = [request supportedRecognitionLanguagesAndReturnError:NULL];
    if (supported.count == 0)
        return nil;
    NSMutableArray *languages = [[NSMutableArray alloc] init];
    for (NSString *preferred in [NSLocale preferredLanguages])
    {
        NSString *prefix = [[preferred componentsSeparatedByString:@"-"] objectAtIndex:0];
        for (NSString *candidate in supported)
        {
            if (([candidate isEqualToString:preferred] || [candidate hasPrefix:[prefix stringByAppendingString:@"-"]] || [candidate isEqualToString:prefix]) && ![languages containsObject:candidate])
                [languages addObject:candidate];
        }
    }
    for (NSString *candidate in supported)
    {
        if ([candidate hasPrefix:@"en"] && ![languages containsObject:candidate])
        {
            [languages addObject:candidate];
            break;
        }
    }
    return languages.count == 0 ? nil : languages;
}

+ (NSString *)recognizeImage:(UIImage *)image error:(NSError **)error
{
    Class requestClass = NSClassFromString(@"VNRecognizeTextRequest");
    Class handlerClass = NSClassFromString(@"VNImageRequestHandler");
    if (requestClass == Nil || handlerClass == Nil || image.CGImage == NULL)
    {
        if (error != NULL)
            *error = [NSError errorWithDomain:TGOnegramTextRecognizerErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: TGLocalized(@"OnegramOCR.Unavailable")}];
        return nil;
    }
    id<TGOnegramVisionTextRequest> request = [(id<TGOnegramVisionTextRequest>)[requestClass alloc] initWithCompletionHandler:nil];
    [request setRecognitionLevel:0];
    [request setUsesLanguageCorrection:true];
    if ([request respondsToSelector:@selector(setAutomaticallyDetectsLanguage:)])
        [request setAutomaticallyDetectsLanguage:true];
    NSArray *languages = [self preferredLanguagesForRequest:request];
    if (languages != nil)
        [request setRecognitionLanguages:languages];
    id<TGOnegramVisionImageHandler> handler = [(id<TGOnegramVisionImageHandler>)[handlerClass alloc] initWithCGImage:image.CGImage options:@{}];
    NSError *performError = nil;
    if (![handler performRequests:@[request] error:&performError])
    {
        if (error != NULL)
            *error = performError ?: [NSError errorWithDomain:TGOnegramTextRecognizerErrorDomain code:2 userInfo:nil];
        return nil;
    }
    NSMutableArray *lines = [[NSMutableArray alloc] init];
    for (id<TGOnegramVisionTextObservation> observation in [request results])
    {
        if (![observation respondsToSelector:@selector(topCandidates:)])
            continue;
        NSArray *candidates = [observation topCandidates:1];
        id<TGOnegramVisionRecognizedText> candidate = candidates.count != 0 ? candidates[0] : nil;
        NSString *string = [candidate respondsToSelector:@selector(string)] ? [candidate string] : nil;
        if (string.length != 0)
            [lines addObject:string];
    }
    return [lines componentsJoinedByString:@"\n"];
}

+ (SSignal *)recognizeTextInImage:(UIImage *)image
{
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^
        {
            [self loadFramework];
            NSError *error = nil;
            NSString *text = [self recognizeImage:image error:&error];
            TGDispatchOnMainThread(^
            {
                if (text != nil)
                {
                    [subscriber putNext:text];
                    [subscriber putCompletion];
                }
                else
                    [subscriber putError:error ?: [NSError errorWithDomain:TGOnegramTextRecognizerErrorDomain code:3 userInfo:nil]];
            });
        });
        return nil;
    }];
}

@end
