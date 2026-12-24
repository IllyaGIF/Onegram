#import <Foundation/Foundation.h>

@class TGTLDynamicObject;
@class TGStarGift;
@class TGWebDocument;

typedef enum {
    TGWalletStateKindNone,
    TGWalletStateKindCreating,
    TGWalletStateKindReady
} TGWalletStateKind;

@interface TGWalletState : NSObject

@property (nonatomic, readonly) TGWalletStateKind kind;
@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, strong, readonly) NSData *publicKey;
@property (nonatomic, readonly) int64_t balance;
@property (nonatomic, readonly) bool backupEnabled;
@property (nonatomic, readonly) bool canExportPhrase;
@property (nonatomic, readonly) bool canEnableBackup;

+ (TGWalletState *)stateWithObject:(TGTLDynamicObject *)object;
- (TGWalletState *)stateWithBalance:(int64_t)balance;

@end

@interface TGWalletNftAttribute : NSObject

@property (nonatomic, strong, readonly) NSString *traitType;
@property (nonatomic, strong, readonly) NSString *value;

@end

@interface TGWalletNftItem : NSObject

@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, strong, readonly) NSString *collectionAddress;
@property (nonatomic, strong, readonly) NSString *ownerAddress;
@property (nonatomic, strong, readonly) NSString *index;
@property (nonatomic, strong, readonly) NSString *name;
@property (nonatomic, strong, readonly) NSString *itemDescription;
@property (nonatomic, strong, readonly) TGWebDocument *image;
@property (nonatomic, strong, readonly) TGWebDocument *imageSmall;
@property (nonatomic, strong, readonly) NSString *contentUrl;
@property (nonatomic, strong, readonly) NSArray *attributes;
@property (nonatomic, strong, readonly) TGStarGift *gift;

+ (TGWalletNftItem *)itemWithObject:(TGTLDynamicObject *)object;
- (NSString *)displayTitle;
- (NSString *)thumbnailUrl;
- (NSString *)imageUrl;

@end

typedef enum {
    TGWalletTransactionPeerKindUser,
    TGWalletTransactionPeerKindChannel,
    TGWalletTransactionPeerKindTelegramGift,
    TGWalletTransactionPeerKindAddress,
    TGWalletTransactionPeerKindOnramp,
    TGWalletTransactionPeerKindUnsupported
} TGWalletTransactionPeerKind;

@interface TGWalletTransactionPeer : NSObject

@property (nonatomic, readonly) TGWalletTransactionPeerKind kind;
@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, strong, readonly) NSString *address;
@property (nonatomic, strong, readonly) NSString *domain;
@property (nonatomic, strong, readonly) NSString *providerName;
@property (nonatomic, readonly) bool ownProfile;

+ (TGWalletTransactionPeer *)peerWithObject:(TGTLDynamicObject *)object;

@end

typedef enum {
    TGWalletTransactionDirectionIncoming,
    TGWalletTransactionDirectionOutgoing
} TGWalletTransactionDirection;

@interface TGWalletTransaction : NSObject

@property (nonatomic, strong, readonly) NSString *transactionId;
@property (nonatomic, readonly) TGWalletTransactionDirection direction;
@property (nonatomic, readonly) bool gasless;
@property (nonatomic, readonly) bool failed;
@property (nonatomic, readonly) bool keyChange;
@property (nonatomic, readonly) bool commentEncrypted;
@property (nonatomic, readonly) int64_t amount;
@property (nonatomic, readonly) int64_t fee;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, strong, readonly) TGWalletTransactionPeer *peer;
@property (nonatomic, strong, readonly) NSString *comment;
@property (nonatomic, strong, readonly) NSString *transactionHash;
@property (nonatomic, strong, readonly) TGWalletNftItem *nft;

+ (TGWalletTransaction *)transactionWithObject:(TGTLDynamicObject *)object;

- (bool)isVisibleInHistory;
- (int64_t)signedDisplayAmount;

@end

@interface TGWalletConfiguration : NSObject

@property (nonatomic, readonly) bool available;
@property (nonatomic, strong, readonly) NSString *explorerUrl;
@property (nonatomic, readonly) int64_t transferMinAmount;
@property (nonatomic, readonly) double gramUsdRate;

+ (TGWalletConfiguration *)configurationWithAppConfiguration:(NSDictionary *)configuration;
- (NSURL *)explorerUrlForAddress:(NSString *)address;
- (NSURL *)explorerUrlForTransactionHash:(NSString *)transactionHash;

@end

#ifdef __cplusplus
extern "C" {
#endif

extern const int64_t TGWalletNanosPerGram;
extern const int64_t TGWalletMinimumVisibleIncomingAmount;

NSString *TGWalletShortAddress(NSString *address);
NSString *TGWalletGramAmountWithCurrencyString(int64_t value, NSInteger maxDecimalPositions);
bool TGWalletAddressesEqual(NSString *lhs, NSString *rhs);
NSArray *TGWalletFiatCurrencyCodes(void);
NSString *TGWalletFiatCurrencySymbol(NSString *code);
NSString *TGWalletFiatCurrencyName(NSString *code);

#ifdef __cplusplus
}
#endif
