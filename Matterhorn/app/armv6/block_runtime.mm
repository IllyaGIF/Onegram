#import <Foundation/Foundation.h>

#include <libkern/OSAtomic.h>
#include <stdlib.h>
#include <string.h>

namespace {

enum : int {
    kReferenceMask = 0xffff,
    kNeedsFree = 1 << 24,
    kHasCopyAndDispose = 1 << 25,
    kIsGlobal = 1 << 28,
};

enum : int {
    kFieldIsObject = 3,
    kFieldIsBlock = 7,
    kFieldIsShared = 8,
    kFieldIsWeak = 16,
    kCalledForShared = 128,
};

struct BlockDescriptor {
    unsigned long reserved;
    unsigned long size;
    void (*copy)(void* target, const void* source);
    void (*dispose)(const void* source);
};

struct BlockLayout {
    void* isa;
    volatile int32_t flags;
    int reserved;
    void (*invoke)(void*, ...);
    BlockDescriptor* descriptor;
};

struct SharedVariable {
    void* isa;
    SharedVariable* forwarding;
    volatile int32_t flags;
    int size;
    void (*keep)(SharedVariable* target, SharedVariable* source);
    void (*destroy)(SharedVariable* source);
};

void retainFlags(volatile int32_t& flags)
{
    for (;;) {
        const int32_t old = flags;
        if ((old & kReferenceMask) == kReferenceMask || OSAtomicCompareAndSwap32Barrier(old, old + 1, &flags))
            return;
    }
}

bool releaseFlags(volatile int32_t& flags)
{
    for (;;) {
        const int32_t old = flags;
        const int32_t count = old & kReferenceMask;
        if (count == kReferenceMask || !count)
            return false;
        if (OSAtomicCompareAndSwap32Barrier(old, old - 1, &flags))
            return count == 1;
    }
}

}

extern "C" void* _Block_copy(const void* source);
extern "C" void _Block_release(const void* source);

@interface MHBlock : NSObject
@end

@implementation MHBlock

- (id)copyWithZone:(NSZone*)zone
{
    return static_cast<id>(_Block_copy(self));
}

- (id)copy
{
    return static_cast<id>(_Block_copy(self));
}

@end

@interface MHStackBlock : MHBlock
@end

@implementation MHStackBlock

- (id)retain
{
    return self;
}

- (oneway void)release
{
}

- (NSUInteger)retainCount
{
    return 1;
}

- (id)autorelease
{
    return self;
}

@end

@interface MHGlobalBlock : MHStackBlock
@end

@implementation MHGlobalBlock
@end

@interface MHHeapBlock : MHBlock
@end

@implementation MHHeapBlock

- (id)retain
{
    return static_cast<id>(_Block_copy(self));
}

- (oneway void)release
{
    _Block_release(self);
}

- (NSUInteger)retainCount
{
    return reinterpret_cast<BlockLayout*>(self)->flags & kReferenceMask;
}

@end

__asm__(".globl __NSConcreteStackBlock\n.set __NSConcreteStackBlock, _OBJC_CLASS_$_MHStackBlock\n"
        ".globl __NSConcreteGlobalBlock\n.set __NSConcreteGlobalBlock, _OBJC_CLASS_$_MHGlobalBlock\n");

extern "C" void* _Block_copy(const void* source)
{
    if (!source)
        return nullptr;
    BlockLayout* const block = static_cast<BlockLayout*>(const_cast<void*>(source));
    if (block->flags & kNeedsFree) {
        retainFlags(block->flags);
        return block;
    }
    if (block->flags & kIsGlobal)
        return block;
    BlockLayout* const copy = static_cast<BlockLayout*>(malloc(block->descriptor->size));
    if (!copy)
        return nullptr;
    memcpy(copy, block, block->descriptor->size);
    copy->flags = (copy->flags & ~kReferenceMask) | kNeedsFree | 1;
    copy->isa = [MHHeapBlock class];
    if (copy->flags & kHasCopyAndDispose)
        block->descriptor->copy(copy, block);
    return copy;
}

extern "C" void _Block_release(const void* source)
{
    BlockLayout* const block = static_cast<BlockLayout*>(const_cast<void*>(source));
    if (!block || !(block->flags & kNeedsFree) || !releaseFlags(block->flags))
        return;
    if (block->flags & kHasCopyAndDispose)
        block->descriptor->dispose(block);
    free(block);
}

extern "C" void _Block_object_assign(void* target, const void* object, const int kind)
{
    void** const field = static_cast<void**>(target);
    if (kind & kCalledForShared) {
        *field = const_cast<void*>(object);
        return;
    }
    if (kind & kFieldIsShared) {
        SharedVariable* const source = static_cast<SharedVariable*>(const_cast<void*>(object))->forwarding;
        if (source->flags & kNeedsFree) {
            retainFlags(source->flags);
            *field = source;
            return;
        }
        SharedVariable* const copy = static_cast<SharedVariable*>(malloc(source->size));
        if (!copy)
            abort();
        memcpy(copy, source, source->size);
        copy->flags = (source->flags & ~kReferenceMask) | kNeedsFree | 2;
        copy->forwarding = copy;
        source->forwarding = copy;
        if (copy->flags & kHasCopyAndDispose)
            source->keep(copy, source);
        *field = copy;
        return;
    }
    if ((kind & kFieldIsBlock) == kFieldIsBlock)
        *field = _Block_copy(object);
    else if ((kind & kFieldIsObject) == kFieldIsObject)
        *field = kind & kFieldIsWeak ? const_cast<void*>(object) : [static_cast<id>(const_cast<void*>(object)) retain];
}

extern "C" void _Block_object_dispose(const void* object, const int kind)
{
    if (kind & kCalledForShared)
        return;
    if (kind & kFieldIsShared) {
        SharedVariable* const variable = static_cast<SharedVariable*>(const_cast<void*>(object))->forwarding;
        if (!(variable->flags & kNeedsFree) || !releaseFlags(variable->flags))
            return;
        if (variable->flags & kHasCopyAndDispose)
            variable->destroy(variable);
        free(variable);
        return;
    }
    if ((kind & kFieldIsBlock) == kFieldIsBlock)
        _Block_release(object);
    else if ((kind & kFieldIsObject) == kFieldIsObject && !(kind & kFieldIsWeak))
        [static_cast<id>(const_cast<void*>(object)) release];
}
