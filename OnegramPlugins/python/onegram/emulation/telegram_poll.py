from onegram import jvm, tl
from onegram.emulation.android_util import SparseArray
from onegram.jvm import JavaObject, java_class


def _tl(name):
    return tl.containers()['TLRPC'][name]


def _is(value, *names):
    members = tl.containers()['TLRPC']
    return value is not None and any(isinstance(value, members[name]) for name in names)


def _is_attached(value, name):
    cls = jvm.find_class('org.telegram.ui.Components.poll.attached.' + name)
    return cls is not None and cls.isInstance(value)


@java_class('org.telegram.ui.Components.poll.PollAttachedMediaPack')
class PollAttachedMediaPack(JavaObject):
    INDEX_EXPLANATION = -3
    INDEX_DESCRIPTION = -2
    INDEX_NONE = -1

    def __init__(self):
        self.medias = SparseArray()

    def get(self, index):
        return self.medias.get(index)

    def set(self, index, media):
        self.medias.set(index, media)

    def remove(self, index):
        self.medias.remove(index)

    def removeAnswerAndShift(self, index):
        if self._has_key_bigger_than(index):
            self._remove_and_shift_keys(index)
        else:
            self.medias.remove(index)

    def _has_key_bigger_than(self, index):
        return any(self.medias.keyAt(position) > index for position in range(self.medias.size()))

    def _remove_and_shift_keys(self, index):
        if index < 0:
            return
        medias = self.medias.clone()
        self.medias.clear()
        for position in range(medias.size()):
            key = medias.keyAt(position)
            media = medias.valueAt(position)
            if key < index:
                self.medias.put(key, media)
            if key > index:
                self.medias.put(key - 1, media)

    @staticmethod
    def findInputMedia(input_media_poll, input_media):
        if input_media_poll.attached_media is input_media:
            return PollAttachedMediaPack.INDEX_DESCRIPTION
        if input_media_poll.solution_media is input_media:
            return PollAttachedMediaPack.INDEX_EXPLANATION
        answers = input_media_poll.poll.answers
        for position in range(answers.size()):
            if answers.get(position).input_media is input_media:
                return position
        return PollAttachedMediaPack.INDEX_NONE

    @staticmethod
    def getFirstInputMedia(input_media_poll):
        if input_media_poll.attached_media is not None:
            return input_media_poll.attached_media
        if input_media_poll.solution_media is not None:
            return input_media_poll.solution_media
        answers = input_media_poll.poll.answers
        for position in range(answers.size()):
            answer = answers.get(position)
            if answer.input_media is not None:
                return answer.input_media
        return None

    @staticmethod
    def getInputMedia(input_media_poll, index):
        if index == PollAttachedMediaPack.INDEX_DESCRIPTION:
            return input_media_poll.attached_media
        if index == PollAttachedMediaPack.INDEX_EXPLANATION:
            return input_media_poll.solution_media
        answers = input_media_poll.poll.answers
        if 0 <= index < answers.size():
            answer = answers.get(index)
            return answer.input_media if answer is not None else None
        return None

    @staticmethod
    def getMedia(media_poll, index):
        if index == PollAttachedMediaPack.INDEX_DESCRIPTION:
            return media_poll.attached_media
        if index == PollAttachedMediaPack.INDEX_EXPLANATION:
            return media_poll.results.solution_media
        answers = media_poll.poll.answers
        if 0 <= index < answers.size():
            answer = answers.get(index)
            return answer.media if answer is not None else None
        return None

    @staticmethod
    def removeInputMedia(input_media_poll, index):
        if index == PollAttachedMediaPack.INDEX_DESCRIPTION:
            input_media_poll.attached_media = None
        elif index == PollAttachedMediaPack.INDEX_EXPLANATION:
            input_media_poll.solution_media = None
        elif 0 <= index < input_media_poll.poll.answers.size():
            answer = input_media_poll.poll.answers.get(index)
            if answer is not None:
                answer.input_media = None

    @staticmethod
    def setInputMedia(input_media_poll, index, input_media):
        if index == PollAttachedMediaPack.INDEX_DESCRIPTION:
            input_media_poll.attached_media = input_media
        elif index == PollAttachedMediaPack.INDEX_EXPLANATION:
            input_media_poll.solution_media = input_media
        elif 0 <= index < input_media_poll.poll.answers.size():
            answer = input_media_poll.poll.answers.get(index)
            if _is(answer, 'TL_inputPollAnswer'):
                answer.input_media = input_media
            else:
                replacement = _tl('TL_inputPollAnswer')()
                replacement.input_media = input_media
                replacement.text = answer.text
                replacement.media = answer.media
                replacement.option = answer.option
                input_media_poll.poll.answers.set(index, replacement)

    def applyAllQuickMedia(self, media_poll):
        if _is(media_poll, 'TL_inputMediaPoll'):
            self._apply_input(media_poll)
        else:
            self._apply_message(media_poll)

    def _apply_input(self, input_media_poll):
        from onegram.emulation.telegram_tlutils import TlUtils
        for position in range(self.medias.size()):
            index = self.medias.keyAt(position)
            media = self.medias.valueAt(position)
            if _is_attached(media, 'PollAttachedMediaLink'):
                web_page = _tl('TL_inputMediaWebPage')()
                web_page.url = media.url
                web_page.optional = True
                PollAttachedMediaPack.setInputMedia(input_media_poll, index, web_page)
            elif _is_attached(media, 'PollAttachedMediaLocation'):
                PollAttachedMediaPack.setInputMedia(input_media_poll, index, TlUtils.toInputMediaGeo(media.media))
            elif _is_attached(media, 'PollAttachedMediaSticker'):
                document = _tl('TL_inputMediaDocument')()
                input_document = _tl('TL_inputDocument')()
                input_document.id = media.sticker.id
                input_document.access_hash = media.sticker.access_hash
                input_document.file_reference = media.sticker.file_reference
                document.id = input_document
                PollAttachedMediaPack.setInputMedia(input_media_poll, index, document)

    def _apply_message(self, message_media_poll):
        for position in range(self.medias.size()):
            index = self.medias.keyAt(position)
            media = self.medias.valueAt(position)
            if _is_attached(media, 'PollAttachedMediaLink'):
                web_page = _tl('TL_messageMediaWebPage')()
                web_page.webpage = _tl('TL_webPage')()
                web_page.webpage.url = web_page.webpage.display_url = media.url
                PollAttachedMediaPack.setMessageMedia(message_media_poll, index, web_page)
            elif _is_attached(media, 'PollAttachedMediaLocation'):
                PollAttachedMediaPack.setMessageMedia(message_media_poll, index, media.media)
            elif _is_attached(media, 'PollAttachedMediaSticker'):
                document = _tl('TL_messageMediaDocument')()
                document.document = media.sticker
                PollAttachedMediaPack.setMessageMedia(message_media_poll, index, document)

    @staticmethod
    def setMessageMedia(media_poll, index, media):
        if index == PollAttachedMediaPack.INDEX_DESCRIPTION:
            media_poll.attached_media = media
        elif index == PollAttachedMediaPack.INDEX_EXPLANATION:
            media_poll.results.solution_media = media
        elif 0 <= index < media_poll.poll.answers.size():
            answer = media_poll.poll.answers.get(index)
            if _is(answer, 'TL_inputPollAnswer'):
                replacement = _tl('TL_pollAnswer')()
                replacement.text = answer.text
                replacement.option = jvm.array_type('byte')([tl.int8(48 + index)])
                replacement.media = media
                media_poll.poll.answers.set(index, replacement)
            else:
                answer.media = media

    @staticmethod
    def getOptionIdQueryParameter(data, name):
        from onegram.emulation.android_util_base64 import Base64
        try:
            encoded = data.getQueryParameter(name)
            if encoded is not None:
                return Base64.decode(encoded, Base64.URL_SAFE | Base64.NO_PADDING)
        except BaseException:
            pass
        return None

    @staticmethod
    def hasWrongInputMediaTypes(input_media_poll):
        def wrong(index):
            return _is(PollAttachedMediaPack.getInputMedia(input_media_poll, index), 'TL_inputMediaUploadedPhoto', 'TL_inputMediaUploadedDocument')
        if wrong(PollAttachedMediaPack.INDEX_DESCRIPTION) or wrong(PollAttachedMediaPack.INDEX_EXPLANATION):
            return True
        return any(wrong(index) for index in range(input_media_poll.poll.answers.size()))

    @staticmethod
    def setAttachPath(message, attach_path, index):
        if message is None:
            return
        if message.pollMediaAttachPaths is None:
            message.pollMediaAttachPaths = SparseArray()
        message.pollMediaAttachPaths.put(index, attach_path)

    @staticmethod
    def getAttachPath(message, index):
        if message is None or message.pollMediaAttachPaths is None:
            return None
        return message.pollMediaAttachPaths.get(index)
