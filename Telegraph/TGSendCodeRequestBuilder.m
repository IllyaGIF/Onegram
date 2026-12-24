#import "TGSendCodeRequestBuilder.h"

#import "TGTelegraph.h"

#import "TGSchema.h"

#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"
#import "../submodules/LegacyComponents/LegacyComponents/SGraphObjectNode.h"

#import "TGTelegramNetworking.h"

#import "TGTimer.h"
#import "TGTermsOfService.h"

#import "TLauth_SentCode$auth_sentCode.h"

@interface TGSendCodeRequestBuilder ()
{
    NSString *_phone;
    NSString *_phoneHash;
    int _networkTimeoutCount;
}

@property (nonatomic, strong) TGTimer *timer;
@property (nonatomic) bool sendingCall;

@end

@implementation TGSendCodeRequestBuilder

- (void)completeActionWithResult:(id)result
{
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        TGTimer *timer = _timer;
        _timer = nil;
        [ActionStageInstance() actionCompleted:self.path result:result];
        if (timer != nil)
            [timer invalidate];
    }];
}

- (void)failActionWithReason:(int)reason
{
    [ActionStageInstance() dispatchOnStageQueue:^
    {
        TGTimer *timer = _timer;
        _timer = nil;
        [ActionStageInstance() actionFailed:self.path reason:reason];
        if (timer != nil)
            [timer invalidate];
    }];
}

@synthesize actionHandle = _actionHandle;

@synthesize timer = _timer;
@synthesize sendingCall = _sendingCall;

+ (NSString *)genericPath
{
    return @"/tg/service/auth/sendCode/@";
}

- (id)initWithPath:(NSString *)path
{
    self = [super initWithPath:path];
    if (self != nil)
    {
        _actionHandle = [[ASHandle alloc] initWithDelegate:self];
        self.cancelTimeout = 0;
    }
    return self;
}

- (void)dealloc
{
    if (_timer != nil)
    {
        [_timer invalidate];
        _timer = nil;
    }
    
    [_actionHandle reset];
}

- (void)execute:(NSDictionary *)options
{
    _phone = [options objectForKey:@"phoneNumber"];
    _phoneHash = [options objectForKey:@"phoneHash"];
    _networkTimeoutCount = 0;
    
    if ([[options objectForKey:@"requestCall"] boolValue])
    {
        _sendingCall = true;
        self.cancelToken = [TGTelegraphInstance doSendPhoneCall:_phone phoneHash:[options objectForKey:@"phoneHash"] requestBuilder:self];
    }
    else
    {
        if ([[TGTelegramNetworking instance] isConnecting] && ![[TGTelegramNetworking instance] isNetworkAvailable])
        {
            TGLog(@"AUTH sendCode reachability unavailable, trying transport anyway");
            [[TGTelegramNetworking instance] resume];
            [[TGTelegramNetworking instance] wakeUpWithCompletion:^{
                TGLog(@"AUTH sendCode wake from stale reachability");
            }];
        }

        ASHandle *actionHandle = _actionHandle;
        _timer = [[TGTimer alloc] initWithTimeout:15.0 repeat:false completion:^
        {
            [actionHandle requestAction:@"networkTimeout" options:nil];
        } queue:[ActionStageInstance() globalStageDispatchQueue]];
        [_timer start];
        
        if ([options[@"requestSms"] boolValue])
        {
            self.cancelToken = [TGTelegraphInstance doSendConfirmationSms:_phone phoneHash:_phoneHash requestBuilder:self];
        }
        else
            self.cancelToken = [TGTelegraphInstance doSendConfirmationCode:_phone requestBuilder:self];
    }
}

- (void)sendCodeRequestSuccess:(TLauth_SentCode$auth_sentCode *)sendCode
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    
    if ([sendCode.type isKindOfClass:[TLauth_SentCodeType$auth_sentCodeTypeApp class]]) {
        [dict setObject:sendCode.phone_code_hash forKey:@"phoneCodeHash"];
        [dict setObject:[NSNumber numberWithBool:sendCode.phone_registered] forKey:@"phoneRegistered"];
        dict[@"callTimeout"] = @(sendCode.timeout);
        dict[@"phoneCodeLength"] = @(sendCode.codeLength);
        dict[@"messageSentToTelegram"] = @true;
    } else {
        [dict setObject:sendCode.phone_code_hash forKey:@"phoneCodeHash"];
        [dict setObject:[NSNumber numberWithBool:sendCode.phone_registered] forKey:@"phoneRegistered"];
        dict[@"callTimeout"] = @(sendCode.timeout);
        dict[@"phoneCodeLength"] = @(sendCode.codeLength);
        if ([sendCode.type isKindOfClass:[TLauth_SentCodeType$auth_sentCodeTypeCall class]]) {
            dict[@"messageSentViaPhone"] = @true;
        }
    }
    
    if (sendCode.terms_of_service != nil)
    {
        TGTermsOfService *tos = [[TGTermsOfService alloc] initWithTL:sendCode.terms_of_service];
        if (tos != nil)
            dict[@"termsOfService"] = tos;
    }
    [self completeActionWithResult:[[SGraphObjectNode alloc] initWithObject:dict]];
}

- (void)sendCodeRequestFailed:(TGSendCodeError)errorCode
{
    [self failActionWithReason:errorCode];
}

- (void)sendCodeRedirect:(NSInteger)datacenterId
{
    if (_timer != nil)
    {
        [_timer invalidate];
        _timer = nil;
    }
    
    ASHandle *actionHandle = _actionHandle;
    _timer = [[TGTimer alloc] initWithTimeout:15.0 repeat:false completion:^
    {
        [actionHandle requestAction:@"networkTimeout" options:nil];
    } queue:[ActionStageInstance() globalStageDispatchQueue]];
    [_timer start];
    
    __weak TGSendCodeRequestBuilder *weakSelf = self;
    [[TGTelegramNetworking instance] moveToDatacenterId:datacenterId completion:^
    {
        __strong TGSendCodeRequestBuilder *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf.cancelToken = [TGTelegraphInstance doSendConfirmationCode:strongSelf->_phone requestBuilder:strongSelf];
    }];
}

- (void)sendSmsRequestSuccess:(TLauth_SentCode$auth_sentCode *)sendCode
{
    NSMutableDictionary *dict = [[NSMutableDictionary alloc] init];
    
    if (sendCode != nil) {
        if ([sendCode.type isKindOfClass:[TLauth_SentCodeType$auth_sentCodeTypeApp class]]) {
            [dict setObject:sendCode.phone_code_hash forKey:@"phoneCodeHash"];
            [dict setObject:[NSNumber numberWithBool:sendCode.phone_registered] forKey:@"phoneRegistered"];
            dict[@"callTimeout"] = @(sendCode.timeout);
            dict[@"phoneCodeLength"] = @(sendCode.codeLength);
            dict[@"messageSentToTelegram"] = @true;
        } else {
            [dict setObject:sendCode.phone_code_hash forKey:@"phoneCodeHash"];
            [dict setObject:[NSNumber numberWithBool:sendCode.phone_registered] forKey:@"phoneRegistered"];
            dict[@"callTimeout"] = @(sendCode.timeout);
            dict[@"phoneCodeLength"] = @(sendCode.codeLength);
            if ([sendCode.type isKindOfClass:[TLauth_SentCodeType$auth_sentCodeTypeCall class]]) {
                dict[@"messageSentViaPhone"] = @true;
            }
        }
        
        if (sendCode.terms_of_service != nil)
        {
            TGTermsOfService *tos = [[TGTermsOfService alloc] initWithTL:sendCode.terms_of_service];
            if (tos != nil)
                dict[@"termsOfService"] = tos;
        }
        
        [self completeActionWithResult:[[SGraphObjectNode alloc] initWithObject:dict]];
    }
    else
        [self failActionWithReason:TGSendCodeErrorUnknown];
}

- (void)sendSmsRequestFailed:(TGSendCodeError)errorCode
{
    [self failActionWithReason:errorCode];
}

- (void)sendSmsRedirect:(NSInteger)datacenterId
{
    if (_timer != nil)
    {
        [_timer invalidate];
        _timer = nil;
    }
    
    ASHandle *actionHandle = _actionHandle;
    _timer = [[TGTimer alloc] initWithTimeout:15.0 repeat:false completion:^
    {
        [actionHandle requestAction:@"networkTimeout" options:nil];
    } queue:[ActionStageInstance() globalStageDispatchQueue]];
    [_timer start];
    
    __weak TGSendCodeRequestBuilder *weakSelf = self;
    [[TGTelegramNetworking instance] moveToDatacenterId:datacenterId completion:^
    {
        __strong TGSendCodeRequestBuilder *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf.cancelToken = [TGTelegraphInstance doSendConfirmationSms:strongSelf->_phone phoneHash:strongSelf->_phoneHash requestBuilder:strongSelf];
    }];
}

- (void)sendCallRequestSuccess:(TLauth_SentCode$auth_sentCode *)sentCode
{
    [self completeActionWithResult:[[SGraphObjectNode alloc] initWithObject:@{@"phoneCodeLength": @(sentCode.codeLength)}]];
}

- (void)sendCallRequestFailed
{
    [self failActionWithReason:-1];
}

- (void)sendCallRedirect:(NSInteger)datacenterId
{
    [self sendCodeRedirect:datacenterId];
}

- (void)cancel
{
    if (_timer != nil)
    {
        [_timer invalidate];
        _timer = nil;
    }
    
    if (self.cancelToken != nil)
    {
        [TGTelegraphInstance cancelRequestByToken:self.cancelToken];
        self.cancelToken = nil;
    }
    
    [super cancel];
}

#pragma mark -

- (void)actionStageActionRequested:(NSString *)action options:(id)__unused options
{
    if ([action isEqualToString:@"networkTimeout"])
    {
        _networkTimeoutCount++;
        bool networkAvailable = [[TGTelegramNetworking instance] isNetworkAvailable];
        TGLog(@"AUTH sendCode local timeout=%d available=%d connecting=%d", _networkTimeoutCount, networkAvailable ? 1 : 0, [[TGTelegramNetworking instance] isConnecting] ? 1 : 0);

        if (!_sendingCall && _networkTimeoutCount < 4 && self.cancelToken != nil)
        {
            [[TGTelegramNetworking instance] resume];
            [[TGTelegramNetworking instance] wakeUpWithCompletion:^{
                TGLog(@"AUTH sendCode wake after local timeout=%d", _networkTimeoutCount);
            }];

            ASHandle *actionHandle = _actionHandle;
            _timer = [[TGTimer alloc] initWithTimeout:15.0 repeat:false completion:^
            {
                [actionHandle requestAction:@"networkTimeout" options:nil];
            } queue:[ActionStageInstance() globalStageDispatchQueue]];
            [_timer start];
            return;
        }

        if (self.cancelToken != nil)
        {
            [TGTelegraphInstance cancelRequestByToken:self.cancelToken];
            self.cancelToken = nil;
        }
        
        if (_sendingCall)
            [self sendCallRequestFailed];
        else
            [self sendCodeRequestFailed:TGSendCodeErrorNetwork];
    }
}

@end
