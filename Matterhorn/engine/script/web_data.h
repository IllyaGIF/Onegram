#pragma once

#include "base/vector.h"
#include "net/mime_type.h"

#include "js/js.h"

namespace mh::script {

inline constexpr const char* kSharedKeyNames[] = { "eventKey", "blobKey", "fileKey", "parametersKey", "formKey", "headersKey", "requestKey", "responseKey", "bodyKey", "imageDataKey", "imageBitmapKey", "canvasKey", "canvasPathKey", "portKey" };
inline constexpr usize kSharedKeyCount = sizeof(kSharedKeyNames) / sizeof(kSharedKeyNames[0]);

enum class WebDataOperation : u8 {
    UrlParts,
    SetUrlPart,
    ParseForm,
    MimeType,
    ExtractMimeType,
    EncodeUtf8,
    DecodeUtf8,
    EncodeUtf8Into,
    TextEncoding,
    TextDecoder,
    DecodeLegacyText,
    DecodeResponseText,
    MatchesIntegrity,
    ErrorSite,
    CopyEvent,
    DefineTrusted,
    DetachBuffer,
    IsBuffer,
    RandomValues,
    EncodeText,
    StreamLibrary,
    DefineLazy,
    RunMicrotasks,
    Compressor,
    Compress,
};

class ResponseFormat {
public:
    bool read(js::Context* context, js::Value contentType, js::Value overrideType);

    StringView essence;
    StringView charset;
    bool xml { false };

private:
    net::MimeType m_mime;
    net::MimeType m_override;
};

js::Value webData(js::Context* context, js::ClassId stateClass, WebDataOperation operation, int count, js::Value* arguments);

}
