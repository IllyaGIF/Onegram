#import "TGWalletModels.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGWebDocument.h"

#import "TGTLDynamic.h"
#import "TGStarGift.h"
#import "TGWalletCard.h"
#import "TGAppConfiguration.h"
#import "TGOnegramSettings.h"

const int64_t TGWalletNanosPerGram = 1000000000;
const int64_t TGWalletMinimumVisibleIncomingAmount = 10000000;

static NSString *const TGWalletDefaultExplorerUrl = @"https://tonscan.org";
static const int64_t TGWalletDefaultTransferMinAmount = 100000000;

static NSString *TGWalletNonEmptyString(NSString *value)
{
    if (![value isKindOfClass:[NSString class]])
        return nil;
    NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length == 0 ? nil : trimmed;
}

static TGWebDocument *TGWalletWebDocument(TGTLDynamicObject *object)
{
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    NSString *url = [object stringField:@"url"];
    if (url.length == 0)
        return nil;
    if ([object isConstructor:@"webDocument"])
        return [[TGWebDocument alloc] initWithNoProxy:false url:url accessHash:[object int64Field:@"access_hash"] size:[object int32Field:@"size"] mimeType:[object stringField:@"mime_type"] attributes:@[] datacenterId:0];
    if ([object isConstructor:@"webDocumentNoProxy"])
        return [[TGWebDocument alloc] initWithNoProxy:true url:url accessHash:0 size:[object int32Field:@"size"] mimeType:[object stringField:@"mime_type"] attributes:@[] datacenterId:0];
    return nil;
}

static NSString *TGWalletWebDocumentUrl(TGWebDocument *document)
{
    if (document == nil)
        return nil;
    return document.noProxy ? document.url : [document.reference toString];
}

@interface TGWalletState ()

@property (nonatomic) TGWalletStateKind kind;
@property (nonatomic, strong) NSString *address;
@property (nonatomic, strong) NSData *publicKey;
@property (nonatomic) int64_t balance;
@property (nonatomic) bool backupEnabled;
@property (nonatomic) bool canExportPhrase;
@property (nonatomic) bool canEnableBackup;

@end

@implementation TGWalletState

+ (TGWalletState *)stateWithObject:(TGTLDynamicObject *)object
{
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return nil;
    TGWalletState *state = [[TGWalletState alloc] init];
    if ([object isConstructor:@"walletStateEmpty"])
    {
        state.kind = [object flag:@"creating"] ? TGWalletStateKindCreating : TGWalletStateKindNone;
        return state;
    }
    if (![object isConstructor:@"walletState"])
        return nil;
    NSString *address = TGWalletNonEmptyString([object stringField:@"address"]);
    if (address == nil)
        return nil;
    state.kind = TGWalletStateKindReady;
    state.address = address;
    state.publicKey = [object dataField:@"public_key"];
    state.balance = [object int64Field:@"balance"];
    state.backupEnabled = [object flag:@"backup_enabled"];
    state.canExportPhrase = [object flag:@"can_export_phrase"];
    state.canEnableBackup = [object flag:@"can_enable_backup"];
    return state;
}

- (TGWalletState *)stateWithBalance:(int64_t)balance
{
    TGWalletState *state = [[TGWalletState alloc] init];
    state.kind = _kind;
    state.address = _address;
    state.publicKey = _publicKey;
    state.balance = balance;
    state.backupEnabled = _backupEnabled;
    state.canExportPhrase = _canExportPhrase;
    state.canEnableBackup = _canEnableBackup;
    return state;
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return true;
    if (![object isKindOfClass:[TGWalletState class]])
        return false;
    TGWalletState *other = object;
    return _kind == other->_kind && TGStringCompare(_address, other->_address) && TGObjectCompare(_publicKey, other->_publicKey) && _balance == other->_balance && _backupEnabled == other->_backupEnabled && _canExportPhrase == other->_canExportPhrase && _canEnableBackup == other->_canEnableBackup;
}

- (NSUInteger)hash
{
    return (NSUInteger)_kind ^ _address.hash ^ (NSUInteger)_balance;
}

@end

@interface TGWalletNftAttribute ()

@property (nonatomic, strong) NSString *traitType;
@property (nonatomic, strong) NSString *value;

@end

@implementation TGWalletNftAttribute

@end

@interface TGWalletNftItem ()

@property (nonatomic, strong) NSString *address;
@property (nonatomic, strong) NSString *collectionAddress;
@property (nonatomic, strong) NSString *ownerAddress;
@property (nonatomic, strong) NSString *index;
@property (nonatomic, strong) NSString *name;
@property (nonatomic, strong) NSString *itemDescription;
@property (nonatomic, strong) TGWebDocument *image;
@property (nonatomic, strong) TGWebDocument *imageSmall;
@property (nonatomic, strong) NSString *contentUrl;
@property (nonatomic, strong) NSArray *attributes;
@property (nonatomic, strong) TGStarGift *gift;

@end

@implementation TGWalletNftItem

+ (TGWalletNftItem *)itemWithObject:(TGTLDynamicObject *)object
{
    if (![object isKindOfClass:[TGTLDynamicObject class]] || ![object isConstructor:@"wallet.nftItem"])
        return nil;
    NSString *address = TGWalletNonEmptyString([object stringField:@"address"]);
    if (address == nil)
        return nil;
    TGWalletNftItem *item = [[TGWalletNftItem alloc] init];
    item.address = address;
    item.collectionAddress = TGWalletNonEmptyString([object stringField:@"collection_address"]);
    item.ownerAddress = TGWalletNonEmptyString([object stringField:@"owner_address"]);
    item.index = TGWalletNonEmptyString([object stringField:@"index"]);
    item.name = TGWalletNonEmptyString([object stringField:@"name"]);
    item.itemDescription = TGWalletNonEmptyString([object stringField:@"description"]);
    item.image = TGWalletWebDocument([object objectField:@"image"]);
    item.imageSmall = TGWalletWebDocument([object objectField:@"image_small"]);
    item.contentUrl = TGWalletNonEmptyString([[object objectField:@"content_url"] stringField:@"url"]);
    NSMutableArray *attributes = [[NSMutableArray alloc] init];
    for (TGTLDynamicObject *attributeObject in [object arrayField:@"attributes"])
    {
        if (![attributeObject isKindOfClass:[TGTLDynamicObject class]] || ![attributeObject isConstructor:@"wallet.nftAttribute"])
            continue;
        TGWalletNftAttribute *attribute = [[TGWalletNftAttribute alloc] init];
        attribute.traitType = TGWalletNonEmptyString([attributeObject stringField:@"trait_type"]);
        attribute.value = TGWalletNonEmptyString([attributeObject stringField:@"value"]);
        if (attribute.traitType != nil && attribute.value != nil)
            [attributes addObject:attribute];
    }
    item.attributes = attributes;
    TGTLDynamicObject *giftObject = [object objectField:@"gift"];
    if ([giftObject isKindOfClass:[TGTLDynamicObject class]])
        item.gift = [TGStarGift starGiftWithObject:giftObject];
    return item;
}

- (NSString *)displayTitle
{
    if (_gift != nil && _gift.title.length != 0 && _gift.unique)
        return [[NSString alloc] initWithFormat:@"%@ #%@", _gift.title, TGOnegramExactCountString(_gift.number)];
    if (_name != nil)
        return _name;
    return TGWalletShortAddress(_address);
}

- (NSString *)thumbnailUrl
{
    return TGWalletWebDocumentUrl(_imageSmall) ?: TGWalletWebDocumentUrl(_image);
}

- (NSString *)imageUrl
{
    return TGWalletWebDocumentUrl(_image) ?: TGWalletWebDocumentUrl(_imageSmall);
}

@end

@interface TGWalletTransactionPeer ()

@property (nonatomic) TGWalletTransactionPeerKind kind;
@property (nonatomic) int64_t peerId;
@property (nonatomic, strong) NSString *address;
@property (nonatomic, strong) NSString *domain;
@property (nonatomic, strong) NSString *providerName;
@property (nonatomic) bool ownProfile;

@end

@implementation TGWalletTransactionPeer

+ (TGWalletTransactionPeer *)peerWithObject:(TGTLDynamicObject *)object
{
    TGWalletTransactionPeer *peer = [[TGWalletTransactionPeer alloc] init];
    peer.kind = TGWalletTransactionPeerKindUnsupported;
    if (![object isKindOfClass:[TGTLDynamicObject class]])
        return peer;
    peer.address = TGWalletNonEmptyString([object stringField:@"address"]);
    peer.domain = TGWalletNonEmptyString([object stringField:@"domain"]);
    if ([object isConstructor:@"walletTransactionPeerUser"])
    {
        peer.kind = TGWalletTransactionPeerKindUser;
        peer.peerId = [object int64Field:@"user_id"];
    }
    else if ([object isConstructor:@"walletTransactionPeerChannel"])
    {
        peer.kind = TGWalletTransactionPeerKindChannel;
        peer.peerId = TGPeerIdFromChannelId([object int64Field:@"channel_id"]);
    }
    else if ([object isConstructor:@"walletTransactionPeerTelegramGift"])
    {
        peer.kind = TGWalletTransactionPeerKindTelegramGift;
        peer.ownProfile = [object flag:@"own_profile"];
    }
    else if ([object isConstructor:@"walletTransactionPeerAddress"])
    {
        peer.kind = TGWalletTransactionPeerKindAddress;
    }
    else if ([object isConstructor:@"walletTransactionPeerOnramp"])
    {
        peer.kind = TGWalletTransactionPeerKindOnramp;
        peer.providerName = TGWalletNonEmptyString([object stringField:@"provider_name"]);
    }
    return peer;
}

@end

@interface TGWalletTransaction ()

@property (nonatomic, strong) NSString *transactionId;
@property (nonatomic) TGWalletTransactionDirection direction;
@property (nonatomic) bool gasless;
@property (nonatomic) bool failed;
@property (nonatomic) bool keyChange;
@property (nonatomic) bool commentEncrypted;
@property (nonatomic) int64_t amount;
@property (nonatomic) int64_t fee;
@property (nonatomic) int32_t date;
@property (nonatomic, strong) TGWalletTransactionPeer *peer;
@property (nonatomic, strong) NSString *comment;
@property (nonatomic, strong) NSString *transactionHash;
@property (nonatomic, strong) TGWalletNftItem *nft;

@end

@implementation TGWalletTransaction

+ (TGWalletTransaction *)transactionWithObject:(TGTLDynamicObject *)object
{
    if (![object isKindOfClass:[TGTLDynamicObject class]] || ![object isConstructor:@"walletTransaction"])
        return nil;
    NSString *transactionId = [object stringField:@"id"];
    if (transactionId.length == 0)
        return nil;
    TGWalletTransaction *transaction = [[TGWalletTransaction alloc] init];
    transaction.transactionId = transactionId;
    transaction.direction = [object flag:@"incoming"] ? TGWalletTransactionDirectionIncoming : TGWalletTransactionDirectionOutgoing;
    transaction.gasless = [object flag:@"gasless"];
    transaction.failed = [object flag:@"failed"];
    transaction.keyChange = [object flag:@"key_change"];
    transaction.commentEncrypted = [object flag:@"comment_encrypted"];
    transaction.amount = [object int64Field:@"amount"];
    transaction.fee = [object int64Field:@"fee"];
    transaction.date = [object int32Field:@"date"];
    transaction.peer = [TGWalletTransactionPeer peerWithObject:[object objectField:@"peer"]];
    transaction.comment = [object stringField:@"comment"].length != 0 ? [object stringField:@"comment"] : nil;
    transaction.transactionHash = TGWalletNonEmptyString([object stringField:@"tx_hash"]);
    transaction.nft = [TGWalletNftItem itemWithObject:[object objectField:@"nft"]];
    return transaction;
}

- (bool)isVisibleInHistory
{
    if (_failed || _keyChange)
        return true;
    if (_nft != nil)
        return true;
    if (_direction == TGWalletTransactionDirectionIncoming)
        return _amount >= TGWalletMinimumVisibleIncomingAmount;
    return true;
}

- (int64_t)signedDisplayAmount
{
    if (_keyChange)
        return -(llabs(_amount) + _fee);
    int64_t magnitude = llabs(_amount);
    return _direction == TGWalletTransactionDirectionIncoming ? magnitude : -magnitude;
}

@end

@interface TGWalletConfiguration ()

@property (nonatomic) bool available;
@property (nonatomic, strong) NSString *explorerUrl;
@property (nonatomic) int64_t transferMinAmount;
@property (nonatomic) double gramUsdRate;

@end

@implementation TGWalletConfiguration

+ (TGWalletConfiguration *)configurationWithAppConfiguration:(NSDictionary *)configuration
{
    TGWalletConfiguration *result = [[TGWalletConfiguration alloc] init];
    result.available = TGAppConfigurationBool(configuration, @"wallet_available", false);
    result.explorerUrl = TGWalletNonEmptyString(TGAppConfigurationString(configuration, @"ton_blockchain_explorer_url")) ?: TGWalletDefaultExplorerUrl;
    double minAmount = TGAppConfigurationDouble(configuration, @"wallet_transfer_min_nanos", (double)TGWalletDefaultTransferMinAmount);
    result.transferMinAmount = (minAmount >= 0.0 && minAmount < 9.0e18 && floor(minAmount) == minAmount) ? (int64_t)minAmount : TGWalletDefaultTransferMinAmount;
    double rate = TGAppConfigurationDouble(configuration, @"ton_usd_rate", 0.0);
    result.gramUsdRate = rate > 0.0 ? rate : 0.0;
    return result;
}

- (NSURL *)explorerUrlWithPath:(NSString *)path
{
    NSString *base = [_explorerUrl hasSuffix:@"/"] ? _explorerUrl : [_explorerUrl stringByAppendingString:@"/"];
    return [NSURL URLWithString:[base stringByAppendingString:path]];
}

- (NSURL *)explorerUrlForAddress:(NSString *)address
{
    if (address.length == 0)
        return nil;
    NSString *encoded = [address stringByAddingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    return encoded == nil ? nil : [self explorerUrlWithPath:[@"address/" stringByAppendingString:encoded]];
}

- (NSURL *)explorerUrlForTransactionHash:(NSString *)transactionHash
{
    NSString *normalized = [[transactionHash stringByReplacingOccurrencesOfString:@"-" withString:@"+"] stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while (normalized.length % 4 != 0)
        normalized = [normalized stringByAppendingString:@"="];
    NSData *data = normalized.length == 0 ? nil : [[NSData alloc] initWithBase64Encoding:normalized];
    if (data.length != 32)
        return nil;
    NSMutableString *hex = [[NSMutableString alloc] initWithCapacity:64];
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    for (NSUInteger index = 0; index < data.length; index++)
        [hex appendFormat:@"%02x", bytes[index]];
    return [self explorerUrlWithPath:[@"transaction/" stringByAppendingString:hex]];
}

@end

NSString *TGWalletShortAddress(NSString *address)
{
    if (address.length == 0)
        return TGLocalized(@"Wallet.Transaction.UnknownAddress");
    if (address.length <= 8)
        return address;
    return [[NSString alloc] initWithFormat:@"%@…%@", [address substringToIndex:4], [address substringFromIndex:address.length - 4]];
}

NSString *TGWalletGramAmountWithCurrencyString(int64_t value, NSInteger maxDecimalPositions)
{
    NSString *amount = TGWalletFormatGramAmount(value, maxDecimalPositions);
    uint64_t magnitude = value < 0 ? (uint64_t)(-(value + 1)) + 1 : (uint64_t)value;
    bool single = magnitude == (uint64_t)TGWalletNanosPerGram;
    return [[NSString alloc] initWithFormat:TGLocalized(single ? @"OnegramWallet.GramAmountOne" : @"OnegramWallet.GramAmountMany"), amount];
}

static uint16_t TGWalletAddressChecksum(const uint8_t *bytes, NSUInteger length)
{
    uint16_t crc = 0;
    for (NSUInteger index = 0; index < length; index++)
    {
        crc ^= (uint16_t)((uint16_t)bytes[index] << 8);
        for (int bit = 0; bit < 8; bit++)
            crc = (crc & 0x8000) != 0 ? (uint16_t)((crc << 1) ^ 0x1021) : (uint16_t)(crc << 1);
    }
    return crc;
}

static int TGWalletHexValue(unichar c)
{
    if (c >= '0' && c <= '9')
        return c - '0';
    if (c >= 'a' && c <= 'f')
        return c - 'a' + 10;
    if (c >= 'A' && c <= 'F')
        return c - 'A' + 10;
    return -1;
}

static bool TGWalletParseAddress(NSString *address, int32_t *workchain, uint8_t hash[32])
{
    NSString *trimmed = [address stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRange colon = [trimmed rangeOfString:@":"];
    if (colon.location != NSNotFound)
    {
        NSString *workchainString = [trimmed substringToIndex:colon.location];
        NSString *hex = [trimmed substringFromIndex:colon.location + 1];
        if (workchainString.length == 0 || workchainString.length > 11 || hex.length != 64)
            return false;
        char *end = NULL;
        const char *workchainChars = workchainString.UTF8String;
        long value = strtol(workchainChars, &end, 10);
        if (end == NULL || *end != 0 || value < INT32_MIN || value > INT32_MAX)
            return false;
        for (NSUInteger index = 0; index < 32; index++)
        {
            int high = TGWalletHexValue([hex characterAtIndex:index * 2]);
            int low = TGWalletHexValue([hex characterAtIndex:index * 2 + 1]);
            if (high < 0 || low < 0)
                return false;
            hash[index] = (uint8_t)((high << 4) | low);
        }
        *workchain = (int32_t)value;
        return true;
    }
    if (trimmed.length != 48)
        return false;
    NSString *normalized = [[trimmed stringByReplacingOccurrencesOfString:@"-" withString:@"+"] stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    NSData *data = [[NSData alloc] initWithBase64Encoding:normalized];
    if (data.length != 36)
        return false;
    const uint8_t *bytes = (const uint8_t *)data.bytes;
    uint16_t checksum = (uint16_t)(((uint16_t)bytes[34] << 8) | bytes[35]);
    if (TGWalletAddressChecksum(bytes, 34) != checksum)
        return false;
    *workchain = (int8_t)bytes[1];
    memcpy(hash, bytes + 2, 32);
    return true;
}

bool TGWalletAddressesEqual(NSString *lhs, NSString *rhs)
{
    if (lhs.length == 0 || rhs.length == 0)
        return false;
    if ([lhs isEqualToString:rhs])
        return true;
    int32_t lhsWorkchain = 0;
    int32_t rhsWorkchain = 0;
    uint8_t lhsHash[32];
    uint8_t rhsHash[32];
    if (!TGWalletParseAddress(lhs, &lhsWorkchain, lhsHash) || !TGWalletParseAddress(rhs, &rhsWorkchain, rhsHash))
        return false;
    return lhsWorkchain == rhsWorkchain && memcmp(lhsHash, rhsHash, 32) == 0;
}

NSArray *TGWalletFiatCurrencyCodes(void)
{
    static NSArray *codes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        codes = @[@"USD", @"EUR", @"RUB", @"CNY", @"AED", @"AFN", @"ALL", @"AMD", @"ARS", @"AUD", @"AZN", @"BAM", @"BDT", @"BGN", @"BHD", @"BND", @"BOB", @"BRL", @"BYN", @"CAD", @"CHF", @"CLP", @"COP", @"CRC", @"CZK", @"DKK", @"DOP", @"DZD", @"EGP", @"ETB", @"GBP", @"GEL", @"GHS", @"GTQ", @"HKD", @"HNL", @"HRK", @"HUF", @"IDR", @"ILS", @"INR", @"IQD", @"IRR", @"ISK", @"JMD", @"JOD", @"JPY", @"KES", @"KGS", @"KRW", @"KZT", @"LBP", @"LKR", @"MAD", @"MDL", @"MMK", @"MNT", @"MOP", @"MUR", @"MVR", @"MXN", @"MYR", @"MZN", @"NGN", @"NIO", @"NOK", @"NPR", @"NZD", @"PAB", @"PEN", @"PHP", @"PKR", @"PLN", @"PYG", @"QAR", @"RON", @"RSD", @"SAR", @"SEK", @"SGD", @"SYP", @"THB", @"TJS", @"TRY", @"TTD", @"TWD", @"TZS", @"UAH", @"UGX", @"UYU", @"UZS", @"VND", @"YER", @"ZAR"];
    });
    return codes;
}

NSString *TGWalletFiatCurrencySymbol(NSString *code)
{
    static NSDictionary *symbols = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        symbols = @{@"USD": @"$", @"EUR": @"€", @"RUB": @"₽", @"CNY": @"¥", @"AFN": @"؋", @"AMD": @"֏", @"AUD": @"A$", @"AZN": @"₼", @"BDT": @"৳", @"BRL": @"R$", @"CAD": @"CA$", @"CRC": @"₡", @"EGP": @"E£", @"GBP": @"£", @"GEL": @"₾", @"GHS": @"GH₵", @"HKD": @"HK$", @"ILS": @"₪", @"INR": @"₹", @"JPY": @"JP¥", @"KRW": @"₩", @"KZT": @"₸", @"MNT": @"₮", @"MXN": @"MX$", @"NGN": @"₦", @"NZD": @"NZ$", @"PHP": @"₱", @"PYG": @"₲", @"THB": @"฿", @"TRY": @"₺", @"TWD": @"NT$", @"UAH": @"₴", @"VND": @"₫"};
    });
    return symbols[code] ?: code;
}

NSString *TGWalletFiatCurrencyName(NSString *code)
{
    NSString *name = [[effectiveLocalization() locale] displayNameForKey:NSLocaleCurrencyCode value:code];
    name = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length != 0 && [name caseInsensitiveCompare:code] != NSOrderedSame)
        return name;
    NSLocale *englishLocale = [[NSLocale alloc] initWithLocaleIdentifier:@"en"];
    return [englishLocale displayNameForKey:NSLocaleCurrencyCode value:code] ?: code;
}
