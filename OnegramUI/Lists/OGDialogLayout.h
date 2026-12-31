#ifndef OG_DIALOG_LAYOUT_H
#define OG_DIALOG_LAYOUT_H

#include <math.h>
#include <stdbool.h>

typedef struct
{
    double width;
    double contentInset;
    double dateOrigin;
    double statusWidth;
    double badgeWidth;
    double mentionWidth;
    double verifiedWidth;
    double premiumWidth;
    double muteWidth;
    double previewPadding;
    double groupIconWidth;
    double trailingInset;
    bool branded;
    bool classic;
    bool current;
    bool encrypted;
    bool muted;
    bool unreadBadge;
    bool pinned;
    bool mention;
    bool deliveryError;
    bool deliveryStatus;
} OGDialogLayoutInput;

typedef struct
{
    double titleOrigin;
    double maximumTitleWidth;
    double rightPadding;
    double previewWidth;
    double authorWidth;
} OGDialogHorizontalLayout;

static inline OGDialogHorizontalLayout OGDialogHorizontalLayoutMake(OGDialogLayoutInput input)
{
    OGDialogHorizontalLayout layout;
    bool counters = input.unreadBadge || input.pinned;
    layout.rightPadding = input.branded ? input.previewPadding : (counters ? input.badgeWidth + (input.current ? 5.0 : 16.0) : 0.0);
    if (!input.branded && input.mention)
    {
        if (input.current)
            layout.rightPadding += input.mentionWidth + (counters ? 4.0 : 5.0);
        else
            layout.rightPadding += counters ? 24.0 : 40.0;
    }
    if (input.deliveryError)
        layout.rightPadding += 36.0;
    if (input.classic)
    {
        layout.rightPadding = 16.0;
        if (counters)
            layout.rightPadding += input.badgeWidth + 7.0;
        if (input.mention)
            layout.rightPadding += input.mentionWidth + 7.0;
        if (input.deliveryError)
            layout.rightPadding += 33.0;
    }
    double titleIconWidth = input.encrypted ? 15.0 : input.groupIconWidth;
    layout.titleOrigin = input.contentInset + titleIconWidth;
    double titleDateSpacing = input.current ? 10.0 : 4.0;
    double deliveryStatusWidth = input.current ? 24.0 : (input.classic ? 18.0 : 20.0);
    double width = input.branded ? input.width - input.contentInset - 8.0 : input.dateOrigin - input.contentInset - titleDateSpacing - (input.deliveryStatus || input.classic ? deliveryStatusWidth : 0.0);
    if (input.branded && input.statusWidth > 0.0)
        width = fmax(34.0, width - input.statusWidth - 3.0);
    width -= titleIconWidth;
    if (input.muted)
        width -= input.muteWidth + 3.0;
    if (input.branded && input.unreadBadge)
        width -= input.badgeWidth + 6.0;
    if (input.branded && input.mention)
        width -= input.mentionWidth + 6.0;
    if (input.verifiedWidth > 0.0)
        width -= input.verifiedWidth + 10.0;
    else if (input.premiumWidth > 0.0)
        width -= input.premiumWidth + 10.0;
    if (input.branded)
        width = fmin(width, input.width - layout.titleOrigin - 75.0);
    layout.maximumTitleWidth = fmax(1.0, width);
    layout.previewWidth = fmax(1.0, input.width - input.contentInset - (input.current ? input.trailingInset : (input.classic ? 10.0 : 7.0)) - layout.rightPadding);
    layout.authorWidth = fmax(1.0, input.width - input.contentInset - (input.current ? input.trailingInset : (input.classic ? 10.0 : 4.0)) - layout.rightPadding);
    return layout;
}

static inline double OGDialogTitleWidth(OGDialogHorizontalLayout layout, double measuredWidth)
{
    return fmax(1.0, fmin(layout.maximumTitleWidth, measuredWidth + 1.0));
}

#endif
