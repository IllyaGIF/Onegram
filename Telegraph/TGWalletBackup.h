#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

typedef enum {
    TGWalletOperationErrorGeneric,
    TGWalletOperationErrorNetwork,
    TGWalletOperationErrorPasswordRequired,
    TGWalletOperationErrorInvalidPassword,
    TGWalletOperationErrorTwoStepMissing,
    TGWalletOperationErrorPasswordTooFresh,
    TGWalletOperationErrorSessionTooFresh,
    TGWalletOperationErrorBackupDisabled,
    TGWalletOperationErrorBackupNotAvailable,
    TGWalletOperationErrorTokenInvalid,
    TGWalletOperationErrorTokenExpired,
    TGWalletOperationErrorClientKeyInvalid,
    TGWalletOperationErrorPartUnavailable,
    TGWalletOperationErrorInvalidBackupData,
    TGWalletOperationErrorReplacementInvalid,
    TGWalletOperationErrorPublicKeyInvalid,
    TGWalletOperationErrorProofInvalid,
    TGWalletOperationErrorProofExpired,
    TGWalletOperationErrorRotationNotFound,
    TGWalletOperationErrorInvalidMnemonic,
    TGWalletOperationErrorWalletKeyMismatch,
    TGWalletOperationErrorWalletChanged
} TGWalletOperationErrorType;

@interface TGWalletOperationError : NSObject

@property (nonatomic, readonly) TGWalletOperationErrorType type;
@property (nonatomic, readonly) int32_t retryAfter;

+ (TGWalletOperationError *)errorWithType:(TGWalletOperationErrorType)type;
+ (TGWalletOperationError *)errorWithNetworkError:(id)error passwordProvided:(bool)passwordProvided;

@end

@interface TGWalletBackup : NSObject

+ (NSArray *)normalizedWords:(NSArray *)words;
+ (NSData *)signingPublicKeyForWords:(NSArray *)words;
+ (NSData *)backupTextForWords:(NSArray *)words;
+ (NSArray *)wordsForBackupText:(NSData *)text;
+ (bool)isMnemonicWord:(NSString *)word;
+ (bool)isValidMnemonic:(NSArray *)words;
+ (NSArray *)mnemonicWordsWithPrefix:(NSString *)prefix limit:(NSUInteger)limit;

+ (SSignal *)exportSecretPhraseWithPassword:(NSString *)password expectedPublicKey:(NSData *)expectedPublicKey;
+ (SSignal *)createWalletWithPassword:(NSString *)password;
+ (SSignal *)importWalletWithWords:(NSArray *)words password:(NSString *)password;
+ (SSignal *)enableBackupWithWords:(NSArray *)words expectedAddress:(NSString *)expectedAddress;
+ (SSignal *)disableBackupWithPassword:(NSString *)password expectedAddress:(NSString *)expectedAddress expectedPublicKey:(NSData *)expectedPublicKey;

@end
