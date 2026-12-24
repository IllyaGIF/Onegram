class Iterator:
    def __init__(self, im):
        if not hasattr(im, 'seek'):
            raise AttributeError('im must have seek method')
        self.im = im
        self.position = getattr(im, '_min_frame', 0)

    def __getitem__(self, index):
        try:
            self.im.seek(index)
        except EOFError as error:
            raise IndexError('end of sequence') from error
        return self.im

    def __iter__(self):
        return self

    def __next__(self):
        try:
            self.im.seek(self.position)
        except EOFError as error:
            raise StopIteration from error
        self.position += 1
        return self.im


def all_frames(im, func=None):
    frames = []
    for image in im if isinstance(im, list) else [im]:
        current = image.tell()
        frames.extend(frame.copy() for frame in Iterator(image))
        image.seek(current)
    return [func(frame) for frame in frames] if func else frames
