#pragma once

#include "base/memory.h"
#include "image/image.h"

#include <string.h>

namespace mh::image {

inline constexpr usize kMaximumWorkingMemory = 96u << 20;

inline bool allocateBitmap(Bitmap& bitmap, u32 width, u32 height)
{
    bitmap.width = width;
    bitmap.height = height;
    bitmap.pixels = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(width) * height * sizeof(u32)));
    if (!bitmap.pixels)
        bitmap = {};
    return bitmap.pixels != nullptr;
}

class Downscaler {
public:
    Downscaler(Bitmap& target, u32 sourceWidth, u32 level)
        : m_target(target)
        , m_sourceWidth(sourceWidth)
        , m_level(level)
    {
    }

    ~Downscaler()
    {
        if (m_sums)
            memory::deallocate(Pool::Image, m_sums, static_cast<usize>(m_target.width) * 4 * sizeof(u32));
    }

    bool initialize()
    {
        if (!m_level)
            return true;
        m_sums = static_cast<u32*>(memory::tryAllocate(Pool::Image, static_cast<usize>(m_target.width) * 4 * sizeof(u32)));
        if (m_sums)
            memset(m_sums, 0, static_cast<usize>(m_target.width) * 4 * sizeof(u32));
        return m_sums != nullptr;
    }

    void addRow(const u32* row, u32 sourceRow)
    {
        if (!m_level) {
            memcpy(m_target.pixels + static_cast<usize>(sourceRow) * m_target.width, row, static_cast<usize>(m_target.width) * sizeof(u32));
            return;
        }
        for (u32 x = 0; x < m_sourceWidth; ++x) {
            u32 pixel = row[x];
            u32* sum = m_sums + (x >> m_level) * 4;
            sum[0] += pixel >> 24;
            sum[1] += (pixel >> 16) & 0xff;
            sum[2] += (pixel >> 8) & 0xff;
            sum[3] += pixel & 0xff;
        }
        u32 factor = 1u << m_level;
        u32 targetRow = sourceRow >> m_level;
        bool lastInBand = ((sourceRow + 1) & (factor - 1)) == 0 || sourceRow + 1 == m_sourceHeight;
        if (lastInBand)
            flush(targetRow, sourceRow + 1 - (targetRow << m_level));
    }

    void setSourceHeight(u32 height) { m_sourceHeight = height; }

private:
    void flush(u32 targetRow, u32 rows)
    {
        u32* output = m_target.pixels + static_cast<usize>(targetRow) * m_target.width;
        u32 factor = 1u << m_level;
        for (u32 x = 0; x < m_target.width; ++x) {
            u32 columns = (x + 1) * factor <= m_sourceWidth ? factor : m_sourceWidth - x * factor;
            u32 count = columns * rows;
            u32* sum = m_sums + x * 4;
            u32 half = count / 2;
            output[x] = (((sum[0] + half) / count) << 24) | (((sum[1] + half) / count) << 16) | (((sum[2] + half) / count) << 8) | ((sum[3] + half) / count);
            sum[0] = sum[1] = sum[2] = sum[3] = 0;
        }
    }

    Bitmap& m_target;
    u32* m_sums { nullptr };
    u32 m_sourceWidth;
    u32 m_sourceHeight { 0 };
    u32 m_level;
};

}
