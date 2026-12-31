#import <Foundation/Foundation.h>

@interface TGPendingContactNotes : NSObject

+ (void)setNote:(NSString *)note forPhoneNumbers:(NSArray *)phoneNumbers;
+ (void)contactsImported:(NSArray *)importedPhones requestedPhoneNumbers:(NSArray *)requestedPhoneNumbers;

@end
