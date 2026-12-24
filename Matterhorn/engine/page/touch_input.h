#pragma once

#include "base/compiler.h"

namespace mh::page {

enum class TouchPhase : u8 { Start, Move, End, Cancel, Pan };

struct TouchInput {
    u32 identifier;
    float clientX;
    float clientY;
    float screenX;
    float screenY;
    bool primary { false };
    bool tapAllowed { true };
    u64 timestamp { 0 };
};

class TouchVelocity {
public:
    void add(u64 timestamp, float x, float y)
    {
        if (m_count && timestamp < m_samples[m_count - 1].timestamp)
            m_count = 0;
        if (m_count && timestamp == m_samples[m_count - 1].timestamp) {
            m_samples[m_count - 1] = { timestamp, x, y };
            return;
        }
        while (m_count && (m_count == 16 || timestamp - m_samples[0].timestamp > 50000)) {
            for (u32 index = 1; index < m_count; ++index)
                m_samples[index - 1] = m_samples[index];
            --m_count;
        }
        m_samples[m_count++] = { timestamp, x, y };
    }

    bool estimate(u64 timestamp, float& x, float& y) const
    {
        x = y = 0;
        if (m_count < 2)
            return false;
        const auto& last = m_samples[m_count - 1];
        const auto& first = m_samples[0];
        if (timestamp < last.timestamp || timestamp - last.timestamp >= 70000 || last.timestamp - first.timestamp < 5000)
            return false;
        const float scale = 1000.0f / static_cast<float>(last.timestamp - first.timestamp);
        x = (first.x - last.x) * scale;
        y = (first.y - last.y) * scale;
        return true;
    }

private:
    struct Sample {
        u64 timestamp;
        float x, y;
    };
    Sample m_samples[16] {};
    u32 m_count { 0 };
};

struct PanGesture {
    u32 identifier { 0 };
    float screenX { 0 };
    float screenY { 0 };
    bool horizontal { false };
    bool vertical { false };
    u64 scroller { 0 };
    float scrollX { 0 };
    float scrollY { 0 };
    float minimumX { 0 };
    float minimumY { 0 };
    float maximumX { 0 };
    float maximumY { 0 };
    float unitsX { 1 };
    float unitsY { 1 };
    bool refused { false };
    bool prevented { false };
};

struct TouchZoom {
    float scale;
    float previousX, previousY;
    float screenX, screenY;
    bool finished;
};

}
