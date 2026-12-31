#import <Foundation/Foundation.h>

@class TGRichMessageText;

#ifdef __cplusplus
extern "C" {
#endif

TGRichMessageText *TGRichMessageTextFromEntities(NSString *string, NSArray *entities);
bool TGMessageEntitiesContainSpoiler(NSArray *entities);

#ifdef __cplusplus
}
#endif
