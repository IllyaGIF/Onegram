#import "TGRichMessageInput.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGRichMessage.h"
#import "TGTLDynamic.h"

static TGTLDynamicObject *TGRichMessageInputObject(NSString *constructor, NSDictionary *fields)
{
    return [TGTLDynamicObject objectWithConstructor:constructor fields:fields];
}

static NSString *TGRichMessageInputTextConstructor(TGRichMessageTextKind kind)
{
    switch (kind)
    {
        case TGRichMessageTextKindBold:
            return @"textBold";
        case TGRichMessageTextKindItalic:
            return @"textItalic";
        case TGRichMessageTextKindUnderline:
            return @"textUnderline";
        case TGRichMessageTextKindStrike:
            return @"textStrike";
        case TGRichMessageTextKindFixed:
            return @"textFixed";
        case TGRichMessageTextKindSpoiler:
            return @"textSpoiler";
        default:
            return nil;
    }
}

static TGTLDynamicObject *TGRichMessageInputText(TGRichMessageText *text)
{
    if (text == nil || text.kind == TGRichMessageTextKindEmpty)
        return TGRichMessageInputObject(@"textEmpty", @{});
    if (text.kind == TGRichMessageTextKindPlain)
        return TGRichMessageInputObject(@"textPlain", @{@"text": text.string ?: @""});
    if (text.kind == TGRichMessageTextKindMath)
        return TGRichMessageInputObject(@"textMath", @{@"source": text.string ?: @""});
    if (text.kind == TGRichMessageTextKindUrl)
        return TGRichMessageInputObject(@"textUrl", @{@"text": TGRichMessageInputText([text text]), @"url": text.string ?: @"", @"webpage_id": @0LL});
    if (text.kind == TGRichMessageTextKindConcat)
    {
        NSMutableArray *texts = [[NSMutableArray alloc] initWithCapacity:text.texts.count];
        for (TGRichMessageText *part in text.texts)
            [texts addObject:TGRichMessageInputText(part)];
        return TGRichMessageInputObject(@"textConcat", @{@"texts": texts});
    }
    NSString *constructor = TGRichMessageInputTextConstructor(text.kind);
    if (constructor != nil)
        return TGRichMessageInputObject(constructor, @{@"text": TGRichMessageInputText([text text])});
    return TGRichMessageInputObject(@"textPlain", @{@"text": [text plainText] ?: @""});
}

static NSArray *TGRichMessageInputListItems(TGRichMessageBlock *block, NSString *constructor)
{
    NSMutableArray *items = [[NSMutableArray alloc] initWithCapacity:block.items.count];
    for (TGRichMessageListItem *item in block.items)
    {
        [items addObject:TGRichMessageInputObject(constructor, @{
            @"checkbox": @((item.flags & TGRichMessageListItemFlagCheckbox) != 0),
            @"checked": @((item.flags & TGRichMessageListItemFlagChecked) != 0),
            @"text": TGRichMessageInputText(item.text)
        })];
    }
    return items;
}

static NSArray *TGRichMessageInputTableRows(TGRichMessageBlock *block)
{
    NSMutableArray *rows = [[NSMutableArray alloc] initWithCapacity:block.rows.count];
    for (NSArray *row in block.rows)
    {
        NSMutableArray *cells = [[NSMutableArray alloc] initWithCapacity:row.count];
        for (TGRichMessageTableCell *cell in row)
        {
            NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{
                @"header": @((cell.flags & TGRichMessageTableCellFlagHeader) != 0),
                @"align_center": @((cell.flags & TGRichMessageTableCellFlagAlignCenter) != 0),
                @"align_right": @((cell.flags & TGRichMessageTableCellFlagAlignRight) != 0),
                @"valign_middle": @((cell.flags & TGRichMessageTableCellFlagVerticalAlignMiddle) != 0),
                @"valign_bottom": @((cell.flags & TGRichMessageTableCellFlagVerticalAlignBottom) != 0)
            }];
            if (cell.text != nil && ![cell.text isEmpty])
                fields[@"text"] = TGRichMessageInputText(cell.text);
            if (cell.colspan > 1)
                fields[@"colspan"] = @(cell.colspan);
            if (cell.rowspan > 1)
                fields[@"rowspan"] = @(cell.rowspan);
            [cells addObject:TGRichMessageInputObject(@"pageTableCell", fields)];
        }
        [rows addObject:TGRichMessageInputObject(@"pageTableRow", @{@"cells": cells})];
    }
    return rows;
}

static TGTLDynamicObject *TGRichMessageInputCaption(TGRichMessageBlock *block)
{
    return TGRichMessageInputObject(@"pageCaption", @{@"text": TGRichMessageInputText(block.caption), @"credit": TGRichMessageInputText(block.credit)});
}

static TGTLDynamicObject *TGRichMessageInputBlock(TGRichMessageBlock *block);

static NSArray *TGRichMessageInputBlocks(NSArray *blocks)
{
    NSMutableArray *result = [[NSMutableArray alloc] initWithCapacity:blocks.count];
    for (TGRichMessageBlock *block in blocks)
    {
        TGTLDynamicObject *inputBlock = TGRichMessageInputBlock(block);
        if (inputBlock == nil)
            return nil;
        [result addObject:inputBlock];
    }
    return result;
}

static TGTLDynamicObject *TGRichMessageInputCollage(TGRichMessageBlock *block, NSString *constructor)
{
    NSArray *items = TGRichMessageInputBlocks(block.blocks);
    return items == nil ? nil : TGRichMessageInputObject(constructor, @{@"items": items, @"caption": TGRichMessageInputCaption(block)});
}

static TGTLDynamicObject *TGRichMessageInputBlock(TGRichMessageBlock *block)
{
    TGTLDynamicObject *text = TGRichMessageInputText(block.text);
    switch (block.kind)
    {
        case TGRichMessageBlockKindParagraph:
            return TGRichMessageInputObject(@"pageBlockParagraph", @{@"text": text});
        case TGRichMessageBlockKindHeading:
            return TGRichMessageInputObject([NSString stringWithFormat:@"pageBlockHeading%d", MAX(1, MIN(6, block.level))], @{@"text": text});
        case TGRichMessageBlockKindBlockquote:
            return TGRichMessageInputObject(@"pageBlockBlockquote", @{@"text": text, @"caption": TGRichMessageInputText(block.secondaryText)});
        case TGRichMessageBlockKindPreformatted:
            return TGRichMessageInputObject(@"pageBlockPreformatted", @{@"text": text, @"language": block.string ?: @""});
        case TGRichMessageBlockKindDivider:
            return TGRichMessageInputObject(@"pageBlockDivider", @{});
        case TGRichMessageBlockKindList:
            return TGRichMessageInputObject(@"pageBlockList", @{@"items": TGRichMessageInputListItems(block, @"pageListItemText")});
        case TGRichMessageBlockKindOrderedList:
            return TGRichMessageInputObject(@"pageBlockOrderedList", @{@"items": TGRichMessageInputListItems(block, @"pageListOrderedItemText")});
        case TGRichMessageBlockKindTable:
            return TGRichMessageInputObject(@"pageBlockTable", @{
                @"bordered": @((block.flags & TGRichMessageBlockFlagTableBordered) != 0),
                @"striped": @((block.flags & TGRichMessageBlockFlagTableStriped) != 0),
                @"compact": @((block.flags & TGRichMessageBlockFlagTableCompact) != 0),
                @"title": text,
                @"rows": TGRichMessageInputTableRows(block)
            });
        case TGRichMessageBlockKindMath:
            return TGRichMessageInputObject(@"pageBlockMath", @{@"source": block.string ?: @""});
        case TGRichMessageBlockKindPhoto:
            return TGRichMessageInputObject(@"pageBlockPhoto", @{@"spoiler": @((block.flags & TGRichMessageBlockFlagPhotoSpoiler) != 0), @"photo_id": @(block.identifier), @"caption": TGRichMessageInputCaption(block)});
        case TGRichMessageBlockKindVideo:
            return TGRichMessageInputObject(@"pageBlockVideo", @{
                @"autoplay": @((block.flags & TGRichMessageBlockFlagVideoAutoplay) != 0),
                @"loop": @((block.flags & TGRichMessageBlockFlagVideoLoop) != 0),
                @"spoiler": @((block.flags & TGRichMessageBlockFlagVideoSpoiler) != 0),
                @"video_id": @(block.identifier),
                @"caption": TGRichMessageInputCaption(block)
            });
        case TGRichMessageBlockKindAudio:
            return TGRichMessageInputObject(@"pageBlockAudio", @{@"audio_id": @(block.identifier), @"caption": TGRichMessageInputCaption(block)});
        case TGRichMessageBlockKindDocument:
            return TGRichMessageInputObject(@"pageBlockDocument", @{@"document_id": @(block.identifier), @"caption": TGRichMessageInputCaption(block)});
        case TGRichMessageBlockKindCollage:
            return TGRichMessageInputCollage(block, @"pageBlockCollage");
        case TGRichMessageBlockKindSlideshow:
            return TGRichMessageInputCollage(block, @"pageBlockSlideshow");
        case TGRichMessageBlockKindMap:
            return TGRichMessageInputObject(@"inputPageBlockMap", @{
                @"geo": TGRichMessageInputObject(@"inputGeoPoint", @{@"lat": @(block.latitude), @"long": @(block.longitude)}),
                @"zoom": @(block.zoom),
                @"w": @((int32_t)block.size.width),
                @"h": @((int32_t)block.size.height),
                @"caption": TGRichMessageInputCaption(block)
            });
        default:
            return nil;
    }
}

static NSArray *TGRichMessageInputPhotos(TGRichMessage *richMessage)
{
    NSMutableArray *photos = [[NSMutableArray alloc] init];
    for (TGImageMediaAttachment *photo in richMessage.photos.allValues)
        [photos addObject:TGRichMessageInputObject(@"inputPhoto", @{@"id": @(photo.imageId), @"access_hash": @(photo.accessHash), @"file_reference": photo.originInfo.fileReference ?: [NSData data]})];
    return photos;
}

static NSArray *TGRichMessageInputDocuments(TGRichMessage *richMessage)
{
    NSMutableArray *documents = [[NSMutableArray alloc] init];
    for (TGDocumentMediaAttachment *document in richMessage.documents.allValues)
    {
        NSData *fileReference = [document.originInfo fileReferenceForDocumentId:document.documentId accessHash:document.accessHash] ?: document.originInfo.fileReference;
        [documents addObject:TGRichMessageInputObject(@"inputDocument", @{@"id": @(document.documentId), @"access_hash": @(document.accessHash), @"file_reference": fileReference ?: [NSData data]})];
    }
    return documents;
}

@implementation TGRichMessageInput

+ (NSArray *)inputBlocksForRichMessage:(TGRichMessage *)richMessage
{
    return TGRichMessageInputBlocks(richMessage.blocks);
}

+ (bool)canSendRichMessage:(TGRichMessage *)richMessage
{
    return !richMessage.part && [self inputBlocksForRichMessage:richMessage].count != 0;
}

+ (NSData *)serializedInputForRichMessage:(TGRichMessage *)richMessage
{
    NSArray *blocks = [self inputBlocksForRichMessage:richMessage];
    if (blocks.count == 0)
        return nil;
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithDictionary:@{@"rtl": @(richMessage.rtl), @"blocks": blocks}];
    if (richMessage.photos.count != 0)
        fields[@"photos"] = TGRichMessageInputPhotos(richMessage);
    if (richMessage.documents.count != 0)
        fields[@"documents"] = TGRichMessageInputDocuments(richMessage);
    return [TGRichMessageInputObject(@"inputRichMessage", fields) serializedData];
}

@end
