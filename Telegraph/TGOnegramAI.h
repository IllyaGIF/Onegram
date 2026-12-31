#import <Foundation/Foundation.h>

@class SSignal;

typedef enum {
    TGOnegramAIRewriteImprove = 0,
    TGOnegramAIRewriteGrammar = 1,
    TGOnegramAIRewriteShorten = 2,
    TGOnegramAIRewriteFormal = 3,
    TGOnegramAIRewriteFriendly = 4
} TGOnegramAIRewriteMode;

@interface TGOnegramAI : NSObject

+ (bool)isConfigured;
+ (bool)isAvailable;
+ (NSString *)completeWithSystemPrompt:(NSString *)systemPrompt messages:(NSArray *)messages temperature:(double)temperature error:(NSError **)error;
+ (SSignal *)completionWithSystemPrompt:(NSString *)systemPrompt messages:(NSArray *)messages;

+ (NSArray *)rewriteModeTitles;
+ (SSignal *)rewriteText:(NSString *)text mode:(TGOnegramAIRewriteMode)mode;
+ (SSignal *)summarizeText:(NSString *)text;
+ (SSignal *)summarizeConversation:(NSString *)transcript;
+ (SSignal *)translateText:(NSString *)text context:(NSString *)context targetLanguageName:(NSString *)languageName;

+ (NSArray *)roles;
+ (void)setRoles:(NSArray *)roles;
+ (NSArray *)defaultRoles;

@end
