#import <Foundation/Foundation.h>

#import "TLObject.h"

typedef struct {
    int64_t documentId;
    int64_t collectibleId;
    int32_t until;
} TGParsedEmojiStatus;

#ifdef __cplusplus
extern "C" {
#endif

TGParsedEmojiStatus TGParseEmojiStatus(NSInputStream *is, int32_t signature, id<TLSerializationEnvironment> environment, __autoreleasing NSError **error);

#ifdef __cplusplus
}
#endif
