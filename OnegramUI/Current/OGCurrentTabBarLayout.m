#import "OGCurrentTabBarLayout.h"

#import <math.h>

#import "../../OnegramPlatform/OGPlatformGraphics.h"

const CGFloat OGCurrentTabBarInnerInset = 4.0f;
const CGFloat OGCurrentTabBarItemLength = 56.0f;
const CGFloat OGCurrentTabBarCompactItemThickness = 40.0f;
const CGFloat OGCurrentTabBarCompactBarThickness = 48.0f;
const CGFloat OGCurrentTabBarSystemBarThickness = 62.0f;
const CGFloat OGCurrentTabBarSystemItemThickness = 54.0f;

static const CGFloat OGCurrentTabBarCompactFillThreshold = 60.0f;

static CGFloat OGCurrentTabBarWidthAtIndex(NSArray *widths, NSUInteger index)
{
    return (CGFloat)[(NSNumber *)[widths objectAtIndex:index] doubleValue];
}

CGSize OGCurrentTabBarItemsLayout(BOOL compact, NSArray *unboundItemWidths, CGFloat availableLength, NSMutableArray *itemFrames)
{
    NSUInteger count = unboundItemWidths.count;
    CGFloat thickness = compact ? OGCurrentTabBarCompactItemThickness : OGCurrentTabBarItemLength;
    CGFloat *lengths = count == 0 ? NULL : (CGFloat *)calloc(count, sizeof(CGFloat));
    if (!compact && count != 0)
    {
        CGFloat availableItemsLength = availableLength - OGCurrentTabBarInnerInset * 2.0f;
        CGFloat equalLength = OGPlatformPixelFloor(availableItemsLength / (CGFloat)count);
        BOOL allFit = YES;
        CGFloat totalWidth = 0.0f;
        for (NSUInteger index = 0; index < count; index++)
        {
            CGFloat width = OGCurrentTabBarWidthAtIndex(unboundItemWidths, index);
            totalWidth += width;
            if (width > equalLength)
                allFit = NO;
        }
        CGFloat weight = totalWidth > 0.0f ? availableItemsLength / totalWidth : 0.0f;
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] = allFit ? equalLength : OGPlatformPixelFloor(OGCurrentTabBarWidthAtIndex(unboundItemWidths, index) * weight);
    }
    else if (compact && count != 0 && availableLength - ((CGFloat)count * OGCurrentTabBarItemLength + OGCurrentTabBarInnerInset * 2.0f) < OGCurrentTabBarCompactFillThreshold)
    {
        CGFloat equalLength = OGPlatformPixelFloor((availableLength - OGCurrentTabBarInnerInset * 2.0f) / (CGFloat)count);
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] = equalLength;
    }
    else
    {
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] = OGCurrentTabBarItemLength;
    }

    CGFloat position = OGCurrentTabBarInnerInset;
    for (NSUInteger index = 0; index < count; index++)
    {
        [itemFrames addObject:[NSValue valueWithCGRect:CGRectMake(position, OGCurrentTabBarInnerInset, lengths[index], thickness)]];
        position += lengths[index];
    }
    free(lengths);
    return CGSizeMake(position + OGCurrentTabBarInnerInset, thickness + OGCurrentTabBarInnerInset * 2.0f);
}

CGSize OGCurrentTabBarSystemItemsLayout(NSArray *fittedItemWidths, CGFloat availableLength, BOOL hasAccessory, CGFloat scale, NSMutableArray *itemFrames)
{
    NSUInteger count = fittedItemWidths.count;
    if (count == 0)
        return CGSizeMake(OGCurrentTabBarInnerInset * 2.0f, OGCurrentTabBarSystemBarThickness);

    if (count == 5 && !hasAccessory)
    {
        CGFloat usable = MAX(0, availableLength - 2 * OGCurrentTabBarInnerInset);
        CGFloat pixels = MAX(1, scale);
        CGFloat start = OGCurrentTabBarInnerInset;
        for (NSUInteger index = 0; index < count; index++)
        {
            CGFloat end = OGCurrentTabBarInnerInset + floor(usable * (index + 1) * pixels / count + 0.5f) / pixels;
            [itemFrames addObject:[NSValue valueWithCGRect:CGRectMake(start, OGCurrentTabBarInnerInset, end - start, OGCurrentTabBarSystemItemThickness)]];
            start = end;
        }
        return CGSizeMake(availableLength, OGCurrentTabBarSystemBarThickness);
    }

    BOOL flexible = count > 3 || hasAccessory;
    CGFloat sideInset = count > 4 ? 15.0f : 24.0f;
    CGFloat spacing = flexible ? 0.0f : 32.0f;
    CGFloat padding = flexible ? 12.0f : 0.0f;
    CGFloat gapCount = (CGFloat)(count - 1);

    CGFloat *lengths = (CGFloat *)calloc(count, sizeof(CGFloat));
    CGFloat maximumLength = 0.0f;
    CGFloat totalLength = 0.0f;
    for (NSUInteger index = 0; index < count; index++)
    {
        lengths[index] = MAX(OGCurrentTabBarSystemItemThickness, OGCurrentTabBarWidthAtIndex(fittedItemWidths, index) + padding);
        maximumLength = MAX(maximumLength, lengths[index]);
        totalLength += lengths[index];
    }

    CGFloat barLength;
    if (!flexible)
    {
        CGFloat ideal = (CGFloat)floor((sideInset * 2.0f + gapCount * spacing + (CGFloat)count * maximumLength) * scale + 0.5f) / scale;
        barLength = MIN(MAX(ideal, 0.0f), availableLength);
    }
    else
        barLength = availableLength;

    CGFloat initialItemsLength = barLength - sideInset * 2.0f;
    CGFloat clampedMaximumLength = MIN(MAX(maximumLength, 0.0f), initialItemsLength);
    CGFloat equalLength = (initialItemsLength - gapCount * (flexible ? 2.0f : spacing)) / (CGFloat)count;
    CGFloat fittedLength = MIN(clampedMaximumLength, equalLength);
    CGFloat contentInset = sideInset;
    CGFloat itemsLength = initialItemsLength;

    if (!flexible)
    {
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] = fittedLength;
        totalLength = fittedLength * (CGFloat)count;
    }
    else
    {
        BOOL equalLengths;
        CGFloat cappedInset = -1.0f;
        if (gapCount > 0.0f && (initialItemsLength - totalLength) / gapCount < 14.0f)
        {
            equalLengths = NO;
            cappedInset = 14.0f;
        }
        else if (OGCurrentTabBarSystemItemThickness >= clampedMaximumLength)
            equalLengths = YES;
        else
        {
            equalLengths = clampedMaximumLength <= equalLength;
            cappedInset = 18.0f;
        }
        if (cappedInset >= 0.0f)
        {
            contentInset = MIN(sideInset, cappedInset);
            itemsLength = barLength - contentInset * 2.0f;
        }
        if (equalLengths)
        {
            CGFloat length = count < 2 ? equalLength : MAX(fittedLength, itemsLength / (CGFloat)count - (contentInset - OGCurrentTabBarInnerInset));
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] = length;
            totalLength = length * (CGFloat)count;
        }
        else if (totalLength < itemsLength)
        {
            CGFloat factor = itemsLength / totalLength;
            for (NSUInteger index = 0; index < count; index++)
                lengths[index] *= factor;
            totalLength = itemsLength;
        }
    }

    CGFloat overflow = totalLength - itemsLength + (flexible ? 0.0f : gapCount * spacing);
    if (overflow > 0.0f)
    {
        CGFloat reduction = overflow / (CGFloat)count;
        for (NSUInteger index = 0; index < count; index++)
            lengths[index] -= reduction;
        totalLength = itemsLength;
    }

    CGFloat gap = gapCount > 0.0f ? (flexible ? (itemsLength - totalLength) / gapCount : spacing) : 0.0f;
    CGFloat outset = contentInset - OGCurrentTabBarInnerInset;
    CGFloat position = contentInset;
    for (NSUInteger index = 0; index < count; index++)
    {
        [itemFrames addObject:[NSValue valueWithCGRect:CGRectMake(position - outset, OGCurrentTabBarInnerInset, lengths[index] + outset * 2.0f, OGCurrentTabBarSystemItemThickness)]];
        position += lengths[index] + gap;
    }
    free(lengths);
    return CGSizeMake(barLength, OGCurrentTabBarSystemBarThickness);
}

CGRect OGCurrentTabBarLensSelectionFrame(CGSize barSize, BOOL hasSelectedItem, CGRect selectedItemFrame, BOOL dragging, CGFloat dragOrigin, CGFloat dragItemLength)
{
    CGFloat origin;
    CGFloat length;
    if (dragging)
    {
        origin = dragOrigin;
        length = dragItemLength + OGCurrentTabBarInnerInset * 2.0f;
    }
    else if (hasSelectedItem)
    {
        CGRect itemFrame = selectedItemFrame;
        if (itemFrame.size.width < itemFrame.size.height)
            itemFrame = CGRectInset(itemFrame, (CGFloat)floor((itemFrame.size.height * 1.2f - itemFrame.size.width) * -0.5f), 0.0f);
        origin = itemFrame.origin.x - OGCurrentTabBarInnerInset;
        length = itemFrame.size.width + OGCurrentTabBarInnerInset * 2.0f;
    }
    else
    {
        origin = 0.0f;
        length = OGCurrentTabBarItemLength;
    }
    origin = MAX(0.0f, MIN(origin, barSize.width - length));
    return CGRectMake(origin, 0.0f, length, barSize.height);
}

NSInteger OGCurrentTabBarItemIndexAtPoint(CGPoint point, NSArray *itemFrames)
{
    NSInteger containing = -1;
    CGFloat containingDistance = 0.0f;
    NSInteger closest = -1;
    CGFloat closestDistance = 0.0f;
    for (NSUInteger index = 0; index < itemFrames.count; index++)
    {
        CGRect frame = [(NSValue *)[itemFrames objectAtIndex:index] CGRectValue];
        CGFloat distance = (CGFloat)fabs(point.x - CGRectGetMidX(frame));
        if (CGRectContainsPoint(frame, point) && (containing < 0 || distance < containingDistance))
        {
            containing = (NSInteger)index;
            containingDistance = distance;
        }
        if (closest < 0 || distance < closestDistance)
        {
            closest = (NSInteger)index;
            closestDistance = distance;
        }
    }
    return containing >= 0 ? containing : closest;
}

CGFloat OGCurrentTabBarFloatingBottomInset(CGFloat bottomInset)
{
    return MAX(bottomInset, 8.0f);
}
