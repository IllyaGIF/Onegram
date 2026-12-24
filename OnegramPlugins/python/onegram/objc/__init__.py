from onegram.objc.encoding import CGAffineTransform, CGPoint, CGRect, CGSize, NSRange, UIEdgeInsets, EncodingError
from onegram.objc.runtime import (AutoreleasePool, Block, ObjCClass, ObjCError, ObjCInstance, Selector, block_signature,
                                  call_block, foundation, is_main_thread, ns_string, run_on_main, run_on_main_sync,
                                  selector, to_foundation, to_python)
from onegram.objc.classes import ObjCPeer, define, method, peer, peer_for


def available():
    try:
        from onegram.objc.runtime import lib
        lib.load()
        return True
    except OSError:
        return False

__all__ = ('CGAffineTransform', 'CGPoint', 'CGRect', 'CGSize', 'NSRange', 'UIEdgeInsets', 'EncodingError', 'AutoreleasePool', 'Block', 'ObjCClass', 'ObjCError', 'ObjCInstance', 'Selector', 'block_signature', 'call_block', 'foundation', 'is_main_thread', 'ns_string', 'run_on_main', 'run_on_main_sync', 'selector', 'to_foundation', 'to_python', 'ObjCPeer', 'define', 'method', 'peer', 'peer_for', 'available')
