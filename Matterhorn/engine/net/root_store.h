#pragma once

#include "base/compiler.h"

namespace mh::net {

struct RootCertificate {
    u32 subjectHash;
    u32 offset;
    u16 length;
    u16 subjectOffset;
    u16 subjectLength;
};

extern const u8 kRootCertificateData[];
extern const RootCertificate kRootCertificates[];
extern const usize kRootCertificateCount;

struct RootRange {
    usize begin;
    usize end;
};

RootRange rootsWithSubjectHash(u32 subjectHash);

}
