#ifndef OG_COMPAT_CONTACTS_H
#define OG_COMPAT_CONTACTS_H

#import <Foundation/Foundation.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 90000

@interface CNPhoneNumber : NSObject
@property (nonatomic, copy) NSString *stringValue;
+ (instancetype)phoneNumberWithStringValue:(NSString *)stringValue;
- (instancetype)initWithStringValue:(NSString *)string;
@end

@interface CNMutablePostalAddress : NSObject
@property (nonatomic, copy) NSString *street;
@property (nonatomic, copy) NSString *city;
@property (nonatomic, copy) NSString *state;
@property (nonatomic, copy) NSString *postalCode;
@property (nonatomic, copy) NSString *country;
@property (nonatomic, copy) NSString *ISOCountryCode;
@end

@interface CNLabeledValue : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic, retain) id value;
+ (instancetype)labeledValueWithLabel:(NSString *)label value:(id)value;
@end

@interface CNMutableContact : NSObject
@property (nonatomic, copy) NSString *givenName;
@property (nonatomic, copy) NSString *familyName;
@property (nonatomic, copy) NSArray *phoneNumbers;
@property (nonatomic, copy) NSArray *postalAddresses;
@end

typedef NSInteger CNContactFormatterStyle;
enum
{
    CNContactFormatterStyleFullName = 0
};

@interface CNContactFormatter : NSObject
+ (NSString *)stringFromContact:(CNMutableContact *)contact style:(CNContactFormatterStyle)style;
@end

@interface CNContactVCardSerialization : NSObject
+ (NSData *)dataWithContacts:(NSArray *)contacts error:(NSError **)error;
@end

#else

#import <Contacts/CNContact.h>
#import <Contacts/CNMutableContact.h>
#import <Contacts/CNContactProperty.h>
#import <Contacts/CNPhoneNumber.h>
#import <Contacts/CNMutablePostalAddress.h>
#import <Contacts/CNLabeledValue.h>
#import <Contacts/CNContactFormatter.h>
#import <Contacts/CNContactVCardSerialization.h>
#import <Contacts/CNContactStore.h>
#import <Contacts/CNContainer.h>
#import <Contacts/CNGroup.h>

#endif

#endif
