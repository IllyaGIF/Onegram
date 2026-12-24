#include "text/unicode.h"

namespace mh::text {

namespace {

constexpr u32 kHangulSBase = 0xAC00;
constexpr u32 kHangulLBase = 0x1100;
constexpr u32 kHangulVBase = 0x1161;
constexpr u32 kHangulTBase = 0x11A7;
constexpr u32 kHangulLCount = 19;
constexpr u32 kHangulVCount = 21;
constexpr u32 kHangulTCount = 28;
constexpr u32 kHangulNCount = kHangulVCount * kHangulTCount;
constexpr u32 kHangulSCount = kHangulLCount * kHangulNCount;

void decomposeInto(u32 codePoint, Vector<u32>& output)
{
    if (codePoint >= kHangulSBase && codePoint < kHangulSBase + kHangulSCount) {
        u32 index = codePoint - kHangulSBase;
        output.push(kHangulLBase + index / kHangulNCount);
        output.push(kHangulVBase + (index % kHangulNCount) / kHangulTCount);
        u32 trailing = index % kHangulTCount;
        if (trailing)
            output.push(kHangulTBase + trailing);
        return;
    }
    const u32* data = nullptr;
    u32 length = canonicalDecomposition(codePoint, data);
    if (length) {
        output.append(data, length);
        return;
    }
    output.push(codePoint);
}

u32 composePair(u32 first, u32 second)
{
    if (first >= kHangulLBase && first < kHangulLBase + kHangulLCount && second >= kHangulVBase && second < kHangulVBase + kHangulVCount)
        return kHangulSBase + ((first - kHangulLBase) * kHangulVCount + (second - kHangulVBase)) * kHangulTCount;
    if (first >= kHangulSBase && first < kHangulSBase + kHangulSCount && (first - kHangulSBase) % kHangulTCount == 0 && second > kHangulTBase && second < kHangulTBase + kHangulTCount)
        return first + (second - kHangulTBase);
    return primaryComposite(first, second);
}

void canonicalOrder(Vector<u32>& buffer)
{
    for (usize index = 1; index < buffer.size(); ++index) {
        u8 currentClass = combiningClass(buffer[index]);
        if (!currentClass)
            continue;
        usize position = index;
        while (position > 0) {
            u8 previousClass = combiningClass(buffer[position - 1]);
            if (previousClass <= currentClass)
                break;
            swap(buffer[position - 1], buffer[position]);
            --position;
        }
    }
}

void compose(Vector<u32>& buffer)
{
    if (buffer.isEmpty())
        return;
    usize starterPosition = 0;
    u32 starter = buffer[0];
    int lastClass = combiningClass(starter) ? 256 : 0;
    bool starterKnown = combiningClass(starter) == 0;
    usize outputPosition = 1;
    for (usize inputPosition = 1; inputPosition < buffer.size(); ++inputPosition) {
        u32 character = buffer[inputPosition];
        int characterClass = combiningClass(character);
        if (starterKnown && (lastClass < characterClass || lastClass == 0)) {
            u32 composite = composePair(starter, character);
            if (composite) {
                buffer[starterPosition] = composite;
                starter = composite;
                continue;
            }
        }
        if (characterClass == 0) {
            starterPosition = outputPosition;
            starter = character;
            starterKnown = true;
        }
        lastClass = characterClass;
        buffer[outputPosition++] = character;
    }
    buffer.resize(outputPosition);
}

}

void normalizeNfc(const u32* input, usize length, Vector<u32>& output)
{
    output.clear();
    output.reserve(length);
    for (usize index = 0; index < length; ++index)
        decomposeInto(input[index], output);
    canonicalOrder(output);
    compose(output);
}

bool isNfc(const u32* input, usize length)
{
    u8 lastClass = 0;
    bool quick = true;
    for (usize index = 0; index < length; ++index) {
        u32 codePoint = input[index];
        u8 currentClass = combiningClass(codePoint);
        if ((currentClass && lastClass > currentClass) || nfcQuickCheck(codePoint) != NfcQuickCheck::Yes) {
            quick = false;
            break;
        }
        lastClass = currentClass;
    }
    if (quick)
        return true;
    Vector<u32> normalized;
    normalizeNfc(input, length, normalized);
    if (normalized.size() != length)
        return false;
    for (usize index = 0; index < length; ++index) {
        if (normalized[index] != input[index])
            return false;
    }
    return true;
}

}
