#include "net/root_store.h"

namespace mh::net {

RootRange rootsWithSubjectHash(u32 subjectHash)
{
    usize low = 0;
    usize high = kRootCertificateCount;
    while (low < high) {
        usize middle = low + (high - low) / 2;
        if (kRootCertificates[middle].subjectHash < subjectHash)
            low = middle + 1;
        else
            high = middle;
    }
    usize end = low;
    while (end < kRootCertificateCount && kRootCertificates[end].subjectHash == subjectHash)
        ++end;
    return RootRange { low, end };
}

}
