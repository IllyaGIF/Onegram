#import "TGWalletBackup.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTLDynamic.h"
#import "TGTelegramNetworking.h"
#import "TGTwoStepConfigSignal.h"
#import "TGTwoStepUtils.h"
#import "TGWalletContext.h"
#import "TGWalletCrypto.h"
#import "TGWalletModels.h"

@implementation TGWalletOperationError

+ (TGWalletOperationError *)errorWithType:(TGWalletOperationErrorType)type
{
    return [self errorWithType:type retryAfter:0];
}

+ (TGWalletOperationError *)errorWithType:(TGWalletOperationErrorType)type retryAfter:(int32_t)retryAfter
{
    TGWalletOperationError *error = [[TGWalletOperationError alloc] init];
    error->_type = type;
    error->_retryAfter = retryAfter;
    return error;
}

static int32_t TGWalletOperationErrorTimeout(NSString *description, NSString *prefix)
{
    NSString *value = [description substringFromIndex:prefix.length];
    if (value.length == 0 || [value rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound)
        return -1;
    return (int32_t)[value intValue];
}

+ (TGWalletOperationError *)errorWithNetworkError:(id)error passwordProvided:(bool)passwordProvided
{
    if ([error isKindOfClass:[TGWalletOperationError class]])
        return error;
    NSString *description = [[TGTelegramNetworking instance] extractNetworkErrorType:error] ?: @"";
    int32_t code = [[TGTelegramNetworking instance] extractNetworkErrorCode:error];
    if ([description isEqualToString:@"PASSWORD_HASH_INVALID"])
        return [self errorWithType:passwordProvided ? TGWalletOperationErrorInvalidPassword : TGWalletOperationErrorGeneric];
    if (code == 400 && [description isEqualToString:@"PASSWORD_MISSING"])
        return [self errorWithType:TGWalletOperationErrorPasswordRequired];
    if ([description isEqualToString:@"INTERNAL_NO_PASSWORD"] || [description isEqualToString:@"NO_PASSWORD"])
        return [self errorWithType:TGWalletOperationErrorTwoStepMissing];
    if ([description hasPrefix:@"PASSWORD_TOO_FRESH_"])
    {
        int32_t timeout = TGWalletOperationErrorTimeout(description, @"PASSWORD_TOO_FRESH_");
        if (timeout >= 0)
            return [self errorWithType:TGWalletOperationErrorPasswordTooFresh retryAfter:timeout];
    }
    if ([description hasPrefix:@"SESSION_TOO_FRESH_"])
    {
        int32_t timeout = TGWalletOperationErrorTimeout(description, @"SESSION_TOO_FRESH_");
        if (timeout >= 0)
            return [self errorWithType:TGWalletOperationErrorSessionTooFresh retryAfter:timeout];
    }
    static NSDictionary *types = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        types = @{
            @"WALLET_BACKUP_DISABLED": @(TGWalletOperationErrorBackupDisabled),
            @"WALLET_BACKUP_NOT_AVAILABLE": @(TGWalletOperationErrorBackupNotAvailable),
            @"WALLET_TOKEN_INVALID": @(TGWalletOperationErrorTokenInvalid),
            @"WALLET_TOKEN_EXPIRED": @(TGWalletOperationErrorTokenExpired),
            @"WALLET_CLIENT_KEY_INVALID": @(TGWalletOperationErrorClientKeyInvalid),
            @"WALLET_PART_UNAVAILABLE": @(TGWalletOperationErrorPartUnavailable),
            @"WALLET_MNEMONIC_PARTS_INVALID": @(TGWalletOperationErrorInvalidBackupData),
            @"WALLET_REPLACEMENT_INVALID": @(TGWalletOperationErrorReplacementInvalid),
            @"WALLET_PUBLIC_KEY_INVALID": @(TGWalletOperationErrorPublicKeyInvalid),
            @"WALLET_PROOF_INVALID": @(TGWalletOperationErrorProofInvalid),
            @"WALLET_PROOF_EXPIRED": @(TGWalletOperationErrorProofExpired),
            @"WALLET_ROTATION_NOT_FOUND": @(TGWalletOperationErrorRotationNotFound)
        };
    });
    NSNumber *type = types[description];
    if (type != nil)
        return [self errorWithType:(TGWalletOperationErrorType)[type intValue]];
    if (code == 400 || code == 406)
        return [self errorWithType:TGWalletOperationErrorGeneric];
    return [self errorWithType:TGWalletOperationErrorNetwork];
}

- (NSString *)description
{
    return [[NSString alloc] initWithFormat:@"<TGWalletOperationError type=%d retryAfter=%d>", (int)_type, (int)_retryAfter];
}

@end

@interface TGWalletEphemeralKey : NSObject
{
    @public
    TGWalletCryptoKeyPair _keyPair;
}

+ (TGWalletEphemeralKey *)generate;
- (NSData *)publicKey;

@end

@implementation TGWalletEphemeralKey

+ (TGWalletEphemeralKey *)generate
{
    TGWalletEphemeralKey *key = [[TGWalletEphemeralKey alloc] init];
    if (!TGWalletCryptoGenerateKeyPair(&key->_keyPair))
        return nil;
    return key;
}

- (void)dealloc
{
    TGWalletCryptoClear(&_keyPair, sizeof(_keyPair));
}

- (NSData *)publicKey
{
    return [[NSData alloc] initWithBytes:_keyPair.publicKey length:TGWalletCryptoKeyLength];
}

@end

@interface TGWalletPhraseKeys : NSObject

@property (nonatomic, strong) NSArray *words;
@property (nonatomic, strong) NSData *anchorPublicKey;
@property (nonatomic, strong) NSData *signingPublicKey;
@property (nonatomic) int32_t workchain;
@property (nonatomic, strong) NSData *addressHash;
@property (nonatomic, strong) NSString *address;

@end

@implementation TGWalletPhraseKeys

@end

@interface TGWalletProofChallenge : NSObject

@property (nonatomic, strong) NSString *payload;
@property (nonatomic, strong) NSString *domain;
@property (nonatomic) int32_t expires;
@property (nonatomic) int32_t timestamp;
@property (nonatomic) CFTimeInterval receivedAt;

@end

@implementation TGWalletProofChallenge

@end

static const NSUInteger TGWalletExportShareCount = TGWalletCryptoBackupShareCount;
static NSString *const TGWalletProofDomain = @"telegram.org";
static const CFTimeInterval TGWalletRotationRetryInterval = 3.0;
static const CFTimeInterval TGWalletRotationRetryTimeout = 30.0;

static bool TGWalletWithMnemonicWords(NSArray *words, bool (^block)(const char *const *items, size_t count))
{
    NSUInteger count = words.count;
    if (count != TGWalletCryptoMnemonicHalfWordCount && count != TGWalletCryptoMnemonicMaxWordCount)
        return false;
    const char *items[TGWalletCryptoMnemonicMaxWordCount];
    for (NSUInteger index = 0; index < count; index++)
    {
        NSString *word = [words objectAtIndex:index];
        items[index] = [word isKindOfClass:[NSString class]] ? [word UTF8String] : NULL;
        if (items[index] == NULL)
            return false;
    }
    return block(items, count);
}

static NSString *TGWalletRawAddress(int32_t workchain, const uint8_t hash[TGWalletCryptoKeyLength])
{
    NSMutableString *address = [[NSMutableString alloc] initWithFormat:@"%d:", (int)workchain];
    for (NSUInteger index = 0; index < TGWalletCryptoKeyLength; index++)
        [address appendFormat:@"%02x", (int)hash[index]];
    return address;
}

@implementation TGWalletBackup

+ (NSArray *)normalizedWords:(NSArray *)words
{
    NSMutableArray *result = [[NSMutableArray alloc] init];
    NSCharacterSet *whitespace = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSString *value in words)
    {
        if (![value isKindOfClass:[NSString class]])
            return nil;
        for (NSString *word in [value componentsSeparatedByCharactersInSet:whitespace])
        {
            if (word.length != 0)
                [result addObject:[word lowercaseString]];
        }
    }
    return result;
}

+ (NSData *)signingPublicKeyForWords:(NSArray *)words
{
    __block NSData *result = nil;
    TGWalletWithMnemonicWords([self normalizedWords:words], ^bool(const char *const *items, size_t count)
    {
        uint8_t publicKey[TGWalletCryptoKeyLength];
        if (!TGWalletCryptoMnemonicSigningPublicKey(items, count, publicKey))
            return false;
        result = [[NSData alloc] initWithBytes:publicKey length:sizeof(publicKey)];
        return true;
    });
    return result;
}

+ (bool)isMnemonicWord:(NSString *)word
{
    const char *value = [word isKindOfClass:[NSString class]] ? [[word lowercaseString] UTF8String] : NULL;
    return value != NULL && TGWalletCryptoMnemonicWordIndex(value) >= 0;
}

+ (bool)isValidMnemonic:(NSArray *)words
{
    return TGWalletWithMnemonicWords([self normalizedWords:words], ^bool(const char *const *items, size_t count)
    {
        return TGWalletCryptoMnemonicIsValid(items, count);
    });
}

+ (NSArray *)mnemonicWordsWithPrefix:(NSString *)prefix limit:(NSUInteger)limit
{
    NSString *normalized = [[prefix stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    const char *value = [normalized UTF8String];
    if (value == NULL || value[0] == 0 || limit == 0)
        return @[];
    size_t length = strlen(value);
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (int index = 0; result.count < limit; index++)
    {
        const char *word = TGWalletCryptoMnemonicWord(index);
        if (word == NULL)
            break;
        if (strncmp(word, value, length) == 0)
            [result addObject:[[NSString alloc] initWithUTF8String:word]];
    }
    return result;
}

+ (TGWalletPhraseKeys *)phraseKeysForWords:(NSArray *)words
{
    NSArray *normalized = [self normalizedWords:words];
    TGWalletPhraseKeys *keys = [[TGWalletPhraseKeys alloc] init];
    bool valid = TGWalletWithMnemonicWords(normalized, ^bool(const char *const *items, size_t count)
    {
        uint8_t anchorPublicKey[TGWalletCryptoKeyLength];
        uint8_t signingPublicKey[TGWalletCryptoKeyLength];
        uint8_t hash[TGWalletCryptoKeyLength];
        int32_t workchain = 0;
        if (!TGWalletCryptoMnemonicAnchorPublicKey(items, count, anchorPublicKey))
            return false;
        if (count == TGWalletCryptoMnemonicHalfWordCount)
            memcpy(signingPublicKey, anchorPublicKey, sizeof(signingPublicKey));
        else if (!TGWalletCryptoMnemonicSigningPublicKey(items, count, signingPublicKey))
            return false;
        if (!TGWalletCryptoWalletAddress(anchorPublicKey, &workchain, hash))
            return false;
        keys.anchorPublicKey = [[NSData alloc] initWithBytes:anchorPublicKey length:sizeof(anchorPublicKey)];
        keys.signingPublicKey = [[NSData alloc] initWithBytes:signingPublicKey length:sizeof(signingPublicKey)];
        keys.workchain = workchain;
        keys.addressHash = [[NSData alloc] initWithBytes:hash length:sizeof(hash)];
        keys.address = TGWalletRawAddress(workchain, hash);
        return true;
    });
    if (!valid)
        return nil;
    keys.words = normalized;
    return keys;
}

+ (SSignal *)phraseKeysSignalForWords:(NSArray *)words
{
    return [[SSignal defer:^SSignal *
    {
        TGWalletPhraseKeys *keys = [self phraseKeysForWords:words];
        if (keys == nil)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidMnemonic]];
        return [SSignal single:keys];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (NSData *)backupTextForWords:(NSArray *)words
{
    NSArray *normalized = [self normalizedWords:words];
    if (normalized.count == 0)
        return nil;
    NSData *joined = [[normalized componentsJoinedByString:@" "] dataUsingEncoding:NSUTF8StringEncoding];
    if (joined == nil || joined.length > TGWalletCryptoBackupTextLength)
        return nil;
    NSMutableData *text = [[NSMutableData alloc] initWithData:joined];
    NSUInteger padding = TGWalletCryptoBackupTextLength - joined.length;
    if (padding != 0)
    {
        [text increaseLengthBy:padding];
        memset((uint8_t *)text.mutableBytes + joined.length, ' ', padding);
    }
    return text;
}

+ (NSArray *)wordsForBackupText:(NSData *)text
{
    if (text.length != TGWalletCryptoBackupTextLength)
        return nil;
    NSString *value = [[NSString alloc] initWithData:text encoding:NSUTF8StringEncoding];
    if (value == nil)
        return nil;
    NSArray *words = [self normalizedWords:@[value]];
    if (words.count == 0 || ![[self backupTextForWords:words] isEqualToData:text])
        return nil;
    return words;
}

+ (SSignal *)passwordProof:(NSString *)password
{
    if (password.length == 0)
        return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidPassword]];
    return [[[[TGTwoStepConfigSignal twoStepConfig] take:1] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:true]];
    }] mapToSignal:^SSignal *(TGTwoStepConfig *config)
    {
        if (!config.hasPassword || config.currentAlgo == nil || config.srpB == nil)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorTwoStepMissing]];
        id proof = [TGTwoStepUtils srpPasswordWithPassword:password algo:config.currentAlgo srpId:config.srpId srpB:config.srpB];
        if (proof == nil)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric]];
        return [SSignal single:proof];
    }];
}

+ (SSignal *)requestWithPassword:(NSString *)password request:(SSignal *(^)(id passwordProof))request
{
    return [request(nil) catch:^SSignal *(TGWalletOperationError *error)
    {
        if (error.type != TGWalletOperationErrorPasswordRequired || password == nil)
            return [SSignal fail:error];
        return [[self passwordProof:password] mapToSignal:^SSignal *(id proof)
        {
            return request(proof);
        }];
    }];
}

+ (SSignal *)requestExportWithProof:(id)proof
{
    NSDictionary *parameters = proof != nil ? @{@"password": proof} : @{};
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.exportSecretPhrase" parameters:parameters] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:proof != nil]];
    }] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"wallet.secretPhraseParts"])
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
        NSString *token = [result stringField:@"token"];
        NSArray *datacenterIds = [result arrayField:@"dcs"];
        if (token.length == 0 || datacenterIds.count != TGWalletExportShareCount || [[NSSet alloc] initWithArray:datacenterIds].count != TGWalletExportShareCount)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
        for (id datacenterId in datacenterIds)
        {
            if (![datacenterId isKindOfClass:[NSNumber class]] || [datacenterId intValue] <= 0)
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
        }
        return [SSignal single:@{@"token": token, @"dcs": datacenterIds}];
    }];
}

+ (SSignal *)requestExportWithPassword:(NSString *)password
{
    return [self requestWithPassword:password request:^SSignal *(id proof)
    {
        return [self requestExportWithProof:proof];
    }];
}

+ (SSignal *)fetchPartFromDatacenterId:(NSInteger)datacenterId token:(NSString *)token publicKey:(NSData *)publicKey
{
    NSDictionary *parameters = @{@"token": token, @"public_key": publicKey};
    SSignal *request = nil;
    if (datacenterId == [TGTelegramNetworking instance].masterDatacenterId)
        request = [TGTLDynamicRpc requestSignalWithMethod:@"wallet.fetchEncryptedSecretPhrasePart" parameters:parameters];
    else
    {
        TGTLDynamicRpc *rpc = [[TGTLDynamicRpc alloc] initWithMethod:@"wallet.fetchEncryptedSecretPhrasePart" parameters:parameters];
        if (rpc.encodingError != nil)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric]];
        request = [[[TGTelegramNetworking instance] downloadWorkerForDatacenterId:datacenterId type:TGNetworkMediaTypeTagGeneric] mapToSignal:^SSignal *(TGNetworkWorkerGuard *worker)
        {
            return [[[TGTelegramNetworking instance] requestSignal:rpc worker:worker] filter:^bool(id next)
            {
                return ![next isKindOfClass:[NSNumber class]];
            }];
        }];
    }
    return [[[request take:1] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:false]];
    }] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        NSData *data = [result isKindOfClass:[TGTLDynamicObject class]] && [result isConstructor:@"wallet.encryptedSecretPhrasePart"] ? [result dataField:@"data"] : nil;
        if (data.length == 0)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
        return [SSignal single:data];
    }];
}

+ (SSignal *)exportAttemptWithPassword:(NSString *)password expectedPublicKey:(NSData *)expectedPublicKey retry:(bool)retry
{
    SSignal *attempt = [[self requestExportWithPassword:password] mapToSignal:^SSignal *(NSDictionary *exportInfo)
    {
        TGWalletEphemeralKey *key = [TGWalletEphemeralKey generate];
        if (key == nil)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric]];
        NSString *token = exportInfo[@"token"];
        NSData *publicKey = [key publicKey];
        NSMutableArray *parts = [[NSMutableArray alloc] init];
        for (NSNumber *datacenterId in exportInfo[@"dcs"])
            [parts addObject:[self fetchPartFromDatacenterId:[datacenterId integerValue] token:token publicKey:publicKey]];
        return [[[SSignal combineSignals:parts] deliverOn:[SQueue concurrentDefaultQueue]] mapToSignal:^SSignal *(NSArray *envelopes)
        {
            NSArray *words = [self wordsFromEnvelopes:envelopes key:key];
            if (words == nil)
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
            NSData *signingPublicKey = [self signingPublicKeyForWords:words];
            if (expectedPublicKey.length != TGWalletCryptoKeyLength || ![signingPublicKey isEqualToData:expectedPublicKey])
            {
                TGLog(@"[TGWalletBackup] exported phrase does not match the wallet public key");
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
            }
            return [SSignal single:words];
        }];
    }];
    if (!retry)
        return attempt;
    return [attempt catch:^SSignal *(TGWalletOperationError *error)
    {
        switch (error.type)
        {
            case TGWalletOperationErrorNetwork:
            case TGWalletOperationErrorTokenInvalid:
            case TGWalletOperationErrorTokenExpired:
            case TGWalletOperationErrorClientKeyInvalid:
            case TGWalletOperationErrorPartUnavailable:
            case TGWalletOperationErrorInvalidBackupData:
                TGLog(@"[TGWalletBackup] secret phrase export failed with %@, retrying", error);
                return [self exportAttemptWithPassword:password expectedPublicKey:expectedPublicKey retry:false];
            default:
                return [SSignal fail:error];
        }
    }];
}

+ (NSArray *)wordsFromEnvelopes:(NSArray *)envelopes key:(TGWalletEphemeralKey *)key
{
    if (envelopes.count != TGWalletExportShareCount)
        return nil;
    const uint8_t *items[TGWalletCryptoBackupShareCount];
    size_t lengths[TGWalletCryptoBackupShareCount];
    for (NSUInteger index = 0; index < TGWalletExportShareCount; index++)
    {
        NSData *envelope = [envelopes objectAtIndex:index];
        if (![envelope isKindOfClass:[NSData class]])
            return nil;
        items[index] = (const uint8_t *)envelope.bytes;
        lengths[index] = envelope.length;
    }
    uint8_t text[TGWalletCryptoBackupTextLength];
    if (!TGWalletCryptoCombineBackupShares(&key->_keyPair, items, lengths, text))
    {
        TGLog(@"[TGWalletBackup] could not decrypt secret phrase parts");
        return nil;
    }
    NSData *textData = [[NSData alloc] initWithBytes:text length:sizeof(text)];
    TGWalletCryptoClear(text, sizeof(text));
    return [self wordsForBackupText:textData];
}

+ (SSignal *)exportSecretPhraseWithPassword:(NSString *)password expectedPublicKey:(NSData *)expectedPublicKey
{
    return [self exportAttemptWithPassword:password expectedPublicKey:expectedPublicKey retry:true];
}

+ (SSignal *)stateRequestWithMethod:(NSString *)method parameters:(NSDictionary *)parameters passwordProvided:(bool)passwordProvided
{
    return [[[[TGTLDynamicRpc requestSignalWithMethod:method parameters:parameters] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:passwordProvided]];
    }] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        TGWalletState *state = [TGWalletState stateWithObject:result];
        if (state == nil)
        {
            TGLog(@"[TGWalletBackup] unexpected %@ result: %@", method, result);
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric]];
        }
        return [SSignal single:state];
    }] mapToSignal:^SSignal *(TGWalletState *state)
    {
        return [[[SSignal single:state] deliverOn:[SQueue mainQueue]] onNext:^(TGWalletState *next)
        {
            [[TGWalletContext currentContext] applyServerState:next];
        }];
    }];
}

+ (SSignal *)proofChallenge
{
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.getProofChallenge" parameters:@{}] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:false]];
    }] mapToSignal:^SSignal *(TGTLDynamicObject *result)
    {
        if (![result isKindOfClass:[TGTLDynamicObject class]] || ![result isConstructor:@"wallet.proofChallenge"])
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorProofInvalid]];
        TGWalletProofChallenge *challenge = [[TGWalletProofChallenge alloc] init];
        challenge.payload = [result stringField:@"payload"] ?: @"";
        challenge.domain = [result stringField:@"domain"];
        challenge.expires = [result int32Field:@"expires"];
        challenge.timestamp = (int32_t)[[TGTelegramNetworking instance] approximateRemoteTime];
        challenge.receivedAt = CACurrentMediaTime();
        return [SSignal single:challenge];
    }];
}

+ (SSignal *)signatureForKeys:(TGWalletPhraseKeys *)keys challenge:(TGWalletProofChallenge *)challenge
{
    return [[SSignal defer:^SSignal *
    {
        NSData *domain = [challenge.domain dataUsingEncoding:NSUTF8StringEncoding];
        NSData *payload = [challenge.payload dataUsingEncoding:NSUTF8StringEncoding];
        NSMutableData *signature = [[NSMutableData alloc] initWithLength:TGWalletCryptoSignatureLength];
        uint8_t *signatureBytes = (uint8_t *)signature.mutableBytes;
        bool signedProof = domain.length != 0 && payload != nil && keys.addressHash.length == TGWalletCryptoKeyLength && TGWalletWithMnemonicWords(keys.words, ^bool(const char *const *items, size_t count)
        {
            return TGWalletCryptoMnemonicSignTonProof(items, count, keys.workchain, (const uint8_t *)keys.addressHash.bytes, (const char *)domain.bytes, domain.length, (uint64_t)challenge.timestamp, (const uint8_t *)payload.bytes, payload.length, signatureBytes);
        });
        if (!signedProof)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorProofInvalid]];
        return [SSignal single:signature];
    }] startOn:[SQueue concurrentDefaultQueue]];
}

+ (SSignal *)ownershipProofRequestForKeys:(TGWalletPhraseKeys *)keys request:(SSignal *(^)(TGTLDynamicObject *proof))request retry:(bool)retry
{
    SSignal *attempt = [[self proofChallenge] mapToSignal:^SSignal *(TGWalletProofChallenge *challenge)
    {
        if (![challenge.domain isEqualToString:TGWalletProofDomain] || challenge.timestamp <= 0)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorProofInvalid]];
        if (challenge.expires <= challenge.timestamp)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorProofExpired]];
        return [[self signatureForKeys:keys challenge:challenge] mapToSignal:^SSignal *(NSData *signature)
        {
            CFTimeInterval elapsed = MAX(0.0, CACurrentMediaTime() - challenge.receivedAt);
            if ((double)challenge.timestamp + elapsed >= (double)challenge.expires)
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorProofExpired]];
            return request([TGTLDynamicObject objectWithConstructor:@"walletOwnershipProof" fields:@{@"timestamp": @(challenge.timestamp), @"signature": signature}]);
        }];
    }];
    if (!retry)
        return attempt;
    return [attempt catch:^SSignal *(TGWalletOperationError *error)
    {
        if (error.type != TGWalletOperationErrorProofExpired)
            return [SSignal fail:error];
        return [self ownershipProofRequestForKeys:keys request:request retry:false];
    }];
}

+ (SSignal *)walletState
{
    return [self stateRequestWithMethod:@"wallet.getState" parameters:@{} passwordProvided:false];
}

+ (SSignal *)replaceWallet:(TGTLDynamicObject *)replacement password:(NSString *)password
{
    return [self requestWithPassword:password request:^SSignal *(id passwordProof)
    {
        NSMutableDictionary *parameters = [[NSMutableDictionary alloc] initWithDictionary:@{@"wallet": replacement}];
        if (passwordProof != nil)
            parameters[@"password"] = passwordProof;
        return [self stateRequestWithMethod:@"wallet.replaceWallet" parameters:parameters passwordProvided:passwordProof != nil];
    }];
}

+ (SSignal *)createWalletWithPassword:(NSString *)password
{
    return [self replaceWallet:[TGTLDynamicObject objectWithConstructor:@"inputWalletNew" fields:@{}] password:password];
}

+ (SSignal *)importWalletWithWords:(NSArray *)words password:(NSString *)password
{
    return [[self phraseKeysSignalForWords:words] mapToSignal:^SSignal *(TGWalletPhraseKeys *keys)
    {
        SSignal *replacement = [self ownershipProofRequestForKeys:keys request:^SSignal *(TGTLDynamicObject *proof)
        {
            NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{@"public_key": keys.signingPublicKey, @"proof": proof}];
            if (![keys.anchorPublicKey isEqualToData:keys.signingPublicKey])
                fields[@"anchor_public_key"] = keys.anchorPublicKey;
            return [self replaceWallet:[TGTLDynamicObject objectWithConstructor:@"inputWalletImported" fields:fields] password:password];
        } retry:true];
        return [replacement mapToSignal:^SSignal *(TGWalletState *state)
        {
            if (state.kind != TGWalletStateKindReady || !TGWalletAddressesEqual(state.address, keys.address) || ![state.publicKey isEqualToData:keys.signingPublicKey])
            {
                TGLog(@"[TGWalletBackup] imported wallet does not match the server state");
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorWalletKeyMismatch]];
            }
            return [SSignal single:state];
        }];
    }];
}

+ (SSignal *)backupHolderPublicKeys
{
    return [[[TGTLDynamicRpc requestSignalWithMethod:@"wallet.getBackupHolderDcs" parameters:@{}] catch:^SSignal *(id error)
    {
        return [SSignal fail:[TGWalletOperationError errorWithNetworkError:error passwordProvided:false]];
    }] mapToSignal:^SSignal *(NSArray *holders)
    {
        if (![holders isKindOfClass:[NSArray class]] || holders.count != TGWalletCryptoBackupShareCount)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
        NSMutableSet *datacenterIds = [[NSMutableSet alloc] init];
        NSMutableArray *publicKeys = [[NSMutableArray alloc] init];
        for (TGTLDynamicObject *holder in holders)
        {
            if (![holder isKindOfClass:[TGTLDynamicObject class]] || ![holder isConstructor:@"wallet.holderDc"])
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
            NSNumber *datacenterId = @([holder int32Field:@"dc"]);
            NSData *publicKey = [holder dataField:@"public_key"];
            if (publicKey.length != TGWalletCryptoKeyLength || [datacenterIds containsObject:datacenterId])
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
            [datacenterIds addObject:datacenterId];
            [publicKeys addObject:publicKey];
        }
        return [SSignal single:publicKeys];
    }];
}

+ (SSignal *)encryptedBackupPartsForWords:(NSArray *)words
{
    NSData *text = [self backupTextForWords:words];
    if (text == nil)
        return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidMnemonic]];
    return [[self backupHolderPublicKeys] mapToSignal:^SSignal *(NSArray *publicKeys)
    {
        return [[SSignal defer:^SSignal *
        {
            uint8_t holderPublicKeys[TGWalletCryptoBackupShareCount][TGWalletCryptoKeyLength];
            for (NSUInteger index = 0; index < TGWalletCryptoBackupShareCount; index++)
                memcpy(holderPublicKeys[index], ((NSData *)[publicKeys objectAtIndex:index]).bytes, TGWalletCryptoKeyLength);
            uint8_t *envelopes[TGWalletCryptoBackupShareCount];
            size_t lengths[TGWalletCryptoBackupShareCount];
            if (!TGWalletCryptoSplitBackupText((const uint8_t *)text.bytes, holderPublicKeys, envelopes, lengths))
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorInvalidBackupData]];
            NSMutableArray *parts = [[NSMutableArray alloc] init];
            for (NSUInteger index = 0; index < TGWalletCryptoBackupShareCount; index++)
            {
                [parts addObject:[[NSData alloc] initWithBytes:envelopes[index] length:lengths[index]]];
                TGWalletCryptoFree(envelopes[index], lengths[index]);
            }
            return [SSignal single:parts];
        }] startOn:[SQueue concurrentDefaultQueue]];
    }];
}

+ (SSignal *)enableBackupWithKeys:(TGWalletPhraseKeys *)keys expectedAddress:(NSString *)expectedAddress retryDeadline:(CFTimeInterval)retryDeadline
{
    SSignal *attempt = [[self walletState] mapToSignal:^SSignal *(TGWalletState *state)
    {
        if (state.kind != TGWalletStateKindReady || !TGWalletAddressesEqual(state.address, expectedAddress))
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorWalletChanged]];
        if (state.backupEnabled && [state.publicKey isEqualToData:keys.signingPublicKey])
            return [SSignal single:state];
        if (!state.canEnableBackup)
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorBackupNotAvailable]];
        return [[self encryptedBackupPartsForWords:keys.words] mapToSignal:^SSignal *(NSArray *parts)
        {
            return [self ownershipProofRequestForKeys:keys request:^SSignal *(TGTLDynamicObject *proof)
            {
                return [self stateRequestWithMethod:@"wallet.enableBackup" parameters:@{@"parts": parts, @"new_public_key": keys.signingPublicKey, @"proof": proof} passwordProvided:false];
            } retry:true];
        }];
    }];
    attempt = [attempt mapToSignal:^SSignal *(TGWalletState *state)
    {
        if (state.kind != TGWalletStateKindReady || !state.backupEnabled || !TGWalletAddressesEqual(state.address, expectedAddress) || ![state.publicKey isEqualToData:keys.signingPublicKey])
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorWalletKeyMismatch]];
        return [SSignal single:state];
    }];
    return [attempt catch:^SSignal *(TGWalletOperationError *error)
    {
        if (error.type != TGWalletOperationErrorRotationNotFound)
            return [SSignal fail:error];
        CFTimeInterval now = CACurrentMediaTime();
        CFTimeInterval deadline = retryDeadline > 0.0 ? retryDeadline : now + TGWalletRotationRetryTimeout;
        if (now + TGWalletRotationRetryInterval >= deadline)
            return [SSignal fail:error];
        return [[[SSignal complete] delay:TGWalletRotationRetryInterval onQueue:[SQueue concurrentDefaultQueue]] then:[SSignal defer:^SSignal *
        {
            return [self enableBackupWithKeys:keys expectedAddress:expectedAddress retryDeadline:deadline];
        }]];
    }];
}

+ (SSignal *)enableBackupWithWords:(NSArray *)words expectedAddress:(NSString *)expectedAddress
{
    return [[self phraseKeysSignalForWords:words] mapToSignal:^SSignal *(TGWalletPhraseKeys *keys)
    {
        if (!TGWalletAddressesEqual(keys.address, expectedAddress))
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorWalletKeyMismatch]];
        return [self enableBackupWithKeys:keys expectedAddress:expectedAddress retryDeadline:0.0];
    }];
}

+ (SSignal *)disableBackupWithPassword:(NSString *)password expectedAddress:(NSString *)expectedAddress expectedPublicKey:(NSData *)expectedPublicKey
{
    return [[self walletState] mapToSignal:^SSignal *(TGWalletState *state)
    {
        if (state.kind != TGWalletStateKindReady || !TGWalletAddressesEqual(state.address, expectedAddress) || ![state.publicKey isEqualToData:expectedPublicKey])
            return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorWalletChanged]];
        if (!state.backupEnabled)
            return [SSignal single:state];
        return [[self requestWithPassword:password request:^SSignal *(id passwordProof)
        {
            return [self stateRequestWithMethod:@"wallet.disableBackup" parameters:passwordProof != nil ? @{@"password": passwordProof} : @{} passwordProvided:passwordProof != nil];
        }] mapToSignal:^SSignal *(TGWalletState *updatedState)
        {
            if (updatedState.kind != TGWalletStateKindReady || updatedState.backupEnabled || !TGWalletAddressesEqual(updatedState.address, expectedAddress))
                return [SSignal fail:[TGWalletOperationError errorWithType:TGWalletOperationErrorGeneric]];
            return [SSignal single:updatedState];
        }];
    }];
}

@end
