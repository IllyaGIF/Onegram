#pragma once

#include "base/string_view.h"
#include "base/vector.h"

#include <lexbor/html/tokenizer.h>

namespace mh::dom {

class ScannedTag {
public:
    explicit ScannedTag(const lxb_html_token_t& token)
        : m_token(token)
    {
    }

    lxb_tag_id_t id() const { return m_token.tag_id; }
    bool closes() const { return m_token.type & LXB_HTML_TOKEN_TYPE_CLOSE; }
    const lxb_html_token_attr_t* find(StringView name) const;

private:
    const lxb_html_token_t& m_token;
};

StringView attribute(const ScannedTag& tag, StringView name);
bool hasAttribute(const ScannedTag& tag, StringView name);

class PreloadScannerClient {
public:
    virtual void onScannedTag(const ScannedTag& tag) = 0;

protected:
    ~PreloadScannerClient() = default;
};

class PreloadScanner {
public:
    PreloadScanner(PreloadScannerClient& client, bool scripting);
    ~PreloadScanner();

    PreloadScanner(const PreloadScanner&) = delete;
    PreloadScanner& operator=(const PreloadScanner&) = delete;

    void scan(StringView markup);

private:
    enum class Scope : u8 {
        Template,
        ShadowTemplate,
        Foreign,
        Integration,
    };

    static lxb_html_token_t* tokenDone(lxb_html_tokenizer_t* tokenizer, lxb_html_token_t* token, void* context);
    void handle(const lxb_html_token_t& token);
    void open(const ScannedTag& tag, bool selfClosing);
    void close(const ScannedTag& tag);
    bool inForeign() const { return !m_scopes.isEmpty() && m_scopes.last().scope == Scope::Foreign; }

    struct OpenScope {
        lxb_tag_id_t tag;
        Scope scope;
    };

    PreloadScannerClient& m_client;
    lxb_html_tokenizer_t* m_tokenizer { nullptr };
    Vector<OpenScope, Pool::Dom> m_scopes;
    u32 m_inertDepth { 0 };
    bool m_scripting;
};

}
