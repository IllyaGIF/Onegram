from onegram import tl
from onegram.emulation.java_lang_core import String
from onegram.jcollections import ArrayList, HashMap, jequals, jstr
from onegram.tl import CLASSES as C, CONTAINERS, external_class as J


def m_TLRPC__TL_chatBannedRights__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.view_messages = ((self.flags & 1) != 0)
    self.send_messages = ((self.flags & 2) != 0)
    self.send_media = ((self.flags & 4) != 0)
    self.send_stickers = ((self.flags & 8) != 0)
    self.send_gifs = ((self.flags & 16) != 0)
    self.send_games = ((self.flags & 32) != 0)
    self.send_inline = ((self.flags & 64) != 0)
    self.embed_links = ((self.flags & 128) != 0)
    self.send_polls = ((self.flags & 256) != 0)
    self.change_info = ((self.flags & 1024) != 0)
    self.invite_users = ((self.flags & 32768) != 0)
    self.pin_messages = ((self.flags & 131072) != 0)
    self.manage_topics = ((self.flags & 262144) != 0)
    self.send_photos = ((self.flags & 524288) != 0)
    self.send_videos = ((self.flags & 1048576) != 0)
    self.send_roundvideos = ((self.flags & 2097152) != 0)
    self.send_audios = ((self.flags & 4194304) != 0)
    self.send_voices = ((self.flags & 8388608) != 0)
    self.send_docs = ((self.flags & 16777216) != 0)
    self.send_plain = ((self.flags & 33554432) != 0)
    self.edit_rank = ((self.flags & 67108864) != 0)
    self.send_reactions = ((self.flags & 134217728) != 0)
    self.manage_linked_peers = ((self.flags & 268435456) != 0)
    if self.send_media:
        self.send_photos = True
        self.send_videos = True
        self.send_roundvideos = True
        self.send_audios = True
        self.send_voices = True
        self.send_docs = True
    self.until_date = stream.readInt32(exception)

def m_TLRPC__TL_chatBannedRights__clone_0(rights):
    if (rights is None):
        return None
    data = tl.SerializedData(rights.getObjectSize())
    rights.serializeToStream(data)
    data = tl.SerializedData(data.toByteArray())
    return C['TLRPC.TL_chatBannedRights'].TLdeserialize(data, data.readInt32(False), False)

def m_TLRPC__TL_chatBannedRights__equals_0(self, obj):
    if (not (isinstance(obj, C['TLRPC.TL_chatBannedRights']))):
        return False
    return (self.flags == (tl.checked_cast(C['TLRPC.TL_chatBannedRights'], obj)).flags)

def m_TLRPC__TL_draftMessage_layer165__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.no_webpage = ((self.flags & 2) != 0)
    if ((self.flags & 1) != 0):
        reply_to = C['TLRPC.TL_inputReplyToMessage']()
        reply_to.flags = (reply_to.flags | 16)
        reply_to.reply_to_msg_id = stream.readInt32(exception)
        self.reply_to = reply_to
    self.message = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_draftMessage_layer165__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_draftMessage_layer165'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.no_webpage)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(((tl.checked_cast(C['TLRPC.TL_inputReplyToMessage'], self.reply_to)).reply_to_msg_id if isinstance(self.reply_to, C['TLRPC.TL_inputReplyToMessage']) else 0))
    stream.writeString(self.message)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.entities)
    stream.writeInt32(self.date)

def m_TLRPC__ChatPhoto__TLdeserialize_0(stream, constructor, exception):
    return C['TLRPC.ChatPhoto'].TLdeserialize(stream, constructor, exception, True)

def m_TLRPC__ChatPhoto__TLdeserialize_1(stream, constructor, exception, allowStripedThumb):
    result = None
    result = tl.instantiate(C['TLRPC.ChatPhoto'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.ChatPhoto'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__TL_chatPhoto__readParams_0(self, stream, exception):
    self.readParams(stream, exception, True)

def m_TLRPC__TL_chatPhoto__readParams_1(self, stream, exception, allowStripedThumbs):
    self.flags = stream.readInt32(exception)
    self.has_video = ((self.flags & 1) != 0)
    self.photo_id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.stripped_thumb = stream.readByteArray(exception)
    self.dc_id = stream.readInt32(exception)
    self.photo_small = C['TLRPC.TL_fileLocationToBeDeprecated']()
    self.photo_small.volume_id = tl.int64(-self.photo_id)
    self.photo_small.local_id = ord('a')
    self.photo_big = C['TLRPC.TL_fileLocationToBeDeprecated']()
    self.photo_big.volume_id = tl.int64(-self.photo_id)
    self.photo_big.local_id = ord('c')
    if (allowStripedThumbs and (self.stripped_thumb is not None)):
        try:
            self.strippedBitmap = J('android.graphics.drawable.BitmapDrawable')(J('org.telegram.messenger.ImageLoader').getStrippedPhotoBitmap(self.stripped_thumb, 'b'))
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)

def m_TLRPC__TL_chatPhoto_layer127__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_video = ((self.flags & 1) != 0)
    self.photo_small = C['TLRPC.FileLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.photo_big = C['TLRPC.FileLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.stripped_thumb = stream.readByteArray(exception)
        try:
            self.strippedBitmap = J('android.graphics.drawable.BitmapDrawable')(J('org.telegram.messenger.ImageLoader').getStrippedPhotoBitmap(self.stripped_thumb, 'b'))
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)
    self.dc_id = stream.readInt32(exception)

def m_TLRPC__TL_chatPhoto_layer127__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatPhoto_layer127'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.has_video)
    stream.writeInt32(self.flags)
    self.photo_small.serializeToStream(stream)
    self.photo_big.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeByteArray(self.stripped_thumb)
    stream.writeInt32(self.dc_id)

def m_TLRPC__NotifyPeer__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.NotifyPeer'], constructor)

def m_TLRPC__TL_error__init_0(self, text):
    self.text = text

def m_TLRPC__TL_error__init_1(self, code, text):
    self.code = code
    self.text = text

def m_TLRPC__GroupCall__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.GroupCall'], constructor)
    return None

def m_TLRPC__DialogPeer__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.DialogPeer'], constructor)

def m_TLRPC__TL_messagePeerReaction_layer144__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.big = ((self.flags & 1) != 0)
    self.unread = ((self.flags & 2) != 0)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.reaction = C['TLRPC.TL_reactionEmoji']()
    (tl.checked_cast(C['TLRPC.TL_reactionEmoji'], self.reaction)).emoticon = stream.readString(exception)

def m_TLRPC__TL_messagePeerReaction_layer144__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messagePeerReaction_layer144'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.big)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.unread)
    stream.writeInt32(self.flags)
    self.peer_id.serializeToStream(stream)
    if isinstance(self.reaction, C['TLRPC.TL_reactionEmoji']):
        stream.writeString((tl.checked_cast(C['TLRPC.TL_reactionEmoji'], self.reaction)).emoticon)
    else:
        stream.writeString('')

def m_TLRPC__TL_messagePeerReaction_layer137__readParams_0(self, stream, exception):
    self.user_id = stream.readInt64(exception)
    self.reaction = C['TLRPC.TL_reactionEmoji']()
    (tl.checked_cast(C['TLRPC.TL_reactionEmoji'], self.reaction)).emoticon = stream.readString(exception)
    self.peer_id = C['TLRPC.TL_peerUser']()
    self.peer_id.user_id = self.user_id

def m_TLRPC__TL_messagePeerReaction_layer137__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messagePeerReaction_layer137'].constructor)
    stream.writeInt64(self.user_id)
    if isinstance(self.reaction, C['TLRPC.TL_reactionEmoji']):
        stream.writeString((tl.checked_cast(C['TLRPC.TL_reactionEmoji'], self.reaction)).emoticon)
    else:
        stream.writeString('')

def m_TLRPC__PollAnswer__TLdeserialize_0(stream, exception):
    return C['TLRPC.PollAnswer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__PollAnswer__TLdeserialize_1(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.PollAnswer'].__javaclass__, C['TLRPC.PollAnswer'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__PollAnswer__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.PollAnswer'], constructor)
    return None

def m_TLRPC__TL_inputPollAnswer__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.text = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.input_media = C['TLRPC.InputMedia'].TLdeserialize(stream, exception)

def m_TLRPC__TL_pollAnswer__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.text = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.option = stream.readByteArray(exception)
    if ((self.flags & 1) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, exception)
    if ((self.flags & 2) != 0):
        self.added_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.date = stream.readInt32(exception)

def m_TLRPC__TL_pollAnswer_layer178__readParams_0(self, stream, exception):
    self.text = C['TLRPC.TL_textWithEntities']()
    self.text.text = stream.readString(exception)
    self.option = stream.readByteArray(exception)

def m_TLRPC__TL_pollAnswer_layer178__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_pollAnswer_layer178'].constructor)
    stream.writeString(('' if (self.text is None) else self.text.text))
    stream.writeByteArray(self.option)

def m_TLRPC__TL_payments_paymentFormStars__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.form_id = stream.readInt64(exception)
    self.bot_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.description = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.invoice = C['TLRPC.TL_invoice'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TLRPC__TL_chatAdminRights__clone_0(rights):
    if (rights is None):
        return None
    data = tl.SerializedData(rights.getObjectSize())
    rights.serializeToStream(data)
    data = tl.SerializedData(data.toByteArray())
    return C['TLRPC.TL_chatAdminRights'].TLdeserialize(data, data.readInt32(False), False)

def m_TLRPC__TL_chatAdminRights__equals_0(self, obj):
    if (not (isinstance(obj, C['TLRPC.TL_chatAdminRights']))):
        return False
    return (self.flags == (tl.checked_cast(C['TLRPC.TL_chatAdminRights'], obj)).flags)

def m_TLRPC__PollResults__TLdeserialize_0(stream, exception):
    return C['TLRPC.PollResults'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__PollResults__TLdeserialize_1(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.PollResults'].__javaclass__, C['TLRPC.PollResults'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__PollResults__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.PollResults'], constructor)
    return None

def m_TLRPC__TL_pollResults_layer111__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.min = ((self.flags & 1) != 0)
    if ((self.flags & 2) != 0):
        self.results = tl.Vector.deserialize(stream, C['TLRPC.PollAnswerVoters'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.total_voters = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.recent_voters = tl.VectorLegacy.deserialize_IntUserIdAsPeer(stream, exception)

def m_TLRPC__TL_pollResults_layer111__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_pollResults_layer111'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.min)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.results)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.total_voters)
    if ((self.flags & 8) != 0):
        tl.VectorLegacy.serialize_PeerAsIntUserId(stream, self.recent_voters)

def m_TLRPC__TL_pollResults_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.min = ((self.flags & 1) != 0)
    if ((self.flags & 2) != 0):
        self.results = tl.Vector.deserialize(stream, C['TLRPC.PollAnswerVoters'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.total_voters = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.recent_voters = tl.VectorLegacy.deserialize_IntUserIdAsPeer(stream, exception)
    if ((self.flags & 16) != 0):
        self.solution = stream.readString(exception)
        self.solution_entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)

def m_TLRPC__TL_pollResults_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_pollResults_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.min)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.results)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.total_voters)
    if ((self.flags & 8) != 0):
        tl.VectorLegacy.serialize_PeerAsIntUserId(stream, self.recent_voters)
    if ((self.flags & 16) != 0):
        stream.writeString(self.solution)
        tl.Vector.serialize(stream, self.solution_entities)

def m_TLRPC__TL_pollResults__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.min = ((self.flags & 1) != 0)
    self.has_unread_votes = ((self.flags & 64) != 0)
    self.can_view_stats = ((self.flags & 128) != 0)
    if ((self.flags & 2) != 0):
        self.results = tl.Vector.deserialize(stream, C['TLRPC.PollAnswerVoters'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.total_voters = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.recent_voters = tl.Vector.deserialize(stream, C['TLRPC.Peer'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.solution = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.solution_entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.solution_media = C['TLRPC.MessageMedia'].TLdeserialize(stream, exception)

def m_TLRPC__TL_pollResults_layer158__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.min = ((self.flags & 1) != 0)
    if ((self.flags & 2) != 0):
        self.results = tl.Vector.deserialize(stream, C['TLRPC.PollAnswerVoters'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.total_voters = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.recent_voters = tl.VectorLegacy.deserialize_LongUserIdAsPeer(stream, exception)
    if ((self.flags & 16) != 0):
        self.solution = stream.readString(exception)
        self.solution_entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)

def m_TLRPC__TL_pollResults_layer158__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_pollResults_layer158'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.min)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.results)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.total_voters)
    if ((self.flags & 8) != 0):
        tl.VectorLegacy.serialize_PeerAsLongUserId(stream, self.recent_voters)
    if ((self.flags & 16) != 0):
        stream.writeString(self.solution)
        tl.Vector.serialize(stream, self.solution_entities)

def m_TLRPC__PollAnswerVoters__TLdeserialize_0(stream, exception):
    return C['TLRPC.PollAnswerVoters'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__PollAnswerVoters__TLdeserialize_1(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.PollAnswerVoters'].__javaclass__, C['TLRPC.PollAnswerVoters'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__PollAnswerVoters__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.PollAnswerVoters'], constructor)
    return None

def m_TLRPC__TL_chatInvite__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.channel = ((self.flags & 1) != 0)
    self.broadcast = ((self.flags & 2) != 0)
    self.isPublic = ((self.flags & 4) != 0)
    self.megagroup = ((self.flags & 8) != 0)
    self.request_needed = ((self.flags & 64) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.scam = ((self.flags & 256) != 0)
    self.fake = ((self.flags & 512) != 0)
    self.can_refulfill_subscription = ((self.flags & 2048) != 0)
    self.title = stream.readString(exception)
    hasAbout = ((self.flags & 32) != 0)
    if hasAbout:
        self.about = stream.readString(exception)
    self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.participants_count = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.participants = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)
    self.color = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.subscription_pricing = C['TL_stars.TL_starsSubscriptionPricing'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4096) != 0):
        self.subscription_form_id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_chatInvite__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatInvite'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.channel)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.isPublic)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 32, (self.about is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.request_needed)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.can_refulfill_subscription)
    stream.writeInt32(self.flags)
    stream.writeString(self.title)
    if (self.about is not None):
        stream.writeString(self.about)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.participants_count)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.participants)
    stream.writeInt32(self.color)
    if ((self.flags & 1024) != 0):
        self.subscription_pricing.serializeToStream(stream)
    if ((self.flags & 4096) != 0):
        stream.writeInt64(self.subscription_form_id)
    if ((self.flags & 8192) != 0):
        self.bot_verification.serializeToStream(stream)

def m_TLRPC__TL_chatInvite_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.channel = ((self.flags & 1) != 0)
    self.broadcast = ((self.flags & 2) != 0)
    self.isPublic = ((self.flags & 4) != 0)
    self.megagroup = ((self.flags & 8) != 0)
    self.request_needed = ((self.flags & 64) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.scam = ((self.flags & 256) != 0)
    self.fake = ((self.flags & 512) != 0)
    self.can_refulfill_subscription = ((self.flags & 2048) != 0)
    self.title = stream.readString(exception)
    hasAbout = ((self.flags & 32) != 0)
    if hasAbout:
        self.about = stream.readString(exception)
    self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.participants_count = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.participants = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)
    self.color = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.subscription_pricing = C['TL_stars.TL_starsSubscriptionPricing'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4096) != 0):
        self.subscription_form_id = stream.readInt64(exception)

def m_TLRPC__TL_chatInvite_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatInvite_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.channel)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.isPublic)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 32, (self.about is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.request_needed)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.can_refulfill_subscription)
    stream.writeInt32(self.flags)
    stream.writeString(self.title)
    if (self.about is not None):
        stream.writeString(self.about)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.participants_count)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.participants)
    stream.writeInt32(self.color)
    if ((self.flags & 1024) != 0):
        self.subscription_pricing.serializeToStream(stream)
    if ((self.flags & 4096) != 0):
        stream.writeInt64(self.subscription_form_id)

def m_TLRPC__TL_chatInvite_layer185__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.channel = ((self.flags & 1) != 0)
    self.broadcast = ((self.flags & 2) != 0)
    self.isPublic = ((self.flags & 4) != 0)
    self.megagroup = ((self.flags & 8) != 0)
    self.request_needed = ((self.flags & 64) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.scam = ((self.flags & 256) != 0)
    self.fake = ((self.flags & 512) != 0)
    self.title = stream.readString(exception)
    hasAbout = ((self.flags & 32) != 0)
    if hasAbout:
        self.about = stream.readString(exception)
    self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.participants_count = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.participants = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)
    self.color = stream.readInt32(exception)

def m_TLRPC__TL_chatInvite_layer185__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatInvite_layer185'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.channel)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.isPublic)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 32, (self.about is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.request_needed)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.fake)
    stream.writeInt32(self.flags)
    stream.writeString(self.title)
    if (self.about is not None):
        stream.writeString(self.about)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.participants_count)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.participants)
    stream.writeInt32(self.color)

def m_TLRPC__TL_chatInvite_layer165__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.channel = ((self.flags & 1) != 0)
    self.broadcast = ((self.flags & 2) != 0)
    self.isPublic = ((self.flags & 4) != 0)
    self.megagroup = ((self.flags & 8) != 0)
    self.request_needed = ((self.flags & 64) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.scam = ((self.flags & 256) != 0)
    self.fake = ((self.flags & 512) != 0)
    self.title = stream.readString(exception)
    hasAbout = ((self.flags & 32) != 0)
    if hasAbout:
        self.about = stream.readString(exception)
    self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.participants_count = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.participants = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.color = stream.readInt32(exception)

def m_TLRPC__TL_chatInvite_layer165__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatInvite_layer165'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.channel)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.isPublic)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 32, (self.about is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.request_needed)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.fake)
    stream.writeInt32(self.flags)
    stream.writeString(self.title)
    if (self.about is not None):
        stream.writeString(self.about)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.participants_count)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.participants)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.color)

def m_TLRPC__SendMessageAction__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.SendMessageAction'], constructor)

def m_TLRPC__InputDialogPeer__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputDialogPeer'], constructor)

def m_TLRPC__TL_themeSettings_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.base_theme = C['TLRPC.BaseTheme'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.accent_color = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        color = stream.readInt32(exception)
        if (color != 0):
            self.message_colors.add(color)
    if ((self.flags & 1) != 0):
        color = stream.readInt32(exception)
        if (color != 0):
            self.message_colors.add(0, color)
    if ((self.flags & 2) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_themeSettings_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_themeSettings_layer131'].constructor)
    stream.writeInt32(self.flags)
    self.base_theme.serializeToStream(stream)
    stream.writeInt32(self.accent_color)
    if ((self.flags & 1) != 0):
        stream.writeInt32((self.message_colors.get(1) if (self.message_colors.size() > 1) else 0))
    if ((self.flags & 1) != 0):
        stream.writeInt32((self.message_colors.get(0) if (self.message_colors.size() > 0) else 0))
    if ((self.flags & 2) != 0):
        self.wallpaper.serializeToStream(stream)

def m_TLRPC__TL_messageMediaInvoice__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.shipping_address_requested = ((self.flags & 2) != 0)
    self.test = ((self.flags & 8) != 0)
    self.title = stream.readString(exception)
    self.description = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.webPhoto = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.receipt_msg_id = stream.readInt32(exception)
    self.currency = stream.readString(exception)
    self.total_amount = stream.readInt64(exception)
    self.start_param = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.extended_media.clear()
        self.extended_media.add(C['TLRPC.MessageExtendedMedia'].TLdeserialize(stream, stream.readInt32(exception), exception))

def m_TLRPC__TL_messageMediaInvoice__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaInvoice'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.webPhoto is not None)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.shipping_address_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.test)
    self.flags = tl.TLObject.setFlag(self.flags, 16, bool(self.extended_media))
    stream.writeInt32(self.flags)
    stream.writeString(self.title)
    stream.writeString(self.description)
    if ((self.flags & 1) != 0):
        self.webPhoto.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.receipt_msg_id)
    stream.writeString(self.currency)
    stream.writeInt64(self.total_amount)
    stream.writeString(self.start_param)
    if ((self.flags & 16) != 0):
        self.extended_media.get(0).serializeToStream(stream)

def m_TLRPC__TL_messageMediaDocument__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.nopremium = ((self.flags & 8) != 0)
    self.spoiler = ((self.flags & 16) != 0)
    self.video = ((self.flags & 64) != 0)
    self.round = ((self.flags & 128) != 0)
    self.voice = ((self.flags & 256) != 0)
    self.live_photo = ((self.flags & 2048) != 0)
    if ((self.flags & 1) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.alt_documents = tl.Vector.deserialize(stream, C['TLRPC.Document'].TLdeserialize, exception)
    if ((self.flags & 512) != 0):
        self.video_cover = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1024) != 0):
        self.video_timestamp = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaDocument_layer187__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.nopremium = ((self.flags & 8) != 0)
    self.spoiler = ((self.flags & 16) != 0)
    self.video = ((self.flags & 64) != 0)
    self.round = ((self.flags & 128) != 0)
    self.voice = ((self.flags & 256) != 0)
    if ((self.flags & 1) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.alt_documents.add(C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaDocument_layer187__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaDocument_layer187'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.nopremium)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.spoiler)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.video)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.round)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.voice)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        self.alt_documents.get(0).serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.ttl_seconds)

def m_TLRPC__TL_messageMediaDocument_layer159__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.nopremium = ((self.flags & 8) != 0)
    self.spoiler = ((self.flags & 16) != 0)
    if ((self.flags & 1) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.document = C['TLRPC.TL_documentEmpty']()
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaDocument_layer159__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaDocument_layer159'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.nopremium)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.spoiler)
    self.flags = tl.TLObject.setFlag(self.flags, 1, (self.document is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.ttl_seconds)

def m_TLRPC__TL_messageMediaDocument_layer74__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.document = C['TLRPC.TL_documentEmpty']()
    if ((self.flags & 2) != 0):
        self.captionLegacy = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaDocument_layer74__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaDocument_layer74'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.captionLegacy)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.ttl_seconds)

def m_TLRPC__TL_messageMediaPhoto__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.spoiler = ((self.flags & 8) != 0)
    self.live_photo = ((self.flags & 16) != 0)
    if ((self.flags & 1) != 0):
        self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.photo = C['TLRPC.TL_photoEmpty']()
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageMediaPhoto_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.spoiler = ((self.flags & 8) != 0)
    if ((self.flags & 1) != 0):
        self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.photo = C['TLRPC.TL_photoEmpty']()
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaPhoto_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaPhoto_layer223'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.spoiler)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.ttl_seconds)

def m_TLRPC__TL_messageMediaPoll__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.poll = C['TLRPC.Poll'].TLdeserialize(stream, exception)
    self.results = C['TLRPC.PollResults'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.attached_media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageMediaPoll_layer223__readParams_0(self, stream, exception):
    self.poll = C['TLRPC.Poll'].TLdeserialize(stream, exception)
    self.results = C['TLRPC.PollResults'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageMediaPoll_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaPoll_layer223'].constructor)
    self.poll.serializeToStream(stream)
    self.results.serializeToStream(stream)

def m_TLRPC__TL_messageMediaPhoto_layer74__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.photo = C['TLRPC.TL_photoEmpty']()
    if ((self.flags & 2) != 0):
        self.captionLegacy = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.ttl_seconds = stream.readInt32(exception)

def m_TLRPC__TL_messageMediaPhoto_layer74__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageMediaPhoto_layer74'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.captionLegacy)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.ttl_seconds)

def m_TLRPC__TL_help_premiumPromo__TLdeserialize_0(stream, constructor, exception):
    def _f1():
        _o2 = C['TLRPC.TL_premiumSubscriptionOption']()
        _o2.months = 1
        _o2.currency = finalResult.currency
        _o2.amount = finalResult.monthly_amount
        _o2.store_product = 'telegram_premium'
        return _o2
    result = None
    result = tl.instantiate(C['TLRPC.TL_help_premiumPromo'], constructor)
    result = tl.TLObject.TLdeserialize(C['TLRPC.TL_help_premiumPromo'].__javaclass__, result, stream, constructor, exception)
    if ((result is not None) and (result.currency is not None)):
        finalResult = result
        result.period_options.add(_f1())
    return result

def m_TLRPC__messages_StickerSet__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.messages_StickerSet'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_messages_stickerSet'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__ReplyMarkup__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ReplyMarkup'], constructor)

def m_TLRPC__WebPageAttribute__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.WebPageAttribute'], constructor)
    return None

def m_TLRPC__TL_webPageAttributeStarGiftAuction__readParams_0(self, stream, exception):
    self.gift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.end_date = stream.readInt32(exception)
    if ((self.gift is not None) and (self.gift.background is not None)):
        self.center_color = self.gift.background.center_color
        self.edge_color = self.gift.background.edge_color
        self.text_color = self.gift.background.text_color

def m_TLRPC__TL_webPageAttributeStory_layer162__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    user_id = stream.readInt64(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = user_id
    self.id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.storyItem = C['TL_stories.StoryItem'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_webPageAttributeStory_layer162__serializeToStream_0(self, stream):
    if (self.storyItem is not None):
        self.flags = (self.flags | 1)
    else:
        self.flags = (self.flags & (~1))
    stream.writeInt32(C['TLRPC.TL_webPageAttributeStory_layer162'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.peer.user_id)
    stream.writeInt32(self.id)
    if ((self.flags & 1) != 0):
        self.storyItem.serializeToStream(stream)

def m_TLRPC__ChatFull__TLdeserialize_0(stream, constructor, exception):
    result = tl.TLObject.TLdeserialize(C['TLRPC.ChatFull'].__javaclass__, C['TLRPC.ChatFull'].fromConstructor(constructor), stream, constructor, exception)
    if ((result is not None) and (result.available_reactions is None)):
        if (not result.available_reactions_legacy.isEmpty()):
            someReactions = C['TLRPC.TL_chatReactionsSome']()
            for i in range(0, result.available_reactions_legacy.size()):
                reaction = C['TLRPC.TL_reactionEmoji']()
                reaction.emoticon = result.available_reactions_legacy.get(i)
                someReactions.reactions.add(reaction)
            result.available_reactions = someReactions
        else:
            result.available_reactions = C['TLRPC.TL_chatReactionsNone']()
    return result

def m_TLRPC__ChatFull__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ChatFull'], constructor)

def m_TLRPC__TL_channelFull_layer110__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_view_stats = ((self.flags & 4096) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer110__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer110'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    stream.writeInt32(self.pts)

def m_TLRPC__TL_chatFull_layer124__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TLRPC__TL_chatFull_layer124__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer124'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)

def m_TLRPC__TL_channelFull_layer124__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8388608) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 33554432) != 0):
        self.pending_suggestions = tl.Vector.deserializeString(stream, exception)

def m_TLRPC__TL_channelFull_layer124__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer124'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8388608) != 0):
        self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 33554432) != 0):
        tl.Vector.serializeString(stream, self.pending_suggestions)

def m_TLRPC__TL_chatFull_layer123__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_chatFull_layer123__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer123'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)

def m_TLRPC__TL_channelFull_layer123__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8388608) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelFull_layer123__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer123'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8388608) != 0):
        self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)

def m_TLRPC__TL_chatFull_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_chatFull_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)

def m_TLRPC__TL_chatFull_layer132__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 65536) != 0):
        self.theme_emoticon = stream.readString(exception)

def m_TLRPC__TL_chatFull_layer132__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer132'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.theme_emoticon)

def m_TLRPC__TL_channelFull_layer132__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8388608) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 33554432) != 0):
        self.pending_suggestions = tl.Vector.deserializeString(stream, exception)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 134217728) != 0):
        self.theme_emoticon = stream.readString(exception)

def m_TLRPC__TL_channelFull_layer132__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer132'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8388608) != 0):
        self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 33554432) != 0):
        tl.Vector.serializeString(stream, self.pending_suggestions)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)
    if ((self.flags & 134217728) != 0):
        stream.writeString(self.theme_emoticon)

def m_TLRPC__TL_chatFull_layer133__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt64(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 65536) != 0):
        self.theme_emoticon = stream.readString(exception)

def m_TLRPC__TL_chatFull_layer133__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer133'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.theme_emoticon)

def m_TLRPC__TL_channelFull_layer133__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt64(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8388608) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt64(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt64(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 33554432) != 0):
        self.pending_suggestions = tl.Vector.deserializeString(stream, exception)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 134217728) != 0):
        self.theme_emoticon = stream.readString(exception)

def m_TLRPC__TL_channelFull_layer133__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer133'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8388608) != 0):
        self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.migrated_from_chat_id)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt64(self.linked_chat_id)
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 33554432) != 0):
        tl.Vector.serializeString(stream, self.pending_suggestions)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)
    if ((self.flags & 134217728) != 0):
        stream.writeString(self.theme_emoticon)

def m_TLRPC__TL_channelFull_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt64(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8388608) != 0):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt64(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt64(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 33554432) != 0):
        self.pending_suggestions = tl.Vector.deserializeString(stream, exception)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelFull_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8388608) != 0):
        self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.migrated_from_chat_id)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt64(self.linked_chat_id)
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 33554432) != 0):
        tl.Vector.serializeString(stream, self.pending_suggestions)
    if ((self.flags & 67108864) != 0):
        self.groupcall_default_join_as.serializeToStream(stream)

def m_TLRPC__TL_channelFull_layer122__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)
    if ((self.flags & 2097152) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelFull_layer122__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer122'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if (self.exported_invite is not None):
        self.exported_invite.serializeToStream(stream)
    else:
        C['TLRPC.TL_chatInviteEmpty_layer122']().serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)
    if ((self.flags & 2097152) != 0):
        self.call.serializeToStream(stream)

def m_TLRPC__TL_channelFull_layer121__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.has_scheduled = ((self.flags & 524288) != 0)
    self.can_view_stats = ((self.flags & 1048576) != 0)
    self.blocked = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.slowmode_seconds = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.slowmode_next_send_date = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.stats_dc = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer121__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer121'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.blocked)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.slowmode_seconds)
    if ((self.flags & 262144) != 0):
        stream.writeInt32(self.slowmode_next_send_date)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.stats_dc)
    stream.writeInt32(self.pts)

def m_TLRPC__TL_channelFull_layer103__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_view_stats = ((self.flags & 4096) != 0)
    self.can_set_location = ((self.flags & 65536) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.location = C['TLRPC.ChannelLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.pts = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer103__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer103'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.can_view_stats)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.can_set_location)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    if ((self.flags & 32768) != 0):
        self.location.serializeToStream(stream)
    stream.writeInt32(self.pts)

def m_TLRPC__TL_channelFull_layer101__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_view_stats = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.linked_chat_id = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer101__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer101'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.can_view_stats)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(tl.int32(self.linked_chat_id))
    stream.writeInt32(self.pts)

def m_TLRPC__TL_channelFull_layer99__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_view_stats = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    self.pts = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer99__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer99'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.can_view_stats)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    stream.writeInt32(self.pts)

def m_TLRPC__TL_channelFull_layer98__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.can_view_stats = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.online_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer98__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer98'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.can_view_stats)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.online_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)

def m_TLRPC__TL_chatFull_layer87__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)

def m_TLRPC__TL_chatFull_layer87__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer87'].constructor)
    stream.writeInt32(tl.int32(self.id))
    self.participants.serializeToStream(stream)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)

def m_TLRPC__TL_channelFull_layer89__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.call_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer89__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer89'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.call_msg_id)

def m_TLRPC__TL_channelFull_layer72__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.hidden_prehistory = ((self.flags & 1024) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 512) != 0):
        self.available_min_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer72__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer72'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.hidden_prehistory)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)
    if ((self.flags & 512) != 0):
        stream.writeInt32(self.available_min_id)

def m_TLRPC__TL_channelFull_layer71__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.can_set_stickers = ((self.flags & 128) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.stickerset = C['TLRPC.StickerSet'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelFull_layer71__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer71'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_stickers)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 256) != 0):
        self.stickerset.serializeToStream(stream)

def m_TLRPC__TL_chatFull_layer122__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 4096) != 0):
        self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_chatFull_layer122__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer122'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 4096) != 0):
        self.call.serializeToStream(stream)

def m_TLRPC__TL_chatFull_layer121__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 256) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)

def m_TLRPC__TL_chatFull_layer121__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer121'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.has_scheduled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)

def m_TLRPC__TL_chatFull_layer98__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_set_username = ((self.flags & 128) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_chatFull_layer98__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer98'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_set_username)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)

def m_TLRPC__TL_chatFull_layer92__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt32(exception)
    self.participants = C['TLRPC.ChatParticipants'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    if ((self.flags & 8) != 0):
        self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_chatFull_layer92__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatFull_layer92'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    self.participants.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)

def m_TLRPC__TL_channelFull_layer70__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.banned_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer70__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer70'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.banned_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)

def m_TLRPC__TL_channelFull_layer52__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.unread_important_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer52__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer52'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.unread_count)
    stream.writeInt32(self.unread_important_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)

def m_TLRPC__TL_channelFull_layer67__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.can_set_username = ((self.flags & 64) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.pinned_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer67'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.can_set_username)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.pinned_msg_id)

def m_TLRPC__TL_channelFull_layer48__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.unread_important_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)
    self.bot_info = tl.Vector.deserialize(stream, C['TL_bots.BotInfo'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_chat_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.migrated_from_max_id = stream.readInt32(exception)

def m_TLRPC__TL_channelFull_layer48__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_layer48'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.unread_count)
    stream.writeInt32(self.unread_important_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)
    tl.Vector.serialize(stream, self.bot_info)
    if ((self.flags & 16) != 0):
        stream.writeInt32(tl.int32(self.migrated_from_chat_id))
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.migrated_from_max_id)

def m_TLRPC__TL_channelFull_old__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_view_participants = ((self.flags & 8) != 0)
    self.id = stream.readInt32(exception)
    self.about = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.admins_count = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.kicked_count = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.unread_important_count = stream.readInt32(exception)
    self.chat_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    invite = C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if isinstance(invite, C['TLRPC.TL_chatInviteExported']):
        self.exported_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], invite)

def m_TLRPC__TL_channelFull_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelFull_old'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.can_view_participants)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeString(self.about)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.admins_count)
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.kicked_count)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.unread_count)
    stream.writeInt32(self.unread_important_count)
    self.chat_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    self.exported_invite.serializeToStream(stream)

def m_TLRPC__VideoSize__TLdeserialize_0(stream, constructor, exception):
    return C['TLRPC.VideoSize'].TLdeserialize(0, 0, stream, constructor, exception)

def m_TLRPC__VideoSize__TLdeserialize_1(photo_id, document_id, stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.VideoSize'], constructor)
    if result is None:
        tl.TLParseException.doThrowOrLog(stream, C['TLRPC.VideoSize'].__javaclass__.getName(), constructor, exception)
        return None
    result.readParams(stream, exception)
    if ((result is not None) and (result.location is None)):
        if ((not tl.text_is_empty(result.type)) and (((photo_id != 0) or (document_id != 0)))):
            result.location = C['TLRPC.TL_fileLocationToBeDeprecated']()
            if (photo_id != 0):
                result.location.volume_id = tl.int64(-photo_id)
                result.location.local_id = ord(String.charAt(result.type, 0))
            else:
                result.location.volume_id = tl.int64(-document_id)
                result.location.local_id = tl.int32(1000 + ord(String.charAt(result.type, 0)))
        else:
            result.location = C['TLRPC.TL_fileLocationUnavailable']()
    return result

def m_TLRPC__BotInlineMessage__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.BotInlineMessage'], constructor)
    return None

def m_TLRPC__TL_webPage_layer107__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.url = stream.readString(exception)
    self.display_url = stream.readString(exception)
    self.hash = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.type = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.site_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.embed_url = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.embed_type = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.embed_width = stream.readInt32(exception)
    if ((self.flags & 64) != 0):
        self.embed_height = stream.readInt32(exception)
    if ((self.flags & 128) != 0):
        self.duration = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.author = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        documents = tl.Vector.deserialize(stream, C['TLRPC.Document'].TLdeserialize, exception)
        attribute = C['TLRPC.TL_webPageAttributeTheme']()
        attribute.documents.addAll(documents)
        self.attributes.add(attribute)
    if ((self.flags & 1024) != 0):
        self.cached_page = C['TL_iv.Page'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_webPage_layer107__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_webPage_layer107'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.url)
    stream.writeString(self.display_url)
    stream.writeInt32(self.hash)
    if ((self.flags & 1) != 0):
        stream.writeString(self.type)
    if ((self.flags & 2) != 0):
        stream.writeString(self.site_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.title)
    if ((self.flags & 8) != 0):
        stream.writeString(self.description)
    if ((self.flags & 16) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeString(self.embed_url)
    if ((self.flags & 32) != 0):
        stream.writeString(self.embed_type)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.embed_width)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.embed_height)
    if ((self.flags & 128) != 0):
        stream.writeInt32(self.duration)
    if ((self.flags & 256) != 0):
        stream.writeString(self.author)
    if ((self.flags & 512) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        tl.Vector.serialize(stream, ArrayList())
    if ((self.flags & 1024) != 0):
        self.cached_page.serializeToStream(stream)

def m_TLRPC__TL_dialogFilterChatlist_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_my_invites = ((self.flags & 67108864) != 0)
    self.id = stream.readInt32(exception)
    self.title = C['TLRPC.TL_textWithEntities']()
    self.title.text = stream.readString(exception)
    if ((self.flags & 33554432) != 0):
        self.emoticon = stream.readString(exception)
    if ((self.flags & 134217728) != 0):
        self.color = stream.readInt32(exception)
    self.pinned_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.include_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)

def m_TLRPC__TL_dialogFilterChatlist_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_dialogFilterChatlist_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.has_my_invites)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeString(('' if (self.title is None) else self.title.text))
    if ((self.flags & 33554432) != 0):
        stream.writeString(self.emoticon)
    if ((self.flags & 134217728) != 0):
        stream.writeInt32(self.color)
    tl.Vector.serialize(stream, self.pinned_peers)
    tl.Vector.serialize(stream, self.include_peers)

def m_TLRPC__TL_dialogFilterChatlist_layer175__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_my_invites = ((self.flags & 67108864) != 0)
    self.id = stream.readInt32(exception)
    self.title = C['TLRPC.TL_textWithEntities']()
    self.title.text = stream.readString(exception)
    if ((self.flags & 33554432) != 0):
        self.emoticon = stream.readString(exception)
    self.pinned_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.include_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)

def m_TLRPC__TL_dialogFilterChatlist_layer175__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_dialogFilterChatlist_layer175'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.has_my_invites)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeString(('' if (self.title is None) else self.title.text))
    if ((self.flags & 33554432) != 0):
        stream.writeString(self.emoticon)
    tl.Vector.serialize(stream, self.pinned_peers)
    tl.Vector.serialize(stream, self.include_peers)

def m_TLRPC__TL_dialogFilter_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.contacts = ((self.flags & 1) != 0)
    self.non_contacts = ((self.flags & 2) != 0)
    self.groups = ((self.flags & 4) != 0)
    self.broadcasts = ((self.flags & 8) != 0)
    self.bots = ((self.flags & 16) != 0)
    self.exclude_muted = ((self.flags & 2048) != 0)
    self.exclude_read = ((self.flags & 4096) != 0)
    self.exclude_archived = ((self.flags & 8192) != 0)
    self.id = stream.readInt32(exception)
    self.title = C['TLRPC.TL_textWithEntities']()
    self.title.text = stream.readString(exception)
    if ((self.flags & 33554432) != 0):
        self.emoticon = stream.readString(exception)
    if ((self.flags & 134217728) != 0):
        self.color = stream.readInt32(exception)
    self.pinned_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.include_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.exclude_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)

def m_TLRPC__TL_dialogFilter_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_dialogFilter_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.contacts)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.non_contacts)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.groups)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.broadcasts)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.bots)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.exclude_muted)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.exclude_read)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.exclude_archived)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeString(('' if (self.title is None) else self.title.text))
    if ((self.flags & 33554432) != 0):
        stream.writeString(self.emoticon)
    if ((self.flags & 134217728) != 0):
        stream.writeInt32(self.color)
    tl.Vector.serialize(stream, self.pinned_peers)
    tl.Vector.serialize(stream, self.include_peers)
    tl.Vector.serialize(stream, self.exclude_peers)

def m_TLRPC__TL_dialogFilter_layer175__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.contacts = ((self.flags & 1) != 0)
    self.non_contacts = ((self.flags & 2) != 0)
    self.groups = ((self.flags & 4) != 0)
    self.broadcasts = ((self.flags & 8) != 0)
    self.bots = ((self.flags & 16) != 0)
    self.exclude_muted = ((self.flags & 2048) != 0)
    self.exclude_read = ((self.flags & 4096) != 0)
    self.exclude_archived = ((self.flags & 8192) != 0)
    self.id = stream.readInt32(exception)
    self.title = C['TLRPC.TL_textWithEntities']()
    self.title.text = stream.readString(exception)
    if ((self.flags & 33554432) != 0):
        self.emoticon = stream.readString(exception)
    self.pinned_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.include_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)
    self.exclude_peers = tl.Vector.deserialize(stream, C['TLRPC.InputPeer'].TLdeserialize, exception)

def m_TLRPC__TL_dialogFilter_layer175__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_dialogFilter_layer175'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.contacts)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.non_contacts)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.groups)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.broadcasts)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.bots)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.exclude_muted)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.exclude_read)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.exclude_archived)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeString(('' if (self.title is None) else self.title.text))
    if ((self.flags & 33554432) != 0):
        stream.writeString(self.emoticon)
    tl.Vector.serialize(stream, self.pinned_peers)
    tl.Vector.serialize(stream, self.include_peers)
    tl.Vector.serialize(stream, self.exclude_peers)

def m_TLRPC__BotCommand__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.BotCommand'], constructor)
    return None

def m_TLRPC__InputNotifyPeer__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputNotifyPeer'], constructor)

def m_TLRPC__User__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.User'], constructor)

def m_TLRPC__TL_user__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.bot_has_main_app = ((self.flags2 & 8192) != 0)
    self.bot_forum_view = ((self.flags2 & 65536) != 0)
    self.bot_forum_can_manage_topics = ((self.flags2 & 131072) != 0)
    self.bot_can_manage_bots = ((self.flags2 & 262144) != 0)
    self.bot_guestchat = ((self.flags2 & 524288) != 0)
    self.bot_guard = ((self.flags2 & 1048576) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory'].TLdeserialize(stream, stream.readInt32(exception), exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)
    if ((self.flags2 & 16384) != 0):
        self.bot_verification_icon = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 2097152) != 0):
        self.linked_community_id = stream.readInt64(exception)

def m_TLRPC__TL_user_layer218__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.bot_has_main_app = ((self.flags2 & 8192) != 0)
    self.bot_forum_view = ((self.flags2 & 65536) != 0)
    self.bot_forum_can_manage_topics = ((self.flags2 & 131072) != 0)
    self.bot_can_manage_bots = ((self.flags2 & 262144) != 0)
    self.bot_guestchat = ((self.flags2 & 524288) != 0)
    self.bot_guard = ((self.flags2 & 1048576) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory'].TLdeserialize(stream, stream.readInt32(exception), exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)
    if ((self.flags2 & 16384) != 0):
        self.bot_verification_icon = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)

def m_TLRPC__TL_user_layer218__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer218'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8192, self.bot_has_main_app)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.bot_forum_view)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 131072, self.bot_forum_can_manage_topics)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 262144, self.bot_can_manage_bots)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 524288, self.bot_guestchat)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1048576, self.bot_guard)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        self.stories_max_id.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        stream.writeInt32(self.bot_active_users)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.bot_verification_icon)
    if ((self.flags2 & 32768) != 0):
        stream.writeInt64(self.send_paid_messages_stars)

def m_TLRPC__TL_user_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.bot_has_main_app = ((self.flags2 & 8192) != 0)
    self.bot_forum_view = ((self.flags2 & 65536) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)
    if ((self.flags2 & 16384) != 0):
        self.bot_verification_icon = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)

def m_TLRPC__TL_user_layer216__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer216'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8192, self.bot_has_main_app)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.bot_forum_view)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        stream.writeInt32(self.bot_active_users)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.bot_verification_icon)
    if ((self.flags2 & 32768) != 0):
        stream.writeInt64(self.send_paid_messages_stars)

def m_TLRPC__TL_user_layer199__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.bot_has_main_app = ((self.flags2 & 8192) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)
    if ((self.flags2 & 16384) != 0):
        self.bot_verification_icon = stream.readInt64(exception)

def m_TLRPC__TL_user_layer199__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer199'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8192, self.bot_has_main_app)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        stream.writeInt32(self.bot_active_users)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.bot_verification_icon)

def m_TLRPC__TL_user_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.bot_has_main_app = ((self.flags2 & 8192) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)

def m_TLRPC__TL_user_layer195__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8192, self.bot_has_main_app)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        stream.writeInt32(self.bot_active_users)

def m_TLRPC__TL_user_layer185__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_active_users = stream.readInt32(exception)

def m_TLRPC__TL_user_layer185__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer185'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        stream.writeInt32(self.bot_active_users)

def m_TLRPC__TL_user_layer184__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.contact_require_premium = ((self.flags2 & 1024) != 0)
    self.bot_business = ((self.flags2 & 2048) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 256) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_user_layer184__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer184'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.contact_require_premium)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2048, self.bot_business)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 256) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        if (self.profile_color is None):
            self.profile_color = C['TLRPC.PeerColor']()
        self.profile_color.serializeToStream(stream)

def m_TLRPC__TL_user_layer166__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.TL_peerColor']()
        self.color.flags = (self.color.flags | 1)
        self.color.color = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.background_emoji_id = stream.readInt64(exception)

def m_TLRPC__TL_user_layer166__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer166'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        stream.writeInt32(self.color.color)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.color.background_emoji_id)

def m_TLRPC__TL_user_layer165__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 8) != 0)
    self.stories_unavailable = ((self.flags2 & 16) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    try:
        if ((self.flags2 & 32) != 0):
            self.stories_max_id = C['TLRPC.TL_recentStory']()
            self.stories_max_id.flags = (self.stories_max_id.flags | 2)
            self.stories_max_id.max_id = stream.readInt32(exception)
    except Exception as e:
        J('org.telegram.messenger.FileLog').e(e)

def m_TLRPC__TL_user_layer165__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer165'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))

def m_TLRPC__TL_user_layer159__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.apply_min_photo = ((self.flags & 33554432) != 0)
    self.fake = ((self.flags & 67108864) != 0)
    self.bot_attach_menu = ((self.flags & 134217728) != 0)
    self.premium = ((self.flags & 268435456) != 0)
    self.attach_menu_enabled = ((self.flags & 536870912) != 0)
    self.flags2 = stream.readInt32(exception)
    self.bot_can_edit = ((self.flags2 & 2) != 0)
    self.close_friend = ((self.flags2 & 4) != 0)
    self.stories_hidden = ((self.flags2 & 32) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)

def m_TLRPC__TL_user_layer159__serializeToStream_0(self, stream):
    if (self.username is None):
        self.flags = (self.flags & (~8))
    stream.writeInt32(C['TLRPC.TL_user_layer159'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.apply_min_photo)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.bot_attach_menu)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.premium)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.attach_menu_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.bot_can_edit)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.close_friend)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 32, self.stories_hidden)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)
    if ((self.flags & 1073741824) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)

def m_TLRPC__TL_user_layer104__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.support = ((self.flags & 8388608) != 0)
    self.scam = ((self.flags & 16777216) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        stream.readString(exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)
    if ((self.flags & 4194304) != 0):
        self.lang_code = stream.readString(exception)

def m_TLRPC__TL_user_layer104__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_user_layer104'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.support)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.scam)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        stream.writeString('')
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)
    if ((self.flags & 4194304) != 0):
        stream.writeString(self.lang_code)

def m_TLRPC__TL_user_layer65__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.self = ((self.flags & 1024) != 0)
    self.contact = ((self.flags & 2048) != 0)
    self.mutual_contact = ((self.flags & 4096) != 0)
    self.deleted = ((self.flags & 8192) != 0)
    self.bot = ((self.flags & 16384) != 0)
    self.bot_chat_history = ((self.flags & 32768) != 0)
    self.bot_nochats = ((self.flags & 65536) != 0)
    self.verified = ((self.flags & 131072) != 0)
    self.restricted = ((self.flags & 262144) != 0)
    self.min = ((self.flags & 1048576) != 0)
    self.bot_inline_geo = ((self.flags & 2097152) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.access_hash = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.first_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.last_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.username = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.phone = stream.readString(exception)
    if ((self.flags & 32) != 0):
        self.photo = C['TLRPC.UserProfilePhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.status = C['TLRPC.UserStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.bot_info_version = stream.readInt32(exception)
    if ((self.flags & 262144) != 0):
        stream.readString(exception)
    if ((self.flags & 524288) != 0):
        self.bot_inline_placeholder = stream.readString(exception)

def m_TLRPC__TL_user_layer65__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_user_layer65'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.self)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.contact)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.mutual_contact)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.deleted)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.bot)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.bot_chat_history)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.bot_nochats)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.bot_inline_geo)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.access_hash)
    if ((self.flags & 2) != 0):
        stream.writeString(self.first_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.last_name)
    if ((self.flags & 8) != 0):
        stream.writeString(self.username)
    if ((self.flags & 16) != 0):
        stream.writeString(self.phone)
    if ((self.flags & 32) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.status.serializeToStream(stream)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.bot_info_version)
    if ((self.flags & 262144) != 0):
        stream.writeString('')
    if ((self.flags & 524288) != 0):
        stream.writeString(self.bot_inline_placeholder)

def m_TLRPC__MessageAction__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.MessageAction'], constructor)

def m_TLRPC__TL_messageActionChatCreate_layer131__readParams_0(self, stream, exception):
    self.title = stream.readString(exception)
    self.users = tl.VectorLegacy.deserialize_IntAsLong(stream, exception)

def m_TLRPC__TL_messageActionChatCreate_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionChatCreate_layer131'].constructor)
    stream.writeString(self.title)
    tl.VectorLegacy.serialize_LongAsInt(stream, self.users)

def m_TLRPC__TL_messageActionSetChatTheme_layer213__readParams_0(self, stream, exception):
    self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))

def m_TLRPC__TL_messageActionSetChatTheme_layer213__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionSetChatTheme_layer213'].constructor)
    if isinstance(self.theme, C['TLRPC.TL_chatTheme']):
        stream.writeString((tl.checked_cast(C['TLRPC.TL_chatTheme'], self.theme)).emoticon)
    else:
        stream.writeString('')

def m_TLRPC__TL_messageActionChatAddUser_layer131__readParams_0(self, stream, exception):
    self.users = tl.VectorLegacy.deserialize_IntAsLong(stream, exception)

def m_TLRPC__TL_messageActionChatAddUser_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionChatAddUser_layer131'].constructor)
    tl.VectorLegacy.serialize_LongAsInt(stream, self.users)

def m_TLRPC__TL_messageActionInviteToGroupCall_layer131__readParams_0(self, stream, exception):
    self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.users = tl.VectorLegacy.deserialize_IntAsLong(stream, exception)

def m_TLRPC__TL_messageActionInviteToGroupCall_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionInviteToGroupCall_layer131'].constructor)
    self.call.serializeToStream(stream)
    tl.VectorLegacy.serialize_LongAsInt(stream, self.users)

def m_TLRPC__TL_messageActionGiftPremium__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.currency = stream.readString(exception)
    self.amount = stream.readInt64(exception)
    self.days = stream.readInt32(exception)
    self.months = tl.int32(J('java.lang.Math').round(tl.fdiv(self.days, tl.float32(30.0))))
    if ((self.flags & 1) != 0):
        self.cryptoCurrency = stream.readString(exception)
        self.cryptoAmount = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageActionGiftPremium_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.currency = stream.readString(exception)
    self.amount = stream.readInt64(exception)
    self.months = stream.readInt32(exception)
    self.days = tl.int32(self.months * 30)
    if ((self.flags & 1) != 0):
        self.cryptoCurrency = stream.readString(exception)
        self.cryptoAmount = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageActionGiftPremium_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGiftPremium_layer216'].constructor)
    stream.writeInt32(self.flags)
    stream.writeString(self.currency)
    stream.writeInt64(self.amount)
    stream.writeInt32(tl.int32(J('java.lang.Math').round(tl.fdiv(self.days, tl.float32(30.0)))))
    if ((self.flags & 1) != 0):
        stream.writeString(self.cryptoCurrency)
        stream.writeInt64(self.cryptoAmount)
    if ((self.flags & 2) != 0):
        self.message.serializeToStream(stream)

def m_TLRPC__TL_messageActionGiftPremium_layer189__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.currency = stream.readString(exception)
    self.amount = stream.readInt64(exception)
    self.months = stream.readInt32(exception)
    self.days = tl.int32(self.months * 30)
    if ((self.flags & 1) != 0):
        self.cryptoCurrency = stream.readString(exception)
        self.cryptoAmount = stream.readInt64(exception)

def m_TLRPC__TL_messageActionGiftPremium_layer189__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGiftPremium_layer189'].constructor)
    stream.writeInt32(self.flags)
    stream.writeString(self.currency)
    stream.writeInt64(self.amount)
    stream.writeInt32(tl.int32(J('java.lang.Math').round(tl.fdiv(self.days, tl.float32(30.0)))))
    if ((self.flags & 1) != 0):
        stream.writeString(self.cryptoCurrency)
        stream.writeInt64(self.cryptoAmount)

def m_TLRPC__TL_decryptedMessage__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.silent = ((self.flags & 32) != 0)
    self.random_id = stream.readInt64(exception)
    self.ttl = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.DecryptedMessageMedia'].TLdeserialize(stream, stream.readInt32(exception), (exception or J('org.telegram.messenger.BuildVars').DEBUG_PRIVATE_VERSION))
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.reply_to_random_id = stream.readInt64(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.message)

def m_TLRPC__TL_decryptedMessage__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_decryptedMessage'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.silent)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.random_id)
    stream.writeInt32(self.ttl)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 2048) != 0):
        stream.writeString(self.via_bot_name)
    if ((self.flags & 8) != 0):
        stream.writeInt64(self.reply_to_random_id)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)

def m_TLRPC__TL_decryptedMessage_layer45__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.random_id = stream.readInt64(exception)
    self.ttl = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.DecryptedMessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.reply_to_random_id = stream.readInt64(exception)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.message)

def m_TLRPC__TL_decryptedMessage_layer45__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_decryptedMessage_layer45'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.random_id)
    stream.writeInt32(self.ttl)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 2048) != 0):
        stream.writeString(self.via_bot_name)
    if ((self.flags & 8) != 0):
        stream.writeInt64(self.reply_to_random_id)

def m_TLRPC__TL_invoice_layer163__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.test = ((self.flags & 1) != 0)
    self.name_requested = ((self.flags & 2) != 0)
    self.phone_requested = ((self.flags & 4) != 0)
    self.email_requested = ((self.flags & 8) != 0)
    self.shipping_address_requested = ((self.flags & 16) != 0)
    self.flexible = ((self.flags & 32) != 0)
    self.phone_to_provider = ((self.flags & 64) != 0)
    self.email_to_provider = ((self.flags & 128) != 0)
    self.recurring = ((self.flags & 512) != 0)
    self.currency = stream.readString(exception)
    self.prices = tl.Vector.deserialize(stream, C['TLRPC.TL_labeledPrice'].TLdeserialize, exception)
    if ((self.flags & 256) != 0):
        self.max_tip_amount = stream.readInt64(exception)
    if ((self.flags & 256) != 0):
        self.suggested_tip_amounts = tl.Vector.deserializeLong(stream, exception)
    if ((self.flags & 1024) != 0):
        self.terms_url = stream.readString(exception)

def m_TLRPC__TL_invoice_layer163__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_invoice_layer163'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.test)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.name_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.phone_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.email_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.shipping_address_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.flexible)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.phone_to_provider)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.email_to_provider)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.recurring)
    stream.writeInt32(self.flags)
    stream.writeString(self.currency)
    tl.Vector.serialize(stream, self.prices)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.max_tip_amount)
    if ((self.flags & 256) != 0):
        tl.Vector.serializeLong(stream, self.suggested_tip_amounts)
    if ((self.flags & 512) != 0):
        stream.writeString(self.terms_url)

def m_TLRPC__MessageReactions__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.MessageReactions'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_messageReactions'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__TL_messageReplyStoryHeader_layer174__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.story_id = stream.readInt32(exception)

def m_TLRPC__TL_messageReplyStoryHeader_layer174__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageReplyStoryHeader_layer174'].constructor)
    stream.writeInt64((0 if (self.peer is None) else self.peer.user_id))
    stream.writeInt32(self.story_id)

def m_TLRPC__Document__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.Document'], constructor)
    result = tl.TLObject.TLdeserialize(C['TLRPC.Document'].__javaclass__, result, stream, constructor, exception)
    if (result is not None):
        result.file_name_fixed = J('org.telegram.messenger.FileLoader').getDocumentFileName(result)
    return result

def m_TLRPC__TL_document_layer92__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.file_reference = stream.readByteArray(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_document_layer92__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_document_layer92'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeByteArray(self.file_reference)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    tl.Vector.serialize(stream, self.attributes)

def m_TLRPC__TL_document_layer82__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)
    stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_document_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_document_layer82'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    stream.writeInt32(0)
    tl.Vector.serialize(stream, self.attributes)

def m_TLRPC__TL_documentEncrypted_old__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.file_name = stream.readString(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)
    self.key = stream.readByteArray(exception)
    self.iv = stream.readByteArray(exception)

def m_TLRPC__TL_documentEncrypted_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_documentEncrypted_old'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(tl.int32(self.user_id))
    stream.writeInt32(self.date)
    stream.writeString(self.file_name)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    stream.writeByteArray(self.key)
    stream.writeByteArray(self.iv)

def m_TLRPC__TL_document__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.file_reference = stream.readByteArray(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.PhotoSize'].TLdeserialize(0, self.id, 0, s, c, e)), exception)
    if ((self.flags & 2) != 0):
        self.video_thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.VideoSize'].TLdeserialize(0, self.id, s, c, e)), exception)
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_document_layer142__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.file_reference = stream.readByteArray(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.PhotoSize'].TLdeserialize(0, self.id, 0, s, c, e)), exception)
    if ((self.flags & 2) != 0):
        self.video_thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.VideoSize'].TLdeserialize(0, self.id, s, c, e)), exception)
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_document_layer142__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_document_layer142'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeByteArray(self.file_reference)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    if ((self.flags & 1) != 0):
        tl.Vector.serialize(stream, self.thumbs)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.video_thumbs)
    stream.writeInt32(self.dc_id)
    tl.Vector.serialize(stream, self.attributes)

def m_TLRPC__TL_document_old__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.file_name = stream.readString(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)

def m_TLRPC__TL_document_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_document_old'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(tl.int32(self.user_id))
    stream.writeInt32(self.date)
    stream.writeString(self.file_name)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)

def m_TLRPC__TL_documentEncrypted__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)
    self.key = stream.readByteArray(exception)
    self.iv = stream.readByteArray(exception)

def m_TLRPC__TL_documentEncrypted__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_documentEncrypted'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeByteArray(self.key)
    stream.writeByteArray(self.iv)

def m_TLRPC__TL_document_layer53__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumbs.add(C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_document_layer53__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_document_layer53'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    tl.Vector.serialize(stream, self.attributes)

def m_TLRPC__InputMedia__TLdeserialize_0(stream, exception):
    return C['TLRPC.InputMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__InputMedia__TLdeserialize_1(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.InputMedia'].__javaclass__, C['TLRPC.InputMedia'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__InputMedia__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputMedia'], constructor)
    return None

def m_TLRPC__TL_inputMediaPoll__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.poll = C['TLRPC.Poll'].TLdeserialize(stream, exception)
    if ((self.flags & 1) != 0):
        self.correct_answers = tl.Vector.deserializeInt(stream, exception)
    if ((self.flags & 8) != 0):
        self.attached_media = C['TLRPC.InputMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.solution = stream.readString(exception)
        self.solution_entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.solution_media = C['TLRPC.InputMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_inputMediaPoll__deserializeLegacyCorrectAnswers_0(stream, exception):
    correntAnswers = tl.Vector.deserializeByteArray(stream, exception)
    result = ArrayList(correntAnswers.size())
    for answer in correntAnswers:
        result.add(tl.int32(answer[0] - 48))
    return result

def m_TLRPC__TL_inputMediaPoll__serializeLegacyCorrectAnswers_0(stream, answers):
    correntAnswers = ArrayList(answers.size())
    for answer in answers:
        a = tl.new_array('byte', 1)
        a[0] = tl.int8((tl.int32(48 + answer)))
        correntAnswers.add(a)
    tl.Vector.serializeByteArray(stream, correntAnswers)

def m_TLRPC__TL_inputMediaPoll_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.poll = C['TLRPC.Poll'].TLdeserialize(stream, exception)
    if ((self.flags & 1) != 0):
        self.correct_answers = C['TLRPC.TL_inputMediaPoll'].deserializeLegacyCorrectAnswers(stream, exception)
    if ((self.flags & 2) != 0):
        self.solution = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.solution_entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)

def m_TLRPC__TL_inputMediaPoll_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_inputMediaPoll_layer223'].constructor)
    stream.writeInt32(self.flags)
    self.poll.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        C['TLRPC.TL_inputMediaPoll'].serializeLegacyCorrectAnswers(stream, self.correct_answers)
    if ((self.flags & 2) != 0):
        stream.writeString(self.solution)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.solution_entities)

def m_TLRPC__Update__TLdeserialize_0(stream, constructor, exception):
    result = C['TLRPC.Update'].fromConstructor(constructor)
    if ((result is None) and (J('org.telegram.messenger.ApplicationLoader').applicationLoaderInstance is not None)):
        result = J('org.telegram.messenger.ApplicationLoader').applicationLoaderInstance.parseTLUpdate(constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.Update'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__Update__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.Update'], constructor)

def m_TLRPC__TL_userProfilePhoto_layer127__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_video = ((self.flags & 1) != 0)
    self.photo_id = stream.readInt64(exception)
    self.photo_small = C['TLRPC.FileLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.photo_big = C['TLRPC.FileLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.stripped_thumb = stream.readByteArray(exception)
        try:
            self.strippedBitmap = J('android.graphics.drawable.BitmapDrawable')(J('org.telegram.messenger.ImageLoader').getStrippedPhotoBitmap(self.stripped_thumb, 'b'))
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)
    self.dc_id = stream.readInt32(exception)

def m_TLRPC__TL_userProfilePhoto_layer127__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userProfilePhoto_layer127'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.has_video)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.photo_id)
    self.photo_small.serializeToStream(stream)
    self.photo_big.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeByteArray(self.stripped_thumb)
    stream.writeInt32(self.dc_id)

def m_TLRPC__TL_userProfilePhoto__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_video = ((self.flags & 1) != 0)
    self.personal = ((self.flags & 4) != 0)
    self.photo_id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.stripped_thumb = stream.readByteArray(exception)
    self.dc_id = stream.readInt32(exception)
    self.photo_small = C['TLRPC.TL_fileLocationToBeDeprecated']()
    self.photo_small.volume_id = tl.int64(-self.photo_id)
    self.photo_small.local_id = ord('a')
    self.photo_big = C['TLRPC.TL_fileLocationToBeDeprecated']()
    self.photo_big.volume_id = tl.int64(-self.photo_id)
    self.photo_big.local_id = ord('c')
    if (self.stripped_thumb is not None):
        try:
            self.strippedBitmap = J('android.graphics.drawable.BitmapDrawable')(J('org.telegram.messenger.ImageLoader').getStrippedPhotoBitmap(self.stripped_thumb, 'b'))
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)

def m_TLRPC__MessageEntity__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.MessageEntity'], constructor)
    return None

def m_TLRPC__MessageEntity__fromJsonConstructor_0(parser):
    constructor = parser.readString('_')
    _s1 = constructor
    if _s1 == 'messageEntityBold':
        return C['TLRPC.TL_messageEntityBold']()
    elif _s1 == 'messageEntityItalic':
        return C['TLRPC.TL_messageEntityItalic']()
    elif _s1 == 'messageEntityStrike':
        return C['TLRPC.TL_messageEntityStrike']()
    elif _s1 == 'messageEntityUnderline':
        return C['TLRPC.TL_messageEntityUnderline']()
    elif _s1 == 'messageEntityUrl':
        return C['TLRPC.TL_messageEntityUrl']()
    elif _s1 == 'messageEntityTextUrl':
        return C['TLRPC.TL_messageEntityTextUrl']()
    elif _s1 == 'messageEntityCustomEmoji':
        return C['TLRPC.TL_messageEntityCustomEmoji']()
    elif _s1 == 'messageEntityPre':
        return C['TLRPC.TL_messageEntityPre']()
    elif _s1 == 'messageEntityEmail':
        return C['TLRPC.TL_messageEntityEmail']()
    elif _s1 == 'messageEntitySpoiler':
        return C['TLRPC.TL_messageEntitySpoiler']()
    elif _s1 == 'messageEntityPhone':
        return C['TLRPC.TL_messageEntityPhone']()
    elif _s1 == 'messageEntityHashtag':
        return C['TLRPC.TL_messageEntityHashtag']()
    elif _s1 == 'messageEntityMention':
        return C['TLRPC.TL_messageEntityMention']()
    elif _s1 == 'messageEntityMentionName':
        return C['TLRPC.TL_messageEntityMentionName']()
    elif _s1 == 'messageEntityBotCommand':
        return C['TLRPC.TL_messageEntityBotCommand']()
    elif _s1 == 'messageEntityUnknown':
        return C['TLRPC.TL_messageEntityUnknown']()
    elif _s1 == 'messageEntityCashtag':
        return C['TLRPC.TL_messageEntityCashtag']()
    elif _s1 == 'messageEntityCode':
        return C['TLRPC.TL_messageEntityCode']()
    elif _s1 == 'messageEntityBlockquote':
        return C['TLRPC.TL_messageEntityBlockquote']()
    elif _s1 == 'messageEntityBankCard':
        return C['TLRPC.TL_messageEntityBankCard']()
    elif _s1 == 'messageEntityTonAddress':
        return C['TLRPC.TL_messageEntityTonAddress']()
    elif _s1 == 'inputMessageEntityMentionName':
        return C['TLRPC.TL_inputMessageEntityMentionName']()
    elif _s1 == 'messageEntityFormattedDate':
        return C['TLRPC.TL_messageEntityFormattedDate']()
    elif _s1 == 'messageEntityDiffInsert':
        return C['TLRPC.TL_messageEntityDiffInsert']()
    elif _s1 == 'messageEntityDiffReplace':
        return C['TLRPC.TL_messageEntityDiffReplace']()
    elif _s1 == 'messageEntityDiffDelete':
        return C['TLRPC.TL_messageEntityDiffDelete']()
    return None

def m_TLRPC__MessageEntity__TLJsonDeserialize_0(parser):
    result = C['TLRPC.MessageEntity'].fromJsonConstructor(parser)
    if (result is not None):
        try:
            result.deserializeFromJson(parser)
            return result
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)
    return None

def m_TLRPC__TL_messageEntityTextUrl__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityTextUrl')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeString('url', self.url)

def m_TLRPC__TL_messageEntityTextUrl__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.url = parser.readString('url', '')

def m_TLRPC__TL_messageEntityBotCommand__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityBotCommand')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityBotCommand__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityEmail__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityEmail')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityEmail__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityPre__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityPre')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeString('language', self.language)

def m_TLRPC__TL_messageEntityPre__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.language = parser.readString('language', None)

def m_TLRPC__TL_messageEntityUnknown__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityUnknown')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityUnknown__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityUrl__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityUrl')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityUrl__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityItalic__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityItalic')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityItalic__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityMention__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityMention')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityMention__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntitySpoiler__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntitySpoiler')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntitySpoiler__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_inputMessageEntityMentionName__serializeToJson_0(self, builder):
    raise J('java.lang.RuntimeException')('NotImplementedError')

def m_TLRPC__TL_inputMessageEntityMentionName__deserializeFromJson_0(self, parser):
    raise J('java.lang.RuntimeException')('NotImplementedError')

def m_TLRPC__TL_messageEntityCashtag__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityCashtag')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityCashtag__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityBold__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityBold')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityBold__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityHashtag__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityHashtag')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityHashtag__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityCode__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityCode')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityCode__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityStrike__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityStrike')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityStrike__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityBlockquote__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityBlockquote')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeBoolean('collapsed', self.collapsed)

def m_TLRPC__TL_messageEntityBlockquote__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.collapsed = parser.readBoolean('collapsed', False)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.collapsed)

def m_TLRPC__TL_messageEntityUnderline__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityUnderline')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityUnderline__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityBankCard__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityBankCard')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityBankCard__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityTonAddress__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityTonAddress')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityTonAddress__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityPhone__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityPhone')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityPhone__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityMentionName__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityMentionName')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeInt64('user_id', self.user_id)

def m_TLRPC__TL_messageEntityMentionName__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.user_id = parser.readInt64('user_id', 0)

def m_TLRPC__TL_photo__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.has_stickers = ((self.flags & 1) != 0)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.file_reference = stream.readByteArray(exception)
    self.date = stream.readInt32(exception)
    self.sizes = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.PhotoSize'].TLdeserialize(self.id, 0, 0, s, c, e)), exception)
    if ((self.flags & 2) != 0):
        self.video_sizes = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.VideoSize'].TLdeserialize(self.id, 0, s, c, e)), exception)
    self.dc_id = stream.readInt32(exception)

def m_TLRPC__messages_Chats__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.messages_Chats'], constructor)

def m_TLRPC__Poll__TLdeserialize_0(stream, exception):
    return C['TLRPC.Poll'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__Poll__TLdeserialize_1(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.Poll'].__javaclass__, C['TLRPC.Poll'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__Poll__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.Poll'], constructor)
    return None

def m_TLRPC__TL_poll_layer178__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.flags = stream.readInt32(exception)
    self.closed = ((self.flags & 1) != 0)
    self.public_voters = ((self.flags & 2) != 0)
    self.multiple_choice = ((self.flags & 4) != 0)
    self.quiz = ((self.flags & 8) != 0)
    self.question = C['TLRPC.TL_textWithEntities']()
    self.question.text = stream.readString(exception)
    self.answers = tl.Vector.deserialize(stream, C['TLRPC.PollAnswer'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.close_period = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.close_date = stream.readInt32(exception)

def m_TLRPC__TL_poll_layer178__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_poll_layer178'].constructor)
    stream.writeInt64(self.id)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.closed)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.public_voters)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.multiple_choice)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.quiz)
    stream.writeInt32(self.flags)
    stream.writeString(('' if (self.question is None) else self.question.text))
    tl.Vector.serialize(stream, self.answers)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.close_period)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.close_date)

def m_TLRPC__TL_poll_toDelete__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.flags = stream.readInt32(exception)
    self.closed = ((self.flags & 1) != 0)
    self.public_voters = ((self.flags & 2) != 0)
    self.multiple_choice = ((self.flags & 4) != 0)
    self.quiz = ((self.flags & 8) != 0)
    self.question = C['TLRPC.TL_textWithEntities']()
    self.question.text = stream.readString(exception)
    self.answers = tl.Vector.deserialize(stream, C['TLRPC.PollAnswer'].TLdeserialize, exception)
    if ((self.flags & 16) != 0):
        self.close_date = stream.readInt32(exception)

def m_TLRPC__TL_poll_toDelete__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_poll_toDelete'].constructor)
    stream.writeInt64(self.id)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.closed)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.public_voters)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.multiple_choice)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.quiz)
    stream.writeInt32(self.flags)
    stream.writeString(('' if (self.question is None) else self.question.text))
    tl.Vector.serialize(stream, self.answers)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.close_date)

def m_TLRPC__TL_poll_layer111__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.flags = stream.readInt32(exception)
    self.closed = ((self.flags & 1) != 0)
    self.public_voters = ((self.flags & 2) != 0)
    self.multiple_choice = ((self.flags & 4) != 0)
    self.quiz = ((self.flags & 8) != 0)
    self.question = C['TLRPC.TL_textWithEntities']()
    self.question.text = stream.readString(exception)
    self.answers = tl.Vector.deserialize(stream, C['TLRPC.PollAnswer'].TLdeserialize, exception)

def m_TLRPC__TL_poll_layer111__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_poll_layer111'].constructor)
    stream.writeInt64(self.id)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.closed)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.public_voters)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.multiple_choice)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.quiz)
    stream.writeInt32(self.flags)
    stream.writeString(('' if (self.question is None) else self.question.text))
    tl.Vector.serialize(stream, self.answers)

def m_TLRPC__Theme__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.Theme'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_theme'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__TL_theme_layer133__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.isDefault = ((self.flags & 2) != 0)
    self.for_chat = ((self.flags & 32) != 0)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.slug = stream.readString(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        settings = C['TLRPC.ThemeSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.settings.add(settings)
    if ((self.flags & 16) != 0):
        self.installs_count = stream.readInt32(exception)

def m_TLRPC__TL_theme_layer133__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_theme_layer133'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.isDefault)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.for_chat)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeString(self.slug)
    stream.writeString(self.title)
    if ((self.flags & 4) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.settings.get(0).serializeToStream(stream)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.installs_count)

def m_TLRPC__TL_theme_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.isDefault = ((self.flags & 2) != 0)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.slug = stream.readString(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.settings.add(C['TLRPC.ThemeSettings'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.installs_count = stream.readInt32(exception)

def m_TLRPC__TL_theme_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_theme_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.isDefault)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeString(self.slug)
    stream.writeString(self.title)
    if ((self.flags & 4) != 0):
        self.document.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.settings.get(0).serializeToStream(stream)
    stream.writeInt32(self.installs_count)

def m_TLRPC__TL_webDocument_layer81__readParams_0(self, stream, exception):
    self.url = stream.readString(exception)
    self.access_hash = stream.readInt64(exception)
    self.size = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)
    stream.readInt32(exception)

def m_TLRPC__TL_webDocument_layer81__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_webDocument_layer81'].constructor)
    stream.writeString(self.url)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(self.size)
    stream.writeString(self.mime_type)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(0)

def m_TLRPC__TL_channelParticipant__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.user_id = self.peer.user_id
    self.date = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.subscription_until_date = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipant_layer222__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.subscription_until_date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipant_layer222__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipant_layer222'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.peer.user_id)
    stream.writeInt32(self.date)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.subscription_until_date)

def m_TLRPC__TL_channelParticipant_layer185__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipant_layer185__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipant_layer185'].constructor)
    stream.writeInt64(self.peer.user_id)
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantSelf_layer133__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.inviter_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantSelf_layer133__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantSelf_layer133'].constructor)
    stream.writeInt64(self.peer.user_id)
    stream.writeInt64(self.inviter_id)
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantCreator__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.user_id = self.peer.user_id
    self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipantAdmin__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_edit = ((self.flags & 1) != 0)
    self.self = ((self.flags & 2) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt64(exception)
    self.user_id = self.peer.user_id
    if ((self.flags & 2) != 0):
        self.inviter_id = stream.readInt64(exception)
    self.promoted_by = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipantBanned_layer125__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.left = ((self.flags & 1) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.kicked_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelParticipantBanned_layer125__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantBanned_layer125'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.left)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.kicked_by))
    stream.writeInt32(self.date)
    self.banned_rights.serializeToStream(stream)

def m_TLRPC__TL_channelParticipantLeft_layer125__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantLeft_layer125__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantLeft_layer125'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))

def m_TLRPC__TL_channelParticipantCreator_layer103__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantCreator_layer103__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantCreator_layer103'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))

def m_TLRPC__TL_channelParticipant_layer131__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipant_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipant_layer131'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantKicked_layer67__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.kicked_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantKicked_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantKicked_layer67'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.kicked_by))
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantSelf_layer131__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.inviter_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantSelf_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantSelf_layer131'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantAdmin_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_edit = ((self.flags & 1) != 0)
    self.self = ((self.flags & 2) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.inviter_id = stream.readInt32(exception)
    self.promoted_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipantAdmin_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantAdmin_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.can_edit)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.self)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(tl.int32(self.promoted_by))
    stream.writeInt32(self.date)
    self.admin_rights.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeString(self.rank)

def m_TLRPC__TL_channelParticipantCreator_layer118__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipantCreator_layer118__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantCreator_layer118'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    if ((self.flags & 1) != 0):
        stream.writeString(self.rank)

def m_TLRPC__TL_channelParticipantCreator_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.rank = stream.readString(exception)

def m_TLRPC__TL_channelParticipantCreator_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantCreator_layer131'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    self.admin_rights.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.rank)

def m_TLRPC__TL_channelParticipantModerator_layer67__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.inviter_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantModerator_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantModerator_layer67'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantEditor_layer67__readParams_0(self, stream, exception):
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.inviter_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_channelParticipantEditor_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantEditor_layer67'].constructor)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(self.date)

def m_TLRPC__TL_channelParticipantAdmin_layer92__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_edit = ((self.flags & 1) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.inviter_id = stream.readInt32(exception)
    self.promoted_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.admin_rights_layer92 = C['TLRPC.TL_channelAdminRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.admin_rights = C['TLRPC.Chat'].mergeAdminRights(self.admin_rights_layer92)

def m_TLRPC__TL_channelParticipantAdmin_layer92__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantAdmin_layer92'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.can_edit)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(tl.int32(self.promoted_by))
    stream.writeInt32(self.date)
    self.admin_rights_layer92.serializeToStream(stream)

def m_TLRPC__TL_channelParticipantAdmin_layer103__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_edit = ((self.flags & 1) != 0)
    self.self = ((self.flags & 2) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.inviter_id = stream.readInt32(exception)
    self.promoted_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channelParticipantAdmin_layer103__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantAdmin_layer103'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.can_edit)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.self)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.inviter_id))
    stream.writeInt32(tl.int32(self.promoted_by))
    stream.writeInt32(self.date)
    self.admin_rights.serializeToStream(stream)

def m_TLRPC__ChatParticipants__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ChatParticipants'], constructor)

def m_TLRPC__TL_decryptedMessageMediaExternalDocument__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.mime_type = stream.readString(exception)
    self.size = stream.readInt32(exception)
    self.thumb = C['TLRPC.PhotoSize'].TLdeserialize(0, self.id, 0, stream, stream.readInt32(exception), exception)
    self.dc_id = stream.readInt32(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TLRPC.DocumentAttribute'].TLdeserialize, exception)

def m_TLRPC__TL_decryptedMessageMediaExternalDocument__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_decryptedMessageMediaExternalDocument'].constructor)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeInt32(self.date)
    stream.writeString(self.mime_type)
    stream.writeInt32(tl.int32(self.size))
    self.thumb.serializeToStream(stream)
    stream.writeInt32(self.dc_id)
    tl.Vector.serialize(stream, self.attributes)

def m_TLRPC__ChatParticipant__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ChatParticipant'], constructor)
    return None

def m_TLRPC__ChatParticipant__setRank_0(self, userId, rank):
    if (self.user_id == userId):
        self.flags = tl.TLObject.setFlag(self.flags, 1, (not tl.text_is_empty(rank)))
        self.rank = (None if tl.text_is_empty(rank) else rank)
        if isinstance(self, C['TLRPC.TL_chatChannelParticipant']):
            p = tl.checked_cast(C['TLRPC.TL_chatChannelParticipant'], self)
            if (p.channelParticipant is not None):
                p.channelParticipant.rank = rank

def m_TLRPC__TL_channelAdminLogEventActionExportedInviteEdit__readParams_0(self, stream, exception):
    self.prev_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))
    self.new_invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))

def m_TLRPC__TL_channelAdminLogEventActionExportedInviteRevoke__readParams_0(self, stream, exception):
    self.invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))

def m_TLRPC__TL_channelAdminLogEventActionExportedInviteDelete__readParams_0(self, stream, exception):
    self.invite = tl.checked_cast(C['TLRPC.TL_chatInviteExported'], C['TLRPC.ExportedChatInvite'].TLdeserialize(stream, stream.readInt32(exception), exception))

def m_TLRPC__Chat__TLdeserialize_0(stream, constructor, exception):
    return C['TLRPC.Chat'].TLdeserialize(stream, constructor, exception, True)

def m_TLRPC__Chat__TLdeserialize_1(stream, constructor, exception, ignoreAllowStrippedThumb):
    return tl.TLObject.TLdeserialize(C['TLRPC.Chat'].__javaclass__, C['TLRPC.Chat'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__Chat__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.Chat'], constructor)

def m_TLRPC__Chat__mergeBannedRights_0(rights):
    if (rights is None):
        return None
    newRights = C['TLRPC.TL_chatBannedRights']()
    newRights.view_messages = rights.view_messages
    newRights.send_messages = rights.send_messages
    newRights.send_media = rights.send_media
    newRights.send_stickers = rights.send_stickers
    newRights.send_gifs = rights.send_gifs
    newRights.send_games = rights.send_games
    newRights.send_inline = rights.send_inline
    newRights.embed_links = rights.embed_links
    newRights.send_polls = rights.send_media
    newRights.change_info = True
    newRights.invite_users = True
    newRights.pin_messages = True
    newRights.until_date = rights.until_date
    return newRights

def m_TLRPC__Chat__mergeAdminRights_0(rights):
    if (rights is None):
        return None
    newRights = C['TLRPC.TL_chatAdminRights']()
    newRights.change_info = rights.change_info
    newRights.post_messages = rights.post_messages
    newRights.edit_messages = rights.edit_messages
    newRights.delete_messages = rights.delete_messages
    newRights.ban_users = rights.ban_users
    newRights.invite_users = rights.invite_users
    newRights.pin_messages = rights.pin_messages
    newRights.add_admins = rights.add_admins
    return newRights

def m_TLRPC__TL_chat__readParams_0(self, stream, exception):
    self.readParams(stream, exception, True)

def m_TLRPC__TL_chat__readParams_1(self, stream, exception, allowStrippedThumb):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.kicked = ((self.flags & 2) != 0)
    self.left = ((self.flags & 4) != 0)
    self.deactivated = ((self.flags & 32) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 33554432) != 0)
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception, allowStrippedThumb)
    self.participants_count = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 64) != 0):
        self.migrated_to = C['TLRPC.InputChannel'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channel_layer48__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.kicked = ((self.flags & 2) != 0)
    self.left = ((self.flags & 4) != 0)
    self.moderator = ((self.flags & 16) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.id = stream.readInt32(exception)
    self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)

def m_TLRPC__TL_channel_layer48__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer48'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.kicked)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.moderator)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')

def m_TLRPC__TL_community__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.flags2 = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.collapsed_in_dialogs = (J('org.telegram.ui.community.CommunityUtils').COLLAPSED_SUPPORT and ((self.flags2 & 1048576) != 0))
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channel_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.signature_profiles = ((self.flags2 & 4096) != 0)
    self.autotranslation = ((self.flags2 & 32768) != 0)
    self.broadcast_messages_allowed = ((self.flags2 & 65536) != 0)
    self.monoforum = ((self.flags2 & 131072) != 0)
    self.forum_tabs = ((self.flags2 & 524288) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 256) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.level = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.subscription_until_date = stream.readInt32(exception)
    if ((self.flags2 & 8192) != 0):
        self.bot_verification_icon = stream.readInt64(exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 262144) != 0):
        self.linked_monoforum_id = stream.readInt64(exception)

def m_TLRPC__TL_channel_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer216'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, self.signature_profiles)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 32768, self.autotranslation)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.broadcast_messages_allowed)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 131072, self.monoforum)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 524288, self.forum_tabs)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.level)
    if ((self.flags2 & 2048) != 0):
        stream.writeInt32(self.subscription_until_date)
    if ((self.flags2 & 8192) != 0):
        stream.writeInt64(self.bot_verification_icon)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)
    if ((self.flags2 & 262144) != 0):
        stream.writeInt64(self.linked_monoforum_id)

def m_TLRPC__TL_channel_layer203__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.signature_profiles = ((self.flags2 & 4096) != 0)
    self.autotranslation = ((self.flags2 & 32768) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 256) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.level = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.subscription_until_date = stream.readInt32(exception)
    if ((self.flags2 & 8192) != 0):
        self.bot_verification_icon = stream.readInt64(exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)

def m_TLRPC__TL_channel_layer203__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer203'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, self.signature_profiles)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 32768, self.autotranslation)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.level)
    if ((self.flags2 & 2048) != 0):
        stream.writeInt32(self.subscription_until_date)
    if ((self.flags2 & 8192) != 0):
        stream.writeInt64(self.bot_verification_icon)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)

def m_TLRPC__TL_channel_layer199__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.signature_profiles = ((self.flags2 & 4096) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 256) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.level = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.subscription_until_date = stream.readInt32(exception)
    if ((self.flags2 & 8192) != 0):
        self.bot_verification_icon = stream.readInt64(exception)

def m_TLRPC__TL_channel_layer199__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer199'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, self.signature_profiles)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.level)
    if ((self.flags2 & 2048) != 0):
        stream.writeInt32(self.subscription_until_date)
    if ((self.flags2 & 8192) != 0):
        stream.writeInt64(self.bot_verification_icon)

def m_TLRPC__TL_channel_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.signature_profiles = ((self.flags2 & 4096) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 256) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.level = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.subscription_until_date = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, self.signature_profiles)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.level)
    if ((self.flags2 & 2048) != 0):
        stream.writeInt32(self.subscription_until_date)

def m_TLRPC__TL_channel_layer185__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 256) != 0):
        self.profile_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 512) != 0):
        self.emoji_status = C['TLRPC.EmojiStatus'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.level = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer185__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer185'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)
    if ((self.flags2 & 256) != 0):
        self.profile_color.serializeToStream(stream)
    if ((self.flags2 & 512) != 0):
        self.emoji_status.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.level)

def m_TLRPC__TL_channel_layer167__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 128) != 0):
        self.color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_channel_layer167__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer167'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 128) != 0):
        self.color.serializeToStream(stream)

def m_TLRPC__TL_channel_layer166__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.color = C['TLRPC.TL_peerColor']()
        self.color.flags = (self.color.flags | 1)
        self.color.color = stream.readInt32(exception)
    if ((self.flags2 & 32) != 0):
        if (self.color is None):
            self.color = C['TLRPC.PeerColor']()
        self.color.background_emoji_id = stream.readInt64(exception)

def m_TLRPC__TL_channel_layer166__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer166'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))
    if ((self.flags2 & 64) != 0):
        stream.writeInt32((tl.int32((tl.irem(self.id, 7))) if (self.color is None) else self.color.color))
    if ((self.flags2 & 32) != 0):
        stream.writeInt64((0 if (self.color is None) else self.color.background_emoji_id))

def m_TLRPC__TL_channel_layer165__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.stories_unavailable = ((self.flags2 & 8) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)
    if ((self.flags2 & 16) != 0):
        self.stories_max_id = C['TLRPC.TL_recentStory']()
        self.stories_max_id.flags = (self.stories_max_id.flags | tl.TLObject.FLAG_0)
        self.stories_max_id.max_id = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer165__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer165'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 8, self.stories_unavailable)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)
    if ((self.flags2 & 16) != 0):
        stream.writeInt32((0 if (self.stories_max_id is None) else self.stories_max_id.max_id))

def m_TLRPC__TL_channel_layer161__readParams_0(self, stream, exception):
    self.readParams(stream, exception, True)

def m_TLRPC__TL_channel_layer161__readParams_1(self, stream, exception, allowStrippedThumb):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.call_active = ((self.flags & 8388608) != 0)
    self.call_not_empty = ((self.flags & 16777216) != 0)
    self.fake = ((self.flags & 33554432) != 0)
    self.gigagroup = ((self.flags & 67108864) != 0)
    self.noforwards = ((self.flags & 134217728) != 0)
    self.join_to_send = ((self.flags & 268435456) != 0)
    self.join_request = ((self.flags & 536870912) != 0)
    self.forum = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.stories_hidden = ((self.flags2 & 2) != 0)
    self.stories_hidden_min = ((self.flags2 & 4) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception, allowStrippedThumb)
    self.date = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)
    if ((self.flags2 & 1) != 0):
        self.usernames = tl.Vector.deserialize(stream, C['TLRPC.TL_username'].TLdeserialize, exception)

def m_TLRPC__TL_channel_layer161__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer161'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.call_active)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.call_not_empty)
    self.flags = tl.TLObject.setFlag(self.flags, 33554432, self.fake)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.gigagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.join_to_send)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.join_request)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.forum)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.stories_hidden)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4, self.stories_hidden_min)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)
    if ((self.flags2 & 1) != 0):
        tl.Vector.serialize(stream, self.usernames)

def m_TLRPC__TL_channel_layer67__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.kicked = ((self.flags & 2) != 0)
    self.left = ((self.flags & 4) != 0)
    self.moderator = ((self.flags & 16) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)

def m_TLRPC__TL_channel_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer67'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.kicked)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.moderator)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')

def m_TLRPC__TL_channel_layer104__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.scam = ((self.flags & 524288) != 0)
    self.has_link = ((self.flags & 1048576) != 0)
    self.has_geo = ((self.flags & 2097152) != 0)
    self.slowmode_enabled = ((self.flags & 4194304) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights = C['TLRPC.TL_chatBannedRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer104__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer104'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.scam)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.has_link)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.has_geo)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, self.slowmode_enabled)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')
    if ((self.flags & 16384) != 0):
        self.admin_rights.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.default_banned_rights.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)

def m_TLRPC__TL_channelParticipantBanned_layer92__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.left = ((self.flags & 1) != 0)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = stream.readInt32(exception)
    self.kicked_by = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.banned_rights_layer92 = C['TLRPC.TL_channelBannedRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.banned_rights = C['TLRPC.Chat'].mergeBannedRights(self.banned_rights_layer92)

def m_TLRPC__TL_channelParticipantBanned_layer92__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channelParticipantBanned_layer92'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.left)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.peer.user_id))
    stream.writeInt32(tl.int32(self.kicked_by))
    stream.writeInt32(self.date)
    self.banned_rights_layer92.serializeToStream(stream)

def m_TLRPC__TL_channel_layer77__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92 = C['TLRPC.TL_channelAdminRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.admin_rights = C['TLRPC.Chat'].mergeAdminRights(self.admin_rights_layer92)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92 = C['TLRPC.TL_channelBannedRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.banned_rights = C['TLRPC.Chat'].mergeBannedRights(self.banned_rights_layer92)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer77__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer77'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)

def m_TLRPC__TL_channel_layer72__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92 = C['TLRPC.TL_channelAdminRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.admin_rights = C['TLRPC.Chat'].mergeAdminRights(self.admin_rights_layer92)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92 = C['TLRPC.TL_channelBannedRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.banned_rights = C['TLRPC.Chat'].mergeBannedRights(self.banned_rights_layer92)

def m_TLRPC__TL_channel_layer72__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer72'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.kicked)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92.serializeToStream(stream)

def m_TLRPC__TL_channel_layer92__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    self.left = ((self.flags & 4) != 0)
    self.broadcast = ((self.flags & 32) != 0)
    self.verified = ((self.flags & 128) != 0)
    self.megagroup = ((self.flags & 256) != 0)
    self.restricted = ((self.flags & 512) != 0)
    self.signatures = ((self.flags & 2048) != 0)
    self.min = ((self.flags & 4096) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    if ((self.flags & 64) != 0):
        self.username = stream.readString(exception)
    self.photo = C['TLRPC.ChatPhoto'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        stream.readString(exception)
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92 = C['TLRPC.TL_channelAdminRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.admin_rights = C['TLRPC.Chat'].mergeAdminRights(self.admin_rights_layer92)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92 = C['TLRPC.TL_channelBannedRights_layer92'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.banned_rights = C['TLRPC.Chat'].mergeBannedRights(self.banned_rights_layer92)
    if ((self.flags & 131072) != 0):
        self.participants_count = stream.readInt32(exception)

def m_TLRPC__TL_channel_layer92__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_channel_layer92'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.creator)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.left)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.broadcast)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.verified)
    self.flags = tl.TLObject.setFlag(self.flags, 256, self.megagroup)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.restricted)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.signatures)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.min)
    stream.writeInt32(self.flags)
    stream.writeInt32(tl.int32(self.id))
    if ((self.flags & 8192) != 0):
        stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    if ((self.flags & 64) != 0):
        stream.writeString(self.username)
    self.photo.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeInt32(self.version)
    if ((self.flags & 512) != 0):
        stream.writeString('')
    if ((self.flags & 16384) != 0):
        self.admin_rights_layer92.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        self.banned_rights_layer92.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        stream.writeInt32(self.participants_count)

def m_TLRPC__TL_stickerSet__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.archived = ((self.flags & 2) != 0)
    self.official = ((self.flags & 4) != 0)
    self.masks = ((self.flags & 8) != 0)
    self.emojis = ((self.flags & 128) != 0)
    self.text_color = ((self.flags & 512) != 0)
    self.channel_emoji_status = ((self.flags & 1024) != 0)
    self.creator = ((self.flags & 2048) != 0)
    if ((self.flags & 1) != 0):
        self.installed_date = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.short_name = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.PhotoSize'].TLdeserialize(0, 0, self.id, s, c, e)), exception)
    if ((self.flags & 16) != 0):
        self.thumb_dc_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.thumb_version = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.thumb_document_id = stream.readInt64(exception)
    self.count = stream.readInt32(exception)
    self.hash = stream.readInt32(exception)

def m_TLRPC__TL_stickerSet_layer143__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.archived = ((self.flags & 2) != 0)
    self.official = ((self.flags & 4) != 0)
    self.masks = ((self.flags & 8) != 0)
    self.emojis = ((self.flags & 128) != 0)
    if ((self.flags & 1) != 0):
        self.installed_date = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.short_name = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.thumbs = tl.Vector.deserialize(stream, (lambda s, c, e: C['TLRPC.PhotoSize'].TLdeserialize(0, 0, self.id, s, c, e)), exception)
    if ((self.flags & 16) != 0):
        self.thumb_dc_id = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.thumb_version = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.thumb_document_id = stream.readInt64(exception)
    self.count = stream.readInt32(exception)
    self.hash = stream.readInt32(exception)

def m_TLRPC__TL_stickerSet_layer143__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_stickerSet_layer143'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.archived)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.official)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.masks)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.emojis)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.installed_date)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    stream.writeString(self.short_name)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.thumbs)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.thumb_dc_id)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.thumb_version)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.thumb_document_id)
    stream.writeInt32(self.count)
    stream.writeInt32(self.hash)

def m_TLRPC__TL_stickerSet_layer97__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.archived = ((self.flags & 2) != 0)
    self.official = ((self.flags & 4) != 0)
    self.masks = ((self.flags & 8) != 0)
    if ((self.flags & 1) != 0):
        self.installed_date = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.short_name = stream.readString(exception)
    if ((self.flags & 16) != 0):
        thumb = C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (thumb is not None):
            self.thumbs.add(thumb)
    self.count = stream.readInt32(exception)
    self.hash = stream.readInt32(exception)

def m_TLRPC__TL_stickerSet_layer97__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_stickerSet_layer97'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.archived)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.official)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.masks)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.installed_date)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    stream.writeString(self.short_name)
    if ((self.flags & 16) != 0):
        self.thumbs.get(0).serializeToStream(stream)
    stream.writeInt32(self.count)
    stream.writeInt32(self.hash)

def m_TLRPC__TL_stickerSet_layer121__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.archived = ((self.flags & 2) != 0)
    self.official = ((self.flags & 4) != 0)
    self.masks = ((self.flags & 8) != 0)
    if ((self.flags & 1) != 0):
        self.installed_date = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.access_hash = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.short_name = stream.readString(exception)
    if ((self.flags & 16) != 0):
        thumb = C['TLRPC.PhotoSize'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (thumb is not None):
            self.thumbs.add(thumb)
    if ((self.flags & 16) != 0):
        self.thumb_dc_id = stream.readInt32(exception)
    self.count = stream.readInt32(exception)
    self.hash = stream.readInt32(exception)

def m_TLRPC__TL_stickerSet_layer121__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_stickerSet_layer121'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.archived)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.official)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.masks)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.installed_date)
    stream.writeInt64(self.id)
    stream.writeInt64(self.access_hash)
    stream.writeString(self.title)
    stream.writeString(self.short_name)
    if ((self.flags & 16) != 0):
        self.thumbs.get(0).serializeToStream(stream)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.thumb_dc_id)
    stream.writeInt32(self.count)
    stream.writeInt32(self.hash)

def m_TLRPC__MessagesFilter__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.MessagesFilter'], constructor)

def m_TLRPC__TL_messageFwdHeader_layer68__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.channel_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.channel_post = stream.readInt32(exception)

def m_TLRPC__TL_messageFwdHeader_layer68__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageFwdHeader_layer68'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.from_id.channel_id))
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.channel_post)

def m_TLRPC__TL_messageFwdHeader_layer118__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.from_name = stream.readString(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.channel_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.channel_post = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.saved_from_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16) != 0):
        self.saved_from_msg_id = stream.readInt32(exception)
    if ((self.flags & 64) != 0):
        self.psa_type = stream.readString(exception)

def m_TLRPC__TL_messageFwdHeader_layer118__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageFwdHeader_layer118'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    if ((self.flags & 32) != 0):
        stream.writeString(self.from_name)
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.from_id.channel_id))
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.channel_post)
    if ((self.flags & 8) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 16) != 0):
        self.saved_from_peer.serializeToStream(stream)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.saved_from_msg_id)
    if ((self.flags & 64) != 0):
        stream.writeString(self.psa_type)

def m_TLRPC__TL_messageFwdHeader_layer112__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    if ((self.flags & 32) != 0):
        self.from_name = stream.readString(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.channel_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.channel_post = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.saved_from_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16) != 0):
        self.saved_from_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_messageFwdHeader_layer112__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageFwdHeader_layer112'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    if ((self.flags & 32) != 0):
        stream.writeString(self.from_name)
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.from_id.channel_id))
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.channel_post)
    if ((self.flags & 8) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 16) != 0):
        self.saved_from_peer.serializeToStream(stream)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.saved_from_msg_id)

def m_TLRPC__TL_messageFwdHeader_layer72__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.channel_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.channel_post = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.post_author = stream.readString(exception)

def m_TLRPC__TL_messageFwdHeader_layer72__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageFwdHeader_layer72'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.from_id.channel_id))
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.channel_post)
    if ((self.flags & 8) != 0):
        stream.writeString(self.post_author)

def m_TLRPC__TL_messageFwdHeader_layer96__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.TL_peerChannel']()
        self.from_id.channel_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.channel_post = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.saved_from_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16) != 0):
        self.saved_from_msg_id = stream.readInt32(exception)

def m_TLRPC__TL_messageFwdHeader_layer96__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageFwdHeader_layer96'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        stream.writeInt32(tl.int32(self.from_id.channel_id))
    if ((self.flags & 4) != 0):
        stream.writeInt32(self.channel_post)
    if ((self.flags & 8) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 16) != 0):
        self.saved_from_peer.serializeToStream(stream)
    if ((self.flags & 16) != 0):
        stream.writeInt32(self.saved_from_msg_id)

def m_TLRPC__PhotoSize__TLdeserialize_0(stream, constructor, exception):
    return C['TLRPC.PhotoSize'].TLdeserialize(0, 0, 0, stream, constructor, exception)

def m_TLRPC__PhotoSize__TLdeserialize_1(photo_id, document_id, sticker_set_id, stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.PhotoSize'], constructor)
    result = tl.TLObject.TLdeserialize(C['TLRPC.PhotoSize'].__javaclass__, result, stream, constructor, exception)
    if ((result is not None) and (result.location is None)):
        if ((not tl.text_is_empty(result.type)) and ((((photo_id != 0) or (document_id != 0)) or (sticker_set_id != 0)))):
            result.location = C['TLRPC.TL_fileLocationToBeDeprecated']()
            if (photo_id != 0):
                result.location.volume_id = tl.int64(-photo_id)
                result.location.local_id = ord(String.charAt(result.type, 0))
            elif (document_id != 0):
                result.location.volume_id = tl.int64(-document_id)
                result.location.local_id = tl.int32(1000 + ord(String.charAt(result.type, 0)))
            elif (sticker_set_id != 0):
                result.location.volume_id = tl.int64(-sticker_set_id)
                result.location.local_id = tl.int32(2000 + ord(String.charAt(result.type, 0)))
        else:
            result.location = C['TLRPC.TL_fileLocationUnavailable']()
    return result

def m_TLRPC__TL_photoStrippedSize__readParams_0(self, stream, exception):
    self.type = stream.readString(exception)
    self.bytes = stream.readByteArray(exception)
    self.h = 50
    self.w = self.h

def m_TLRPC__TL_photoSizeProgressive_layer127__readParams_0(self, stream, exception):
    self.type = stream.readString(exception)
    self.location = C['TLRPC.FileLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.w = stream.readInt32(exception)
    self.h = stream.readInt32(exception)
    self.sizes = tl.Vector.deserializeInt(stream, exception)
    if (not self.sizes.isEmpty()):
        self.size = self.sizes.get(tl.int32(self.sizes.size() - 1))

def m_TLRPC__TL_photoSizeProgressive_layer127__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_photoSizeProgressive_layer127'].constructor)
    stream.writeString(self.type)
    self.location.serializeToStream(stream)
    stream.writeInt32(self.w)
    stream.writeInt32(self.h)
    tl.Vector.serializeInt(stream, self.sizes)

def m_TLRPC__TL_photoSizeProgressive__readParams_0(self, stream, exception):
    self.type = stream.readString(exception)
    self.w = stream.readInt32(exception)
    self.h = stream.readInt32(exception)
    self.sizes = tl.Vector.deserializeInt(stream, exception)
    if (not self.sizes.isEmpty()):
        self.size = self.sizes.get(tl.int32(self.sizes.size() - 1))

def m_TLRPC__ExportedChatInvite__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.ExportedChatInvite'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_chatInviteExported'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__TL_groupCallMessage__TLJsonDeserialize_0(parser):
    constructor = parser.readString('_')
    if J('android.text.TextUtils').equals(constructor, 'groupCallMessage'):
        try:
            result = C['TLRPC.TL_groupCallMessage']()
            result.deserializeFromJson(parser)
            return result
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)
    return None

def m_TLRPC__TL_groupCallMessage__serializeToJson_0(self, builder):
    builder.writeString('_', 'groupCallMessage')
    builder.writeInt64('random_id', self.random_id)
    builder.writeObject('message', self.message)

def m_TLRPC__TL_groupCallMessage__deserializeFromJson_0(self, parser):
    self.random_id = parser.readInt64('random_id', 0)
    self.message = parser.readObject('message', C['TLRPC.TL_textWithEntities'].TLJsonDeserialize)
    J('java.util.Objects').requireNonNull(self.message)

def m_TLRPC__TL_textWithEntities__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.text)

def m_TLRPC__TL_textWithEntities__TLJsonDeserialize_0(parser):
    constructor = parser.readString('_')
    if J('android.text.TextUtils').equals(constructor, 'textWithEntities'):
        try:
            result = C['TLRPC.TL_textWithEntities']()
            result.deserializeFromJson(parser)
            return result
        except Exception as e:
            J('org.telegram.messenger.FileLog').e(e)
    return None

def m_TLRPC__TL_textWithEntities__serializeToJson_0(self, builder):
    builder.writeString('_', 'textWithEntities')
    builder.writeString('text', self.text)
    builder.writeVector('entities', self.entities)

def m_TLRPC__TL_textWithEntities__deserializeFromJson_0(self, parser):
    self.text = parser.readString('text')
    self.entities = parser.readVector('entities', C['TLRPC.MessageEntity'].TLJsonDeserialize)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.text)

def m_TLRPC__TL_textWithEntities__equals_0(self, obj):
    if (self is obj):
        return True
    if isinstance(obj, C['TLRPC.TL_textWithEntities']):
        t = tl.checked_cast(C['TLRPC.TL_textWithEntities'], obj)
        return (J('android.text.TextUtils').equals(self.text, t.text) and J('org.telegram.messenger.MediaDataController').entitiesEqual(self.entities, t.entities))
    if tl.instance_of(obj, 'java.lang.String'):
        return (self.entities.isEmpty() and J('android.text.TextUtils').equals(self.text, tl.reference_cast('java.lang.String', obj)))
    return False

def m_TLRPC__TL_reactionCount__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.chosen = ((self.flags & 1) != 0)
    if self.chosen:
        self.chosen_order = stream.readInt32(exception)
    self.reaction = C['TLRPC.Reaction'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.count = stream.readInt32(exception)

def m_TLRPC__UserFull__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.UserFull'], constructor)
    return None

def m_TLRPC__UserFull__getTheme_emoticon_0(self):
    if isinstance(self.theme, C['TLRPC.TL_chatTheme']):
        return (tl.checked_cast(C['TLRPC.TL_chatTheme'], self.theme)).emoticon
    return None

def m_TLRPC__TL_userFull_layer213__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.display_gifts_button = ((self.flags2 & 65536) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts = C['TLRPC.DisallowedGiftsSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating = C['TL_stars.Tl_starsRating'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 262144) != 0):
        self.stars_my_pending_rating = C['TL_stars.Tl_starsRating'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.stars_my_pending_rating_date = stream.readInt32(exception)
    if ((self.flags2 & 1048576) != 0):
        self.main_tab = C['TLRPC.ProfileTab'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2097152) != 0):
        self.saved_music = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer213__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer213'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.display_gifts_button)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 131072, (self.stars_rating is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 262144, (self.stars_my_pending_rating is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1048576, (self.main_tab is not None))
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts.serializeToStream(stream)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating.serializeToStream(stream)
    if ((self.flags2 & 262144) != 0):
        self.stars_my_pending_rating.serializeToStream(stream)
        stream.writeInt32(self.stars_my_pending_rating_date)
    if ((self.flags2 & 1048576) != 0):
        self.main_tab.serializeToStream(stream)
    if ((self.flags2 & 2097152) != 0):
        self.saved_music.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer212__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.display_gifts_button = ((self.flags2 & 65536) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts = C['TLRPC.DisallowedGiftsSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating = C['TL_stars.Tl_starsRating'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 262144) != 0):
        self.stars_my_pending_rating = C['TL_stars.Tl_starsRating'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.stars_my_pending_rating_date = stream.readInt32(exception)

def m_TLRPC__TL_userFull_layer212__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer212'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.display_gifts_button)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 131072, (self.stars_rating is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 262144, (self.stars_my_pending_rating is not None))
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts.serializeToStream(stream)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating.serializeToStream(stream)
    if ((self.flags2 & 262144) != 0):
        self.stars_my_pending_rating.serializeToStream(stream)
        stream.writeInt32(self.stars_my_pending_rating_date)

def m_TLRPC__TL_userFull_layer210__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.display_gifts_button = ((self.flags2 & 65536) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts = C['TLRPC.DisallowedGiftsSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating = C['TL_stars.Tl_starsRating'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer210__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer210'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.display_gifts_button)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 131072, (self.stars_rating is not None))
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts.serializeToStream(stream)
    if ((self.flags2 & 131072) != 0):
        self.stars_rating.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer209__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.display_gifts_button = ((self.flags2 & 65536) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts = C['TLRPC.DisallowedGiftsSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer209__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer209'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 65536, self.display_gifts_button)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)
    if ((self.flags2 & 32768) != 0):
        self.disallowed_stargifts.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer200__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16384) != 0):
        self.send_paid_messages_stars = stream.readInt64(exception)

def m_TLRPC__TL_userFull_layer200__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer200'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)
    if ((self.flags2 & 16384) != 0):
        stream.writeInt64(self.send_paid_messages_stars)

def m_TLRPC__TL_userFull_layer199__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification = C['TL_bots.BotVerification'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer199__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer199'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)
    if ((self.flags2 & 4096) != 0):
        self.bot_verification.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.starref_program = C['TL_payments.starRefProgram'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)
    if ((self.flags2 & 2048) != 0):
        self.starref_program.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer194__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.can_view_revenue = ((self.flags2 & 512) != 0)
    self.bot_can_manage_emoji_status = ((self.flags2 & 1024) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)
    if ((self.flags2 & 256) != 0):
        self.stargifts_count = stream.readInt32(exception)

def m_TLRPC__TL_userFull_layer194__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer194'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.can_view_revenue)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 1024, self.bot_can_manage_emoji_status)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)
    if ((self.flags2 & 256) != 0):
        stream.writeInt32(self.stargifts_count)

def m_TLRPC__TL_userFull_layer188__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.sponsored_enabled = ((self.flags2 & 128) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 16) != 0):
        self.business_intro = C['TL_account.TL_businessIntro'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.birthday = C['TL_account.TL_birthday'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 64) != 0):
        self.personal_channel_id = stream.readInt64(exception)
        self.personal_channel_message = stream.readInt32(exception)

def m_TLRPC__TL_userFull_layer188__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer188'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, self.sponsored_enabled)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)
    if ((self.flags2 & 16) != 0):
        self.business_intro.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        self.birthday.serializeToStream(stream)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.personal_channel_id)
        stream.writeInt32(self.personal_channel_message)

def m_TLRPC__TL_userFull_layer176__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.flags2 = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours = C['TL_account.TL_businessWorkHours'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 2) != 0):
        self.business_location = C['TLRPC.TL_businessLocation'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message = C['TL_account.TL_businessGreetingMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 8) != 0):
        self.business_away_message = C['TL_account.TL_businessAwayMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer176__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer176'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.flags2)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)
    if ((self.flags2 & 1) != 0):
        self.business_work_hours.serializeToStream(stream)
    if ((self.flags2 & 2) != 0):
        self.business_location.serializeToStream(stream)
    if ((self.flags2 & 4) != 0):
        self.business_greeting_message.serializeToStream(stream)
    if ((self.flags2 & 8) != 0):
        self.business_away_message.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer175__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.wallpaper_overridden = ((self.flags & 268435456) != 0)
    self.contact_require_premium = ((self.flags & 536870912) != 0)
    self.read_dates_private = ((self.flags & 1073741824) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer175__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer175'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    self.flags = tl.TLObject.setFlag(self.flags, 268435456, self.wallpaper_overridden)
    self.flags = tl.TLObject.setFlag(self.flags, 536870912, self.contact_require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.read_dates_private)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer162__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.stories_pinned_available = ((self.flags & 67108864) != 0)
    self.blocked_my_stories_from = ((self.flags & 134217728) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 33554432) != 0):
        self.stories = C['TL_stories.PeerStories'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer162__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer162'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.stories_pinned_available)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.blocked_my_stories_from)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)
    if ((self.flags & 33554432) != 0):
        self.stories.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer159__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)
    if ((self.flags & 16777216) != 0):
        self.wallpaper = C['TLRPC.WallPaper'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer159__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer159'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)
    if ((self.flags & 16777216) != 0):
        self.wallpaper.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer156__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.translations_disabled = ((self.flags & 8388608) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2097152) != 0):
        self.personal_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)

def m_TLRPC__TL_userFull_layer156__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer156'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    self.flags = tl.TLObject.setFlag(self.flags, 8388608, self.translations_disabled)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 2097152) != 0):
        self.personal_photo.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        self.fallback_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)

def m_TLRPC__TL_userFull_layer150__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.voice_messages_forbidden = ((self.flags & 1048576) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 524288) != 0):
        self.premium_gifts = tl.Vector.deserialize(stream, C['TLRPC.TL_premiumGiftOption'].TLdeserialize, exception)

def m_TLRPC__TL_userFull_layer150__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer150'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1048576, self.voice_messages_forbidden)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)
    if ((self.flags & 524288) != 0):
        tl.Vector.serialize(stream, self.premium_gifts)

def m_TLRPC__TL_userFull_layer143__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_userFull_layer143__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer143'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)
    if ((self.flags & 131072) != 0):
        self.bot_group_admin_rights.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        self.bot_broadcast_admin_rights.serializeToStream(stream)

def m_TLRPC__TL_userFull_layer139__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))
    if ((self.flags & 65536) != 0):
        self.private_forward_name = stream.readString(exception)

def m_TLRPC__TL_userFull_layer139__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer139'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.private_forward_name)

def m_TLRPC__TL_userFull_layer134__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.blocked = ((self.flags & 1) != 0)
    self.phone_calls_available = ((self.flags & 16) != 0)
    self.phone_calls_private = ((self.flags & 32) != 0)
    self.can_pin_message = ((self.flags & 128) != 0)
    self.has_scheduled = ((self.flags & 4096) != 0)
    self.video_calls_available = ((self.flags & 8192) != 0)
    self.user = C['TLRPC.User'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.about = stream.readString(exception)
    self.settings = C['TLRPC.PeerSettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.profile_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.bot_info = C['TL_bots.BotInfo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 64) != 0):
        self.pinned_msg_id = stream.readInt32(exception)
    self.common_chats_count = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.folder_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.theme = C['TLRPC.ChatTheme'].ofEmoticon(stream.readString(exception))

def m_TLRPC__TL_userFull_layer134__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_userFull_layer134'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.blocked)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.phone_calls_available)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.phone_calls_private)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.can_pin_message)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.has_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.video_calls_available)
    emoticon = self.getTheme_emoticon()
    self.flags = tl.TLObject.setFlag(self.flags, 32768, (emoticon is not None))
    stream.writeInt32(self.flags)
    self.user.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.about)
    self.settings.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.profile_photo.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.bot_info.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        stream.writeInt32(self.pinned_msg_id)
    stream.writeInt32(self.common_chats_count)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(self.folder_id)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 32768) != 0):
        stream.writeString(emoticon)

def m_TLRPC__Updates__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.Updates'], constructor)

def m_TLRPC__EmojiStatus__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.EmojiStatus'], constructor)
    result = tl.TLObject.TLdeserialize(C['TLRPC.EmojiStatus'].__javaclass__, result, stream, constructor, exception)
    if isinstance(result, C['TLRPC.TL_emojiStatusUntil_layer197']):
        oldUntil = tl.checked_cast(C['TLRPC.TL_emojiStatusUntil_layer197'], result)
        newUntil = C['TLRPC.TL_emojiStatus']()
        newUntil.document_id = oldUntil.document_id
        newUntil.flags = (newUntil.flags | 1)
        newUntil.until = oldUntil.until
        result = newUntil
    return result

def m_TLRPC__Reaction__equals_0(self, other):
    if (other is None):
        return False
    if (isinstance(self, C['TLRPC.TL_reactionEmpty']) and isinstance(other, C['TLRPC.TL_reactionEmpty'])):
        return True
    if (isinstance(self, C['TLRPC.TL_reactionEmoji']) and isinstance(other, C['TLRPC.TL_reactionEmoji'])):
        return J('android.text.TextUtils').equals((tl.checked_cast(C['TLRPC.TL_reactionEmoji'], self)).emoticon, (tl.checked_cast(C['TLRPC.TL_reactionEmoji'], other)).emoticon)
    if (isinstance(self, C['TLRPC.TL_reactionCustomEmoji']) and isinstance(other, C['TLRPC.TL_reactionCustomEmoji'])):
        return ((tl.checked_cast(C['TLRPC.TL_reactionCustomEmoji'], self)).document_id == (tl.checked_cast(C['TLRPC.TL_reactionCustomEmoji'], other)).document_id)
    return False

def m_TLRPC__TL_messages_sendMedia__serializeToStream_0(self, stream):
    if (self.ephemeralReceiverBotId != 0):
        self.peer = C['TLRPC.TL_inputPeerEmpty']()
        if J('org.telegram.messenger.BuildConfig').DEBUG_PRIVATE_VERSION:
            raise J('java.lang.IllegalStateException')('ephemeral unsupported')
    stream.writeInt32(C['TLRPC.TL_messages_sendMedia'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.background)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.clear_draft)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.update_stickersets_order)
    self.flags = tl.TLObject.setFlag(self.flags, 65536, self.invert_media)
    self.flags = tl.TLObject.setFlag(self.flags, 4194304, (self.suggested_post is not None))
    stream.writeInt32(self.flags)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        self.reply_to.serializeToStream(stream)
    self.media.serializeToStream(stream)
    stream.writeString(self.message)
    stream.writeInt64(self.random_id)
    if ((self.flags & 4) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.schedule_date)
    if ((self.flags & 16777216) != 0):
        stream.writeInt32(self.schedule_repeat_period)
    if ((self.flags & 8192) != 0):
        self.send_as.serializeToStream(stream)
    if ((self.flags & 131072) != 0):
        self.quick_reply_shortcut.serializeToStream(stream)
    if ((self.flags & 262144) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags & 2097152) != 0):
        stream.writeInt64(self.allow_paid_stars)
    if ((self.flags & 4194304) != 0):
        self.suggested_post.serializeToStream(stream)

def m_TLRPC__TL_messages_dialogFilters__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.tags_enabled = ((self.flags & 1) != 0)
    self.filters = tl.Vector.deserialize(stream, C['TLRPC.DialogFilter'].TLdeserialize, exception)

def m_TLRPC__TL_photoPathSize__readParams_0(self, stream, exception):
    self.type = stream.readString(exception)
    self.bytes = stream.readByteArray(exception)
    self.h = 512
    self.w = self.h
    self.svgPath = J('org.telegram.messenger.SvgHelper').doPath(J('org.telegram.messenger.SvgHelper').decompress(self.bytes))

def m_TLRPC__MessageMedia__TLdeserialize_0(stream, exception):
    return C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__MessageMedia__TLdeserialize_1(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.MessageMedia'], constructor)
    result = tl.TLObject.TLdeserialize(C['TLRPC.MessageMedia'].__javaclass__, result, stream, constructor, exception)
    if ((result is not None) and (result.video_unused is not None)):
        mediaDocument = C['TLRPC.TL_messageMediaDocument']()
        if isinstance(result.video_unused, C['TLRPC.TL_videoEncrypted']):
            mediaDocument.document = C['TLRPC.TL_documentEncrypted']()
            mediaDocument.document.key = result.video_unused.key
            mediaDocument.document.iv = result.video_unused.iv
        else:
            mediaDocument.document = C['TLRPC.TL_document']()
        mediaDocument.flags = 3
        mediaDocument.document.file_reference = tl.new_array('byte', 0)
        mediaDocument.document.id = result.video_unused.id
        mediaDocument.document.access_hash = result.video_unused.access_hash
        mediaDocument.document.date = result.video_unused.date
        if (result.video_unused.mime_type is not None):
            mediaDocument.document.mime_type = result.video_unused.mime_type
        else:
            mediaDocument.document.mime_type = 'video/mp4'
        mediaDocument.document.size = result.video_unused.size
        mediaDocument.document.thumbs.add(result.video_unused.thumb)
        mediaDocument.document.dc_id = result.video_unused.dc_id
        mediaDocument.captionLegacy = result.captionLegacy
        attributeVideo = C['TLRPC.TL_documentAttributeVideo']()
        attributeVideo.w = result.video_unused.w
        attributeVideo.h = result.video_unused.h
        attributeVideo.duration = float(result.video_unused.duration)
        mediaDocument.document.attributes.add(attributeVideo)
        result = mediaDocument
        if (mediaDocument.captionLegacy is None):
            mediaDocument.captionLegacy = ''
    elif ((result is not None) and (result.audio_unused is not None)):
        mediaDocument = C['TLRPC.TL_messageMediaDocument']()
        if isinstance(result.audio_unused, C['TLRPC.TL_audioEncrypted']):
            mediaDocument.document = C['TLRPC.TL_documentEncrypted']()
            mediaDocument.document.key = result.audio_unused.key
            mediaDocument.document.iv = result.audio_unused.iv
        else:
            mediaDocument.document = C['TLRPC.TL_document']()
        mediaDocument.flags = 3
        mediaDocument.document.file_reference = tl.new_array('byte', 0)
        mediaDocument.document.id = result.audio_unused.id
        mediaDocument.document.access_hash = result.audio_unused.access_hash
        mediaDocument.document.date = result.audio_unused.date
        if (result.audio_unused.mime_type is not None):
            mediaDocument.document.mime_type = result.audio_unused.mime_type
        else:
            mediaDocument.document.mime_type = 'audio/ogg'
        mediaDocument.document.size = result.audio_unused.size
        thumb = C['TLRPC.TL_photoSizeEmpty']()
        thumb.type = 's'
        mediaDocument.document.thumbs.add(thumb)
        mediaDocument.document.dc_id = result.audio_unused.dc_id
        mediaDocument.captionLegacy = result.captionLegacy
        attributeAudio = C['TLRPC.TL_documentAttributeAudio']()
        attributeAudio.duration = float(result.audio_unused.duration)
        attributeAudio.voice = True
        mediaDocument.document.attributes.add(attributeAudio)
        result = mediaDocument
        if (mediaDocument.captionLegacy is None):
            mediaDocument.captionLegacy = ''
    return result

def m_TLRPC__MessageMedia__getDocument_0(self):
    if ((not self.alt_documents.isEmpty()) and (not J('org.telegram.messenger.MessagesController').isStoryQualityFull())):
        return self.alt_documents.get(0)
    return self.document

def m_TLRPC__Message__TLdeserialize_0(stream, constructor, exception):
    result = tl.TLObject.TLdeserialize(C['TLRPC.Message'].__javaclass__, C['TLRPC.Message'].fromConstructor(constructor), stream, constructor, exception)
    if ((result is not None) and (result.from_id is None)):
        if ((result.id < 0) and (result.random_id == 0)):
            result.from_id = C['TLRPC.TL_peerUser']()
        else:
            result.from_id = result.peer_id
    return result

def m_TLRPC__Message__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.Message'], constructor)

def m_TLRPC__Message__readAttachPath_0(self, stream, currentUserId):
    hasMedia = (((self.media is not None) and (not (isinstance(self.media, C['TLRPC.TL_messageMediaEmpty'])))) and (not (isinstance(self.media, C['TLRPC.TL_messageMediaWebPage']))))
    fixCaption = (((not tl.text_is_empty(self.message)) and ((((((isinstance(self.media, C['TLRPC.TL_messageMediaPhoto_old']) or isinstance(self.media, C['TLRPC.TL_messageMediaPhoto_layer68'])) or isinstance(self.media, C['TLRPC.TL_messageMediaPhoto_layer74'])) or isinstance(self.media, C['TLRPC.TL_messageMediaDocument_old'])) or isinstance(self.media, C['TLRPC.TL_messageMediaDocument_layer68'])) or isinstance(self.media, C['TLRPC.TL_messageMediaDocument_layer74'])))) and String.startsWith(self.message, '-1'))
    if ((((self.out or (((((self.peer_id is not None) and (self.from_id is not None)) and (self.peer_id.user_id != 0)) and (self.peer_id.user_id == self.from_id.user_id)) and (self.from_id.user_id == currentUserId)))) and ((((self.id < 0) or hasMedia) or (self.send_state == 3)))) or self.legacy):
        if (hasMedia and fixCaption):
            if ((String.length(self.message) > 6) and (String.charAt(self.message, 2) == '_')):
                self.params = HashMap()
                self.params.put('ve', self.message)
            if ((self.params is not None) or (String.length(self.message) == 2)):
                self.message = ''
        if (stream.remaining() > 0):
            self.attachPath = stream.readString(False)
            if (self.attachPath is not None):
                isPollWithAttachedMedia = False
                if String.startsWith(self.attachPath, 'poll_with_media='):
                    self.attachPath = String.substring(self.attachPath, 16)
                    isPollWithAttachedMedia = True
                if ((((((self.id < 0) or (self.send_state == 3)) or self.legacy) or isPollWithAttachedMedia)) and String.startsWith(self.attachPath, '||')):
                    args = String.split(self.attachPath, '\\|\\|')
                    if (len(args) > 0):
                        if (self.params is None):
                            self.params = HashMap()
                        a = 1
                        while (a < tl.int32(len(args) - 1)):
                            args2 = String.split(args[a], '\\|=\\|')
                            if (len(args2) == 2):
                                paramsKey = args2[0]
                                paramsValue = args2[1]
                                if (isPollWithAttachedMedia and String.startsWith(paramsKey, 'poll_attach_path_at_')):
                                    try:
                                        pollIndex = J('java.lang.Integer').parseInt(String.substring(paramsKey, String.length('poll_attach_path_at_')))
                                        J('org.telegram.ui.Components.poll.PollAttachedMediaPack').setAttachPath(self, paramsValue, pollIndex)
                                    except Exception:
                                        pass
                                else:
                                    self.params.put(paramsKey, paramsValue)
                            a = tl.int32(a + 1)
                        self.attachPath = String.trim(args[tl.int32(len(args) - 1)])
                        if self.legacy:
                            self.layer = J('org.telegram.messenger.Utilities').parseInt(self.params.get('legacy_layer'))
                else:
                    self.attachPath = String.trim(self.attachPath)
    if ((((self.flags & CONTAINERS['TLRPC'].MESSAGE_FLAG_FWD)) != 0) and (self.id < 0)):
        self.fwd_msg_id = stream.readInt32(False)

def m_TLRPC__Message__writeAttachPath_0(self, stream):
    if J('org.telegram.messenger.ApplicationLoader').isAndroidTestEnvironment():
        return
    if (isinstance(self, C['TLRPC.TL_message_secret']) or isinstance(self, C['TLRPC.TL_message_secret_layer72'])):
        path = (self.attachPath if (self.attachPath is not None) else '')
        if (((self.send_state == 1) and (self.params is not None)) and (self.params.size() > 0)):
            for entry in self.params.entrySet():
                path = jstr(jstr(jstr(jstr(entry.getKey()) + jstr('|=|')) + jstr(entry.getValue())) + jstr('||')) + jstr(path)
            path = jstr('||') + jstr(path)
        stream.writeString(path)
    else:
        path = (self.attachPath if (not tl.text_is_empty(self.attachPath)) else ' ')
        if self.legacy:
            if (self.params is None):
                self.params = HashMap()
            self.layer = tl.LAYER
            self.params.put('legacy_layer', jstr('') + jstr(tl.LAYER))
        isPollWithAttachedMedia = False
        if (((self.pollMediaAttachPaths is not None) and (self.pollMediaAttachPaths.size() > 0)) and isinstance(self.media, C['TLRPC.TL_messageMediaPoll'])):
            if (self.params is None):
                self.params = HashMap()
            a = 0
            N = self.pollMediaAttachPaths.size()
            while (a < N):
                pollIndex = self.pollMediaAttachPaths.keyAt(a)
                pollAttachPath = self.pollMediaAttachPaths.valueAt(a)
                self.params.put(jstr('poll_attach_path_at_') + jstr(pollIndex), pollAttachPath)
                a = tl.int32(a + 1)
            isPollWithAttachedMedia = True
        if (((((((self.id < 0) or (self.send_state == 3)) or self.legacy) or isPollWithAttachedMedia)) and (self.params is not None)) and (self.params.size() > 0)):
            for entry in self.params.entrySet():
                path = jstr(jstr(jstr(jstr(entry.getKey()) + jstr('|=|')) + jstr(entry.getValue())) + jstr('||')) + jstr(path)
            path = jstr('||') + jstr(path)
        if isPollWithAttachedMedia:
            path = jstr('poll_with_media=') + jstr(path)
        stream.writeString(path)
        if ((((self.flags & CONTAINERS['TLRPC'].MESSAGE_FLAG_FWD)) != 0) and (self.id < 0)):
            stream.writeInt32(self.fwd_msg_id)

def m_TLRPC__TL_messageEmpty_layer122__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.TL_peerUser']()

def m_TLRPC__TL_messageEmpty_layer122__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageEmpty_layer122'].constructor)
    stream.writeInt32(self.id)

def m_TLRPC__TL_messageEmpty__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    else:
        self.peer_id = C['TLRPC.TL_peerUser']()

def m_TLRPC__TL_messageService_old2__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.action = C['TLRPC.MessageAction'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.flags = (self.flags | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID)

def m_TLRPC__TL_messageService_old2__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageService_old2'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID)
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    self.action.serializeToStream(stream)

def m_TLRPC__TL_message_layer72__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)

def m_TLRPC__TL_message_layer72__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_layer72'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_layer68__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.with_my_score = ((self.flags & 1073741824) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.from_id is None):
        self.from_id = self.peer_id
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    else:
        self.media = C['TLRPC.TL_messageMediaEmpty']()
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)

def m_TLRPC__TL_message_layer68__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_layer68'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 1073741824, self.with_my_score)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_layer47__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.from_id is None):
        self.from_id = self.peer_id
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (peer is not None):
            self.fwd_from.from_id = peer
            self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    else:
        self.media = C['TLRPC.TL_messageMediaEmpty']()
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)

def m_TLRPC__TL_message_layer47__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_layer47'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        if (self.fwd_from.from_id is not None):
            self.fwd_from.from_id.serializeToStream(stream)
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old7__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.from_id is None):
        self.from_id = self.peer_id
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (peer is not None):
            self.fwd_from.from_id = peer
            self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    else:
        self.media = C['TLRPC.TL_messageMediaEmpty']()
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)

def m_TLRPC__TL_message_old7__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old7'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        if (self.fwd_from.from_id is not None):
            self.fwd_from.from_id.serializeToStream(stream)
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    self.writeAttachPath(stream)

def m_TLRPC__TL_messageForwarded_old2__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
    self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
    self.fwd_from.from_id.user_id = stream.readInt32(exception)
    self.fwd_from.flags = (self.fwd_from.flags | 1)
    self.fwd_from.date = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.flags = (self.flags | ((CONTAINERS['TLRPC'].MESSAGE_FLAG_FWD | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy

def m_TLRPC__TL_messageForwarded_old2__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageForwarded_old2'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_FWD | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
    stream.writeInt32(self.fwd_from.date)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)

def m_TLRPC__TL_message__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    if ((self.flags2 & 4096) != 0):
        self.from_rank = stream.readString(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 524288) != 0):
        self.guestchat_via_from = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.schedule_repeat_period = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.summary_from_language = stream.readString(exception)
    if ((self.flags2 & 8192) != 0):
        self.rich_message = C['TL_iv.RichMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_message_layer117__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)

def m_TLRPC__TL_message_layer117__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_layer117'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_layer104__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)

def m_TLRPC__TL_message_layer104__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_layer104'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old6__readParams_0(self, stream, exception):
    self.flags = (stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
        self.fwd_from.from_id.user_id = stream.readInt32(exception)
        self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    else:
        self.media = C['TLRPC.TL_messageMediaEmpty']()
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)

def m_TLRPC__TL_message_old6__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old6'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID)
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old5__readParams_0(self, stream, exception):
    self.flags = ((stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
        self.fwd_from.from_id.user_id = stream.readInt32(exception)
        self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)

def m_TLRPC__TL_message_old5__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old5'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    self.writeAttachPath(stream)

def m_TLRPC__TL_messageService_layer48__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.from_id is None):
        self.from_id = self.peer_id
    self.date = stream.readInt32(exception)
    self.action = C['TLRPC.MessageAction'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageService_layer48__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageService_layer48'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    self.action.serializeToStream(stream)

def m_TLRPC__TL_message_old4__readParams_0(self, stream, exception):
    self.flags = ((stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
        self.fwd_from.from_id.user_id = stream.readInt32(exception)
        self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_message_old4__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old4'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old3__readParams_0(self, stream, exception):
    self.flags = ((stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
        self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
        self.fwd_from.from_id.user_id = stream.readInt32(exception)
        self.fwd_from.flags = (self.fwd_from.flags | 1)
        self.fwd_from.date = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy

def m_TLRPC__TL_message_old3__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old3'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
        stream.writeInt32(self.fwd_from.date)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old2__readParams_0(self, stream, exception):
    self.flags = ((stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy

def m_TLRPC__TL_message_old2__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old2'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_messageService_old__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.out = stream.readBool(exception)
    self.unread = stream.readBool(exception)
    self.flags = (self.flags | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID)
    self.date = stream.readInt32(exception)
    self.action = C['TLRPC.MessageAction'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageService_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageService_old'].constructor)
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeBool(self.out)
    stream.writeBool(self.unread)
    stream.writeInt32(self.date)
    self.action.serializeToStream(stream)

def m_TLRPC__TL_messageForwarded_old__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.fwd_from = C['TLRPC.TL_messageFwdHeader']()
    self.fwd_from.from_id = C['TLRPC.TL_peerUser']()
    self.fwd_from.from_id.user_id = stream.readInt32(exception)
    self.fwd_from.flags = (self.fwd_from.flags | 1)
    self.fwd_from.date = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.out = stream.readBool(exception)
    self.unread = stream.readBool(exception)
    self.flags = (self.flags | ((CONTAINERS['TLRPC'].MESSAGE_FLAG_FWD | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy

def m_TLRPC__TL_messageForwarded_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageForwarded_old'].constructor)
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.fwd_from.from_id.user_id))
    stream.writeInt32(self.fwd_from.date)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeBool(self.out)
    stream.writeBool(self.unread)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_old__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.out = stream.readBool(exception)
    self.unread = stream.readBool(exception)
    self.flags = (self.flags | (CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy

def m_TLRPC__TL_message_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_old'].constructor)
    stream.writeInt32(self.id)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeBool(self.out)
    stream.writeBool(self.unread)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_secret__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.ttl = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy
    self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.reply_to_random_id = stream.readInt64(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.message)

def m_TLRPC__TL_message_secret__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_secret'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeInt32(self.ttl)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 2048) != 0):
        stream.writeString(self.via_bot_name)
    if ((self.flags & 8) != 0):
        stream.writeInt64(self.reply_to.reply_to_random_id)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_secret_layer72__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.ttl = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy
    self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_name = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.reply_to_random_id = stream.readInt64(exception)
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.message)

def m_TLRPC__TL_message_secret_layer72__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_secret_layer72'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeInt32(self.ttl)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 2048) != 0):
        stream.writeString(self.via_bot_name)
    if ((self.flags & 8) != 0):
        stream.writeInt64(self.reply_to.reply_to_random_id)
    self.writeAttachPath(stream)

def m_TLRPC__TL_message_secret_old__readParams_0(self, stream, exception):
    self.flags = ((stream.readInt32(exception) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID) | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.id = stream.readInt32(exception)
    self.ttl = stream.readInt32(exception)
    self.from_id = C['TLRPC.TL_peerUser']()
    self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
        self.message = self.media.captionLegacy
    J('org.telegram.messenger.utils.tlutils.TlUtils').validateEntities(self.entities, self.message)

def m_TLRPC__TL_message_secret_old__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_message_secret_old'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    stream.writeInt32(self.flags & ~(CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_FROM_ID | CONTAINERS['TLRPC'].MESSAGE_FLAG_HAS_MEDIA))
    stream.writeInt32(self.id)
    stream.writeInt32(self.ttl)
    stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    self.media.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_messageService_layer123__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.action = C['TLRPC.MessageAction'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageService_layer123__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageService_layer123'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    self.action.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__TL_messageService_layer118__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.unread = ((self.flags & 1) != 0)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.action = C['TLRPC.MessageAction'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageService_layer118__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageService_layer118'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.unread)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    self.action.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TLRPC__Dialog__TLdeserialize_0(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.Dialog'].__javaclass__, C['TLRPC.Dialog'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__Dialog__fromConstructor_0(constructor):
    _s1 = constructor
    if _s1 == -58066957:
        return C['TLRPC.TL_dialog']()
    elif _s1 == -712374074:
        return C['TLRPC.TL_dialog_layer223']()
    elif _s1 == -1460809483:
        return C['TLRPC.TL_dialog_layer149']()
    elif _s1 == 1908216652:
        d = C['TLRPC.TL_dialogFolder']()
        d.isFolder = True
        return d
    elif _s1 == -141948557:
        return C['TLRPC.TL_dialogCommunity']()
    return None

def m_TLRPC__TL_chatEmpty__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.title = 'DELETED'

def m_TLRPC__TL_chatEmpty_layer131__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.title = 'DELETED'

def m_TLRPC__TL_chatEmpty_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_chatEmpty_layer131'].constructor)
    stream.writeInt32(tl.int32(self.id))

def m_TLRPC__TL_upload_saveFilePart__freeResources_0(self):
    if self.disableFree:
        return
    if (self.bytes is not None):
        self.bytes.reuse()
        self.bytes = None

def m_TLRPC__TL_upload_saveBigFilePart__freeResources_0(self):
    if self.disableFree:
        return
    if (self.bytes is not None):
        self.bytes.reuse()
        self.bytes = None

def m_TLRPC__TL_upload_webFile__freeResources_0(self):
    if self.disableFree:
        return
    if (self.bytes is not None):
        self.bytes.reuse()
        self.bytes = None

def m_TLRPC__TL_upload_cdnFile__freeResources_0(self):
    if self.disableFree:
        return
    if (self.bytes is not None):
        self.bytes.reuse()
        self.bytes = None

def m_TLRPC__TL_upload_file__freeResources_0(self):
    if self.disableFree:
        return
    if (self.bytes is not None):
        self.bytes.reuse()
        self.bytes = None

def m_TLRPC__TL_messages_sendEncryptedFile__freeResources_0(self):
    if (self.data is not None):
        self.data.reuse()
        self.data = None

def m_TLRPC__TL_messages_sendEncryptedMultiMedia__serializeToStream_0(self, stream):
    pass

def m_TLRPC__TL_messages_sendEncryptedMultiMedia__freeResources_0(self):
    pass

def m_TLRPC__TL_messages_sendEncrypted__freeResources_0(self):
    if (self.data is not None):
        self.data.reuse()
        self.data = None

def m_TLRPC__TL_messages_sendEncryptedService__freeResources_0(self):
    if (self.data is not None):
        self.data.reuse()
        self.data = None

def m_TLRPC__TL_attachMenuBot_layer140__TLdeserialize_0(stream, constructor, exception):
    result = (None if (C['TLRPC.TL_attachMenuBot'].constructor != constructor) else C['TLRPC.TL_attachMenuBot']())
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_attachMenuBot'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__AttachMenuBot__TLdeserialize_0(stream, constructor, exception):
    result = None
    result = tl.instantiate(C['TLRPC.AttachMenuBot'], constructor)
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_attachMenuBot'].__javaclass__, result, stream, constructor, exception)

def m_TLRPC__TL_requestPeerTypeUser__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.bot = stream.readBool(exception)
    if ((self.flags & 2) != 0):
        self.premium = stream.readBool(exception)

def m_TLRPC__TL_requestPeerTypeChat__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.bot_participant = ((self.flags & 32) != 0)
    self.creator = ((self.flags & 1) != 0)
    if ((self.flags & 8) != 0):
        self.has_username = stream.readBool(exception)
    if ((self.flags & 16) != 0):
        self.forum = stream.readBool(exception)
    if ((self.flags & 2) != 0):
        self.user_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.bot_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_requestPeerTypeBroadcast__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.creator = ((self.flags & 1) != 0)
    if ((self.flags & 8) != 0):
        self.has_username = stream.readBool(exception)
    if ((self.flags & 2) != 0):
        self.user_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.bot_admin_rights = C['TLRPC.TL_chatAdminRights'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__InputInvoice__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputInvoice'], constructor)
    return None

def m_TLRPC__TL_messageEntityCustomEmoji__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityCustomEmoji')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeInt64('document_id', self.document_id)

def m_TLRPC__TL_messageEntityCustomEmoji__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.document_id = parser.readInt64('document_id', 0)

def m_TLRPC__TL_messageEntityFormattedDate__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.offset = stream.readInt32(exception)
    self.length = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.applyFlags()

def m_TLRPC__TL_messageEntityFormattedDate__applyFlags_0(self):
    self.relative = ((self.flags & 1) != 0)
    self.short_time = ((self.flags & 2) != 0)
    self.long_time = ((self.flags & 4) != 0)
    self.short_date = ((self.flags & 8) != 0)
    self.long_date = ((self.flags & 16) != 0)
    self.day_of_week = ((self.flags & 32) != 0)

def m_TLRPC__TL_messageEntityFormattedDate__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityFormattedDate')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeBoolean('relative', self.relative)
    builder.writeBoolean('short_time', self.short_time)
    builder.writeBoolean('long_time', self.long_time)
    builder.writeBoolean('short_date', self.short_date)
    builder.writeBoolean('long_date', self.long_date)

def m_TLRPC__TL_messageEntityFormattedDate__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.relative = parser.readBoolean('relative', False)
    self.short_time = parser.readBoolean('short_time', False)
    self.long_time = parser.readBoolean('long_time', False)
    self.short_date = parser.readBoolean('short_date', False)
    self.long_date = parser.readBoolean('long_date', False)

def m_TLRPC__TL_messageEntityDiffInsert__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityDiffInsert')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityDiffInsert__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__TL_messageEntityDiffReplace__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityDiffReplace')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)
    builder.writeString('old_text', self.old_text)

def m_TLRPC__TL_messageEntityDiffReplace__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)
    self.old_text = parser.readString('old_text')

def m_TLRPC__TL_messageEntityDiffDelete__serializeToJson_0(self, builder):
    builder.writeString('_', 'messageEntityDiffDelete')
    builder.writeInt32('offset', self.offset)
    builder.writeInt32('length', self.length)

def m_TLRPC__TL_messageEntityDiffDelete__deserializeFromJson_0(self, parser):
    self.offset = parser.readInt32('offset', 0)
    self.length = parser.readInt32('length', 0)

def m_TLRPC__ForumTopic__TLdeserialize_0(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TLRPC.TL_forumTopic'].__javaclass__, C['TLRPC.ForumTopic'].fromConstructor(constructor), stream, constructor, exception)

def m_TLRPC__ForumTopic__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ForumTopic'], constructor)
    return None

def m_TLRPC__TL_forumTopic_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.my = ((self.flags & 2) != 0)
    self.closed = ((self.flags & 4) != 0)
    self.pinned = ((self.flags & 8) != 0)
    self.isShort = ((self.flags & 32) != 0)
    self.hidden = ((self.flags & 64) != 0)
    self.title_missing = ((self.flags & 128) != 0)
    self.id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.title = stream.readString(exception)
    self.icon_color = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.icon_emoji_id = stream.readInt64(exception)
    self.top_message = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.unread_mentions_count = stream.readInt32(exception)
    self.unread_reactions_count = stream.readInt32(exception)
    self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16) != 0):
        self.draft = C['TLRPC.DraftMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_forumTopic_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_forumTopic_layer223'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.my)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.closed)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.isShort)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.hidden)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.title_missing)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    stream.writeInt32(self.date)
    if (self.peer is None):
        self.from_id.serializeToStream(stream)
    else:
        self.peer.serializeToStream(stream)
    stream.writeString(self.title)
    stream.writeInt32(self.icon_color)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.icon_emoji_id)
    stream.writeInt32(self.top_message)
    stream.writeInt32(self.read_inbox_max_id)
    stream.writeInt32(self.read_outbox_max_id)
    stream.writeInt32(self.unread_count)
    stream.writeInt32(self.unread_mentions_count)
    stream.writeInt32(self.unread_reactions_count)
    self.from_id.serializeToStream(stream)
    self.notify_settings.serializeToStream(stream)
    if ((self.flags & 16) != 0):
        self.draft.serializeToStream(stream)

def m_TLRPC__TL_forumTopic__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.my = ((self.flags & 2) != 0)
    self.closed = ((self.flags & 4) != 0)
    self.pinned = ((self.flags & 8) != 0)
    self.isShort = ((self.flags & 32) != 0)
    self.hidden = ((self.flags & 64) != 0)
    self.title_missing = ((self.flags & 128) != 0)
    self.id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.title = stream.readString(exception)
    self.icon_color = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.icon_emoji_id = stream.readInt64(exception)
    self.top_message = stream.readInt32(exception)
    self.read_inbox_max_id = stream.readInt32(exception)
    self.read_outbox_max_id = stream.readInt32(exception)
    self.unread_count = stream.readInt32(exception)
    self.unread_mentions_count = stream.readInt32(exception)
    self.unread_reactions_count = stream.readInt32(exception)
    self.unread_poll_votes_count = stream.readInt32(exception)
    self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.notify_settings = C['TLRPC.PeerNotifySettings'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 16) != 0):
        self.draft = C['TLRPC.DraftMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messages_getSavedDialogsByID__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messages_getSavedDialogsByID'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 2, ((self.parent_peer is not None)))
    stream.writeInt32(flags)
    if ((flags & 2) != 0):
        self.parent_peer.serializeToStream(stream)
    tl.Vector.serialize(stream, self.ids)

def m_TLRPC__TL_messageActionRequestedPeer_layer168__readParams_0(self, stream, exception):
    self.button_id = stream.readInt32(exception)
    self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.peer is None):
        return
    self.peers.add(self.peer)

def m_TLRPC__TL_messageActionRequestedPeer_layer168__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionRequestedPeer_layer168'].constructor)
    stream.writeInt32(self.button_id)
    self.peer.serializeToStream(stream)

def m_TLRPC__TL_messageActionGramTransfer__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.comment_encrypted = ((flags & 2) != 0)
    self.amount = stream.readInt64(exception)
    self.peer_address = stream.readString(exception)
    self.transaction_id = stream.readString(exception)
    if ((flags & 1) != 0):
        self.comment = stream.readString(exception)

def m_TLRPC__TL_messageActionGramTransfer__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGramTransfer'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.comment is not None))
    flags = tl.TLObject.setFlag(flags, 2, self.comment_encrypted)
    stream.writeInt32(flags)
    stream.writeInt64(self.amount)
    stream.writeString(self.peer_address)
    stream.writeString(self.transaction_id)
    if ((flags & 1) != 0):
        stream.writeString(self.comment)

def m_TLRPC__InputReplyTo__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputReplyTo'], constructor)

def m_TLRPC__TL_inputReplyToStory_layer173__readParams_0(self, stream, exception):
    user_id = C['TLRPC.InputUser'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer = C['TLRPC.TL_inputPeerUser']()
    self.peer.user_id = user_id.user_id
    self.peer.access_hash = user_id.access_hash
    self.story_id = stream.readInt32(exception)

def m_TLRPC__TL_inputReplyToStory_layer173__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_inputReplyToStory_layer173'].constructor)
    user_id = C['TLRPC.TL_inputUser']()
    user_id.user_id = self.peer.user_id
    user_id.access_hash = self.peer.access_hash
    user_id.serializeToStream(stream)
    stream.writeInt32(self.story_id)

def m_TLRPC__TL_messageMediaStory_layer162__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_mention = ((self.flags & 2) != 0)
    self.user_id = stream.readInt64(exception)
    self.id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.storyItem = C['TL_stories.StoryItem'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = self.user_id

def m_TLRPC__TL_messageMediaStory_layer162__serializeToStream_0(self, stream):
    if (self.storyItem is not None):
        self.flags = (self.flags | 1)
    else:
        self.flags = (self.flags & (~1))
    stream.writeInt32(C['TLRPC.TL_messageMediaStory_layer162'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.via_mention)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.peer.user_id)
    stream.writeInt32(self.id)
    if ((self.flags & 1) != 0):
        self.storyItem.serializeToStream(stream)

def m_TLRPC__TL_messageActionGiftCode__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_giveaway = ((self.flags & 1) != 0)
    self.unclaimed = ((self.flags & 32) != 0)
    if ((self.flags & 2) != 0):
        self.boost_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.days = stream.readInt32(exception)
    self.months = tl.int32(J('java.lang.Math').round(tl.fdiv(self.days, tl.float32(30.0))))
    self.slug = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.currency = stream.readString(exception)
        self.amount = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.cryptoCurrency = stream.readString(exception)
        self.cryptoAmount = stream.readInt64(exception)
    if ((self.flags & 16) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageActionGiftCode_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_giveaway = ((self.flags & 1) != 0)
    self.unclaimed = ((self.flags & 32) != 0)
    if ((self.flags & 2) != 0):
        self.boost_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.months = stream.readInt32(exception)
    self.days = tl.int32(self.months * 30)
    self.slug = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.currency = stream.readString(exception)
        self.amount = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.cryptoCurrency = stream.readString(exception)
        self.cryptoAmount = stream.readInt64(exception)
    if ((self.flags & 16) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_messageActionGiftCode_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGiftCode_layer216'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.via_giveaway)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.unclaimed)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        self.boost_peer.serializeToStream(stream)
    stream.writeInt32(self.months)
    stream.writeString(self.slug)
    if ((self.flags & 4) != 0):
        stream.writeString(self.currency)
        stream.writeInt64(self.amount)
    if ((self.flags & 8) != 0):
        stream.writeString(self.cryptoCurrency)
        stream.writeInt64(self.cryptoAmount)
    if ((self.flags & 16) != 0):
        self.message.serializeToStream(stream)

def m_TLRPC__TL_messageActionGiftCode_layer189__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_giveaway = ((self.flags & 1) != 0)
    self.unclaimed = ((self.flags & 4) != 0)
    if ((self.flags & 2) != 0):
        self.boost_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.months = stream.readInt32(exception)
    self.days = tl.int32(self.months * 30)
    self.slug = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.currency = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.amount = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.cryptoCurrency = stream.readString(exception)
    if ((self.flags & 8) != 0):
        self.cryptoAmount = stream.readInt64(exception)

def m_TLRPC__TL_messageActionGiftCode_layer189__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGiftCode_layer189'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.via_giveaway)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.unclaimed)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        self.boost_peer.serializeToStream(stream)
    stream.writeInt32(self.months)
    stream.writeString(self.slug)
    if ((self.flags & 4) != 0):
        stream.writeString(self.currency)
    if ((self.flags & 4) != 0):
        stream.writeInt64(self.amount)
    if ((self.flags & 8) != 0):
        stream.writeString(self.cryptoCurrency)
    if ((self.flags & 8) != 0):
        stream.writeInt64(self.cryptoAmount)

def m_TLRPC__TL_messageActionGiftCode_layer167__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_giveaway = ((self.flags & 1) != 0)
    self.unclaimed = ((self.flags & 4) != 0)
    if ((self.flags & 2) != 0):
        self.boost_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.months = stream.readInt32(exception)
    self.days = tl.int32(self.months * 30)
    self.slug = stream.readString(exception)

def m_TLRPC__TL_messageActionGiftCode_layer167__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messageActionGiftCode_layer167'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.via_giveaway)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.unclaimed)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        self.boost_peer.serializeToStream(stream)
    stream.writeInt32(self.months)
    stream.writeString(self.slug)

def m_TLRPC__TL_inputStorePaymentStarsTopup__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.stars = stream.readInt64(exception)
    self.currency = stream.readString(exception)
    self.amount = stream.readInt64(exception)
    if ((flags & 1) != 0):
        self.spend_purpose_peer = C['TLRPC.InputPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_inputStorePaymentStarsTopup__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_inputStorePaymentStarsTopup'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.spend_purpose_peer is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.stars)
    stream.writeString(self.currency)
    stream.writeInt64(self.amount)
    if ((flags & 1) != 0):
        self.spend_purpose_peer.serializeToStream(stream)

def m_TLRPC__TL_payments_checkedGiftCode__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.via_giveaway = ((self.flags & 4) != 0)
    if ((self.flags & 16) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.giveaway_msg_id = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.to_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.days = stream.readInt32(exception)
    self.months = tl.int32(J('java.lang.Math').round(tl.fdiv(self.days, tl.float32(30.0))))
    if ((self.flags & 2) != 0):
        self.used_date = stream.readInt32(exception)
    self.chats = tl.Vector.deserialize(stream, C['TLRPC.Chat'].TLdeserialize, exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TLRPC__TL_messageActionStarGiftPurchaseOffer__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.accepted = ((flags & 1) != 0)
    self.declined = ((flags & 2) != 0)
    self.gift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.price = C['TL_stars.StarsAmount'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.expires_at = stream.readInt32(exception)

def m_TLRPC__TL_messageActionStarGiftPurchaseOfferDeclined__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.expired = ((flags & 1) != 0)
    self.gift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.price = C['TL_stars.StarsAmount'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TLRPC__TL_peerColor__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.color = (stream.readInt32(exception) if ((self.flags & 1) != 0) else -1)
    if ((self.flags & 2) != 0):
        self.background_emoji_id = stream.readInt64(exception)

def m_TLRPC__TL_peerColor__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_peerColor'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.color)
    if ((self.flags & 2) != 0):
        stream.writeInt64(self.background_emoji_id)

def m_TLRPC__TL_broadcastRevenueBalances_layer186__readParams_0(self, stream, exception):
    self.current_balance = stream.readInt64(exception)
    self.available_balance = stream.readInt64(exception)
    self.overall_revenue = stream.readInt64(exception)
    self.withdrawal_enabled = True

def m_TLRPC__TL_broadcastRevenueBalances_layer186__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_broadcastRevenueBalances_layer186'].constructor)
    stream.writeInt64(self.current_balance)
    stream.writeInt64(self.available_balance)
    stream.writeInt64(self.overall_revenue)

def m_TLRPC__messages_FoundStickers__TLdeserialize_0(stream, constructor, exception):
    _s1 = constructor
    if _s1 == -2100698480:
        return CONTAINERS['TLRPC'].deserialize(C['TLRPC.TL_messages_foundStickers'](), stream, exception)
    elif _s1 == 1611711796:
        return CONTAINERS['TLRPC'].deserialize(C['TLRPC.TL_messages_foundStickersNotModified'](), stream, exception)
    else:
        tl.TLParseException.doThrowOrLog(stream, 'messages_FoundStickers', constructor, exception)
        return None

def m_TLRPC__Users__TLdeserialize_0(stream, constructor, exception):
    _s1 = constructor
    if _s1 == 1658259128:
        return CONTAINERS['TLRPC'].deserialize(C['TLRPC.TL_users'](), stream, exception)
    elif _s1 == 828000628:
        return CONTAINERS['TLRPC'].deserialize(C['TLRPC.TL_usersSlice'](), stream, exception)
    else:
        tl.TLParseException.doThrowOrLog(stream, 'Users', constructor, exception)
        return None

def m_TLRPC__TL_todoCompletion_layer216__readParams_0(self, stream, exception):
    self.id = stream.readInt32(exception)
    self.completed_by = C['TLRPC.TL_peerUser']()
    self.completed_by.user_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)

def m_TLRPC__TL_todoCompletion_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_todoCompletion_layer216'].constructor)
    stream.writeInt32(self.id)
    stream.writeInt64(J('org.telegram.messenger.DialogObject').getPeerDialogId(self.completed_by))
    stream.writeInt32(self.date)

def m_TLRPC__ChatTheme__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ChatTheme'], constructor)
    return None

def m_TLRPC__ChatTheme__ofEmoticon_0(emoticon):
    theme = C['TLRPC.TL_chatTheme']()
    theme.emoticon = emoticon
    return theme

def m_TLRPC__InputChatTheme__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.InputChatTheme'], constructor)
    return None

def m_TLRPC__EmojiGameInfo__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.EmojiGameInfo'], constructor)
    return None

def m_TLRPC__TL_messages_composeMessageWithAI__serializeToStream_0(self, stream):
    stream.writeInt32(C['TLRPC.TL_messages_composeMessageWithAI'].constructor)
    flags = tl.TLObject.setFlag(0, 1, self.proofread)
    flags = tl.TLObject.setFlag(flags, 2, (self.translate_to_lang is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.tone is not None))
    flags = tl.TLObject.setFlag(flags, 8, self.emojify)
    stream.writeInt32(flags)
    self.text.serializeToStream(stream)
    if ((flags & 2) != 0):
        stream.writeString(self.translate_to_lang)
    if ((flags & 4) != 0):
        self.tone.serializeToStream(stream)

def m_TLRPC__JoinChatBotResult__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.JoinChatBotResult'], constructor)

def m_TLRPC__ChatInviteJoinResult__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ChatInviteJoinResult'], constructor)

def m_TLRPC__TL_exportedNoPaidMessagesToken__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.TL_exportedNoPaidMessagesToken'], constructor)

def m_TLRPC__ShareTheme__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ShareTheme'], constructor)

def m_TLRPC__ShareThemeBackdrops__fromConstructor_0(constructor):
    return tl.instantiate(C['TLRPC.ShareThemeBackdrops'], constructor)

def m_TL_account__TL_inputBusinessAwayMessage__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.offline_only = ((self.flags & 1) != 0)
    self.shortcut_id = stream.readInt32(exception)
    self.schedule = C['TL_account.BusinessAwayMessageSchedule'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.recipients = C['TL_account.TL_inputBusinessRecipients'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_account__TL_businessBotRights__all_0():
    rights = C['TL_account.TL_businessBotRights']()
    rights.reply = True
    rights.read_messages = True
    rights.delete_sent_messages = True
    rights.delete_received_messages = True
    rights.edit_name = True
    rights.edit_bio = True
    rights.edit_profile_photo = True
    rights.edit_username = True
    rights.view_gifts = True
    rights.sell_gifts = True
    rights.change_gift_settings = True
    rights.transfer_and_upgrade_gifts = True
    rights.transfer_stars = True
    rights.manage_stories = True
    return rights

def m_TL_account__TL_businessBotRights__makeDefault_0():
    rights = C['TL_account.TL_businessBotRights']()
    rights.reply = True
    rights.read_messages = True
    rights.delete_sent_messages = True
    rights.delete_received_messages = True
    rights.edit_name = False
    rights.edit_bio = False
    rights.edit_profile_photo = False
    rights.edit_username = False
    rights.view_gifts = False
    rights.sell_gifts = False
    rights.change_gift_settings = False
    rights.transfer_and_upgrade_gifts = False
    rights.transfer_stars = False
    rights.manage_stories = False
    return rights

def m_TL_account__TL_businessBotRights__clone_0(a):
    rights = C['TL_account.TL_businessBotRights']()
    rights.reply = a.reply
    rights.read_messages = a.read_messages
    rights.delete_sent_messages = a.delete_sent_messages
    rights.delete_received_messages = a.delete_received_messages
    rights.edit_name = a.edit_name
    rights.edit_bio = a.edit_bio
    rights.edit_profile_photo = a.edit_profile_photo
    rights.edit_username = a.edit_username
    rights.view_gifts = a.view_gifts
    rights.sell_gifts = a.sell_gifts
    rights.change_gift_settings = a.change_gift_settings
    rights.transfer_and_upgrade_gifts = a.transfer_and_upgrade_gifts
    rights.transfer_stars = a.transfer_stars
    rights.manage_stories = a.manage_stories
    return rights

def m_TL_account__TL_businessBotRights__equals_0(self, obj):
    if (not (isinstance(obj, C['TL_account.TL_businessBotRights']))):
        return False
    b = tl.checked_cast(C['TL_account.TL_businessBotRights'], obj)
    return (((((((((((((((self.reply == b.reply) and (self.read_messages == b.read_messages)) and (self.delete_sent_messages == b.delete_sent_messages)) and (self.delete_received_messages == b.delete_received_messages)) and (self.edit_name == b.edit_name)) and (self.edit_bio == b.edit_bio)) and (self.edit_profile_photo == b.edit_profile_photo)) and (self.edit_username == b.edit_username)) and (self.view_gifts == b.view_gifts)) and (self.sell_gifts == b.sell_gifts)) and (self.change_gift_settings == b.change_gift_settings)) and (self.transfer_and_upgrade_gifts == b.transfer_and_upgrade_gifts)) and (self.transfer_stars == b.transfer_stars)) and (self.manage_stories == b.manage_stories)))

def m_TL_account__ChatThemes__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_account.ChatThemes'], constructor)
    return None

def m_TL_account__WebBrowserSettings__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_account.WebBrowserSettings'], constructor)

def m_TL_account__WebDomainException__equalsByDomain_0(a, b):
    if (a is b):
        return True
    if ((a is None) or (b is None)):
        return False
    return J('android.text.TextUtils').equals(String.toLowerCase(a.domain), String.toLowerCase(b.domain))

def m_TL_aicompose__InputAiComposeTone__from_0(tone):
    if isinstance(tone, C['TL_aicompose.TL_aiComposeTone']):
        input = C['TL_aicompose.inputAiComposeToneID']()
        input.id = (tl.checked_cast(C['TL_aicompose.TL_aiComposeTone'], tone)).id
        input.access_hash = (tl.checked_cast(C['TL_aicompose.TL_aiComposeTone'], tone)).access_hash
        return input
    elif isinstance(tone, C['TL_aicompose.TL_aiComposeToneDefault']):
        input = C['TL_aicompose.inputAiComposeToneDefault']()
        input.tone = (tl.checked_cast(C['TL_aicompose.TL_aiComposeToneDefault'], tone)).tone
        return input
    return None

def m_TL_aicompose__InputAiComposeTone__fromDefault_0(tone):
    i = C['TL_aicompose.inputAiComposeToneDefault']()
    i.tone = tone
    return i

def m_TL_aicompose__InputAiComposeTone__equals_0(a, b):
    if ((a is None) and (b is None)):
        return True
    if ((a is None) or (b is None)):
        return False
    if isinstance(a, C['TL_aicompose.inputAiComposeToneDefault']):
        return (isinstance(b, C['TL_aicompose.inputAiComposeToneDefault']) and J('android.text.TextUtils').equals((tl.checked_cast(C['TL_aicompose.inputAiComposeToneDefault'], a)).tone, (tl.checked_cast(C['TL_aicompose.inputAiComposeToneDefault'], b)).tone))
    if isinstance(a, C['TL_aicompose.inputAiComposeToneID']):
        return ((isinstance(b, C['TL_aicompose.inputAiComposeToneID']) and ((tl.checked_cast(C['TL_aicompose.inputAiComposeToneID'], a)).id == (tl.checked_cast(C['TL_aicompose.inputAiComposeToneID'], b)).id)) and ((tl.checked_cast(C['TL_aicompose.inputAiComposeToneID'], a)).access_hash == (tl.checked_cast(C['TL_aicompose.inputAiComposeToneID'], b)).access_hash))
    if isinstance(a, C['TL_aicompose.inputAiComposeToneSlug']):
        return (isinstance(b, C['TL_aicompose.inputAiComposeToneSlug']) and J('android.text.TextUtils').equals((tl.checked_cast(C['TL_aicompose.inputAiComposeToneSlug'], a)).slug, (tl.checked_cast(C['TL_aicompose.inputAiComposeToneSlug'], b)).slug))
    if isinstance(a, C['TL_aicompose.inputAiComposeToneSingleUse']):
        return (isinstance(b, C['TL_aicompose.inputAiComposeToneSingleUse']) and J('android.text.TextUtils').equals((tl.checked_cast(C['TL_aicompose.inputAiComposeToneSingleUse'], a)).custom_prompt, (tl.checked_cast(C['TL_aicompose.inputAiComposeToneSingleUse'], b)).custom_prompt))
    return False

def m_TL_aicompose__InputAiComposeTone__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_aicompose.InputAiComposeTone'], constructor)

def m_TL_aicompose__AiComposeTone__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_aicompose.AiComposeTone'], constructor)
    return None

def m_TL_aicompose__Tones__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_aicompose.Tones'], constructor)
    return None

def m_TL_aicompose__aiComposeToneExample__TLdeserialize_0(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TL_aicompose.aiComposeToneExample'].__javaclass__, (C['TL_aicompose.aiComposeToneExample']() if (constructor == C['TL_aicompose.aiComposeToneExample'].constructor) else None), stream, constructor, exception)

def m_TL_bots__BotInfo__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_bots.BotInfo'], constructor)

def m_TL_bots__TL_botInfo_layer48__readParams_0(self, stream, exception):
    self.user_id = stream.readInt32(exception)
    self.version = stream.readInt32(exception)
    stream.readString(exception)
    self.description = stream.readString(exception)
    self.commands = tl.Vector.deserialize(stream, C['TLRPC.BotCommand'].TLdeserialize, exception)

def m_TL_bots__TL_botInfo_layer48__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_bots.TL_botInfo_layer48'].constructor)
    stream.writeInt32(tl.int32(self.user_id))
    stream.writeInt32(self.version)
    stream.writeString('')
    stream.writeString(self.description)
    tl.Vector.serialize(stream, self.commands)

def m_TL_bots__botAppSettings__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.placeholder_path = stream.readByteArray(exception)
        self.placeholder_svg_path = J('org.telegram.messenger.SvgHelper').doPath(J('org.telegram.messenger.SvgHelper').decompress(self.placeholder_path))
    if ((self.flags & 2) != 0):
        self.background_color = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.background_dark_color = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.header_color = stream.readInt32(exception)
    if ((self.flags & 16) != 0):
        self.header_dark_color = stream.readInt32(exception)

def m_TL_bots__BotVerifierSettings__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_bots.BotVerifierSettings'], constructor)

def m_TL_bots__TL_botVerifierSettings_layer229__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.can_modify_custom_description = ((self.flags & 2) != 0)
    self.icon = stream.readInt64(exception)
    self.company = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.custom_description = C['TLRPC.TL_textWithEntities']()
        self.custom_description.text = stream.readString(exception)

def m_TL_bots__TL_botVerifierSettings_layer229__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_bots.TL_botVerifierSettings_layer229'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, (self.custom_description is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.can_modify_custom_description)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.icon)
    stream.writeString(self.company)
    if ((self.flags & 1) != 0):
        stream.writeString(self.custom_description.text)

def m_TL_bots__botVerification_layer229__readParams_0(self, stream, exception):
    self.bot_id = stream.readInt64(exception)
    self.icon = stream.readInt64(exception)
    self.description = C['TLRPC.TL_textWithEntities']()
    self.description.text = stream.readString(exception)

def m_TL_bots__botVerification_layer229__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_bots.botVerification_layer229'].constructor)
    stream.writeInt64(self.bot_id)
    stream.writeInt64(self.icon)
    stream.writeString(self.description.text)

def m_TL_chatlists__TL_chatlists_chatlistInvite__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.title_noanimate = ((self.flags & 2) != 0)
    self.title = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (((self.flags & 1)) > 0):
        self.emoticon = stream.readString(exception)
    self.peers = tl.Vector.deserialize(stream, C['TLRPC.Peer'].TLdeserialize, exception)
    self.chats = tl.Vector.deserialize(stream, C['TLRPC.Chat'].TLdeserialize, exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TL_chatlists__TL_chatlists_chatlistInvite_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.title = C['TLRPC.TL_textWithEntities']()
    self.title.text = stream.readString(exception)
    if (((self.flags & 1)) > 0):
        self.emoticon = stream.readString(exception)
    self.peers = tl.Vector.deserialize(stream, C['TLRPC.Peer'].TLdeserialize, exception)
    self.chats = tl.Vector.deserialize(stream, C['TLRPC.Chat'].TLdeserialize, exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TL_chatlists__TL_chatlists_chatlistInvite_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_chatlists.TL_chatlists_chatlistInvite_layer195'].constructor)
    stream.writeInt32(self.flags)
    stream.writeString(self.title.text)
    if (((self.flags & 1)) > 0):
        stream.writeString(self.emoticon)
    tl.Vector.serialize(stream, self.peers)
    tl.Vector.serialize(stream, self.chats)
    tl.Vector.serialize(stream, self.users)

def m_TL_ephemeral__WelcomeMessages__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_ephemeral.WelcomeMessages'], constructor)

def m_TL_ephemeral__EphemeralMessage__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_ephemeral.EphemeralMessage'], constructor)

def m_TL_forum__TL_messages_getForumTopics__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_forum.TL_messages_getForumTopics'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.q is not None))
    stream.writeInt32(flags)
    self.peer.serializeToStream(stream)
    if ((flags & 1) != 0):
        stream.writeString(self.q)
    stream.writeInt32(self.offset_date)
    stream.writeInt32(self.offset_id)
    stream.writeInt32(self.offset_topic)
    stream.writeInt32(self.limit)

def m_TL_forum__TL_messages_reorderPinnedForumTopics__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_forum.TL_messages_reorderPinnedForumTopics'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.force)
    stream.writeInt32(flags)
    self.peer.serializeToStream(stream)
    tl.Vector.serializeInt(stream, self.order)

def m_TL_iv__Page__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_iv.Page'], constructor)
    return None

def m_TL_iv__TL_pagePart_layer82__readParams_0(self, stream, exception):
    self.part = True
    self.blocks = tl.Vector.deserialize(stream, C['TL_iv.PageBlock'].TLdeserialize, exception)
    self.photos = tl.Vector.deserialize(stream, C['TLRPC.Photo'].TLdeserialize, exception)
    self.documents = tl.Vector.deserialize(stream, C['TLRPC.Document'].TLdeserialize, exception)

def m_TL_iv__TL_pagePart_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.TL_pagePart_layer82'].constructor)
    tl.Vector.serialize(stream, self.blocks)
    tl.Vector.serialize(stream, self.photos)
    tl.Vector.serialize(stream, self.documents)

def m_TL_iv__TL_pagePart_layer67__readParams_0(self, stream, exception):
    self.part = True
    self.blocks = tl.Vector.deserialize(stream, C['TL_iv.PageBlock'].TLdeserialize, exception)
    self.photos = tl.Vector.deserialize(stream, C['TLRPC.Photo'].TLdeserialize, exception)
    self.documents = tl.Vector.deserialize(stream, C['TLRPC.Document'].TLdeserialize, exception)

def m_TL_iv__TL_pagePart_layer67__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.TL_pagePart_layer67'].constructor)
    tl.Vector.serialize(stream, self.blocks)
    tl.Vector.serialize(stream, self.photos)
    tl.Vector.serialize(stream, self.documents)

def m_TL_iv__RichText__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_iv.RichText'], constructor)
    return None

def m_TL_iv__textButton__getType_0(self):
    return self.type

def m_TL_iv__textButton__getText_0(self):
    if isinstance(self.text, C['TL_iv.textPlain']):
        return (tl.checked_cast(C['TL_iv.textPlain'], self.text)).text
    return None

def m_TL_iv__PageBlock__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_iv.PageBlock'], constructor)
    return None

def m_TL_iv__pageBlockAuthorDate_layer60__readParams_0(self, stream, exception):
    authorString = stream.readString(exception)
    self.author = C['TL_iv.textPlain']()
    (tl.checked_cast(C['TL_iv.textPlain'], self.author)).text = authorString
    self.published_date = stream.readInt32(exception)

def m_TL_iv__pageBlockAuthorDate_layer60__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockAuthorDate_layer60'].constructor)
    stream.writeString((tl.checked_cast(C['TL_iv.textPlain'], self.author)).text)
    stream.writeInt32(self.published_date)

def m_TL_iv__pageBlockList_layer82__readParams_0(self, stream, exception):
    self.ordered = stream.readBool(exception)
    richTexts = tl.Vector.deserialize(stream, C['TL_iv.RichText'].TLdeserialize, exception)
    for richText in richTexts:
        item = C['TL_iv.TL_pageListItemText']()
        item.text = richText
        self.items.add(item)

def m_TL_iv__pageBlockList_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockList_layer82'].constructor)
    stream.writeBool(self.ordered)
    richTexts = ArrayList(self.items.size())
    for item in self.items:
        if isinstance(item, C['TL_iv.TL_pageListItemText']):
            richTexts.add((tl.checked_cast(C['TL_iv.TL_pageListItemText'], item)).text)
    tl.Vector.serialize(stream, richTexts)

def m_TL_iv__pageBlockPhoto_layer82__readParams_0(self, stream, exception):
    self.photo_id = stream.readInt64(exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockPhoto_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockPhoto_layer82'].constructor)
    stream.writeInt64(self.photo_id)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockVideo_layer82__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.autoplay = ((self.flags & 1) != 0)
    self.loop = ((self.flags & 2) != 0)
    self.video_id = stream.readInt64(exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockVideo_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockVideo_layer82'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.autoplay)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.loop)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.video_id)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockCover__readParams_0(self, stream, exception):
    self.cover = C['TL_iv.PageBlock'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_iv__pageBlockEmbed_layer82__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.full_width = ((self.flags & 1) != 0)
    self.allow_scrolling = ((self.flags & 8) != 0)
    if ((self.flags & 2) != 0):
        self.url = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.html = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.poster_photo_id = stream.readInt64(exception)
    self.w = stream.readInt32(exception)
    self.h = stream.readInt32(exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockEmbed_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockEmbed_layer82'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.full_width)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.allow_scrolling)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        stream.writeString(self.url)
    if ((self.flags & 4) != 0):
        stream.writeString(self.html)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.poster_photo_id)
    stream.writeInt32(self.w)
    stream.writeInt32(self.h)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockEmbed_layer60__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.full_width = ((self.flags & 1) != 0)
    self.allow_scrolling = ((self.flags & 8) != 0)
    if ((self.flags & 2) != 0):
        self.url = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.html = stream.readString(exception)
    self.w = stream.readInt32(exception)
    self.h = stream.readInt32(exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockEmbed_layer60__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockEmbed_layer60'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.full_width)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.allow_scrolling)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        stream.writeString(self.url)
    if ((self.flags & 4) != 0):
        stream.writeString(self.html)
    stream.writeInt32(self.w)
    stream.writeInt32(self.h)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockEmbedPost_layer82__readParams_0(self, stream, exception):
    self.url = stream.readString(exception)
    self.webpage_id = stream.readInt64(exception)
    self.author_photo_id = stream.readInt64(exception)
    self.author = stream.readString(exception)
    self.date = stream.readInt32(exception)
    self.blocks = tl.Vector.deserialize(stream, C['TL_iv.PageBlock'].TLdeserialize, exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockEmbedPost_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockEmbedPost_layer82'].constructor)
    stream.writeString(self.url)
    stream.writeInt64(self.webpage_id)
    stream.writeInt64(self.author_photo_id)
    stream.writeString(self.author)
    stream.writeInt32(self.date)
    tl.Vector.serialize(stream, self.blocks)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockCollage_layer82__readParams_0(self, stream, exception):
    self.items = tl.Vector.deserialize(stream, C['TL_iv.PageBlock'].TLdeserialize, exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockCollage_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockCollage_layer82'].constructor)
    tl.Vector.serialize(stream, self.items)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockSlideshow_layer82__readParams_0(self, stream, exception):
    self.items = tl.Vector.deserialize(stream, C['TL_iv.PageBlock'].TLdeserialize, exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockSlideshow_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockSlideshow_layer82'].constructor)
    tl.Vector.serialize(stream, self.items)
    self.caption.text.serializeToStream(stream)

def m_TL_iv__pageBlockAudio_layer82__readParams_0(self, stream, exception):
    self.audio_id = stream.readInt64(exception)
    self.caption = C['TL_iv.PageCaption']()
    self.caption.text = C['TL_iv.RichText'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.caption.credit = C['TL_iv.textEmpty']()

def m_TL_iv__pageBlockAudio_layer82__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_iv.pageBlockAudio_layer82'].constructor)
    stream.writeInt64(self.audio_id)
    self.caption.text.serializeToStream(stream)

def m_TL_keyboard__ButtonType__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_keyboard.ButtonType'], constructor)

def m_TL_keyboard__InlineButtonType__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_keyboard.InlineButtonType'], constructor)

def m_TL_keyboard__PageButton__getType_0(self):
    return self.type

def m_TL_keyboard__PageButton__getText_0(self):
    if isinstance(self.text, C['TL_iv.textPlain']):
        return (tl.checked_cast(C['TL_iv.textPlain'], self.text)).text
    return None

def m_TL_keyboard__KeyboardButtonProto__getUrl_0(self):
    type_ = self.getType()
    if isinstance(type_, C['TL_keyboard.TL_inlineButtonTypeUrl']):
        return (tl.checked_cast(C['TL_keyboard.TL_inlineButtonTypeUrl'], type_)).url
    if isinstance(type_, C['TL_keyboard.TL_inlineButtonTypeUrlAuth']):
        return (tl.checked_cast(C['TL_keyboard.TL_inlineButtonTypeUrlAuth'], type_)).url
    if isinstance(type_, C['TL_keyboard.TL_inlineButtonTypeWebView']):
        return (tl.checked_cast(C['TL_keyboard.TL_inlineButtonTypeWebView'], type_)).url
    if isinstance(type_, C['TL_keyboard.TL_buttonTypeSimpleWebView']):
        return (tl.checked_cast(C['TL_keyboard.TL_buttonTypeSimpleWebView'], type_)).url
    return None

def m_TL_keyboard__KeyboardButtonProto__getData_0(self):
    type_ = self.getType()
    if isinstance(type_, C['TL_keyboard.TL_inlineButtonTypeCallback']):
        return (tl.checked_cast(C['TL_keyboard.TL_inlineButtonTypeCallback'], type_)).data
    return None

def m_TL_keyboard__KeyboardInlineButtonRow__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_keyboard.KeyboardInlineButtonRow'], constructor)
    return None

def m_TL_keyboard__TL_keyboardInlineButtonRow_layer228__readParams_0(self, stream, exception):
    buttonProto = tl.Vector.deserialize(stream, CONTAINERS['TL_keyboard'].TLdeserializeLegacy, exception)
    self.buttons = ArrayList(buttonProto.size())
    for proto in buttonProto:
        if isinstance(proto, C['TL_keyboard.KeyboardInlineButton']):
            self.buttons.add(tl.checked_cast(C['TL_keyboard.KeyboardInlineButton'], proto))

def m_TL_keyboard__TL_keyboardInlineButtonRow_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardInlineButtonRow_layer228'].constructor)
    tl.Vector.serialize(stream, self.buttons)

def m_TL_keyboard__KeyboardInlineButton__TLdeserialize_0(stream, constructor, exception):
    keyboardButtonLegacy = C['TL_keyboard.KeyboardButton'].fromConstructor(constructor)
    if (keyboardButtonLegacy is not None):
        keyboardButtonLegacy.readParams(stream, exception)
        button = C['TL_keyboard.TL_keyboardInlineButton']()
        button.text = keyboardButtonLegacy.text
        button.type = C['TL_keyboard.TL_inlineButtonTypeDisabled']()
        button._legacy_button = keyboardButtonLegacy
        return button
    return tl.TLObject.TLdeserialize(C['TL_keyboard.KeyboardInlineButton'].__javaclass__, C['TL_keyboard.KeyboardInlineButton'].fromConstructor(constructor), stream, constructor, exception)

def m_TL_keyboard__TL_keyboardInlineButton__serializeToStream_0(self, stream):
    legacy = getattr(self, '_legacy_button', None)
    if legacy is not None:
        legacy.serializeToStream(stream)
    else:
        tl.TLObject.serializeToStream(self, stream)

def m_TL_keyboard__KeyboardInlineButton__fromConstructor_0(constructor):
    if (constructor == C['TL_keyboard.TL_keyboardInlineButton'].constructor):
        return C['TL_keyboard.TL_keyboardInlineButton']()
    return C['TL_keyboard.KeyboardInlineButton'].fromConstructorLegacy(constructor)

def m_TL_keyboard__KeyboardInlineButton__fromConstructorLegacy_0(constructor):
    _s1 = constructor
    if _s1 == -1675883435:
        return C['TL_keyboard.TL_keyboardInlineButton_legacy']()
    elif _s1 == -433338016:
        return C['TL_keyboard.TL_keyboardButtonCallback_layer228']()
    elif _s1 == 901503851:
        return C['TL_keyboard.TL_keyboardButtonCallback_layer223']()
    elif _s1 == 1748655686:
        return C['TL_keyboard.TL_keyboardButtonCallback_layer117']()
    elif _s1 == -1726768644:
        return C['TL_keyboard.TL_keyboardButtonSwitchInline_layer228']()
    elif _s1 == -1816527947:
        return C['TL_keyboard.TL_keyboardButtonSwitchInline_layer223']()
    elif _s1 == 90744648:
        return C['TL_keyboard.TL_keyboardButtonSwitchInline_layer157']()
    elif _s1 == -1983540999:
        return C['TL_keyboard.TL_keyboardButtonGame_layer228']()
    elif _s1 == 1358175439:
        return C['TL_keyboard.TL_keyboardButtonGame_layer223']()
    elif _s1 == -670292500:
        return C['TL_keyboard.TL_keyboardButtonUrl_layer228']()
    elif _s1 == 629866245:
        return C['TL_keyboard.TL_keyboardButtonUrl_layer223']()
    elif _s1 == -183499015:
        return C['TL_keyboard.TL_keyboardButtonUrlAuth_layer228']()
    elif _s1 == 280464681:
        return C['TL_keyboard.TL_keyboardButtonUrlAuth_layer223']()
    elif _s1 == 1744911986:
        return C['TL_keyboard.TL_inputKeyboardButtonUrlAuth_layer228']()
    elif _s1 == -802258988:
        return C['TL_keyboard.TL_inputKeyboardButtonUrlAuth_layer223']()
    elif _s1 == 1067792645:
        return C['TL_keyboard.TL_keyboardButtonBuy_layer228']()
    elif _s1 == -1344716869:
        return C['TL_keyboard.TL_keyboardButtonBuy_layer223']()
    elif _s1 == -1127960816:
        return C['TL_keyboard.TL_keyboardButtonCopy_layer228']()
    elif _s1 == 1976723854:
        return C['TL_keyboard.TL_keyboardButtonCopy_layer223']()
    elif _s1 == 2103314375:
        return C['TL_keyboard.TL_inputKeyboardButtonUserProfile_layer228']()
    elif _s1 == -376962181:
        return C['TL_keyboard.TL_inputKeyboardButtonUserProfile_layer223']()
    elif _s1 == -1057137399:
        return C['TL_keyboard.TL_keyboardButtonUserProfile_layer228']()
    elif _s1 == 814112961:
        return C['TL_keyboard.TL_keyboardButtonUserProfile_layer223']()
    elif _s1 == -398020192:
        return C['TL_keyboard.TL_keyboardButtonWebView_layer228']()
    elif _s1 == 326529584:
        return C['TL_keyboard.TL_keyboardButtonWebView_layer223']()
    return None

def m_TL_keyboard__KeyboardButton__TLdeserialize_0(stream, constructor, exception):
    keyboardInlineButtonLegacy = C['TL_keyboard.KeyboardInlineButton'].fromConstructor(constructor)
    if (keyboardInlineButtonLegacy is not None):
        keyboardInlineButtonLegacy.readParams(stream, exception)
        button = C['TL_keyboard.TL_keyboardButton_layer223']()
        button.text = keyboardInlineButtonLegacy.text
        button.type = C['TL_keyboard.TL_buttonTypeDefault']()
        return button
    return tl.TLObject.TLdeserialize(C['TL_keyboard.KeyboardButton'].__javaclass__, C['TL_keyboard.KeyboardButton'].fromConstructor(constructor), stream, constructor, exception)

def m_TL_keyboard__KeyboardButton__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_keyboard.KeyboardButton'], constructor)
    return None

def m_TL_keyboard__TL_keyboardButton__getType_0(self):
    return self.type

def m_TL_keyboard__TL_keyboardButton__getText_0(self):
    return self.text

def m_TL_keyboard__TL_keyboardInlineButton__getType_0(self):
    return self.type

def m_TL_keyboard__TL_keyboardInlineButton__getText_0(self):
    return self.text

def m_TL_keyboard__TL_keyboardButton_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.type = C['TL_keyboard.TL_buttonTypeDefault']()

def m_TL_keyboard__TL_keyboardButton_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.type = C['TL_keyboard.TL_buttonTypeDefault']()

def m_TL_keyboard__TL_keyboardButton_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButton_layer223'].constructor)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonRequestPhone_layer228__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_buttonTypeRequestPhone']()
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPhone_layer223__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_buttonTypeRequestPhone']()
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPhone_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPhone_layer223'].constructor)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonGame_layer228__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_inlineButtonTypeGame']()
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonGame_layer223__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_inlineButtonTypeGame']()
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonGame_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonGame_layer223'].constructor)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonUrl_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonUrl_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUrl_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonUrl_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonUrl_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonUrl_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUrl_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonRequestGeoLocation_layer228__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_buttonTypeRequestGeoLocation']()
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestGeoLocation_layer223__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_buttonTypeRequestGeoLocation']()
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestGeoLocation_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestGeoLocation_layer223'].constructor)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonUrlAuth_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.mType.fwd_text = stream.readString(exception)
    self.mType.url = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.flags = (self.flags & 1)

def m_TL_keyboard__TL_keyboardButtonUrlAuth_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUrlAuth_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, (self.mType.fwd_text is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    if ((self.flags & 1) != 0):
        stream.writeString(self.mType.fwd_text)
    stream.writeString(self.mType.url)
    stream.writeInt32(self.mType.button_id)

def m_TL_keyboard__TL_keyboardButtonUrlAuth_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonUrlAuth_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.text = stream.readString(exception)
    if ((self.flags & 1) != 0):
        self.mType.fwd_text = stream.readString(exception)
    self.mType.url = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.flags = (self.flags & 1)

def m_TL_keyboard__TL_keyboardButtonUrlAuth_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUrlAuth_layer223'].constructor)
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    if ((self.flags & 1) != 0):
        stream.writeString(self.mType.fwd_text)
    stream.writeString(self.mType.url)
    stream.writeInt32(self.mType.button_id)

def m_TL_keyboard__TL_inputKeyboardButtonUrlAuth_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.request_write_access = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.mType.fwd_text = stream.readString(exception)
    self.mType.url = stream.readString(exception)
    self.mType.bot = C['TLRPC.InputUser'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.request_write_access)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, (self.mType.fwd_text is not None))
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 4, (self.mType.bot is not None))

def m_TL_keyboard__TL_inputKeyboardButtonUrlAuth_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonUrlAuth_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.request_write_access)
    self.flags = tl.TLObject.setFlag(self.flags, 2, (self.mType.fwd_text is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    if ((self.flags & 2) != 0):
        stream.writeString(self.mType.fwd_text)
    stream.writeString(self.mType.url)
    self.mType.bot.serializeToStream(stream)

def m_TL_keyboard__TL_inputKeyboardButtonUrlAuth_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_inputKeyboardButtonUrlAuth_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.request_write_access = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.mType.fwd_text = stream.readString(exception)
    self.mType.url = stream.readString(exception)
    self.mType.bot = C['TLRPC.InputUser'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.request_write_access)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, (self.mType.fwd_text is not None))
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 4, (self.mType.bot is not None))

def m_TL_keyboard__TL_inputKeyboardButtonUrlAuth_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonUrlAuth_layer223'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.request_write_access)
    self.flags = tl.TLObject.setFlag(self.flags, 2, (self.mType.fwd_text is not None))
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    if ((self.flags & 2) != 0):
        stream.writeString(self.mType.fwd_text)
    stream.writeString(self.mType.url)
    self.mType.bot.serializeToStream(stream)

def m_TL_keyboard__TL_keyboardButtonRequestPoll_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.flags = (self.flags & 1)
    if ((self.flags & 1) != 0):
        self.mType.quiz = stream.readBool(exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPoll_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPoll_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeBool(self.mType.quiz)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonRequestPoll_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonRequestPoll_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.flags = (self.flags & 1)
    if ((self.flags & 1) != 0):
        self.mType.quiz = stream.readBool(exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPoll_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPoll_layer223'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeBool(self.mType.quiz)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonBuy_layer228__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_inlineButtonTypeBuy']()
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonBuy_layer223__readParams_0(self, stream, exception):
    self.type = C['TL_keyboard.TL_inlineButtonTypeBuy']()
    self.text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonBuy_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonBuy_layer223'].constructor)
    stream.writeString(self.text)

def m_TL_keyboard__TL_keyboardButtonCopy_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.copy_text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonCopy_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonCopy_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeString(self.mType.copy_text)

def m_TL_keyboard__TL_keyboardButtonCopy_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonCopy_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.copy_text = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonCopy_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonCopy_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeString(self.mType.copy_text)

def m_TL_keyboard__TL_inputKeyboardButtonUserProfile_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.user_id = C['TLRPC.InputUser'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_keyboard__TL_inputKeyboardButtonUserProfile_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonUserProfile_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    self.mType.user_id.serializeToStream(stream)

def m_TL_keyboard__TL_inputKeyboardButtonUserProfile_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_inputKeyboardButtonUserProfile_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.user_id = C['TLRPC.InputUser'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_keyboard__TL_inputKeyboardButtonUserProfile_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonUserProfile_layer223'].constructor)
    stream.writeString(self.text)
    self.mType.user_id.serializeToStream(stream)

def m_TL_keyboard__TL_keyboardButtonUserProfile_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.user_id = stream.readInt64(exception)

def m_TL_keyboard__TL_keyboardButtonUserProfile_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUserProfile_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeInt64(self.mType.user_id)

def m_TL_keyboard__TL_keyboardButtonUserProfile_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonUserProfile_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.user_id = stream.readInt64(exception)

def m_TL_keyboard__TL_keyboardButtonUserProfile_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonUserProfile_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeInt64(self.mType.user_id)

def m_TL_keyboard__TL_keyboardButtonWebView_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonWebView_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonWebView_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonWebView_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonWebView_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonWebView_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonWebView_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonSimpleWebView_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonSimpleWebView_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonSimpleWebView_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonSimpleWebView_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonSimpleWebView_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.url = stream.readString(exception)

def m_TL_keyboard__TL_keyboardButtonSimpleWebView_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonSimpleWebView_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeString(self.mType.url)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.peer_type = C['TLRPC.RequestPeerType'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.max_quantity = stream.readInt32(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPeer_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeInt32(self.mType.button_id)
    self.mType.peer_type.serializeToStream(stream)
    stream.writeInt32(self.mType.max_quantity)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer223__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.peer_type = C['TLRPC.RequestPeerType'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.max_quantity = stream.readInt32(exception)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPeer_layer223'].constructor)
    stream.writeString(self.text)
    stream.writeInt32(self.mType.button_id)
    self.mType.peer_type.serializeToStream(stream)
    stream.writeInt32(self.mType.max_quantity)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer168__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.peer_type = C['TLRPC.RequestPeerType'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_keyboard__TL_keyboardButtonRequestPeer_layer168__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonRequestPeer_layer168'].constructor)
    stream.writeString(self.text)
    stream.writeInt32(self.mType.button_id)
    self.mType.peer_type.serializeToStream(stream)

def m_TL_keyboard__TL_keyboardButtonCallback_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.requires_password = ((self.flags & 1) != 0)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.data = stream.readByteArray(exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.requires_password)

def m_TL_keyboard__TL_keyboardButtonCallback_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonCallback_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.requires_password)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeByteArray(self.mType.data)

def m_TL_keyboard__TL_keyboardButtonCallback_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonCallback_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.requires_password = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    self.mType.data = stream.readByteArray(exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.requires_password)

def m_TL_keyboard__TL_keyboardButtonCallback_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonCallback_layer223'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.requires_password)
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    stream.writeByteArray(self.mType.data)

def m_TL_keyboard__TL_keyboardButtonCallback_layer117__readParams_0(self, stream, exception):
    self.text = stream.readString(exception)
    self.mType.data = stream.readByteArray(exception)

def m_TL_keyboard__TL_keyboardButtonCallback_layer117__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonCallback_layer117'].constructor)
    stream.writeString(self.text)
    stream.writeByteArray(self.mType.data)

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.same_peer = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    self.mType.query = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.mType.peer_types = tl.Vector.deserialize(stream, C['TLRPC.InlineQueryPeerType'].TLdeserialize, exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.same_peer)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, (self.mType.peer_types is not None))

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonSwitchInline_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.same_peer)
    self.flags = tl.TLObject.setFlag(self.flags, 2, (self.mType.peer_types is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeString(self.mType.query)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.mType.peer_types)

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer223__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.same_peer = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    self.mType.query = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.mType.peer_types = tl.Vector.deserialize(stream, C['TLRPC.InlineQueryPeerType'].TLdeserialize, exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.same_peer)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, (self.mType.peer_types is not None))

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer223__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonSwitchInline_layer223'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.same_peer)
    self.flags = tl.TLObject.setFlag(self.flags, 2, (self.mType.peer_types is not None))
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    stream.writeString(self.mType.query)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.mType.peer_types)

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer157__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.same_peer = ((self.flags & 1) != 0)
    self.text = stream.readString(exception)
    self.mType.query = stream.readString(exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.same_peer)

def m_TL_keyboard__TL_keyboardButtonSwitchInline_layer157__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_keyboardButtonSwitchInline_layer157'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.same_peer)
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    stream.writeString(self.mType.query)

def m_TL_keyboard__TL_inputKeyboardButtonRequestPeer_layer228__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.name_requested = ((self.flags & 1) != 0)
    self.mType.username_requested = ((self.flags & 2) != 0)
    self.mType.photo_requested = ((self.flags & 4) != 0)
    if ((self.flags & 1024) != 0):
        self.style = C['TL_keyboard.KeyboardButtonStyle'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.text = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.peer_type = C['TLRPC.RequestPeerType'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.max_quantity = stream.readInt32(exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.name_requested)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, self.mType.username_requested)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 4, self.mType.photo_requested)

def m_TL_keyboard__TL_inputKeyboardButtonRequestPeer_layer228__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonRequestPeer_layer228'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.name_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.mType.username_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.mType.photo_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, (self.style is not None))
    stream.writeInt32(self.flags)
    if ((self.flags & 1024) != 0):
        self.style.serializeToStream(stream)
    stream.writeString(self.text)
    stream.writeInt32(self.mType.button_id)
    self.mType.peer_type.serializeToStream(stream)
    stream.writeInt32(self.mType.max_quantity)

def m_TL_keyboard__TL_inputKeyboardButtonRequestPeer_layer228__init_0(self):
    self.type = self.mType

def m_TL_keyboard__TL_inputKeyboardButtonRequestPeer_layer221__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.mType.name_requested = ((self.flags & 1) != 0)
    self.mType.username_requested = ((self.flags & 2) != 0)
    self.mType.photo_requested = ((self.flags & 4) != 0)
    self.text = stream.readString(exception)
    self.mType.button_id = stream.readInt32(exception)
    self.mType.peer_type = C['TLRPC.RequestPeerType'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.mType.max_quantity = stream.readInt32(exception)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 1, self.mType.name_requested)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 2, self.mType.username_requested)
    self.mType.flags = tl.TLObject.setFlag(self.mType.flags, 4, self.mType.photo_requested)

def m_TL_keyboard__TL_inputKeyboardButtonRequestPeer_layer221__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_keyboard.TL_inputKeyboardButtonRequestPeer_layer221'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.mType.name_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.mType.username_requested)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.mType.photo_requested)
    stream.writeInt32(self.flags)
    stream.writeString(self.text)
    stream.writeInt32(self.mType.button_id)
    self.mType.peer_type.serializeToStream(stream)
    stream.writeInt32(self.mType.max_quantity)

def init_TL_payments__starRefProgram__daily_revenue_per_user(self):
    return C['TL_stars.StarsAmount'].ofStars(0)

def m_TL_payments__StarGiftActiveAuctions__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_payments.StarGiftActiveAuctions'], constructor)
    return None

def m_TL_payments__TL_resolveStarGiftOffer__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_payments.TL_resolveStarGiftOffer'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.decline)
    stream.writeInt32(flags)
    stream.writeInt32(self.offer_msg_id)

def m_TL_phone__toggleGroupCallSettings__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_phone.toggleGroupCallSettings'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.join_muted is not None))
    flags = tl.TLObject.setFlag(flags, 2, self.reset_invite_hash)
    flags = tl.TLObject.setFlag(flags, 4, (self.messages_enabled is not None))
    flags = tl.TLObject.setFlag(flags, 8, (self.send_paid_messages_stars is not None))
    stream.writeInt32(flags)
    self.call.serializeToStream(stream)
    if ((flags & 1) != 0):
        stream.writeBool(self.join_muted)
    if ((flags & 4) != 0):
        stream.writeBool(self.messages_enabled)
    if ((flags & 8) != 0):
        stream.writeInt64(self.send_paid_messages_stars)

def m_TL_phone__groupCallDonor__TLdeserialize_0(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TL_phone.groupCallDonor'].__javaclass__, (C['TL_phone.groupCallDonor']() if (constructor == C['TL_phone.groupCallDonor'].constructor) else None), stream, constructor, exception)

def m_TL_phone__groupCallStars__TLdeserialize_0(stream, constructor, exception):
    return tl.TLObject.TLdeserialize(C['TL_phone.groupCallStars'].__javaclass__, (C['TL_phone.groupCallStars']() if (constructor == C['TL_phone.groupCallStars'].constructor) else None), stream, constructor, exception)

def m_TL_stars__StarGift__getResellAmount_0(self, currency):
    if ((self.resell_amount is None) or self.resell_amount.isEmpty()):
        return J('org.telegram.messenger.utils.tlutils.AmountUtils').Amount.fromNano(0, currency)
    for r in self.resell_amount:
        if (r.getCurrency() is currency):
            return J('org.telegram.messenger.utils.tlutils.AmountUtils').Amount.of(r)
    return J('org.telegram.messenger.utils.tlutils.AmountUtils').Amount.fromNano(0, currency)

def m_TL_stars__StarGift__getResellStars_0(self):
    amount = self.getResellAmount(J('org.telegram.messenger.utils.tlutils.AmountUtils').Currency.STARS)
    return (amount.asDecimal() if (amount is not None) else 0)

def m_TL_stars__StarGift__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_stars.StarGift'], constructor)
    return None

def m_TL_stars__StarGift__getDocument_0(self):
    if (self.sticker is not None):
        return self.sticker
    for attr in self.attributes:
        if isinstance(attr, C['TL_stars.starGiftAttributeModel']):
            return (tl.checked_cast(C['TL_stars.starGiftAttributeModel'], attr)).document
    return None

def m_TL_stars__TL_starGiftUnique__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.theme_available = ((self.flags & 512) != 0)
    self.burned = ((self.flags & 16384) != 0)
    self.crafted = ((self.flags & 32768) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)
        self.value_usd_amount = stream.readInt64(exception)
    if ((self.flags & 1024) != 0):
        self.theme_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.peer_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4096) != 0):
        self.host_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.offer_min_stars = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.craft_chance_permille = stream.readInt32(exception)

def m_TL_stars__TL_starGiftUnique_layer221__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.theme_available = ((self.flags & 512) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)
        self.value_usd_amount = stream.readInt64(exception)
    if ((self.flags & 1024) != 0):
        self.theme_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.peer_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4096) != 0):
        self.host_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8192) != 0):
        self.offer_min_stars = stream.readInt32(exception)

def m_TL_stars__TL_starGiftUnique_layer221__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer221'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.theme_available)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.gift_id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.value_amount)
        stream.writeString(self.value_currency)
        stream.writeInt64(self.value_usd_amount)
    if ((self.flags & 1024) != 0):
        self.theme_peer.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        self.peer_color.serializeToStream(stream)
    if ((self.flags & 4096) != 0):
        self.host_id.serializeToStream(stream)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.offer_min_stars)

def m_TL_stars__TL_starGiftUnique_layer219__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.theme_available = ((self.flags & 512) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)
    if ((self.flags & 1024) != 0):
        self.theme_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.peer_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4096) != 0):
        self.host_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starGiftUnique_layer219__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer219'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.theme_available)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.gift_id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.value_amount)
        stream.writeString(self.value_currency)
    if ((self.flags & 1024) != 0):
        self.theme_peer.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        self.peer_color.serializeToStream(stream)
    if ((self.flags & 4096) != 0):
        self.host_id.serializeToStream(stream)

def m_TL_stars__TL_starGiftUnique_layer215__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.theme_available = ((self.flags & 512) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)
    if ((self.flags & 1024) != 0):
        self.theme_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.peer_color = C['TLRPC.PeerColor'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starGiftUnique_layer215__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer215'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.theme_available)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.gift_id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.value_amount)
        stream.writeString(self.value_currency)
    if ((self.flags & 1024) != 0):
        self.theme_peer.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        self.peer_color.serializeToStream(stream)

def m_TL_stars__TL_starGiftUnique_layer214__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.theme_available = ((self.flags & 512) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)
    if ((self.flags & 1024) != 0):
        self.theme_peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starGiftUnique_layer214__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer214'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.theme_available)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.gift_id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.value_amount)
        stream.writeString(self.value_currency)
    if ((self.flags & 1024) != 0):
        self.theme_peer.serializeToStream(stream)

def m_TL_stars__TL_starGiftUnique_layer213__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.id = stream.readInt64(exception)
    self.gift_id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 256) != 0):
        self.value_amount = stream.readInt64(exception)
        self.value_currency = stream.readString(exception)

def m_TL_stars__TL_starGiftUnique_layer213__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer213'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeInt64(self.gift_id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.value_amount)
        stream.writeString(self.value_currency)

def m_TL_stars__TL_starGiftUnique_layer211__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.resale_ton_only = ((self.flags & 128) != 0)
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = tl.Vector.deserialize(stream, C['TL_stars.StarsAmount'].TLdeserialize, exception)
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starGiftUnique_layer211__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer211'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 16, ((self.resell_amount is not None) and (not self.resell_amount.isEmpty())))
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    self.flags = tl.TLObject.setFlag(self.flags, 128, self.resale_ton_only)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        tl.Vector.serialize(stream, self.resell_amount)
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)

def m_TL_stars__TL_starGiftUnique_layer210__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.require_premium = ((self.flags & 64) != 0)
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = ArrayList()
        self.resell_amount.add(C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception)))
    if ((self.flags & 32) != 0):
        self.released_by = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starGiftUnique_layer210__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer210'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.require_premium)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.getResellStars())
    if ((self.flags & 32) != 0):
        self.released_by.serializeToStream(stream)

def m_TL_stars__TL_starGiftUnique_layer206__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.owner_address = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.gift_address = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.resell_amount = ArrayList()
        self.resell_amount.add(C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception)))

def m_TL_stars__TL_starGiftUnique_layer206__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer206'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        self.owner_id.serializeToStream(stream)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    if ((self.flags & 4) != 0):
        stream.writeString(self.owner_address)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)
    if ((self.flags & 8) != 0):
        stream.writeString(self.gift_address)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.getResellStars())

def m_TL_stars__TL_starGiftUnique_layer197__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.slug = stream.readString(exception)
    self.num = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.owner_id = C['TLRPC.TL_peerUser']()
        self.owner_id.user_id = stream.readInt64(exception)
    if ((self.flags & 2) != 0):
        self.owner_name = stream.readString(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)

def m_TL_stars__TL_starGiftUnique_layer197__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer197'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    stream.writeString(self.title)
    stream.writeString(self.slug)
    stream.writeInt32(self.num)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.owner_id.user_id)
    if ((self.flags & 2) != 0):
        stream.writeString(self.owner_name)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)

def m_TL_stars__TL_starGiftUnique_layer196__readParams_0(self, stream, exception):
    self.id = stream.readInt64(exception)
    self.title = stream.readString(exception)
    self.num = stream.readInt32(exception)
    self.owner_id = C['TLRPC.TL_peerUser']()
    self.owner_id.user_id = stream.readInt64(exception)
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, exception)
    self.availability_issued = stream.readInt32(exception)
    self.availability_total = stream.readInt32(exception)

def m_TL_stars__TL_starGiftUnique_layer196__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGiftUnique_layer196'].constructor)
    stream.writeInt64(self.id)
    stream.writeString(self.title)
    stream.writeInt32(self.num)
    stream.writeInt64(self.owner_id.user_id)
    tl.Vector.serialize(stream, self.attributes)
    stream.writeInt32(self.availability_issued)
    stream.writeInt32(self.availability_total)

def m_TL_stars__TL_starGift_layer190__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.limited = ((self.flags & 1) != 0)
    self.id = stream.readInt64(exception)
    self.sticker = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.stars = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.availability_remains = stream.readInt32(exception)
        self.availability_total = stream.readInt32(exception)
    self.convert_stars = stream.readInt64(exception)
    self.sold_out = (self.limited and (self.availability_remains <= 0))

def m_TL_stars__TL_starGift_layer190__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starGift_layer190'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.limited)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.id)
    self.sticker.serializeToStream(stream)
    stream.writeInt64(self.stars)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.availability_remains)
        stream.writeInt32(self.availability_total)
    stream.writeInt64(self.convert_stars)

def m_TL_stars__StarsTransaction__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_stars.StarsTransaction'], constructor)
    return None

def init_TL_stars__StarsTransaction__amount(self):
    return C['TL_stars.StarsAmount'].ofStars(0)

def m_TL_stars__TL_starsTransaction_layer181__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starsTransaction_layer181__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer181'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)

def m_TL_stars__TL_starsTransaction_layer182__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)

def m_TL_stars__TL_starsTransaction_layer182__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer182'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)

def m_TL_stars__StarsAmount__ofStars_0(stars):
    starsAmount = C['TL_stars.TL_starsAmount']()
    starsAmount.amount = stars
    return starsAmount

def m_TL_stars__StarsAmount__equals_0(self, amount):
    if (amount is None):
        return False
    return ((self.amount == amount.amount) and (self.nanos == amount.nanos))

def m_TL_stars__StarsAmount__toDouble_0(self):
    return (self.amount + tl.fdiv(float(self.nanos), 1000000000))

def m_TL_stars__StarsAmount__positive_0(self):
    return ((self.nanos > 0) if (self.amount == 0) else (self.amount > 0))

def m_TL_stars__StarsAmount__negative_0(self):
    return ((self.nanos < 0) if (self.amount == 0) else (self.amount < 0))

def m_TL_stars__TL_starsTonAmount__getCurrency_0(self):
    return J('org.telegram.messenger.utils.tlutils.AmountUtils').Currency.TON

def m_TL_stars__TL_starsAmount__getCurrency_0(self):
    return J('org.telegram.messenger.utils.tlutils.AmountUtils').Currency.STARS

def m_TL_stars__TL_starsTransaction_layer194__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.gift = ((self.flags & 1024) != 0)
    self.reaction = ((self.flags & 2048) != 0)
    self.subscription = ((self.flags & 4096) != 0)
    self.floodskip = ((self.flags & 32768) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)
    if ((self.flags & 128) != 0):
        self.bot_payload = stream.readByteArray(exception)
    if ((self.flags & 256) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.extended_media = tl.Vector.deserialize(stream, C['TLRPC.MessageMedia'].TLdeserialize, exception)
    if ((self.flags & 4096) != 0):
        self.subscription_period = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.giveaway_post_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.stargift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.floodskip_number = stream.readInt32(exception)

def m_TL_stars__TL_starsTransaction_layer194__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer194'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.gift)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.reaction)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.subscription)
    self.flags = tl.TLObject.setFlag(self.flags, 32768, self.floodskip)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)
    if ((self.flags & 128) != 0):
        stream.writeByteArray(self.bot_payload)
    if ((self.flags & 256) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.extended_media)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.subscription_period)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.giveaway_post_id)
    if ((self.flags & 16384) != 0):
        self.stargift.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.floodskip_number)

def m_TL_stars__TL_starsTransaction_layer191__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.gift = ((self.flags & 1024) != 0)
    self.reaction = ((self.flags & 2048) != 0)
    self.subscription = ((self.flags & 4096) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)
    if ((self.flags & 128) != 0):
        self.bot_payload = stream.readByteArray(exception)
    if ((self.flags & 256) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.extended_media = tl.Vector.deserialize(stream, C['TLRPC.MessageMedia'].TLdeserialize, exception)
    if ((self.flags & 4096) != 0):
        self.subscription_period = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.giveaway_post_id = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.stargift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__TL_starsTransaction_layer191__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer191'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.gift)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.reaction)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.subscription)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)
    if ((self.flags & 128) != 0):
        stream.writeByteArray(self.bot_payload)
    if ((self.flags & 256) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.extended_media)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.subscription_period)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.giveaway_post_id)
    if ((self.flags & 16384) != 0):
        self.stargift.serializeToStream(stream)

def m_TL_stars__TL_starsTransaction_layer188__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.gift = ((self.flags & 1024) != 0)
    self.reaction = ((self.flags & 2048) != 0)
    self.subscription = ((self.flags & 4096) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)
    if ((self.flags & 128) != 0):
        self.bot_payload = stream.readByteArray(exception)
    if ((self.flags & 256) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.extended_media = tl.Vector.deserialize(stream, C['TLRPC.MessageMedia'].TLdeserialize, exception)
    if ((self.flags & 4096) != 0):
        self.subscription_period = stream.readInt32(exception)
    if ((self.flags & 8192) != 0):
        self.giveaway_post_id = stream.readInt32(exception)

def m_TL_stars__TL_starsTransaction_layer188__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer188'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.gift)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.reaction)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.subscription)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)
    if ((self.flags & 128) != 0):
        stream.writeByteArray(self.bot_payload)
    if ((self.flags & 256) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.extended_media)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.subscription_period)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.giveaway_post_id)

def m_TL_stars__TL_starsTransaction_layer186__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.gift = ((self.flags & 1024) != 0)
    self.reaction = ((self.flags & 2048) != 0)
    self.subscription = ((self.flags & 4096) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)
    if ((self.flags & 128) != 0):
        self.bot_payload = stream.readByteArray(exception)
    if ((self.flags & 256) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.extended_media = tl.Vector.deserialize(stream, C['TLRPC.MessageMedia'].TLdeserialize, exception)
    if ((self.flags & 4096) != 0):
        self.subscription_period = stream.readInt32(exception)

def m_TL_stars__TL_starsTransaction_layer186__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer186'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.gift)
    self.flags = tl.TLObject.setFlag(self.flags, 2048, self.reaction)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.subscription)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)
    if ((self.flags & 128) != 0):
        stream.writeByteArray(self.bot_payload)
    if ((self.flags & 256) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.extended_media)
    if ((self.flags & 4096) != 0):
        stream.writeInt32(self.subscription_period)

def m_TL_stars__TL_starsTransaction_layer185__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.refund = ((self.flags & 8) != 0)
    self.pending = ((self.flags & 16) != 0)
    self.failed = ((self.flags & 64) != 0)
    self.gift = ((self.flags & 1024) != 0)
    self.id = stream.readString(exception)
    self.amount = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    self.date = stream.readInt32(exception)
    self.peer = C['TL_stars.StarsTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 1) != 0):
        self.title = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.description = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.photo = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)
    if ((self.flags & 128) != 0):
        self.bot_payload = stream.readByteArray(exception)
    if ((self.flags & 256) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 512) != 0):
        self.extended_media = tl.Vector.deserialize(stream, C['TLRPC.MessageMedia'].TLdeserialize, exception)

def m_TL_stars__TL_starsTransaction_layer185__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_starsTransaction_layer185'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 8, self.refund)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 64, self.failed)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.gift)
    stream.writeInt32(self.flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount.amount)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((self.flags & 1) != 0):
        stream.writeString(self.title)
    if ((self.flags & 2) != 0):
        stream.writeString(self.description)
    if ((self.flags & 4) != 0):
        self.photo.serializeToStream(stream)
    if ((self.flags & 32) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)
    if ((self.flags & 128) != 0):
        stream.writeByteArray(self.bot_payload)
    if ((self.flags & 256) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 512) != 0):
        tl.Vector.serialize(stream, self.extended_media)

def init_TL_stars__StarsStatus__balance(self):
    return C['TL_stars.StarsAmount'].ofStars(0)

def m_TL_stars__TL_payments_starsStatus_layer194__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.balance = C['TL_stars.StarsAmount'].ofStars(stream.readInt64(exception))
    if ((self.flags & 2) != 0):
        self.subscriptions = tl.Vector.deserialize(stream, C['TL_stars.StarsSubscription'].TLdeserialize, exception)
    if ((self.flags & 4) != 0):
        self.subscriptions_next_offset = stream.readString(exception)
    if ((self.flags & 16) != 0):
        self.subscriptions_missing_balance = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.history = tl.Vector.deserialize(stream, C['TL_stars.StarsTransaction'].TLdeserialize, exception)
    if ((self.flags & 1) != 0):
        self.next_offset = stream.readString(exception)
    self.chats = tl.Vector.deserialize(stream, C['TLRPC.Chat'].TLdeserialize, exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TL_stars__TL_payments_starsStatus_layer194__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_payments_starsStatus_layer194'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.balance.amount)
    if ((self.flags & 2) != 0):
        tl.Vector.serialize(stream, self.subscriptions)
    if ((self.flags & 4) != 0):
        stream.writeString(self.subscriptions_next_offset)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.subscriptions_missing_balance)
    if ((self.flags & 8) != 0):
        tl.Vector.serialize(stream, self.history)
    if ((self.flags & 1) != 0):
        stream.writeString(self.next_offset)
    tl.Vector.serialize(stream, self.chats)
    tl.Vector.serialize(stream, self.users)

def m_TL_stars__TL_payments_getStarsStatus__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_payments_getStarsStatus'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.ton)
    stream.writeInt32(flags)
    self.peer.serializeToStream(stream)

def m_TL_stars__StarGiftAttribute__getRarityPermille_0(self):
    if isinstance(self.rarity, C['TL_stars.TL_starGiftAttributeRarity']):
        return (tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille
    return 0

def m_TL_stars__starGiftAttributeModel__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.crafted = ((self.flags & 1) != 0)
    self.name = stream.readString(exception)
    self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.rarity = C['TL_stars.StarGiftAttributeRarity'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__starGiftAttributeModel_layer221__readParams_0(self, stream, exception):
    self.name = stream.readString(exception)
    self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.rarity = C['TL_stars.TL_starGiftAttributeRarity']()
    (tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille = stream.readInt32(exception)

def m_TL_stars__starGiftAttributeModel_layer221__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.starGiftAttributeModel_layer221'].constructor)
    stream.writeString(self.name)
    self.document.serializeToStream(stream)
    if isinstance(self.rarity, C['TL_stars.TL_starGiftAttributeRarity']):
        stream.writeInt32((tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille)
    else:
        stream.writeInt32(0)

def m_TL_stars__starGiftAttributePattern_layer221__readParams_0(self, stream, exception):
    self.name = stream.readString(exception)
    self.document = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.rarity = C['TL_stars.TL_starGiftAttributeRarity']()
    (tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille = stream.readInt32(exception)

def m_TL_stars__starGiftAttributePattern_layer221__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.starGiftAttributePattern_layer221'].constructor)
    stream.writeString(self.name)
    self.document.serializeToStream(stream)
    if isinstance(self.rarity, C['TL_stars.TL_starGiftAttributeRarity']):
        stream.writeInt32((tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille)
    else:
        stream.writeInt32(0)

def m_TL_stars__starGiftAttributeBackdrop_layer221__readParams_0(self, stream, exception):
    self.name = stream.readString(exception)
    self.backdrop_id = stream.readInt32(exception)
    self.center_color = stream.readInt32(exception)
    self.edge_color = stream.readInt32(exception)
    self.pattern_color = stream.readInt32(exception)
    self.text_color = stream.readInt32(exception)
    self.rarity = C['TL_stars.TL_starGiftAttributeRarity']()
    (tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille = stream.readInt32(exception)

def m_TL_stars__starGiftAttributeBackdrop_layer221__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.starGiftAttributeBackdrop_layer221'].constructor)
    stream.writeString(self.name)
    stream.writeInt32(self.backdrop_id)
    stream.writeInt32(self.center_color)
    stream.writeInt32(self.edge_color)
    stream.writeInt32(self.pattern_color)
    stream.writeInt32(self.text_color)
    if isinstance(self.rarity, C['TL_stars.TL_starGiftAttributeRarity']):
        stream.writeInt32((tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille)
    else:
        stream.writeInt32(0)

def m_TL_stars__starGiftAttributeBackdrop_layer202__readParams_0(self, stream, exception):
    self.name = stream.readString(exception)
    self.center_color = stream.readInt32(exception)
    self.edge_color = stream.readInt32(exception)
    self.pattern_color = stream.readInt32(exception)
    self.text_color = stream.readInt32(exception)
    self.rarity = C['TL_stars.TL_starGiftAttributeRarity']()
    (tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille = stream.readInt32(exception)

def m_TL_stars__starGiftAttributeBackdrop_layer202__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.starGiftAttributeBackdrop_layer202'].constructor)
    stream.writeString(self.name)
    stream.writeInt32(self.center_color)
    stream.writeInt32(self.edge_color)
    stream.writeInt32(self.pattern_color)
    stream.writeInt32(self.text_color)
    if isinstance(self.rarity, C['TL_stars.TL_starGiftAttributeRarity']):
        stream.writeInt32((tl.checked_cast(C['TL_stars.TL_starGiftAttributeRarity'], self.rarity)).permille)
    else:
        stream.writeInt32(0)

def m_TL_stars__starGiftAttributeOriginalDetails_layer197__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 1) != 0):
        self.sender_id = C['TLRPC.TL_peerUser']()
        self.sender_id.user_id = stream.readInt64(exception)
    self.recipient_id = C['TLRPC.TL_peerUser']()
    self.recipient_id.user_id = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stars__starGiftAttributeOriginalDetails_layer197__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.starGiftAttributeOriginalDetails_layer197'].constructor)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt64(self.sender_id.user_id)
    stream.writeInt64(self.recipient_id.user_id)
    stream.writeInt32(self.date)
    if ((self.flags & 2) != 0):
        self.message.serializeToStream(stream)

def m_TL_stars__TL_savedStarGift_layer221_2__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.name_hidden = ((self.flags & 1) != 0)
    self.unsaved = ((self.flags & 32) != 0)
    self.refunded = ((self.flags & 512) != 0)
    self.can_upgrade = ((self.flags & 1024) != 0)
    self.pinned_to_top = ((self.flags & 4096) != 0)
    self.upgrade_separate = ((self.flags & 131072) != 0)
    if ((self.flags & 2) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.gift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.message = C['TLRPC.TL_textWithEntities'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 2048) != 0):
        self.saved_id = stream.readInt64(exception)
    if ((self.flags & 16) != 0):
        self.convert_stars = stream.readInt64(exception)
    if ((self.flags & 64) != 0):
        self.upgrade_stars = stream.readInt64(exception)
    if ((self.flags & 128) != 0):
        self.can_export_at = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.transfer_stars = stream.readInt64(exception)
    if ((self.flags & 8192) != 0):
        self.can_transfer_at = stream.readInt32(exception)
    if ((self.flags & 16384) != 0):
        self.can_resell_at = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.collection_id = tl.Vector.deserializeInt(stream, exception)
    if ((self.flags & 65536) != 0):
        self.prepaid_upgrade_hash = stream.readString(exception)
    if ((self.flags & 262144) != 0):
        self.drop_original_details_stars = stream.readInt64(exception)
    if ((self.flags & 524288) != 0):
        self.gift_num = stream.readInt32(exception)
    if ((self.flags & 1048576) != 0):
        self.can_craft_at = stream.readInt32(exception)
        stream.readInt32(exception)

def m_TL_stars__TL_savedStarGift_layer221_2__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.TL_savedStarGift_layer221_2'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.name_hidden)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.unsaved)
    self.flags = tl.TLObject.setFlag(self.flags, 512, self.refunded)
    self.flags = tl.TLObject.setFlag(self.flags, 1024, self.can_upgrade)
    self.flags = tl.TLObject.setFlag(self.flags, 4096, self.pinned_to_top)
    self.flags = tl.TLObject.setFlag(self.flags, 131072, self.upgrade_separate)
    stream.writeInt32(self.flags)
    if ((self.flags & 2) != 0):
        self.from_id.serializeToStream(stream)
    stream.writeInt32(self.date)
    self.gift.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.message.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.msg_id)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.saved_id)
    if ((self.flags & 16) != 0):
        stream.writeInt64(self.convert_stars)
    if ((self.flags & 64) != 0):
        stream.writeInt64(self.upgrade_stars)
    if ((self.flags & 128) != 0):
        stream.writeInt32(self.can_export_at)
    if ((self.flags & 256) != 0):
        stream.writeInt64(self.transfer_stars)
    if ((self.flags & 8192) != 0):
        stream.writeInt32(self.can_transfer_at)
    if ((self.flags & 16384) != 0):
        stream.writeInt32(self.can_resell_at)
    if ((self.flags & 32768) != 0):
        tl.Vector.serializeInt(stream, self.collection_id)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.prepaid_upgrade_hash)
    if ((self.flags & 262144) != 0):
        stream.writeInt64(self.drop_original_details_stars)
    if ((self.flags & 524288) != 0):
        stream.writeInt32(self.gift_num)
    if ((self.flags & 1048576) != 0):
        stream.writeInt32(self.can_craft_at)
        stream.writeInt32(0)

def m_TL_stars__displayStarGift__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stars.displayStarGift'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, (self.peer is not None))
    stream.writeInt32(self.flags)
    if (self.peer is not None):
        self.peer.serializeToStream(stream)
    stream.writeString(self.slug)

def m_TL_stars__PaidReactionPrivacy__getDialogId_0(self):
    if isinstance(self, C['TL_stars.paidReactionPrivacyDefault']):
        return 0
    if isinstance(self, C['TL_stars.paidReactionPrivacyAnonymous']):
        return J('org.telegram.messenger.UserObject').ANONYMOUS
    if isinstance(self, C['TL_stars.paidReactionPrivacyPeer']):
        return J('org.telegram.messenger.DialogObject').getPeerDialogId(self.peer)
    return 0

def m_TL_stars__TL_starGiftCollection__TLdeserialize_0(stream, constructor, exception):
    result = None
    if (constructor == C['TL_stars.TL_starGiftCollection'].constructor):
        result = C['TL_stars.TL_starGiftCollection']()
    return tl.TLObject.TLdeserialize(C['TL_stars.TL_starGiftCollection'].__javaclass__, result, stream, constructor, exception)

def m_TL_stars__UniqueStarGiftValueInfo__TLdeserialize_0(stream, constructor, exception):
    result = None
    if (constructor == C['TL_stars.UniqueStarGiftValueInfo'].constructor):
        result = C['TL_stars.UniqueStarGiftValueInfo']()
    return tl.TLObject.TLdeserialize(C['TL_stars.UniqueStarGiftValueInfo'].__javaclass__, result, stream, constructor, exception)

def m_TL_stars__StarGiftAuctionState__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_stars.StarGiftAuctionState'], constructor)
    return None

def m_TL_stars__InputStarGiftAuction__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_stars.InputStarGiftAuction'], constructor)
    return None

def m_TL_stars__starGiftUpgradeAttributes__readParams_0(self, stream, exception):
    self.attributes = tl.Vector.deserialize(stream, C['TL_stars.StarGiftAttribute'].TLdeserialize, False)

def m_TL_stars__StarGiftAttributeRarity__fromConstructor_0(constructor):
    return tl.instantiate(C['TL_stars.StarGiftAttributeRarity'], constructor)
    return None

def m_TL_stats__TL_broadcastRevenueTransactionWithdrawal__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.pending = ((self.flags & 1) != 0)
    self.failed = ((self.flags & 4) != 0)
    self.amount = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.provider = stream.readString(exception)
    if ((self.flags & 2) != 0):
        self.transaction_date = stream.readInt32(exception)
        self.transaction_url = stream.readString(exception)

def m_TL_stats__TL_broadcastRevenueTransactionWithdrawal__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stats.TL_broadcastRevenueTransactionWithdrawal'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.pending)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.failed)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.amount)
    stream.writeInt32(self.date)
    stream.writeString(self.provider)
    if ((self.flags & 2) != 0):
        stream.writeInt32(self.transaction_date)
        stream.writeString(self.transaction_url)

def m_TL_stories__TL_peerStories_layer162__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    user_id = stream.readInt64(exception)
    self.peer = C['TLRPC.TL_peerUser']()
    self.peer.user_id = user_id
    if ((self.flags & 1) != 0):
        self.max_read_id = stream.readInt32(exception)
    self.stories = tl.Vector.deserialize(stream, C['TL_stories.StoryItem'].TLdeserialize, exception)

def m_TL_stories__TL_peerStories_layer162__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stories.TL_peerStories_layer162'].constructor)
    stream.writeInt32(self.flags)
    stream.writeInt64(self.peer.user_id)
    if ((self.flags & 1) != 0):
        stream.writeInt32(self.max_read_id)
    tl.Vector.serialize(stream, self.stories)

def m_TL_stories__TL_storyAlbum__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.album_id = stream.readInt32(exception)
    self.title = stream.readString(exception)
    if ((flags & 1) != 0):
        self.icon_photo = C['TLRPC.Photo'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 2) != 0):
        self.icon_video = C['TLRPC.Document'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_stories__TL_storyAlbum__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stories.TL_storyAlbum'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.icon_photo is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.icon_video is not None))
    stream.writeInt32(flags)
    stream.writeInt32(self.album_id)
    stream.writeString(self.title)
    if ((flags & 1) != 0):
        self.icon_photo.serializeToStream(stream)
    if ((flags & 2) != 0):
        self.icon_video.serializeToStream(stream)

def m_TL_stories__TL_geoPointAddress__toString_0(self):
    return jstr(jstr(jstr(jstr(jstr(jstr('geo{country=') + jstr(self.country_iso2)) + jstr(', ')) + jstr(((jstr(jstr('state=') + jstr(self.state)) + jstr(', ') if (self.state is not None) else '')))) + jstr(((jstr(jstr('city=') + jstr(self.city)) + jstr(', ') if (self.city is not None) else '')))) + jstr(((jstr('street=') + jstr(self.street) if (self.street is not None) else '')))) + jstr('}')

def m_TL_stories__TL_storyReactionPublicRepost__readParams_0(self, stream, exception):
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.story = C['TL_stories.StoryItem'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if (self.story is not None):
        self.story.dialogId = J('org.telegram.messenger.DialogObject').getPeerDialogId(self.peer_id)

def m_TL_stories__TL_updateAlbum__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_stories.TL_updateAlbum'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.title is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.delete_stories is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.add_stories is not None))
    flags = tl.TLObject.setFlag(flags, 8, (self.order is not None))
    stream.writeInt32(flags)
    self.peer.serializeToStream(stream)
    stream.writeInt32(self.album_id)
    if ((flags & 1) != 0):
        stream.writeString(self.title)
    if ((flags & 2) != 0):
        tl.Vector.serializeInt(stream, self.delete_stories)
    if ((flags & 4) != 0):
        tl.Vector.serializeInt(stream, self.add_stories)
    if ((flags & 8) != 0):
        tl.Vector.serializeInt(stream, self.order)

def m_TL_toncenter__performApiRequest__serializeToStream_0(self, stream):
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.post)
    flags = tl.TLObject.setFlag(flags, 2, (self.query is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.payload is not None))
    stream.writeInt32(C['TL_toncenter.performApiRequest'].constructor)
    stream.writeInt32(flags)
    stream.writeString(self.endpoint)
    if (self.query is not None):
        stream.writeString(self.query)
    if (self.payload is not None):
        stream.writeString(self.payload)

def m_TL_toncenter__onrampAvailability__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.allowed = ((self.flags & 1) != 0)
    self.buy_allowed = ((self.flags & 2) != 0)
    self.country_code = stream.readString(exception)
    if ((self.flags & 4) != 0):
        self.state = stream.readString(exception)
    self.methods = tl.Vector.deserialize(stream, C['TL_toncenter.onrampMethodAvailability'].TLdeserialize, exception)

def m_TL_toncenter__onrampAvailability__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_toncenter.onrampAvailability'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, self.allowed)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.buy_allowed)
    self.flags = tl.TLObject.setFlag(self.flags, 4, (self.state is not None))
    stream.writeInt32(self.flags)
    stream.writeString(self.country_code)
    if (self.state is not None):
        stream.writeString(self.state)
    tl.Vector.serialize(stream, self.methods)

def m_TL_toncenter__onrampBaseCurrencies__readParams_0(self, stream, exception):
    self.currencies = tl.Vector.deserializeString(stream, exception)

def m_TL_toncenter__onrampBaseCurrencies__serializeToStream_0(self, stream):
    tl.Vector.serializeString(stream, self.currencies)

def m_TL_toncenter__onrampBaseCurrencies__TLdeserialize_0(stream, constructor, exception):
    if (constructor != 0x1cb5c415):
        return tl.TLObject.TLdeserialize(C['TL_toncenter.onrampBaseCurrencies'].__javaclass__, None, stream, constructor, exception)
    result = C['TL_toncenter.onrampBaseCurrencies']()
    result.readParams(stream, exception)
    return result

def m_TL_toncenter__getOnrampProviders__serializeToStream_0(self, stream):
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.crypto_currency is not None))
    stream.writeInt32(C['TL_toncenter.getOnrampProviders'].constructor)
    stream.writeInt32(flags)
    if (self.crypto_currency is not None):
        stream.writeString(self.crypto_currency)

def m_TL_toncenter__getOnrampAvailability__serializeToStream_0(self, stream):
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.base_currency is not None))
    stream.writeInt32(C['TL_toncenter.getOnrampAvailability'].constructor)
    stream.writeInt32(flags)
    stream.writeString(self.provider)
    stream.writeString(self.crypto_currency)
    if (self.base_currency is not None):
        stream.writeString(self.base_currency)

def m_TL_toncenter__getOnrampLimits__serializeToStream_0(self, stream):
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.payment_method is not None))
    stream.writeInt32(C['TL_toncenter.getOnrampLimits'].constructor)
    stream.writeInt32(flags)
    stream.writeString(self.provider)
    stream.writeString(self.crypto_currency)
    stream.writeString(self.base_currency)
    if (self.payment_method is not None):
        stream.writeString(self.payment_method)

def m_TL_toncenter__getOnrampQuote__serializeToStream_0(self, stream):
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.base_amount is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.crypto_amount is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.payment_method is not None))
    stream.writeInt32(C['TL_toncenter.getOnrampQuote'].constructor)
    stream.writeInt32(flags)
    stream.writeString(self.provider)
    stream.writeString(self.crypto_currency)
    stream.writeString(self.base_currency)
    if (self.base_amount is not None):
        stream.writeString(self.base_amount)
    if (self.crypto_amount is not None):
        stream.writeString(self.crypto_amount)
    if (self.payment_method is not None):
        stream.writeString(self.payment_method)

def m_TL_toncenter__createOnrampSession__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_toncenter.createOnrampSession'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.payment_method is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.base_currency is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.base_amount is not None))
    flags = tl.TLObject.setFlag(flags, 8, (self.memo is not None))
    flags = tl.TLObject.setFlag(flags, 16, (self.theme is not None))
    flags = tl.TLObject.setFlag(flags, 32, (self.success_return_url is not None))
    flags = tl.TLObject.setFlag(flags, 64, (self.fail_return_url is not None))
    flags = tl.TLObject.setFlag(flags, 128, (self.crypto_amount is not None))
    stream.writeInt32(flags)
    stream.writeString(self.provider)
    stream.writeString(self.crypto_currency)
    stream.writeString(self.address)
    if (self.payment_method is not None):
        stream.writeString(self.payment_method)
    if (self.base_currency is not None):
        stream.writeString(self.base_currency)
    if (self.base_amount is not None):
        stream.writeString(self.base_amount)
    if (self.memo is not None):
        stream.writeString(self.memo)
    if (self.theme is not None):
        stream.writeString(self.theme)
    if (self.success_return_url is not None):
        stream.writeString(self.success_return_url)
    if (self.fail_return_url is not None):
        stream.writeString(self.fail_return_url)
    if (self.crypto_amount is not None):
        stream.writeString(self.crypto_amount)

def m_TL_update__TL_updateGroupCallChainBlocks__readParams_0(self, stream, exception):
    self.call = C['TLRPC.InputGroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.sub_chain_id = stream.readInt32(exception)
    self.blocks = tl.Vector.deserializeByteArray(stream, exception)
    self.next_offset = stream.readInt32(exception)

def m_TL_update__TL_updateStarGiftCraftFail__readParams_0(self, stream, exception):
    C['TLRPC.Update'].readParams(self, stream, exception)

def m_TL_update__TL_updateMessagePoll__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    if ((self.flags & 2) != 0):
        self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
        self.msg_id = stream.readInt32(exception)
    if ((self.flags & 4) != 0):
        self.top_msg_id = stream.readInt32(exception)
    self.poll_id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.poll = C['TLRPC.Poll'].TLdeserialize(stream, exception)
    self.results = C['TLRPC.PollResults'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_update__TL_updatePinnedForumTopic__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.pinned = ((flags & 1) != 0)
    self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.topic_id = stream.readInt32(exception)

def m_TL_update__TL_updatePinnedForumTopic__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_update.TL_updatePinnedForumTopic'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.pinned)
    stream.writeInt32(flags)
    self.peer.serializeToStream(stream)
    stream.writeInt32(self.topic_id)

def m_TL_update__TL_updateGroupCall_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.live_story = ((self.flags & 4) != 0)
    if ((self.flags & 1) != 0):
        chat_id = stream.readInt64(exception)
        self.peer = C['TLRPC.TL_peerChannel']()
        self.peer.channel_id = tl.int64(-chat_id)
    self.call = C['TLRPC.GroupCall'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_update__TL_updateGroupCall_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_update.TL_updateGroupCall_layer216'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 4, self.live_story)
    stream.writeInt32(self.flags)
    if ((self.flags & 1) != 0):
        stream.writeInt64(tl.int32(-J('org.telegram.messenger.DialogObject').getPeerDialogId(self.peer)))
    self.call.serializeToStream(stream)

def m_TL_update__TL_updateEphemeralBotCallbackQuery__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.query_id = stream.readInt64(exception)
    self.user_id = stream.readInt64(exception)
    if ((self.flags & 1) != 0):
        self.peer = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.msg_id = stream.readInt32(exception)
    self.data = stream.readByteArray(exception)
    if ((self.flags & 2) != 0):
        self.chat_instance = stream.readInt64(exception)
    self.message = C['TL_ephemeral.EphemeralMessage'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_update__TL_updateEphemeralBotCallbackQuery__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_update.TL_updateEphemeralBotCallbackQuery'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 1, (self.peer is not None))
    self.flags = tl.TLObject.setFlag(self.flags, 2, (self.chat_instance != 0))
    stream.writeInt32(self.flags)
    stream.writeInt64(self.query_id)
    stream.writeInt64(self.user_id)
    if ((self.flags & 1) != 0):
        self.peer.serializeToStream(stream)
    stream.writeInt32(self.msg_id)
    stream.writeByteArray(self.data)
    if ((self.flags & 2) != 0):
        stream.writeInt64(self.chat_instance)
    self.message.serializeToStream(stream)

def m_TL_update__TL_updateSentWalletTransaction__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.gasless = (((flags & 1)) != 0)
    self.msg_hash = stream.readString(exception)
    if (((flags & 2)) != 0):
        self.transaction = C['TL_wallet.walletTransaction'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_update__TL_updateSentWalletTransaction__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_update.TL_updateSentWalletTransaction'].constructor)
    stream.writeInt32((((1 if self.gasless else 0)) | ((2 if (self.transaction is not None) else 0))))
    stream.writeString(self.msg_hash)
    if (self.transaction is not None):
        self.transaction.serializeToStream(stream)

def m_TL_update__TL_updateWalletGaslessInfo__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.available = (((flags & 1)) != 0)
    self.left = stream.readInt32(exception)
    self.reset_at = stream.readInt32(exception)
    self.min_amount = stream.readInt64(exception)
    self.relayer_address = stream.readString(exception)

def m_TL_update__TL_updateWalletGaslessInfo__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_update.TL_updateWalletGaslessInfo'].constructor)
    flags = 0
    flags = (1 if self.available else 0)
    stream.writeInt32(flags)
    stream.writeInt32(self.left)
    stream.writeInt32(self.reset_at)
    stream.writeInt64(self.min_amount)
    stream.writeString(self.relayer_address)

def m_TL_wallet__TL_walletStateEmpty__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.creating = ((flags & 1) != 0)

def m_TL_wallet__TL_walletStateEmpty__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.TL_walletStateEmpty'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.creating)
    stream.writeInt32(flags)

def m_TL_wallet__TL_walletState__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.backup_enabled = ((flags & 1) != 0)
    self.can_export_phrase = ((flags & 2) != 0)
    self.can_enable_backup = ((flags & 4) != 0)
    self.address = stream.readString(exception)
    self.public_key = stream.readByteArray(exception)
    self.balance = stream.readInt64(exception)

def m_TL_wallet__TL_walletState__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.TL_walletState'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.backup_enabled)
    flags = tl.TLObject.setFlag(flags, 2, self.can_export_phrase)
    flags = tl.TLObject.setFlag(flags, 4, self.can_enable_backup)
    stream.writeInt32(flags)
    stream.writeString(self.address)
    stream.writeByteArray(self.public_key)
    stream.writeInt64(self.balance)

def m_TL_wallet__walletUserAddress__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    if ((flags & 1) != 0):
        self.user_id = stream.readInt64(exception)
    self.address = stream.readString(exception)
    self.public_key = stream.readByteArray(exception)

def m_TL_wallet__walletUserAddress__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletUserAddress'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.user_id != 0))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        stream.writeInt64(self.user_id)
    stream.writeString(self.address)
    stream.writeByteArray(self.public_key)

def m_TL_wallet__WalletTransactionPeer__equals_0(self, obj):
    if (not (isinstance(obj, C['TL_wallet.WalletTransactionPeer']))):
        return False
    peer = tl.checked_cast(C['TL_wallet.WalletTransactionPeer'], obj)
    if isinstance(peer, C['TL_wallet.walletTransactionPeerUser']):
        if (not (isinstance(self, C['TL_wallet.walletTransactionPeerUser']))):
            return False
        a = tl.checked_cast(C['TL_wallet.walletTransactionPeerUser'], self)
        b = tl.checked_cast(C['TL_wallet.walletTransactionPeerUser'], peer)
        return ((a.user_id == b.user_id) and J('android.text.TextUtils').equals(a.address, b.address))
    elif isinstance(peer, C['TL_wallet.walletTransactionPeerChannel']):
        if (not (isinstance(self, C['TL_wallet.walletTransactionPeerChannel']))):
            return False
        a = tl.checked_cast(C['TL_wallet.walletTransactionPeerChannel'], self)
        b = tl.checked_cast(C['TL_wallet.walletTransactionPeerChannel'], peer)
        return ((a.channel_id == b.channel_id) and J('android.text.TextUtils').equals(a.address, b.address))
    elif isinstance(peer, C['TL_wallet.walletTransactionPeerAddress']):
        if (not (isinstance(self, C['TL_wallet.walletTransactionPeerAddress']))):
            return False
        a = tl.checked_cast(C['TL_wallet.walletTransactionPeerAddress'], self)
        b = tl.checked_cast(C['TL_wallet.walletTransactionPeerAddress'], peer)
        return J('android.text.TextUtils').equals(a.address, b.address)
    elif isinstance(peer, C['TL_wallet.walletTransactionPeerTelegramGift']):
        if (not (isinstance(self, C['TL_wallet.walletTransactionPeerTelegramGift']))):
            return False
        return ((tl.checked_cast(C['TL_wallet.walletTransactionPeerTelegramGift'], self)).own_profile == (tl.checked_cast(C['TL_wallet.walletTransactionPeerTelegramGift'], peer)).own_profile)
    elif isinstance(peer, C['TL_wallet.walletTransactionPeerUnsupported']):
        return isinstance(self, C['TL_wallet.walletTransactionPeerUnsupported'])
    return False

def m_TL_wallet__walletTransactionPeerUser__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.user_id = stream.readInt64(exception)
    self.address = stream.readString(exception)
    if ((flags & 1) != 0):
        self.domain = stream.readString(exception)

def m_TL_wallet__walletTransactionPeerUser__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactionPeerUser'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.domain is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.user_id)
    stream.writeString(self.address)
    if ((flags & 1) != 0):
        stream.writeString(self.domain)

def m_TL_wallet__walletTransactionPeerChannel__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.channel_id = stream.readInt64(exception)
    self.address = stream.readString(exception)
    if ((flags & 1) != 0):
        self.domain = stream.readString(exception)

def m_TL_wallet__walletTransactionPeerChannel__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactionPeerChannel'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.domain is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.channel_id)
    stream.writeString(self.address)
    if ((flags & 1) != 0):
        stream.writeString(self.domain)

def m_TL_wallet__walletTransactionPeerAddress__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.address = stream.readString(exception)
    if ((flags & 1) != 0):
        self.domain = stream.readString(exception)

def m_TL_wallet__walletTransactionPeerAddress__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactionPeerAddress'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.domain is not None))
    stream.writeInt32(flags)
    stream.writeString(self.address)
    if ((flags & 1) != 0):
        stream.writeString(self.domain)

def m_TL_wallet__walletTransactionPeerOnramp__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.address = stream.readString(exception)
    if ((flags & 1) != 0):
        self.domain = stream.readString(exception)
    self.provider_name = stream.readString(exception)

def m_TL_wallet__walletTransactionPeerOnramp__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactionPeerOnramp'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.domain is not None))
    stream.writeInt32(flags)
    stream.writeString(self.address)
    if ((flags & 1) != 0):
        stream.writeString(self.domain)
    stream.writeString(self.provider_name)

def m_TL_wallet__walletTransactionPeerTelegramGift__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.own_profile = ((flags & 1) != 0)

def m_TL_wallet__walletTransactionPeerTelegramGift__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactionPeerTelegramGift'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.own_profile)
    stream.writeInt32(flags)

def m_TL_wallet__walletTransaction__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.incoming = ((flags & 1) != 0)
    self.gasless = ((flags & 2) != 0)
    self.failed = ((flags & 4) != 0)
    self.key_change = ((flags & 32) != 0)
    self.comment_encrypted = ((flags & 64) != 0)
    self.id = stream.readString(exception)
    self.amount = stream.readInt64(exception)
    self.fee = stream.readInt64(exception)
    self.date = stream.readInt32(exception)
    self.peer = C['TL_wallet.WalletTransactionPeer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 8) != 0):
        self.comment = stream.readString(exception)
    if ((flags & 16) != 0):
        self.tx_hash = stream.readString(exception)
    if ((flags & 128) != 0):
        self.nft = C['TL_wallet.nftItem'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_wallet__walletTransaction__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransaction'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.incoming)
    flags = tl.TLObject.setFlag(flags, 2, self.gasless)
    flags = tl.TLObject.setFlag(flags, 4, self.failed)
    flags = tl.TLObject.setFlag(flags, 8, (self.comment is not None))
    flags = tl.TLObject.setFlag(flags, 16, (self.tx_hash is not None))
    flags = tl.TLObject.setFlag(flags, 32, self.key_change)
    flags = tl.TLObject.setFlag(flags, 64, self.comment_encrypted)
    flags = tl.TLObject.setFlag(flags, 128, (self.nft is not None))
    stream.writeInt32(flags)
    stream.writeString(self.id)
    stream.writeInt64(self.amount)
    stream.writeInt64(self.fee)
    stream.writeInt32(self.date)
    self.peer.serializeToStream(stream)
    if ((flags & 8) != 0):
        stream.writeString(self.comment)
    if ((flags & 16) != 0):
        stream.writeString(self.tx_hash)
    if ((flags & 128) != 0):
        self.nft.serializeToStream(stream)

def m_TL_wallet__walletTransaction__equals_0(self, obj):
    if (self is obj):
        return True
    if (not (isinstance(obj, C['TL_wallet.walletTransaction']))):
        return False
    t = tl.checked_cast(C['TL_wallet.walletTransaction'], obj)
    return ((((((((((((((((((((((J('android.text.TextUtils').equals(self.id, t.id) and (self.incoming == t.incoming)) and (self.pending == t.pending)) and (self.key_change == t.key_change)) and (self.failed == t.failed)) and (self.amount == t.amount)) and (self.fee == t.fee)) and (self.date == t.date)) and C['TL_wallet.walletTransaction'].peerEquals(self.peer, t.peer)) and (self.comment_encrypted == t.comment_encrypted)) and (self.comment_encrypted_preparing == t.comment_encrypted_preparing)) and J('android.text.TextUtils').equals(self.comment, t.comment)) and J('android.text.TextUtils').equals(self.tx_hash, t.tx_hash)) and jequals(self.nft, t.nft)) and (self.preview == t.preview)) and (self.feeUnknown == t.feeUnknown)) and jequals(self.traceFeesNanograms, t.traceFeesNanograms)) and (self.validUntil == t.validUntil)) and (self.traceSucceeded == t.traceSucceeded)) and (self.traceIncomplete == t.traceIncomplete)) and jequals(self.operationId, t.operationId)) and jequals(self.messageHash, t.messageHash)) and (self.phase is t.phase))

def m_TL_wallet__walletTransaction__peerEquals_0(a, b):
    return ((a is b) or ((((a is not None) and (b is not None)) and a.equals(b))))

def m_TL_wallet__walletTransaction__set_0(self, t):
    if ((((((((((((((((((((((self.incoming != t.incoming) or (self.pending != t.pending)) or (self.key_change != t.key_change)) or (self.failed != t.failed)) or (self.amount != t.amount)) or (self.fee != t.fee)) or (self.date != t.date)) or (not C['TL_wallet.walletTransaction'].peerEquals(self.peer, t.peer))) or (self.comment_encrypted != t.comment_encrypted)) or (self.comment_encrypted_preparing != t.comment_encrypted_preparing)) or (not J('android.text.TextUtils').equals(self.comment, t.comment))) or (not J('android.text.TextUtils').equals(self.tx_hash, t.tx_hash))) or (not jequals(self.nft, t.nft))) or (self.preview != t.preview)) or (self.feeUnknown != t.feeUnknown)) or (not J('android.text.TextUtils').equals(self.traceFeesNanograms, t.traceFeesNanograms))) or (self.validUntil != t.validUntil)) or (self.traceSucceeded != t.traceSucceeded)) or (self.traceIncomplete != t.traceIncomplete)) or (not J('android.text.TextUtils').equals(self.operationId, t.operationId))) or (not J('android.text.TextUtils').equals(self.messageHash, t.messageHash))) or (self.phase is not t.phase)):
        self.incoming = t.incoming
        self.pending = t.pending
        self.key_change = t.key_change
        self.failed = t.failed
        self.amount = t.amount
        self.fee = t.fee
        self.date = t.date
        self.peer = t.peer
        self.comment_encrypted = t.comment_encrypted
        self.comment_encrypted_preparing = t.comment_encrypted_preparing
        self.comment = t.comment
        self.tx_hash = t.tx_hash
        self.nft = t.nft
        self.preview = t.preview
        self.feeUnknown = t.feeUnknown
        self.traceFeesNanograms = t.traceFeesNanograms
        self.validUntil = t.validUntil
        self.traceSucceeded = t.traceSucceeded
        self.traceIncomplete = t.traceIncomplete
        self.operationId = t.operationId
        self.messageHash = t.messageHash
        self.phase = t.phase
        return True
    return False

def m_TL_wallet__walletTransactions__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.balance = stream.readInt64(exception)
    self.transactions = tl.Vector.deserialize(stream, C['TL_wallet.walletTransaction'].TLdeserialize, exception)
    if ((flags & 1) != 0):
        self.next_offset = stream.readString(exception)
    self.chats = tl.Vector.deserialize(stream, C['TLRPC.Chat'].TLdeserialize, exception)
    self.users = tl.Vector.deserialize(stream, C['TLRPC.User'].TLdeserialize, exception)

def m_TL_wallet__walletTransactions__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.walletTransactions'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.next_offset is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.balance)
    tl.Vector.serialize(stream, self.transactions)
    if ((flags & 1) != 0):
        stream.writeString(self.next_offset)
    tl.Vector.serialize(stream, self.chats)
    tl.Vector.serialize(stream, self.users)

def m_TL_wallet__inputWalletImported__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.public_key = stream.readByteArray(exception)
    if ((flags & 1) != 0):
        self.anchor_public_key = stream.readByteArray(exception)
    self.proof = C['TL_wallet.walletOwnershipProof'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_wallet__inputWalletImported__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.inputWalletImported'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.anchor_public_key is not None))
    stream.writeInt32(flags)
    stream.writeByteArray(self.public_key)
    if ((flags & 1) != 0):
        stream.writeByteArray(self.anchor_public_key)
    self.proof.serializeToStream(stream)

def m_TL_wallet__getUserAddresses__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.getUserAddresses'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.force)
    stream.writeInt32(flags)
    tl.Vector.serialize(stream, self.id)
    tl.Vector.serializeString(stream, self.addresses)

def m_TL_wallet__getTransactions__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.getTransactions'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.inbound)
    flags = tl.TLObject.setFlag(flags, 2, self.outbound)
    stream.writeInt32(flags)
    stream.writeString(self.offset)
    stream.writeInt32(self.limit)

def m_TL_wallet__exportSecretPhrase__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.exportSecretPhrase'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.password is not None))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        self.password.serializeToStream(stream)

def m_TL_wallet__replaceWallet__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.replaceWallet'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.password is not None))
    stream.writeInt32(flags)
    self.wallet.serializeToStream(stream)
    if ((flags & 1) != 0):
        self.password.serializeToStream(stream)

def m_TL_wallet__disableBackup__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.disableBackup'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.password is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.new_public_key is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.proof is not None))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        self.password.serializeToStream(stream)
    if ((flags & 2) != 0):
        stream.writeByteArray(self.new_public_key)
    if ((flags & 4) != 0):
        self.proof.serializeToStream(stream)

def m_TL_wallet__enableBackup__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.enableBackup'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 2, (self.new_public_key is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.proof is not None))
    stream.writeInt32(flags)
    tl.Vector.serializeByteArray(stream, self.parts)
    if ((flags & 2) != 0):
        stream.writeByteArray(self.new_public_key)
    if ((flags & 4) != 0):
        self.proof.serializeToStream(stream)

def m_TL_wallet__sendTransfer__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.sendTransfer'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.data_gasless is not None))
    stream.writeInt32(flags)
    stream.writeByteArray(self.data_normal)
    if ((flags & 1) != 0):
        stream.writeByteArray(self.data_gasless)
    self.user_id.serializeToStream(stream)
    stream.writeInt64(self.random_id)

def m_TL_wallet__existingBalance__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.has_balance = ((flags & 1) != 0)
    self.url = stream.readString(exception)

def m_TL_wallet__existingBalance__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.existingBalance'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.has_balance)
    stream.writeInt32(flags)
    stream.writeString(self.url)

def m_TL_wallet__tonConnectManifest__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.url = stream.readString(exception)
    self.name = stream.readString(exception)
    if ((flags & 1) != 0):
        self.icon = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_wallet__tonConnectManifest__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectManifest'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.icon is not None))
    stream.writeInt32(flags)
    stream.writeString(self.url)
    stream.writeString(self.name)
    if ((flags & 1) != 0):
        self.icon.serializeToStream(stream)

def m_TL_wallet__tonConnectSession__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.pending = ((flags & 1) != 0)
    self.closing = ((flags & 2) != 0)
    self.closed = ((flags & 4) != 0)
    self.id = stream.readInt64(exception)
    self.dapp_client_id = stream.readString(exception)
    if ((flags & 8) != 0):
        self.client_id = stream.readString(exception)
    self.nonce = stream.readByteArray(exception)
    if ((flags & 16) != 0):
        self.manifest = C['TL_wallet.tonConnectManifest'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 32) != 0):
        self.manifest_error = stream.readInt32(exception)
    self.date = stream.readInt32(exception)

def m_TL_wallet__tonConnectSession__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectSession'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.pending)
    flags = tl.TLObject.setFlag(flags, 2, self.closing)
    flags = tl.TLObject.setFlag(flags, 4, self.closed)
    flags = tl.TLObject.setFlag(flags, 8, (self.client_id is not None))
    flags = tl.TLObject.setFlag(flags, 16, (self.manifest is not None))
    flags = tl.TLObject.setFlag(flags, 32, (self.manifest_error is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.id)
    stream.writeString(self.dapp_client_id)
    if ((flags & 8) != 0):
        stream.writeString(self.client_id)
    stream.writeByteArray(self.nonce)
    if ((flags & 16) != 0):
        self.manifest.serializeToStream(stream)
    if ((flags & 32) != 0):
        stream.writeInt32(self.manifest_error)
    stream.writeInt32(self.date)

def m_TL_wallet__tonConnectRequest__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.session_id = stream.readInt64(exception)
    self.msg_id = stream.readInt32(exception)
    self.body = stream.readByteArray(exception)
    self.expires = stream.readInt32(exception)
    if ((flags & 1) != 0):
        self.topic = stream.readString(exception)
    if ((flags & 2) != 0):
        self.trace_id = stream.readString(exception)

def m_TL_wallet__tonConnectRequest__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectRequest'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.topic is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.trace_id is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.session_id)
    stream.writeInt32(self.msg_id)
    stream.writeByteArray(self.body)
    stream.writeInt32(self.expires)
    if ((flags & 1) != 0):
        stream.writeString(self.topic)
    if ((flags & 2) != 0):
        stream.writeString(self.trace_id)

def m_TL_wallet__tonConnectSubmitConnectResult__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectSubmitConnectResult'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, self.error)
    flags = tl.TLObject.setFlag(flags, 2, (self.trace_id is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.session_id)
    stream.writeByteArray(self.challenge_answer)
    stream.writeByteArray(self.body)
    if ((flags & 2) != 0):
        stream.writeString(self.trace_id)

def m_TL_wallet__tonConnectGetPending__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectGetPending'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.dapp_client_id is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.session_id is not None))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        stream.writeString(self.dapp_client_id)
    if ((flags & 2) != 0):
        stream.writeInt64(self.session_id)

def m_TL_wallet__tonConnectClaimRequest__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectClaimRequest'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.challenge_answer is not None))
    flags = tl.TLObject.setFlag(flags, 2, self.declined)
    stream.writeInt32(flags)
    stream.writeInt64(self.session_id)
    stream.writeInt32(self.msg_id)
    stream.writeString(self.app_request_id)
    if ((flags & 1) != 0):
        stream.writeByteArray(self.challenge_answer)

def m_TL_wallet__tonConnectSubmitResponse__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectSubmitResponse'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.trace_id is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.session_id)
    stream.writeInt32(self.msg_id)
    stream.writeByteArray(self.body)
    if ((flags & 1) != 0):
        stream.writeString(self.trace_id)

def m_TL_wallet__tonConnectCloseSession__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.tonConnectCloseSession'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.body is not None))
    stream.writeInt32(flags)
    stream.writeInt64(self.session_id)
    if ((flags & 1) != 0):
        stream.writeByteArray(self.body)

def m_TL_wallet__nftItem__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    if ((flags & 1) != 0):
        self.collection_address = stream.readString(exception)
    self.address = stream.readString(exception)
    self.owner_address = stream.readString(exception)
    self.index = stream.readString(exception)
    if ((flags & 2) != 0):
        self.name = stream.readString(exception)
    if ((flags & 4) != 0):
        self.description = stream.readString(exception)
    if ((flags & 8) != 0):
        self.image = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 16) != 0):
        self.image_small = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 32) != 0):
        self.content_url = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 64) != 0):
        self.lottie = C['TLRPC.WebDocument'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 128) != 0):
        self.attributes = tl.Vector.deserialize(stream, C['TL_wallet.nftAttribute'].TLdeserialize, exception)
    if ((flags & 256) != 0):
        self.extra = C['TLRPC.TL_dataJSON'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((flags & 512) != 0):
        self.gift = C['TL_stars.StarGift'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_wallet__nftItem__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.nftItem'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.collection_address is not None))
    flags = tl.TLObject.setFlag(flags, 2, (self.name is not None))
    flags = tl.TLObject.setFlag(flags, 4, (self.description is not None))
    flags = tl.TLObject.setFlag(flags, 8, (self.image is not None))
    flags = tl.TLObject.setFlag(flags, 16, (self.image_small is not None))
    flags = tl.TLObject.setFlag(flags, 32, (self.content_url is not None))
    flags = tl.TLObject.setFlag(flags, 64, (self.lottie is not None))
    flags = tl.TLObject.setFlag(flags, 128, ((self.attributes is not None) and (not self.attributes.isEmpty())))
    flags = tl.TLObject.setFlag(flags, 256, (self.extra is not None))
    flags = tl.TLObject.setFlag(flags, 512, (self.gift is not None))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        stream.writeString(self.collection_address)
    stream.writeString(self.address)
    stream.writeString(self.owner_address)
    stream.writeString(self.index)
    if ((flags & 2) != 0):
        stream.writeString(self.name)
    if ((flags & 4) != 0):
        stream.writeString(self.description)
    if ((flags & 8) != 0):
        self.image.serializeToStream(stream)
    if ((flags & 16) != 0):
        self.image_small.serializeToStream(stream)
    if ((flags & 32) != 0):
        self.content_url.serializeToStream(stream)
    if ((flags & 64) != 0):
        self.lottie.serializeToStream(stream)
    if ((flags & 128) != 0):
        tl.Vector.serialize(stream, self.attributes)
    if ((flags & 256) != 0):
        self.extra.serializeToStream(stream)
    if ((flags & 512) != 0):
        self.gift.serializeToStream(stream)

def m_TL_wallet__nftItem__isGift_0(self):
    return (((((self.content_url is not None) and (self.content_url.url is not None)) and String.startsWith(self.content_url.url, 'https://nft.fragment.com/gift/')) or (((self.image is not None) and (self.image.url is not None)) and String.startsWith(self.image.url, 'https://nft.fragment.com/gift/'))))

def m_TL_wallet__nftItem__isUsername_0(self):
    return (((((self.content_url is not None) and (self.content_url.url is not None)) and String.startsWith(self.content_url.url, 'https://nft.fragment.com/username/')) or (((self.image is not None) and (self.image.url is not None)) and String.startsWith(self.image.url, 'https://nft.fragment.com/username/'))))

def m_TL_wallet__nftItem__isPhoneNumber_0(self):
    return (((((self.content_url is not None) and (self.content_url.url is not None)) and String.startsWith(self.content_url.url, 'https://nft.fragment.com/number/')) or (((self.image is not None) and (self.image.url is not None)) and String.startsWith(self.image.url, 'https://nft.fragment.com/number/'))))

def m_TL_wallet__nftItems__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    self.items = tl.Vector.deserialize(stream, C['TL_wallet.nftItem'].TLdeserialize, exception)
    if ((flags & 1) != 0):
        self.next_offset = stream.readString(exception)

def m_TL_wallet__nftItems__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.nftItems'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.next_offset is not None))
    stream.writeInt32(flags)
    tl.Vector.serialize(stream, self.items)
    if ((flags & 1) != 0):
        stream.writeString(self.next_offset)

def m_TL_wallet__card__readParams_0(self, stream, exception):
    flags = stream.readInt32(exception)
    if ((flags & 1) != 0):
        self.stickers = tl.Vector.deserialize(stream, C['TL_wallet.cardSticker'].TLdeserialize, exception)
    if ((flags & 2) != 0):
        self.bg_nft_item = C['TL_wallet.nftItem'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.address = stream.readString(exception)
    self.balance = stream.readInt64(exception)

def m_TL_wallet__card__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.card'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, ((self.stickers is not None) and (not self.stickers.isEmpty())))
    flags = tl.TLObject.setFlag(flags, 2, (self.bg_nft_item is not None))
    stream.writeInt32(flags)
    if ((flags & 1) != 0):
        tl.Vector.serialize(stream, self.stickers)
    if ((flags & 2) != 0):
        self.bg_nft_item.serializeToStream(stream)
    stream.writeString(self.address)
    stream.writeInt64(self.balance)

def m_TL_wallet__setCardStickers__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_wallet.setCardStickers'].constructor)
    flags = 0
    flags = tl.TLObject.setFlag(flags, 1, (self.bg_nft_address is not None))
    stream.writeInt32(flags)
    tl.Vector.serialize(stream, self.stickers)
    if ((flags & 1) != 0):
        stream.writeString(self.bg_nft_address)

def m_TL_legacy_message__TL_message_layer226__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    if ((self.flags2 & 4096) != 0):
        self.from_rank = stream.readString(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 524288) != 0):
        self.guestchat_via_from = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.schedule_repeat_period = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.summary_from_language = stream.readString(exception)

def m_TL_legacy_message__TL_message_layer226__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer226'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, (self.suggested_post is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 256, self.paid_suggested_post_stars)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.paid_suggested_post_ton)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, (self.from_rank is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 524288, (self.guestchat_via_from is not None))
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    if ((self.flags2 & 4096) != 0):
        stream.writeString(self.from_rank)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags2 & 524288) != 0):
        self.guestchat_via_from.serializeToStream(stream)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    if ((self.flags2 & 128) != 0):
        self.suggested_post.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.schedule_repeat_period)
    if ((self.flags2 & 2048) != 0):
        stream.writeString(self.summary_from_language)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer224__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    if ((self.flags2 & 4096) != 0):
        self.from_rank = stream.readString(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.schedule_repeat_period = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.summary_from_language = stream.readString(exception)

def m_TL_legacy_message__TL_message_layer224__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer224'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, (self.suggested_post is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 256, self.paid_suggested_post_stars)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.paid_suggested_post_ton)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 4096, (self.from_rank is not None))
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    if ((self.flags2 & 4096) != 0):
        stream.writeString(self.from_rank)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    if ((self.flags2 & 128) != 0):
        self.suggested_post.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.schedule_repeat_period)
    if ((self.flags2 & 2048) != 0):
        stream.writeString(self.summary_from_language)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer222__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.schedule_repeat_period = stream.readInt32(exception)
    if ((self.flags2 & 2048) != 0):
        self.summary_from_language = stream.readString(exception)

def m_TL_legacy_message__TL_message_layer222__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer222'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, (self.suggested_post is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 256, self.paid_suggested_post_stars)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.paid_suggested_post_ton)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    if ((self.flags2 & 128) != 0):
        self.suggested_post.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.schedule_repeat_period)
    if ((self.flags2 & 2048) != 0):
        stream.writeString(self.summary_from_language)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer220__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 1024) != 0):
        self.schedule_repeat_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer220__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer220'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, (self.suggested_post is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 256, self.paid_suggested_post_stars)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.paid_suggested_post_ton)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    if ((self.flags2 & 128) != 0):
        self.suggested_post.serializeToStream(stream)
    if ((self.flags2 & 1024) != 0):
        stream.writeInt32(self.schedule_repeat_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer216__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.paid_suggested_post_stars = ((self.flags2 & 256) != 0)
    self.paid_suggested_post_ton = ((self.flags2 & 512) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)
    if ((self.flags2 & 128) != 0):
        self.suggested_post = C['TLRPC.SuggestedPost'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_legacy_message__TL_message_layer216__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer216'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 128, (self.suggested_post is not None))
    self.flags2 = tl.TLObject.setFlag(self.flags2, 256, self.paid_suggested_post_stars)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 512, self.paid_suggested_post_ton)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    if ((self.flags2 & 128) != 0):
        self.suggested_post.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer205__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)
    if ((self.flags2 & 64) != 0):
        self.paid_message_stars = stream.readInt64(exception)

def m_TL_legacy_message__TL_message_layer205__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer205'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    if ((self.flags2 & 64) != 0):
        stream.writeInt64(self.paid_message_stars)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer199__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags2 & 32) != 0):
        self.report_delivery_until_date = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer199__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer199'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    if ((self.flags2 & 32) != 0):
        stream.writeInt32(self.report_delivery_until_date)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer195__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.video_processing_pending = ((self.flags2 & 16) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)
    if ((self.flags2 & 8) != 0):
        self.factcheck = C['TLRPC.TL_factCheck'].TLdeserialize(stream, stream.readInt32(exception), exception)

def m_TL_legacy_message__TL_message_layer195__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer195'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 16, self.video_processing_pending)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    if ((self.flags2 & 8) != 0):
        self.factcheck.serializeToStream(stream)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer180__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)
    if ((self.flags2 & 4) != 0):
        self.effect = stream.readInt64(exception)

def m_TL_legacy_message__TL_message_layer180__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer180'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    if ((self.flags2 & 4) != 0):
        stream.writeInt64(self.effect)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer179__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.flags2 = stream.readInt32(exception)
    self.offline = ((self.flags2 & 2) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags2 & 1) != 0):
        self.via_business_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer179__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer179'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    self.flags2 = tl.TLObject.setFlag(self.flags2, 2, self.offline)
    stream.writeInt32(self.flags2)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags2 & 1) != 0):
        stream.writeInt64(self.via_business_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer176__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)
    if ((self.flags & 1073741824) != 0):
        self.quick_reply_shortcut_id = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer176__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer176'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    if ((self.flags & 1073741824) != 0):
        stream.writeInt32(self.quick_reply_shortcut_id)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer175__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 536870912) != 0):
        self.from_boosts_applied = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer175__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer175'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    if ((self.flags & 536870912) != 0):
        stream.writeInt32(self.from_boosts_applied)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer173__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer173__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer173'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 268435456) != 0):
        self.saved_peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer169__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.invert_media = ((self.flags & 134217728) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 1048576) != 0):
        self.reactions = C['TLRPC.MessageReactions'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer169__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer169'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    self.flags = tl.TLObject.setFlag(self.flags, 134217728, self.invert_media)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 1048576) != 0):
        self.reactions.serializeToStream(stream)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer135__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.noforwards = ((self.flags & 67108864) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt64(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer135__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer135'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    self.flags = tl.TLObject.setFlag(self.flags, 67108864, self.noforwards)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt64(self.via_bot_id)
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer131__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)
    if ((self.flags & 33554432) != 0):
        self.ttl_period = stream.readInt32(exception)

def m_TL_legacy_message__TL_message_layer131__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer131'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    if ((self.flags & 33554432) != 0):
        stream.writeInt32(self.ttl_period)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer123__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.pinned = ((self.flags & 16777216) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.MessageReplyHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 8388608) != 0):
        self.replies = C['TLRPC.MessageReplies'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)

def m_TL_legacy_message__TL_message_layer123__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer123'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    self.flags = tl.TLObject.setFlag(self.flags, 16777216, self.pinned)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        self.from_id.serializeToStream(stream)
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        self.reply_to.serializeToStream(stream)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 8388608) != 0):
        self.replies.serializeToStream(stream)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    self.writeAttachPath(stream)

def m_TL_legacy_message__TL_message_layer118__readParams_0(self, stream, exception):
    self.flags = stream.readInt32(exception)
    self.out = ((self.flags & 2) != 0)
    self.mentioned = ((self.flags & 16) != 0)
    self.media_unread = ((self.flags & 32) != 0)
    self.silent = ((self.flags & 8192) != 0)
    self.post = ((self.flags & 16384) != 0)
    self.from_scheduled = ((self.flags & 262144) != 0)
    self.legacy = ((self.flags & 524288) != 0)
    self.edit_hide = ((self.flags & 2097152) != 0)
    self.id = stream.readInt32(exception)
    if ((self.flags & 256) != 0):
        self.from_id = C['TLRPC.TL_peerUser']()
        self.from_id.user_id = stream.readInt32(exception)
    self.peer_id = C['TLRPC.Peer'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 4) != 0):
        self.fwd_from = C['TLRPC.MessageFwdHeader'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 2048) != 0):
        self.via_bot_id = stream.readInt32(exception)
    if ((self.flags & 8) != 0):
        self.reply_to = C['TLRPC.TL_messageReplyHeader']()
        self.reply_to.flags = (self.reply_to.flags | 16)
        self.reply_to.reply_to_msg_id = stream.readInt32(exception)
    self.date = stream.readInt32(exception)
    self.message = stream.readString(exception)
    if ((self.flags & 512) != 0):
        self.media = C['TLRPC.MessageMedia'].TLdeserialize(stream, stream.readInt32(exception), exception)
        if (self.media is not None):
            self.ttl = self.media.ttl_seconds
        if ((self.media is not None) and (not tl.text_is_empty(self.media.captionLegacy))):
            self.message = self.media.captionLegacy
    if ((self.flags & 64) != 0):
        self.reply_markup = C['TLRPC.ReplyMarkup'].TLdeserialize(stream, stream.readInt32(exception), exception)
    if ((self.flags & 128) != 0):
        self.entities = tl.Vector.deserialize(stream, C['TLRPC.MessageEntity'].TLdeserialize, exception)
    if ((self.flags & 1024) != 0):
        self.views = stream.readInt32(exception)
    if ((self.flags & 1024) != 0):
        self.forwards = stream.readInt32(exception)
    if ((self.flags & 32768) != 0):
        self.edit_date = stream.readInt32(exception)
    if ((self.flags & 65536) != 0):
        self.post_author = stream.readString(exception)
    if ((self.flags & 131072) != 0):
        self.grouped_id = stream.readInt64(exception)
    if ((self.flags & 4194304) != 0):
        self.restriction_reason = tl.Vector.deserialize(stream, C['TLRPC.RestrictionReason'].TLdeserialize, exception)

def m_TL_legacy_message__TL_message_layer118__serializeToStream_0(self, stream):
    stream.writeInt32(C['TL_legacy_message.TL_message_layer118'].constructor)
    self.flags = tl.TLObject.setFlag(self.flags, 2, self.out)
    self.flags = tl.TLObject.setFlag(self.flags, 16, self.mentioned)
    self.flags = tl.TLObject.setFlag(self.flags, 32, self.media_unread)
    self.flags = tl.TLObject.setFlag(self.flags, 8192, self.silent)
    self.flags = tl.TLObject.setFlag(self.flags, 16384, self.post)
    self.flags = tl.TLObject.setFlag(self.flags, 262144, self.from_scheduled)
    self.flags = tl.TLObject.setFlag(self.flags, 524288, self.legacy)
    self.flags = tl.TLObject.setFlag(self.flags, 2097152, self.edit_hide)
    stream.writeInt32(self.flags)
    stream.writeInt32(self.id)
    if ((self.flags & 256) != 0):
        stream.writeInt32(tl.int32(self.from_id.user_id))
    self.peer_id.serializeToStream(stream)
    if ((self.flags & 4) != 0):
        self.fwd_from.serializeToStream(stream)
    if ((self.flags & 2048) != 0):
        stream.writeInt32(tl.int32(self.via_bot_id))
    if ((self.flags & 8) != 0):
        stream.writeInt32(self.reply_to.reply_to_msg_id)
    stream.writeInt32(self.date)
    stream.writeString(self.message)
    if ((self.flags & 512) != 0):
        self.media.serializeToStream(stream)
    if ((self.flags & 64) != 0):
        self.reply_markup.serializeToStream(stream)
    if ((self.flags & 128) != 0):
        tl.Vector.serialize(stream, self.entities)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.views)
    if ((self.flags & 1024) != 0):
        stream.writeInt32(self.forwards)
    if ((self.flags & 32768) != 0):
        stream.writeInt32(self.edit_date)
    if ((self.flags & 65536) != 0):
        stream.writeString(self.post_author)
    if ((self.flags & 131072) != 0):
        stream.writeInt64(self.grouped_id)
    if ((self.flags & 4194304) != 0):
        tl.Vector.serialize(stream, self.restriction_reason)
    self.writeAttachPath(stream)

def m_MessageMediaStoryFull__readParams_0(self, stream, exception):
    self.user_id = stream.readInt64(exception)
    self.id = stream.readInt32(exception)
    self.storyItem = C['TL_stories.StoryItem'].TLdeserialize(stream, stream.readInt32(exception), exception)
    self.via_mention = stream.readBool(exception)
    self.peer = J('org.telegram.messenger.MessagesController').getInstance(J('org.telegram.messenger.UserConfig').selectedAccount).getPeer(self.user_id)

def m_MessageMediaStoryFull__serializeToStream_0(self, stream):
    stream.writeInt32(C['MessageMediaStoryFull'].constructor)
    stream.writeInt64(self.user_id)
    stream.writeInt32(self.id)
    self.storyItem.serializeToStream(stream)
    stream.writeBool(self.via_mention)

def c_TLRPC__deserialize_0(object_, stream, exception):
    object_.readParams(stream, exception)
    return object_

def c_TL_keyboard__TLdeserializeLegacy_0(stream, constructor, exception):
    keyboardButton = C['TL_keyboard.KeyboardButton'].fromConstructor(constructor)
    if (keyboardButton is not None):
        keyboardButton.readParams(stream, exception)
        return keyboardButton
    keyboardInlineButton = C['TL_keyboard.KeyboardInlineButton'].fromConstructor(constructor)
    if (keyboardInlineButton is not None):
        keyboardInlineButton.readParams(stream, exception)
        return keyboardInlineButton
    tl.TLParseException.doThrowOrLog(stream, C['TL_keyboard.KeyboardButtonProto'].__javaclass__.getName(), constructor, exception)
    return None
