import ast
import threading

_PARSE_STACK_SIZE = 32 * 1024 * 1024
_lock = threading.Lock()


def parse(text, filename='<unknown>'):
    outcome = {}

    def run():
        try:
            outcome['tree'] = ast.parse(text, filename=filename)
        except BaseException as error:
            outcome['error'] = error

    with _lock:
        previous = threading.stack_size(_PARSE_STACK_SIZE)
        try:
            worker = threading.Thread(target=run, name='onegram-source-parser')
            worker.start()
        finally:
            threading.stack_size(previous)
    worker.join()
    if 'error' in outcome:
        raise outcome['error']
    return outcome['tree']
