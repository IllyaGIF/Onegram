#pragma once

#include "page/content.h"

#include <stdio.h>

namespace mh::app {

struct DownloadState {
    u32 id { 0 };
    u64 received { 0 };
    u64 total { 0 };
    bool finished { false };
    bool failed { false };
    Vector<char> name;
};

class FileDownload;

class DownloadListener {
public:
    virtual void downloadChanged(FileDownload& download) = 0;

protected:
    ~DownloadListener() = default;
};

class FileDownload final : private net::ResourceClient {
public:
    FileDownload(net::NetworkContext& network, DownloadListener& listener, u32 id);
    ~FileDownload();

    FileDownload(const FileDownload&) = delete;
    FileDownload& operator=(const FileDownload&) = delete;

    void start(const page::DownloadRequest& request, StringView userAgent, const char* path);
    void cancel();

    u32 id() const { return m_id; }
    bool isFinished() const { return m_finished; }
    DownloadState state() const;

private:
    void onResourceRedirect(const net::Url&, u16) override {}
    void onResourceResponse(const net::Url& url, u16 status, const net::HeaderList& headers) override;
    void onResourceData(const u8* data, usize length) override;
    void onResourceFinished(net::NetError error) override;
    void finish(bool failed);

    DownloadListener& m_listener;
    net::ResourceLoader m_loader;
    FILE* m_file { nullptr };
    Vector<char> m_path;
    Vector<char> m_suggestedName;
    Vector<char> m_name;
    u64 m_received { 0 };
    u64 m_total { 0 };
    u64 m_reported { 0 };
    const u32 m_id;
    bool m_finished { false };
    bool m_failed { false };
};

void downloadName(StringView disposition, StringView suggestedName, const net::Url& url, Vector<char>& name);

}
