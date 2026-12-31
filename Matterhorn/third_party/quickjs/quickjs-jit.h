#ifdef JS_JIT

#include <sys/mman.h>
#include <unistd.h>
#if defined(__APPLE__)
#include <libkern/OSCacheControl.h>
#endif

#define JIT_VS ((int32_t)sizeof(JSValue))
#if JS_NAN_BOXING
#define JIT_TO 4
#else
#define JIT_TO ((int32_t)offsetof(JSValue, tag))
#endif
#define JIT_W ((int32_t)sizeof(void *))
#define JIT_RC_OFF ((int32_t)offsetof(JSMallocBlockHeader, ref_count) - \
                    (int32_t)offsetof(JSMallocBlockHeader, user_data))
#define JIT_F(field) ((int32_t)offsetof(JSJitFrame, field))
#define JIT_CHUNK_SIZE (256 * 1024)
#define JIT_PENDING_MAX 4
#define JIT_OPEN_LITERALS 16
#define JS_JIT_COLLECT_INTERVAL 4
#define JIT_NATIVE_PADDED_ARGS 4
#define JIT_OBJECT_TAG 0xff
#define JIT_CALL_METHOD 0x10000

enum {
    JC_EQ, JC_NE, JC_LT, JC_GE, JC_LE, JC_GT,
    JC_ULT, JC_UGE, JC_ULE, JC_UGT, JC_OV, JC_NOV,
};

enum { JA_ADD, JA_SUB, JA_AND, JA_OR, JA_XOR, JA_CMP };
enum { JSH_SHL, JSH_SAR, JSH_SHR };
enum { JFIX_JCC, JFIX_JMP, JFIX_JCC_SHORT, JFIX_JMP_SHORT, JFIX_CALL };

typedef struct JSJitChunk {
    struct JSJitChunk *next;
    uint8_t *base;
    size_t size;
    size_t used;
    size_t live;
} JSJitChunk;

typedef struct JSJitState {
    JSJitChunk *chunks;
    struct list_head jobs;
    JSJitCompileExecutor executor;
    bool disabled;
} JSJitState;

typedef struct JSJitEntry {
    uint32_t pc;
    uint32_t offset;
} JSJitEntry;

typedef struct JSJitAtomValue {
    uint32_t pc;
    JSAtomStruct *string;
} JSJitAtomValue;

enum {
    JIT_JOB_QUEUED,
    JIT_JOB_RUNNING,
    JIT_JOB_DONE,
    JIT_JOB_FAILED,
    JIT_JOB_CANCELLED,
};

#define JIT_IC_WAYS 8
#define JIT_IC_ABSENT UINT32_MAX
#define JIT_IC_GETTER 0x80000000u
#define JIT_IC_TRANSITION 0xfffffffeu
#define JIT_TRANSITION_MAX_PROPERTIES 64
#define JIT_TRANSITION_MAX_UPDATES 32
#define JIT_UNHASHED_MAX_UPDATES 8

typedef struct JSJitICEntry {
    JSShape *shape;
    union {
        JSObject *holder;
        JSShape *next_shape;
    };
    uint32_t offset;
    uint32_t epoch;
} JSJitICEntry;

typedef struct JSJitIC {
    JSShape *own_shape;
    uint32_t own_offset;
    const uint32_t *current_epoch;
    JSAtom atom;
    uint32_t pc;
    uint8_t op;
    uint8_t size;
    uint8_t next;
    uint8_t transition_updates;
    uint8_t unhashed_updates;
    uint32_t own_epoch;
    JSObject *object;
    struct JSJitIC *literal;
    uint8_t literal_index;
    uint8_t literal_length;
    JSJitICEntry e[JIT_IC_WAYS];
} JSJitIC;

typedef struct JSJitCode {
    JSJitChunk *chunk;
    uint8_t *code;
    const void *entry;
    const void *start;
    uint32_t locals_size;
    uint16_t arg_count;
    uint16_t var_count;
    uint16_t var_ref_count;
    uint16_t var_refs_index;
    uint8_t is_strict;
    uint32_t size;
    uint32_t entry_count;
    JSJitIC *ics;
    uint32_t ic_count;
    JSJitEntry entries[];
} JSJitCode;

#if defined(JS_JIT_A32)
typedef struct JSJitCall {
    int32_t at;
    int32_t veneer;
    uint32_t function;
} JSJitCall;
#endif

struct JSJitCompileJob {
    struct list_head link;
    JSRuntime *rt;
    JSFunctionBytecode *b;
    JSJitReallocate *reallocate;
    void *allocator;
    JSJitIC *ics;
    uint32_t ic_count;
    JSJitAtomValue *atoms;
    uint32_t atom_count;
    uint8_t *code;
    uint32_t code_size;
    uint32_t code_capacity;
    JSJitEntry *entries;
    uint32_t entry_count;
#if defined(JS_JIT_A32)
    JSJitCall *calls;
    int call_count;
    int call_capacity;
#endif
    JSJitCode *installed;
    bool finished;
    int state;
};

typedef struct JitFixup {
    int32_t at;
    int32_t label;
    uint8_t kind;
    uint8_t cond;
} JitFixup;

typedef enum {
    JSTUB_STEP,
    JSTUB_POLL,
    JSTUB_FREE_TMP,
    JSTUB_BRANCH_BOOL,
    JSTUB_PROBE,
    JSTUB_TYPED,
} JitStubKind;

typedef JSValue *JitOpHelper(JSJitFrame *f, JSValue *sp, const uint8_t *pc);
typedef JSValue *JitSizedHelper(JSJitFrame *f, JSValue *sp, const uint8_t *pc, uint32_t size);

typedef enum {
    JOP_SLOT,
    JOP_VAR_REF,
    JOP_CONST,
    JOP_STRING,
    JOP_IMM,
} JitOperandKind;

typedef struct JitOperand {
    uint8_t kind;
    uint8_t base;
    bool owned;
    int32_t tag;
    int32_t offset;
    intptr_t value;
} JitOperand;

typedef enum {
    JROUTINE_VALUE,
    JROUTINE_LOCAL,
    JROUTINE_BRANCH,
    JROUTINE_BOOL,
    JROUTINE_ELEMENT,
    JROUTINE_STORE,
} JitRoutineResult;

typedef struct JitStub {
    JitStubKind kind;
    JitOpHelper *helper;
    int32_t label;
    int32_t resume;
    int32_t target;
    const uint8_t *pc;
    int sense;
    uint8_t value_reg;
    uint8_t tag_reg;
    uint8_t operand_count;
    JitOperand operands[3];
    const void *routine;
    JitOperand routine_operands[2];
    uint8_t routine_result;
    uint8_t condition;
    uint8_t stacked;
    int32_t result_offset;
} JitStub;

#if defined(JS_JIT_A32)
typedef struct JitLiteral {
    int32_t at;
    int32_t place;
    uint32_t value;
} JitLiteral;
#endif

typedef struct JitAsm {
    JSRuntime *rt;
    JSJitReallocate *reallocate;
    void *allocator;
    uint8_t *buf;
    uint32_t len;
    uint32_t cap;
    int32_t *labels;
    int label_count;
    int label_cap;
    JitFixup *fixups;
    int fixup_count;
    int fixup_cap;
    JitStub *stubs;
    int stub_count;
    int stub_cap;
#if defined(JS_JIT_A32)
    JitLiteral *literals;
    int literal_count;
    int literal_cap;
    JSJitCall *calls;
    int call_count;
    int call_cap;
#endif
    bool error;
} JitAsm;

static void *ja_resize(JitAsm *a, void *pointer, size_t old_size, size_t new_size)
{
    return a->reallocate(a->allocator, pointer, old_size, new_size);
}

static void ja_grow(JitAsm *a, uint32_t n)
{
    uint32_t cap;
    uint8_t *buf;
    if (a->error)
        return;
    if (a->len + n <= a->cap)
        return;
    cap = max_int(a->cap * 2, a->len + n + 256);
    buf = ja_resize(a, a->buf, a->cap, cap);
    if (!buf) {
        a->error = true;
        return;
    }
    a->buf = buf;
    a->cap = cap;
}

static void ja_u8(JitAsm *a, uint8_t v)
{
    ja_grow(a, 1);
    if (!a->error)
        a->buf[a->len++] = v;
}

static void ja_u16(JitAsm *a, uint16_t v)
{
    ja_u8(a, v);
    ja_u8(a, v >> 8);
}

static void ja_u32(JitAsm *a, uint32_t v)
{
    ja_grow(a, sizeof(v));
    if (a->error)
        return;
    memcpy(a->buf + a->len, &v, sizeof(v));
    a->len += sizeof(v);
}

static void ja_put32(JitAsm *a, int32_t at, uint32_t v)
{
    a->buf[at] = v;
    a->buf[at + 1] = v >> 8;
    a->buf[at + 2] = v >> 16;
    a->buf[at + 3] = v >> 24;
}

static int ja_label(JitAsm *a)
{
    if (a->label_count >= a->label_cap) {
        int cap = max_int(64, a->label_cap * 2);
        int32_t *l = ja_resize(a, a->labels, sizeof(*l) * a->label_cap, sizeof(*l) * cap);
        if (!l) {
            a->error = true;
            return 0;
        }
        a->labels = l;
        a->label_cap = cap;
    }
    a->labels[a->label_count] = -1;
    return a->label_count++;
}

static void ja_bind(JitAsm *a, int label)
{
    if (!a->error)
        a->labels[label] = a->len;
}

static void ja_fixup(JitAsm *a, int32_t at, int label, int kind, int cond)
{
    if (a->error)
        return;
    if (a->fixup_count >= a->fixup_cap) {
        int cap = max_int(64, a->fixup_cap * 2);
        JitFixup *f = ja_resize(a, a->fixups, sizeof(*f) * a->fixup_cap, sizeof(*f) * cap);
        if (!f) {
            a->error = true;
            return;
        }
        a->fixups = f;
        a->fixup_cap = cap;
    }
    a->fixups[a->fixup_count].at = at;
    a->fixups[a->fixup_count].label = label;
    a->fixups[a->fixup_count].kind = kind;
    a->fixups[a->fixup_count].cond = cond;
    a->fixup_count++;
}

static JitStub *ja_stub(JitAsm *a, JitStubKind kind, const uint8_t *pc)
{
    JitStub *s;
    if (a->stub_count >= a->stub_cap) {
        int cap = max_int(32, a->stub_cap * 2);
        JitStub *st = ja_resize(a, a->stubs, sizeof(*st) * a->stub_cap, sizeof(*st) * cap);
        if (!st) {
            a->error = true;
            return NULL;
        }
        a->stubs = st;
        a->stub_cap = cap;
    }
    s = &a->stubs[a->stub_count++];
    memset(s, 0, sizeof(*s));
    s->kind = kind;
    s->pc = pc;
    s->label = ja_label(a);
    s->resume = -1;
    s->target = -1;
    return s;
}

#if defined(JS_JIT_X64)

enum {
    X_RAX = 0, X_RCX = 1, X_RDX = 2, X_RBX = 3, X_RSP = 4, X_RBP = 5,
    X_RSI = 6, X_RDI = 7, X_R8 = 8, X_R9 = 9, X_R10 = 10, X_R11 = 11,
    X_R12 = 12, X_R13 = 13, X_R14 = 14, X_R15 = 15,
};

#define JR_RET X_RAX
#define JR_A0 X_RDI
#define JR_A1 X_RSI
#define JR_A2 X_RDX
#define JR_A3 X_RCX
#define JR_T0 X_RAX
#define JR_T1 X_RDX
#define JR_T2 X_RCX
#define JR_T3 X_R8
#define JR_T4 X_R9
#define JR_T5 X_R10
#define JR_F X_RBX
#define JR_SP X_R12
#define JR_VARS X_R13
#define JR_ARGS X_R14
#define JR_CTX X_R15
#define JR_SCRATCH X_R11

static void x_rex(JitAsm *a, int w, int reg, int index, int base, bool force)
{
    int v = 0x40 | (w << 3) | ((reg >> 3) << 2) | ((index >> 3) << 1) | (base >> 3);
    if (v != 0x40 || force)
        ja_u8(a, v);
}

static void x_mem(JitAsm *a, int reg, int base, int32_t disp)
{
    int mod;
    if (disp == 0 && (base & 7) != X_RBP)
        mod = 0;
    else if (disp >= -128 && disp <= 127)
        mod = 1;
    else
        mod = 2;
    ja_u8(a, (mod << 6) | ((reg & 7) << 3) | (base & 7));
    if ((base & 7) == X_RSP)
        ja_u8(a, 0x24);
    if (mod == 1)
        ja_u8(a, disp);
    else if (mod == 2)
        ja_u32(a, disp);
}

static void x_op_mem(JitAsm *a, int w, int opc, int reg, int base, int32_t disp)
{
    x_rex(a, w, reg, 0, base, false);
    ja_u8(a, opc);
    x_mem(a, reg, base, disp);
}

static void x_op_rr(JitAsm *a, int w, int opc, int reg, int rm)
{
    x_rex(a, w, reg, 0, rm, false);
    ja_u8(a, opc);
    ja_u8(a, 0xc0 | ((reg & 7) << 3) | (rm & 7));
}

static void ja_ldw(JitAsm *a, int r, int base, int32_t off)
{
    x_op_mem(a, 1, 0x8b, r, base, off);
}

static void ja_stw(JitAsm *a, int r, int base, int32_t off)
{
    x_op_mem(a, 1, 0x89, r, base, off);
}

static void ja_ld32(JitAsm *a, int r, int base, int32_t off)
{
    x_op_mem(a, 0, 0x8b, r, base, off);
}

static void ja_st32(JitAsm *a, int r, int base, int32_t off)
{
    x_op_mem(a, 0, 0x89, r, base, off);
}

static void ja_ld16u(JitAsm *a, int r, int base, int32_t off)
{
    x_rex(a, 0, r, 0, base, false);
    ja_u8(a, 0x0f);
    ja_u8(a, 0xb7);
    x_mem(a, r, base, off);
}

static void ja_ld8u(JitAsm *a, int r, int base, int32_t off)
{
    x_rex(a, 0, r, 0, base, false);
    ja_u8(a, 0x0f);
    ja_u8(a, 0xb6);
    x_mem(a, r, base, off);
}

static void ja_movw(JitAsm *a, int d, int s)
{
    if (d != s)
        x_op_rr(a, 1, 0x89, s, d);
}

static void ja_testw(JitAsm *a, int r)
{
    x_op_rr(a, 1, 0x85, r, r);
}

static void ja_movi(JitAsm *a, int d, intptr_t imm)
{
    if (imm >= 0 && imm <= 0xffffffffLL) {
        x_rex(a, 0, 0, 0, d, false);
        ja_u8(a, 0xb8 + (d & 7));
        ja_u32(a, (uint32_t)imm);
    } else if (imm >= INT32_MIN && imm < 0) {
        x_rex(a, 1, 0, 0, d, false);
        ja_u8(a, 0xc7);
        ja_u8(a, 0xc0 | (d & 7));
        ja_u32(a, (uint32_t)imm);
    } else {
        x_rex(a, 1, 0, 0, d, false);
        ja_u8(a, 0xb8 + (d & 7));
        ja_u32(a, (uint32_t)(uint64_t)imm);
        ja_u32(a, (uint32_t)((uint64_t)imm >> 32));
    }
}

static void ja_addwi(JitAsm *a, int r, int32_t imm)
{
    x_op_mem(a, 1, 0x8d, r, r, imm);
}

static void ja_leaw(JitAsm *a, int d, int base, int32_t off)
{
    x_op_mem(a, 1, 0x8d, d, base, off);
}

static void ja_stwi(JitAsm *a, int base, int32_t off, int32_t imm)
{
    x_rex(a, 1, 0, 0, base, false);
    ja_u8(a, 0xc7);
    x_mem(a, 0, base, off);
    ja_u32(a, imm);
}

static void ja_st32i(JitAsm *a, int base, int32_t off, int32_t imm)
{
    x_rex(a, 0, 0, 0, base, false);
    ja_u8(a, 0xc7);
    x_mem(a, 0, base, off);
    ja_u32(a, imm);
}

static const uint8_t x_alu_rr[] = { 0x01, 0x29, 0x21, 0x09, 0x31, 0x39 };
static const uint8_t x_alu_ext[] = { 0, 5, 4, 1, 6, 7 };

static void ja_alu32(JitAsm *a, int op, int d, int s)
{
    x_op_rr(a, 0, x_alu_rr[op], s, d);
}

static void ja_alu32i(JitAsm *a, int op, int d, int32_t imm)
{
    x_rex(a, 0, 0, 0, d, false);
    if (imm >= -128 && imm <= 127) {
        ja_u8(a, 0x83);
        ja_u8(a, 0xc0 | (x_alu_ext[op] << 3) | (d & 7));
        ja_u8(a, imm);
    } else {
        ja_u8(a, 0x81);
        ja_u8(a, 0xc0 | (x_alu_ext[op] << 3) | (d & 7));
        ja_u32(a, imm);
    }
}

static void ja_cmpw(JitAsm *a, int r1, int r2)
{
    x_op_rr(a, 1, 0x39, r2, r1);
}

static void ja_shift32(JitAsm *a, int op, int d, int cnt)
{
    static const uint8_t ext[] = { 4, 7, 5 };
    assert(cnt == X_RCX);
    x_rex(a, 0, 0, 0, d, false);
    ja_u8(a, 0xd3);
    ja_u8(a, 0xc0 | (ext[op] << 3) | (d & 7));
}

static void ja_index(JitAsm *a, int base, int idx, int shift)
{
    bool disp = (base & 7) == X_RBP;
    x_rex(a, 1, base, idx, base, false);
    ja_u8(a, 0x8d);
    ja_u8(a, (disp ? 0x44 : 0x04) | ((base & 7) << 3));
    ja_u8(a, (shift << 6) | ((idx & 7) << 3) | (base & 7));
    if (disp)
        ja_u8(a, 0);
}

static void ja_inc32m(JitAsm *a, int base, int32_t off)
{
    x_rex(a, 0, 0, 0, base, false);
    ja_u8(a, 0x83);
    x_mem(a, 0, base, off);
    ja_u8(a, 1);
}

static void ja_dec32m(JitAsm *a, int base, int32_t off)
{
    x_rex(a, 0, 0, 0, base, false);
    ja_u8(a, 0x83);
    x_mem(a, 5, base, off);
    ja_u8(a, 1);
}

static const uint8_t x_cc[] = {
    [JC_EQ] = 0x4, [JC_NE] = 0x5, [JC_LT] = 0xc, [JC_GE] = 0xd,
    [JC_LE] = 0xe, [JC_GT] = 0xf, [JC_ULT] = 0x2, [JC_UGE] = 0x3,
    [JC_ULE] = 0x6, [JC_UGT] = 0x7, [JC_OV] = 0x0, [JC_NOV] = 0x1,
};

static void ja_jcc(JitAsm *a, int cond, int label)
{
    ja_u8(a, 0x0f);
    ja_u8(a, 0x80 | x_cc[cond]);
    ja_fixup(a, a->len, label, JFIX_JCC, cond);
    ja_u32(a, 0);
}

static void ja_jmp(JitAsm *a, int label)
{
    ja_u8(a, 0xe9);
    ja_fixup(a, a->len, label, JFIX_JMP, 0);
    ja_u32(a, 0);
}

static void ja_jcc_short(JitAsm *a, int cond, int label)
{
    ja_u8(a, 0x70 | x_cc[cond]);
    ja_fixup(a, a->len, label, JFIX_JCC_SHORT, cond);
    ja_u8(a, 0);
}

static void ja_jmp_short(JitAsm *a, int label)
{
    ja_u8(a, 0xeb);
    ja_fixup(a, a->len, label, JFIX_JMP_SHORT, 0);
    ja_u8(a, 0);
}

static void ja_call_label(JitAsm *a, int label)
{
    ja_u8(a, 0xe8);
    ja_fixup(a, a->len, label, JFIX_CALL, 0);
    ja_u32(a, 0);
}

static void ja_ret(JitAsm *a)
{
    ja_u8(a, 0xc3);
}

static void ja_get_sp(JitAsm *a, int d)
{
    ja_movw(a, d, JR_SP);
}

static void ja_set_sp(JitAsm *a, int s)
{
    ja_movw(a, JR_SP, s);
}

static void ja_mul32_ov(JitAsm *a, int d, int s, int label)
{
    x_rex(a, 0, d, 0, s, false);
    ja_u8(a, 0x0f);
    ja_u8(a, 0xaf);
    ja_u8(a, 0xc0 | ((d & 7) << 3) | (s & 7));
    ja_jcc(a, JC_OV, label);
}

static void ja_call(JitAsm *a, const void *fn)
{
    ja_movi(a, JR_SCRATCH, (intptr_t)fn);
    x_rex(a, 0, 0, 0, JR_SCRATCH, false);
    ja_u8(a, 0xff);
    ja_u8(a, 0xc0 | (2 << 3) | (JR_SCRATCH & 7));
}

static void x_push(JitAsm *a, int r)
{
    x_rex(a, 0, 0, 0, r, false);
    ja_u8(a, 0x50 + (r & 7));
}

static void x_pop(JitAsm *a, int r)
{
    x_rex(a, 0, 0, 0, r, false);
    ja_u8(a, 0x58 + (r & 7));
}

static void ja_prologue(JitAsm *a)
{
    x_push(a, X_RBP);
    x_op_rr(a, 1, 0x89, X_RSP, X_RBP);
    x_push(a, X_RBX);
    x_push(a, X_R12);
    x_push(a, X_R13);
    x_push(a, X_R14);
    x_push(a, X_R15);
    x_push(a, X_R15);
    ja_movw(a, JR_F, X_RDI);
    ja_ldw(a, JR_SP, JR_F, JIT_F(sp));
    ja_ldw(a, JR_VARS, JR_F, JIT_F(var_buf));
    ja_ldw(a, JR_ARGS, JR_F, JIT_F(arg_buf));
    ja_ldw(a, JR_CTX, JR_F, JIT_F(ctx));
    x_rex(a, 0, 0, 0, X_RSI, false);
    ja_u8(a, 0xff);
    ja_u8(a, 0xc0 | (4 << 3) | (X_RSI & 7));
}

static void ja_epilogue(JitAsm *a)
{
    x_pop(a, X_R15);
    x_pop(a, X_R15);
    x_pop(a, X_R14);
    x_pop(a, X_R13);
    x_pop(a, X_R12);
    x_pop(a, X_RBX);
    x_pop(a, X_RBP);
    ja_u8(a, 0xc3);
}

static bool ja_resolve(JitAsm *a)
{
    int i;
    for (i = 0; i < a->fixup_count; i++) {
        JitFixup *f = &a->fixups[i];
        int32_t target = a->labels[f->label];
        if (target < 0)
            return false;
        if (f->kind == JFIX_JCC_SHORT || f->kind == JFIX_JMP_SHORT) {
            int32_t off = target - (f->at + 1);
            if (off < INT8_MIN || off > INT8_MAX)
                return false;
            a->buf[f->at] = off;
        } else {
            ja_put32(a, f->at, target - (f->at + 4));
        }
    }
    return true;
}

#define JIT_ENTRY_BIT 0

#elif defined(JS_JIT_THUMB2)

#define JR_RET 0
#define JR_A0 0
#define JR_A1 1
#define JR_A2 2
#define JR_A3 3
#define JR_T0 0
#define JR_T1 1
#define JR_T2 2
#define JR_T3 3
#define JR_T4 14
#define JR_T5 9
#define JR_FLOAT_BIAS 11
#define JR_F 4
#define JR_SP 5
#define JR_VARS 6
#define JR_ARGS 8
#define JR_CTX 10
#define JR_SCRATCH 12
#define JIT_SP_BIAS 64
#if defined(__APPLE__)
#define JIT_SAVED_HIGH ((1 << 8) | (1 << 10) | (1 << 11))
#else
#define JIT_SAVED_HIGH ((1 << 8) | (1 << 9) | (1 << 10) | (1 << 11) | (1 << 12))
#endif

static void t_w(JitAsm *a, uint16_t hw1, uint16_t hw2)
{
    ja_u16(a, hw1);
    ja_u16(a, hw2);
}

static void t_movw16(JitAsm *a, int d, uint32_t imm, bool top)
{
    uint16_t hw1 = (top ? 0xf2c0 : 0xf240) | (((imm >> 11) & 1) << 10) | ((imm >> 12) & 0xf);
    uint16_t hw2 = (((imm >> 8) & 7) << 12) | (d << 8) | (imm & 0xff);
    t_w(a, hw1, hw2);
}

static void ja_movi(JitAsm *a, int d, intptr_t imm)
{
    uint32_t v = (uint32_t)imm;
    if (d < 8 && v <= 255) {
        ja_u16(a, 0x2000 | (d << 8) | v);
        return;
    }
    if (~v <= 255) {
        t_w(a, 0xf06f, (d << 8) | ~v);
        return;
    }
    t_movw16(a, d, v & 0xffff, false);
    if (v >> 16)
        t_movw16(a, d, v >> 16, true);
}

static void t_ldst(JitAsm *a, uint16_t op_imm12, uint16_t op_imm8, int r, int base, int32_t off)
{
    if (base == JR_SP)
        off += JIT_SP_BIAS;
    if (r < 8 && base < 8 && (uint32_t)off < 128 && !(off & 3) &&
        (op_imm12 == 0xf8d0 || op_imm12 == 0xf8c0)) {
        ja_u16(a, (op_imm12 == 0xf8d0 ? 0x6800 : 0x6000) | (off << 4) | (base << 3) | r);
    } else if (r < 8 && base < 8 && op_imm12 == 0xf8b0 && (uint32_t)off < 64 && !(off & 1)) {
        ja_u16(a, 0x8800 | (off << 5) | (base << 3) | r);
    } else if (r < 8 && base < 8 && op_imm12 == 0xf890 && (uint32_t)off < 32) {
        ja_u16(a, 0x7800 | (off << 6) | (base << 3) | r);
    } else if (off >= 0 && off < 4096) {
        t_w(a, op_imm12 | base, (r << 12) | off);
    } else if (off < 0 && off > -256) {
        t_w(a, op_imm8 | base, (r << 12) | 0xc00 | (-off));
    } else {
        ja_movi(a, JR_SCRATCH, off);
        t_w(a, 0xeb00 | JR_SCRATCH, (JR_SCRATCH << 8) | base);
        t_w(a, op_imm12 | JR_SCRATCH, r << 12);
    }
}

static void ja_ldw(JitAsm *a, int r, int base, int32_t off)
{
    t_ldst(a, 0xf8d0, 0xf850, r, base, off);
}

static void ja_stw(JitAsm *a, int r, int base, int32_t off)
{
    t_ldst(a, 0xf8c0, 0xf840, r, base, off);
}

#define ja_ld32 ja_ldw
#define ja_st32 ja_stw

static void ja_ld16u(JitAsm *a, int r, int base, int32_t off)
{
    t_ldst(a, 0xf8b0, 0xf830, r, base, off);
}

static void ja_ld8u(JitAsm *a, int r, int base, int32_t off)
{
    t_ldst(a, 0xf890, 0xf810, r, base, off);
}

static void ja_movw(JitAsm *a, int d, int s)
{
    if (d != s)
        ja_u16(a, 0x4600 | ((d & 8) << 4) | (s << 3) | (d & 7));
}

static void ja_alu32i(JitAsm *a, int op, int d, int32_t imm);

static void ja_testw(JitAsm *a, int r)
{
    ja_alu32i(a, JA_CMP, r, 0);
}

static void ja_leaw(JitAsm *a, int d, int base, int32_t off)
{
    if (base == JR_SP && d != JR_SP)
        off += JIT_SP_BIAS;
    if (off >= 0 && off < 4096)
        t_w(a, 0xf200 | (((off >> 11) & 1) << 10) | base,
            (((off >> 8) & 7) << 12) | (d << 8) | (off & 0xff));
    else if (off < 0 && off > -4096)
        t_w(a, 0xf2a0 | ((((-off) >> 11) & 1) << 10) | base,
            ((((-off) >> 8) & 7) << 12) | (d << 8) | ((-off) & 0xff));
    else {
        ja_movi(a, JR_SCRATCH, off);
        t_w(a, 0xeb00 | base, (d << 8) | JR_SCRATCH);
    }
}

static void ja_addwi(JitAsm *a, int r, int32_t imm)
{
    if (r < 8 && imm >= -255 && imm <= 255)
        ja_u16(a, (imm < 0 ? 0x3800 : 0x3000) | (r << 8) | (imm < 0 ? -imm : imm));
    else
        ja_leaw(a, r, r, imm);
}

static void ja_get_sp(JitAsm *a, int d)
{
    ja_leaw(a, d, JR_SP, 0);
}

static void ja_set_sp(JitAsm *a, int s)
{
    ja_leaw(a, JR_SP, s, -JIT_SP_BIAS);
}

static void ja_stwi(JitAsm *a, int base, int32_t off, int32_t imm)
{
    ja_movi(a, JR_SCRATCH, imm);
    ja_stw(a, JR_SCRATCH, base, off);
}

#define ja_st32i ja_stwi

static void ja_alu32(JitAsm *a, int op, int d, int s)
{
    if (d < 8 && s < 8) {
        switch (op) {
        case JA_ADD: ja_u16(a, 0x1800 | (s << 6) | (d << 3) | d); return;
        case JA_SUB: ja_u16(a, 0x1a00 | (s << 6) | (d << 3) | d); return;
        case JA_AND: ja_u16(a, 0x4000 | (s << 3) | d); return;
        case JA_OR:  ja_u16(a, 0x4300 | (s << 3) | d); return;
        case JA_XOR: ja_u16(a, 0x4040 | (s << 3) | d); return;
        case JA_CMP: ja_u16(a, 0x4280 | (s << 3) | d); return;
        }
    }
    switch (op) {
    case JA_ADD: t_w(a, 0xeb10 | d, (d << 8) | s); break;
    case JA_SUB: t_w(a, 0xebb0 | d, (d << 8) | s); break;
    case JA_AND: t_w(a, 0xea10 | d, (d << 8) | s); break;
    case JA_OR:  t_w(a, 0xea50 | d, (d << 8) | s); break;
    case JA_XOR: t_w(a, 0xea90 | d, (d << 8) | s); break;
    case JA_CMP: t_w(a, 0xebb0 | d, 0x0f00 | s); break;
    }
}

static void ja_alu32i(JitAsm *a, int op, int d, int32_t imm)
{
    if (d < 8 && (uint32_t)imm <= 255 && (op == JA_CMP || op == JA_ADD || op == JA_SUB)) {
        ja_u16(a, (op == JA_CMP ? 0x2800 : op == JA_ADD ? 0x3000 : 0x3800) | (d << 8) | imm);
    } else if (op == JA_AND && (uint32_t)imm <= 255) {
        t_w(a, 0xf010 | d, (d << 8) | imm);
    } else if (op == JA_AND && imm == INT32_MAX) {
        t_w(a, 0xf030 | d, 0x4000 | (d << 8));
    } else if (op == JA_CMP && imm >= 0 && imm <= 255) {
        t_w(a, 0xf1b0 | d, 0x0f00 | imm);
    } else if (op == JA_CMP && imm < 0 && imm >= -255) {
        t_w(a, 0xf110 | d, 0x0f00 | (-imm));
    } else if ((op == JA_ADD || op == JA_SUB) && imm >= 0 && imm <= 255) {
        t_w(a, (op == JA_ADD ? 0xf110 : 0xf1b0) | d, (d << 8) | imm);
    } else {
        ja_movi(a, JR_SCRATCH, imm);
        ja_alu32(a, op, d, JR_SCRATCH);
    }
}

static void ja_cmpw(JitAsm *a, int r1, int r2)
{
    ja_alu32(a, JA_CMP, r1, r2);
}

static void ja_shift32(JitAsm *a, int op, int d, int cnt)
{
    static const uint16_t opc[] = { 0xfa00, 0xfa40, 0xfa20 };
    t_w(a, 0xf000 | cnt, (JR_SCRATCH << 8) | 31);
    t_w(a, opc[op] | d, 0xf000 | (d << 8) | JR_SCRATCH);
}

static void ja_index(JitAsm *a, int base, int idx, int shift)
{
    if (!shift && base < 8 && idx < 8) {
        ja_u16(a, 0x1800 | (idx << 6) | (base << 3) | base);
        return;
    }
    t_w(a, 0xeb00 | base, ((shift >> 2) << 12) | (base << 8) | ((shift & 3) << 6) | idx);
}

static void ja_inc32m(JitAsm *a, int base, int32_t off)
{
    ja_ldw(a, JR_SCRATCH, base, off);
    t_w(a, 0xf100 | JR_SCRATCH, (JR_SCRATCH << 8) | 1);
    ja_stw(a, JR_SCRATCH, base, off);
}

static void ja_dec32m(JitAsm *a, int base, int32_t off)
{
    ja_ldw(a, JR_SCRATCH, base, off);
    t_w(a, 0xf1b0 | JR_SCRATCH, (JR_SCRATCH << 8) | 1);
    ja_stw(a, JR_SCRATCH, base, off);
}

static const uint8_t t_cc[] = {
    [JC_EQ] = 0, [JC_NE] = 1, [JC_LT] = 11, [JC_GE] = 10,
    [JC_LE] = 13, [JC_GT] = 12, [JC_ULT] = 3, [JC_UGE] = 2,
    [JC_ULE] = 9, [JC_UGT] = 8, [JC_OV] = 6, [JC_NOV] = 7,
};

static void ja_jcc(JitAsm *a, int cond, int label)
{
    ja_fixup(a, a->len, label, JFIX_JCC, t_cc[cond]);
    t_w(a, 0xf000, 0x8000);
}

static void ja_jmp(JitAsm *a, int label)
{
    ja_fixup(a, a->len, label, JFIX_JMP, 0);
    t_w(a, 0xf000, 0x9000);
}

static void ja_jcc_short(JitAsm *a, int cond, int label)
{
    ja_fixup(a, a->len, label, JFIX_JCC_SHORT, t_cc[cond]);
    ja_u16(a, 0xd000);
}

static void ja_jmp_short(JitAsm *a, int label)
{
    ja_fixup(a, a->len, label, JFIX_JMP_SHORT, 0);
    ja_u16(a, 0xe000);
}

static void ja_call_label(JitAsm *a, int label)
{
    ja_fixup(a, a->len, label, JFIX_CALL, 0);
    t_w(a, 0xf000, 0xd000);
}

static void ja_ret(JitAsm *a)
{
    ja_u16(a, 0x4770);
}

static void ja_mul32_ov(JitAsm *a, int d, int s, int label)
{
    t_w(a, 0xfb80 | d, (d << 12) | (JR_SCRATCH << 8) | s);
    t_w(a, 0xebb0 | JR_SCRATCH, 0x0f00 | (7 << 12) | (3 << 6) | (2 << 4) | d);
    ja_jcc(a, JC_NE, label);
}

static void ja_call(JitAsm *a, const void *fn)
{
    ja_movi(a, JR_SCRATCH, (intptr_t)fn);
    ja_u16(a, 0x4780 | (JR_SCRATCH << 3));
}

static void ja_prologue(JitAsm *a)
{
    ja_u16(a, 0xb5f0);
    ja_u16(a, 0xaf03);
    t_w(a, 0xe92d, JIT_SAVED_HIGH);
    ja_movw(a, JR_F, 0);
    ja_ldw(a, JR_SP, JR_F, JIT_F(sp));
    ja_addwi(a, JR_SP, -JIT_SP_BIAS);
    ja_ldw(a, JR_VARS, JR_F, JIT_F(var_buf));
    ja_ldw(a, JR_ARGS, JR_F, JIT_F(arg_buf));
    ja_ldw(a, JR_CTX, JR_F, JIT_F(ctx));
    ja_movi(a, JR_FLOAT_BIAS, JS_FLOAT64_TAG_ADDEND);
    ja_u16(a, 0x4700 | (1 << 3));
}

static void ja_epilogue(JitAsm *a)
{
    t_w(a, 0xe8bd, JIT_SAVED_HIGH);
    ja_u16(a, 0xbdf0);
}

static bool ja_resolve(JitAsm *a)
{
    int i;
    for (i = 0; i < a->fixup_count; i++) {
        JitFixup *f = &a->fixups[i];
        int32_t target = a->labels[f->label];
        int32_t off;
        uint32_t s, j1, j2;
        if (target < 0)
            return false;
        off = target - (f->at + 4);
        if (f->kind == JFIX_JCC_SHORT || f->kind == JFIX_JMP_SHORT) {
            bool conditional = f->kind == JFIX_JCC_SHORT;
            int32_t range = conditional ? 256 : 2048;
            uint16_t hw;
            if (off < -range || off >= range)
                return false;
            hw = conditional ? 0xd000 | (f->cond << 8) | ((off >> 1) & 0xff)
                : 0xe000 | ((off >> 1) & 0x7ff);
            a->buf[f->at] = hw;
            a->buf[f->at + 1] = hw >> 8;
        } else if (f->kind == JFIX_JCC) {
            uint16_t hw1, hw2;
            if (off < -(1 << 20) || off >= (1 << 20))
                return false;
            s = (off >> 20) & 1;
            j2 = (off >> 19) & 1;
            j1 = (off >> 18) & 1;
            hw1 = 0xf000 | (s << 10) | (f->cond << 6) | ((off >> 12) & 0x3f);
            hw2 = 0x8000 | (j1 << 13) | (j2 << 11) | ((off >> 1) & 0x7ff);
            a->buf[f->at] = hw1;
            a->buf[f->at + 1] = hw1 >> 8;
            a->buf[f->at + 2] = hw2;
            a->buf[f->at + 3] = hw2 >> 8;
        } else {
            uint16_t hw1, hw2;
            uint32_t i1, i2;
            if (off < -(1 << 24) || off >= (1 << 24))
                return false;
            s = (off >> 24) & 1;
            i1 = (off >> 23) & 1;
            i2 = (off >> 22) & 1;
            j1 = (!(i1 ^ s)) & 1;
            j2 = (!(i2 ^ s)) & 1;
            hw1 = 0xf000 | (s << 10) | ((off >> 12) & 0x3ff);
            hw2 = (f->kind == JFIX_CALL ? 0xd000 : 0x9000) | (j1 << 13) | (j2 << 11) | ((off >> 1) & 0x7ff);
            a->buf[f->at] = hw1;
            a->buf[f->at + 1] = hw1 >> 8;
            a->buf[f->at + 2] = hw2;
            a->buf[f->at + 3] = hw2 >> 8;
        }
    }
    return true;
}

#define JIT_ENTRY_BIT 1

static bool ja_pair(JitAsm *a, bool load, int r1, int r2, int base, int32_t off)
{
    if (base == JR_SP)
        off += JIT_SP_BIAS;
    if ((off & 3) || off < -1020 || off > 1020)
        return false;
    t_w(a, (load ? 0xe950 : 0xe940) | (off >= 0 ? 0x80 : 0) | base, (r1 << 12) | (r2 << 8) | ((off < 0 ? -off : off) >> 2));
    return true;
}

static void ja_jcc_float(JitAsm *a, int cond, bool sense, int label)
{
    static const uint8_t ordered[] = {
        [JC_EQ] = 0, [JC_NE] = 1, [JC_LT] = 4, [JC_GE] = 10, [JC_LE] = 9, [JC_GT] = 12,
    };
    ja_fixup(a, a->len, label, JFIX_JCC, sense ? ordered[cond] : ordered[cond] ^ 1);
    t_w(a, 0xf000, 0x8000);
}

#elif defined(JS_JIT_A32)

#define JR_RET 0
#define JR_A0 0
#define JR_A1 1
#define JR_A2 2
#define JR_A3 3
#define JR_T0 0
#define JR_T1 1
#define JR_T2 2
#define JR_T3 3
#define JR_T4 14
#define JR_FLOAT_BIAS 11
#define JR_F 4
#define JR_SP 5
#define JR_VARS 6
#define JR_ARGS 8
#define JR_CTX 10
#define JR_SCRATCH 12
#define JIT_SAVED_LOW ((1 << 4) | (1 << 5) | (1 << 6) | (1 << 7))
#define JIT_SAVED_HIGH ((1 << 8) | (1 << 10) | (1 << 11))
#define JIT_LITERAL_REACH 4000

enum {
    A32_AND, A32_EOR, A32_SUB, A32_RSB, A32_ADD, A32_ADC, A32_SBC, A32_RSC,
    A32_TST, A32_TEQ, A32_CMP, A32_CMN, A32_ORR, A32_MOV, A32_BIC, A32_MVN,
};

static void a_place_literals(JitAsm *a, bool reachable)
{
    int i, j, count = a->literal_count;
    if (!count || a->error)
        return;
    if (reachable)
        ja_u32(a, 0xea000000);
    int32_t start = a->len;
    for (i = 0; i < count && !a->error; i++) {
        JitLiteral *literal = &a->literals[i];
        for (j = 0; j < i && a->literals[j].value != literal->value; j++)
            continue;
        if (j < i) {
            literal->place = a->literals[j].place;
        } else {
            literal->place = a->len;
            ja_u32(a, literal->value);
        }
        if (!a->error) {
            uint32_t distance = literal->place - (literal->at + 8);
            a->buf[literal->at] = distance;
            a->buf[literal->at + 1] |= distance >> 8;
        }
    }
    if (reachable && !a->error)
        ja_put32(a, start - 4, 0xea000000 | ((((int32_t)a->len - (start + 4)) >> 2) & 0xffffff));
    a->literal_count = 0;
}

static void a_need(JitAsm *a, int bytes)
{
    if (a->literal_count &&
        (int32_t)a->len + bytes + 4 * a->literal_count - a->literals[0].at > JIT_LITERAL_REACH)
        a_place_literals(a, true);
}

static void a_w(JitAsm *a, uint32_t instruction)
{
    a_need(a, 4);
    ja_u32(a, instruction);
}

static int a_immediate(uint32_t value)
{
    int rotation;
    for (rotation = 0; rotation < 32; rotation += 2) {
        uint32_t base = rotation ? (value << rotation) | (value >> (32 - rotation)) : value;
        if (base <= 255)
            return (rotation << 7) | base;
    }
    return -1;
}

static void a_op(JitAsm *a, int op, bool flags, int d, int n, int m)
{
    a_w(a, 0xe0000000 | (op << 21) | (flags << 20) | (n << 16) | (d << 12) | m);
}

static void a_op_imm(JitAsm *a, int op, bool flags, int d, int n, int encoded)
{
    a_op(a, op, flags, d, n, (1 << 25) | encoded);
}

static uint32_t a_low_part(uint32_t value)
{
    return value ? value & (0xffu << (__builtin_ctz(value) & ~1)) : 0;
}

static void a_literal(JitAsm *a, int d, uint32_t value)
{
    a_need(a, 8);
    if (a->error)
        return;
    if (a->literal_count >= a->literal_cap) {
        int cap = max_int(64, a->literal_cap * 2);
        JitLiteral *literals = ja_resize(a, a->literals, sizeof(*literals) * a->literal_cap,
                                         sizeof(*literals) * cap);
        if (!literals) {
            a->error = true;
            return;
        }
        a->literals = literals;
        a->literal_cap = cap;
    }
    a->literals[a->literal_count].at = a->len;
    a->literals[a->literal_count].value = value;
    a->literal_count++;
    ja_u32(a, 0xe59f0000 | (d << 12));
}

static void ja_movi(JitAsm *a, int d, intptr_t imm)
{
    uint32_t v = (uint32_t)imm, low = a_low_part(v), inverted_low = a_low_part(~v);
    if (a_immediate(v) >= 0) {
        a_op_imm(a, A32_MOV, false, d, 0, a_immediate(v));
    } else if (a_immediate(~v) >= 0) {
        a_op_imm(a, A32_MVN, false, d, 0, a_immediate(~v));
    } else if (a_immediate(v & ~low) >= 0) {
        a_op_imm(a, A32_MOV, false, d, 0, a_immediate(v & ~low));
        a_op_imm(a, A32_ORR, false, d, d, a_immediate(low));
    } else if (a_immediate(~v & ~inverted_low) >= 0) {
        a_op_imm(a, A32_MVN, false, d, 0, a_immediate(~v & ~inverted_low));
        a_op_imm(a, A32_BIC, false, d, d, a_immediate(inverted_low));
    } else {
        a_literal(a, d, v);
    }
}

static void a_index_offset(JitAsm *a, int r, int32_t off)
{
    if (r == JR_SCRATCH)
        a->error = true;
    ja_movi(a, JR_SCRATCH, off);
}

static void a_word_or_byte(JitAsm *a, uint32_t op, int r, int base, int32_t off)
{
    uint32_t registers = (base << 16) | (r << 12);
    if (off > -4096 && off < 4096) {
        a_w(a, 0xe5000000 | op | registers | (off < 0 ? 0 : 1 << 23) | abs(off));
    } else {
        a_index_offset(a, r, off);
        a_w(a, 0xe7800000 | op | registers | JR_SCRATCH);
    }
}

static void ja_ldw(JitAsm *a, int r, int base, int32_t off)
{
    a_word_or_byte(a, 1 << 20, r, base, off);
}

static void ja_stw(JitAsm *a, int r, int base, int32_t off)
{
    a_word_or_byte(a, 0, r, base, off);
}

#define ja_ld32 ja_ldw
#define ja_st32 ja_stw

static void ja_ld16u(JitAsm *a, int r, int base, int32_t off)
{
    uint32_t registers = (base << 16) | (r << 12);
    if (off > -256 && off < 256) {
        uint32_t distance = abs(off);
        a_w(a, 0xe15000b0 | registers | (off < 0 ? 0 : 1 << 23) | ((distance >> 4) << 8) | (distance & 15));
    } else {
        a_index_offset(a, r, off);
        a_w(a, 0xe19000b0 | registers | JR_SCRATCH);
    }
}

static void ja_ld8u(JitAsm *a, int r, int base, int32_t off)
{
    a_word_or_byte(a, (1 << 20) | (1 << 22), r, base, off);
}

static void ja_movw(JitAsm *a, int d, int s)
{
    if (d != s)
        a_op(a, A32_MOV, false, d, 0, s);
}

static void ja_alu32i(JitAsm *a, int op, int d, int32_t imm);

static void ja_testw(JitAsm *a, int r)
{
    ja_alu32i(a, JA_CMP, r, 0);
}

static void ja_leaw(JitAsm *a, int d, int base, int32_t off)
{
    int op = off < 0 ? A32_SUB : A32_ADD;
    uint32_t distance = off < 0 ? -(uint32_t)off : (uint32_t)off, low = a_low_part(distance);
    if (a_immediate(distance) >= 0) {
        a_op_imm(a, op, false, d, base, a_immediate(distance));
    } else if (a_immediate(distance & ~low) >= 0) {
        a_op_imm(a, op, false, d, base, a_immediate(distance & ~low));
        a_op_imm(a, op, false, d, d, a_immediate(low));
    } else {
        ja_movi(a, JR_SCRATCH, off);
        a_op(a, A32_ADD, false, d, base, JR_SCRATCH);
    }
}

static void ja_addwi(JitAsm *a, int r, int32_t imm)
{
    ja_leaw(a, r, r, imm);
}

static void ja_get_sp(JitAsm *a, int d)
{
    ja_movw(a, d, JR_SP);
}

static void ja_set_sp(JitAsm *a, int s)
{
    ja_movw(a, JR_SP, s);
}

static void ja_stwi(JitAsm *a, int base, int32_t off, int32_t imm)
{
    ja_movi(a, JR_SCRATCH, imm);
    ja_stw(a, JR_SCRATCH, base, off);
}

#define ja_st32i ja_stwi

static void ja_alu32(JitAsm *a, int op, int d, int s)
{
    static const uint8_t opc[] = { A32_ADD, A32_SUB, A32_AND, A32_ORR, A32_EOR, A32_CMP };
    a_op(a, opc[op], true, op == JA_CMP ? 0 : d, d, s);
}

static void ja_alu32i(JitAsm *a, int op, int d, int32_t imm)
{
    static const uint8_t opc[] = { A32_ADD, A32_SUB, A32_AND, A32_ORR, A32_EOR, A32_CMP };
    int result = op == JA_CMP ? 0 : d;
    int negated = a_immediate(-(uint32_t)imm);
    if (a_immediate(imm) >= 0) {
        a_op_imm(a, opc[op], true, result, d, a_immediate(imm));
    } else if (negated >= 0 && (op == JA_ADD || op == JA_SUB || op == JA_CMP)) {
        a_op_imm(a, op == JA_ADD ? A32_SUB : op == JA_SUB ? A32_ADD : A32_CMN, true, result, d, negated);
    } else if (op == JA_AND && a_immediate(~(uint32_t)imm) >= 0) {
        a_op_imm(a, A32_BIC, true, d, d, a_immediate(~(uint32_t)imm));
    } else {
        ja_movi(a, JR_SCRATCH, imm);
        ja_alu32(a, op, d, JR_SCRATCH);
    }
}

static void ja_cmpw(JitAsm *a, int r1, int r2)
{
    ja_alu32(a, JA_CMP, r1, r2);
}

static void ja_shift32(JitAsm *a, int op, int d, int cnt)
{
    static const uint8_t type[] = { 0, 2, 1 };
    a_op_imm(a, A32_AND, false, JR_SCRATCH, cnt, 31);
    a_op(a, A32_MOV, false, d, 0, (JR_SCRATCH << 8) | (type[op] << 5) | (1 << 4) | d);
}

static void ja_index(JitAsm *a, int base, int idx, int shift)
{
    a_op(a, A32_ADD, false, base, base, (shift << 7) | idx);
}

static void a_only_when(JitAsm *a, int condition)
{
    if (!a->error)
        a->buf[a->len - 1] = (condition << 4) | (a->buf[a->len - 1] & 15);
}

static void ja_inc32m(JitAsm *a, int base, int32_t off)
{
    ja_ldw(a, JR_SCRATCH, base, off);
    a_op_imm(a, A32_ADD, false, JR_SCRATCH, JR_SCRATCH, 1);
    ja_stw(a, JR_SCRATCH, base, off);
}

static void a_branch(JitAsm *a, int condition, int label, int kind)
{
    a_need(a, 4);
    ja_fixup(a, a->len, label, kind, condition);
    ja_u32(a, 0);
}

static const uint8_t a_cc[] = {
    [JC_EQ] = 0, [JC_NE] = 1, [JC_LT] = 11, [JC_GE] = 10,
    [JC_LE] = 13, [JC_GT] = 12, [JC_ULT] = 3, [JC_UGE] = 2,
    [JC_ULE] = 9, [JC_UGT] = 8, [JC_OV] = 6, [JC_NOV] = 7,
};

static void ja_jcc(JitAsm *a, int cond, int label)
{
    a_branch(a, a_cc[cond], label, JFIX_JCC);
}

static void ja_jmp(JitAsm *a, int label)
{
    a_branch(a, 14, label, JFIX_JMP);
}

#define ja_jcc_short ja_jcc
#define ja_jmp_short ja_jmp

static void ja_call_label(JitAsm *a, int label)
{
    a_branch(a, 14, label, JFIX_CALL);
}

static void ja_ret(JitAsm *a)
{
    a_w(a, 0xe12fff1e);
}

static void ja_mul32_ov(JitAsm *a, int d, int s, int label)
{
    a_w(a, 0xe0c00090 | (JR_SCRATCH << 16) | (d << 12) | (s << 8) | d);
    a_op(a, A32_CMP, true, 0, JR_SCRATCH, (31 << 7) | (2 << 5) | d);
    ja_jcc(a, JC_NE, label);
}

static void a_call_when(JitAsm *a, const void *fn, int condition)
{
    a_need(a, 8);
    if (a->error)
        return;
    if (a->call_count >= a->call_cap) {
        int cap = max_int(64, a->call_cap * 2);
        JSJitCall *calls = ja_resize(a, a->calls, sizeof(*calls) * a->call_cap, sizeof(*calls) * cap);
        if (!calls) {
            a->error = true;
            return;
        }
        a->calls = calls;
        a->call_cap = cap;
    }
    a->calls[a->call_count].at = a->len;
    a->calls[a->call_count].function = (uint32_t)(uintptr_t)fn;
    a->call_count++;
    ja_u32(a, (uint32_t)condition << 28);
}

static void ja_call(JitAsm *a, const void *fn)
{
    a_call_when(a, fn, 14);
}

static void ja_prologue(JitAsm *a)
{
    a_w(a, 0xe92d0000 | JIT_SAVED_LOW | (1 << 14));
    a_op_imm(a, A32_ADD, false, 7, 13, 12);
    a_w(a, 0xe92d0000 | JIT_SAVED_HIGH);
    ja_movw(a, JR_F, 0);
    ja_ldw(a, JR_SP, JR_F, JIT_F(sp));
    ja_ldw(a, JR_VARS, JR_F, JIT_F(var_buf));
    ja_ldw(a, JR_ARGS, JR_F, JIT_F(arg_buf));
    ja_ldw(a, JR_CTX, JR_F, JIT_F(ctx));
    ja_movi(a, JR_FLOAT_BIAS, JS_FLOAT64_TAG_ADDEND);
    a_w(a, 0xe12fff10 | 1);
}

static uint32_t a_branch_offset(int32_t from, int32_t to)
{
    return ((to - (from + 8)) >> 2) & 0xffffff;
}

static void ja_epilogue(JitAsm *a)
{
    int i, j;
    a_w(a, 0xe8bd0000 | JIT_SAVED_HIGH);
    a_w(a, 0xe8bd0000 | JIT_SAVED_LOW | (1 << 15));
    a_place_literals(a, false);
    for (i = 0; i < a->call_count; i++) {
        JSJitCall *call = &a->calls[i];
        for (j = 0; j < i && a->calls[j].function != call->function; j++)
            continue;
        if (j < i) {
            call->veneer = a->calls[j].veneer;
        } else {
            call->veneer = a->len;
            ja_u32(a, 0xe51ff004);
            ja_u32(a, call->function);
        }
        if (a->error)
            return;
        ja_put32(a, call->at, ((uint32_t)a->buf[call->at + 3] << 24) | 0x0b000000 |
                 a_branch_offset(call->at, call->veneer));
    }
}

static bool ja_resolve(JitAsm *a)
{
    int i;
    for (i = 0; i < a->fixup_count; i++) {
        JitFixup *f = &a->fixups[i];
        int32_t target = a->labels[f->label];
        if (target < 0 || a->len >= 1 << 25)
            return false;
        ja_put32(a, f->at, ((uint32_t)f->cond << 28) | (f->kind == JFIX_CALL ? 0x0b000000 : 0x0a000000) |
                 a_branch_offset(f->at, target));
    }
    return true;
}

static void a_link_calls(uint8_t *code, const JSJitCall *calls, int count)
{
    int i;
    for (i = 0; i < count; i++) {
        uint32_t *place = (uint32_t *)(void *)(code + calls[i].at);
        int64_t distance = (int64_t)calls[i].function - ((int64_t)(uintptr_t)place + 8);
        if (distance >= -(1 << 25) && distance < 1 << 25 && !(calls[i].function & 3))
            *place = (*place & 0xff000000) | ((uint32_t)(distance >> 2) & 0xffffff);
    }
}

#define JIT_ENTRY_BIT 0

static bool ja_pair(JitAsm *a, bool load, int r1, int r2, int base, int32_t off)
{
    uint32_t distance = abs(off);
    if ((r1 & 1) || r2 != r1 + 1 || r1 == JR_T4 || (off & 3) || distance > 255)
        return false;
    a_w(a, 0xe14000d0 | (load ? 0 : 1 << 5) | (off < 0 ? 0 : 1 << 23) | (base << 16) | (r1 << 12) |
        ((distance >> 4) << 8) | (distance & 15));
    return true;
}

static void ja_jcc_float(JitAsm *a, int cond, bool sense, int label)
{
    static const uint8_t ordered[] = {
        [JC_EQ] = 0, [JC_NE] = 1, [JC_LT] = 4, [JC_GE] = 10, [JC_LE] = 9, [JC_GT] = 12,
    };
    a_branch(a, sense ? ordered[cond] : ordered[cond] ^ 1, label, JFIX_JCC);
}

#endif

#include "quickjs-jit-arm.h"

#if defined(JS_JIT_ARM)
#define JIT_CALL_HELPER js_jit_call_direct
#else
#define JIT_CALL_HELPER js_jit_call
#endif

static __attribute__((used)) void js_jit_free_value(JSContext *ctx, JSValue *pv)
{
    js_free_value_rt(ctx->rt, *pv);
}

static int js_jit_to_bool_free(JSContext *ctx, JSValue *pv)
{
    return JS_ToBoolFree(ctx, *pv);
}

static JSValue *js_jit_step(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    const uint8_t *next = pc + short_opcode_info(*pc).size;
    f->sp = sp;
    f->pc = (uint8_t *)pc;
    f->status = JS_JIT_BAILOUT;
    JS_CallInternal(f->ctx, f->sf->cur_func, JS_UNDEFINED, JS_UNDEFINED, 0,
                    (JSValueConst *)(void *)f, JS_CALL_FLAG_JIT_STEP);
    if (f->status == JS_JIT_CONTINUE) {
        if (f->pc == next)
            return f->sp;
        f->status = JS_JIT_BAILOUT;
    }
    return NULL;
}

static int js_jit_poll(JSContext *ctx)
{
    return __js_poll_interrupts(ctx);
}

static __attribute__((used)) JSValue *js_jit_exception(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    f->sp = sp;
    f->pc = (uint8_t *)pc;
    f->status = JS_JIT_EXCEPTION;
    return NULL;
}

static bool js_jit_may_be_numeric_index(JSRuntime *rt, JSAtom atom)
{
    const JSAtomStruct *name = rt->atom_array[atom];
    int first;

    if (name->atom_type != JS_ATOM_TYPE_STRING || name->len == 0)
        return false;
    if (name->is_wide_char)
        return true;
    first = str8((JSString *)name)[0];
    return is_num(first) || first == '-' || first == 'I' || first == 'N';
}

static bool js_jit_ordinary_for_atom(JSRuntime *rt, JSObject *p, JSAtom atom)
{
    if (!p->is_exotic)
        return true;
    if (__JS_AtomIsTaggedInt(atom))
        return false;
    return p->class_id == JS_CLASS_ARRAY
        || (is_typed_array(p->class_id) && !js_jit_may_be_numeric_index(rt, atom));
}

static bool js_jit_readable_for_atom(JSRuntime *rt, JSObject *p, JSAtom atom)
{
    return js_jit_ordinary_for_atom(rt, p, atom)
        || (p->class_id == JS_CLASS_STRING && !__JS_AtomIsTaggedInt(atom));
}

static void js_jit_ic_release(JSRuntime *rt, const JSJitICEntry *e)
{
    if (!e->shape)
        return;
    if (e->offset == JIT_IC_TRANSITION)
        js_free_shape(rt, e->next_shape);
    js_free_shape(rt, e->shape);
}

static void js_jit_ic_store(JSRuntime *rt, JSJitIC *ic, JSJitICEntry entry)
{
    JSJitICEntry previous;
    int i;

    for (i = 0; i < JIT_IC_WAYS; i++) {
        if (ic->e[i].shape == entry.shape)
            break;
    }
    if (i == JIT_IC_WAYS) {
        i = ic->next;
        ic->next = (i + 1) % JIT_IC_WAYS;
    }
    previous = ic->e[i];
    ic->e[i] = entry;
    if (ic->own_shape == previous.shape)
        ic->own_shape = NULL;
    if (!entry.holder && entry.offset <= INT32_MAX) {
        ic->own_shape = entry.shape;
        ic->own_offset = entry.offset;
    }
    js_jit_ic_release(rt, &previous);
}

static void js_jit_ic_set(JSRuntime *rt, JSJitIC *ic, JSObject *receiver, JSObject *holder,
                          uint32_t offset, JSAtom atom)
{
    JSShape *sh = receiver->shape;

    if (!sh->is_hashed && (receiver->extensible || receiver->class_id != JS_CLASS_OBJECT)) {
        if (ic->unhashed_updates >= JIT_UNHASHED_MAX_UPDATES)
            return;
        ic->unhashed_updates++;
    }
    js_jit_ic_store(rt, ic, (JSJitICEntry) {
        .shape = js_dup_shape(sh),
        .holder = holder,
        .offset = offset,
        .epoch = *js_prototype_epoch(rt, atom),
    });
}

static JSJitICEntry *js_jit_find_transition(JSJitIC *ic, const JSObject *p)
{
    JSJitICEntry *e;
    int i;

    if (p->is_exotic || !p->extensible || p->is_prototype)
        return NULL;
    for (i = 0; i < JIT_IC_WAYS; i++) {
        e = &ic->e[i];
        if (e->shape == p->shape && e->offset == JIT_IC_TRANSITION)
            return e;
    }
    return NULL;
}

static bool js_jit_inherits_plain_write(JSRuntime *rt, JSObject *p, JSAtom atom)
{
    JSProperty *pr;
    JSShapeProperty *prs;

    for (p = p->shape->proto; p; p = p->shape->proto) {
        prs = find_own_property(&pr, p, atom);
        if (prs)
            return (prs->flags & (JS_PROP_TMASK | JS_PROP_WRITABLE | JS_PROP_LENGTH)) == JS_PROP_WRITABLE;
        if (!js_jit_ordinary_for_atom(rt, p, atom))
            return false;
    }
    return true;
}

static bool js_jit_can_add_field(JSRuntime *rt, JSObject *p, JSAtom atom, bool uses_prototype)
{
    return !p->is_exotic && p->extensible && !p->is_prototype && p->shape->is_hashed
        && p->shape->prop_count < JIT_TRANSITION_MAX_PROPERTIES
        && (!uses_prototype || js_jit_inherits_plain_write(rt, p, atom));
}

static JSProperty *js_jit_add_cached_field(JSContext *ctx, JSObject *p, JSShape *next)
{
    JSShape *previous = p->shape;

    if (next->prop_size != previous->prop_size) {
        JSProperty *prop = resize_object_prop(ctx, p, previous->prop_size, next->prop_size);
        if (unlikely(!prop))
            return NULL;
        p->prop = prop;
    }
    p->shape = js_dup_shape(next);
    js_free_shape(ctx->rt, previous);
    return &p->prop[next->prop_count - 1];
}

static JSProperty *js_jit_add_field(JSContext *ctx, JSJitIC *ic, JSObject *p, JSAtom atom)
{
    JSRuntime *rt = ctx->rt;
    JSJitICEntry *known = js_jit_find_transition(ic, p);
    JSShape *previous;
    JSProperty *pr;

    if (known) {
        known->epoch = *js_prototype_epoch(rt, atom);
        return js_jit_add_cached_field(ctx, p, known->next_shape);
    }
    if (ic->transition_updates >= JIT_TRANSITION_MAX_UPDATES)
        return add_property(ctx, p, atom, JS_PROP_C_W_E);
    previous = js_dup_shape(p->shape);
    pr = add_property(ctx, p, atom, JS_PROP_C_W_E);
    if (!pr || !p->shape->is_hashed) {
        js_free_shape(rt, previous);
        return pr;
    }
    pr->u.value = JS_UNDEFINED;
    ic->transition_updates++;
    js_jit_ic_store(rt, ic, (JSJitICEntry) {
        .shape = previous,
        .next_shape = js_dup_shape(p->shape),
        .offset = JIT_IC_TRANSITION,
        .epoch = *js_prototype_epoch(rt, atom),
    });
    return pr;
}

static bool js_jit_is_native_accessor(const JSObject *function)
{
    const int cproto = function->u.cfunc.cproto;

    return function->class_id == JS_CLASS_C_FUNCTION
        && (cproto == JS_CFUNC_getter || cproto == JS_CFUNC_getter_magic
            || cproto == JS_CFUNC_setter || cproto == JS_CFUNC_setter_magic);
}

static JSValue js_jit_call_native_accessor(JSContext *ctx, JSObject *function, JSValueConst this_obj,
                                           JSValueConst argument)
{
    JSRuntime *rt = ctx->rt;
    JSContext *realm = function->u.cfunc.realm;
    const JSCFunctionType native = function->u.cfunc.c_function;
    const int magic = function->u.cfunc.magic;
    JSStackFrame frame;
    JSValue result;

    if (js_poll_interrupts(ctx))
        return JS_EXCEPTION;
    if (js_check_stack_overflow(rt, 0))
        return JS_ThrowStackOverflow(ctx);
    frame.prev_frame = rt->current_stack_frame;
    frame.cur_func = JS_MKPTR(JS_TAG_OBJECT, function);
    frame.arg_buf = (JSValue *)&argument;
    frame.arg_count = 1;
    frame.is_strict_mode = false;
    frame.is_constructor = false;
    rt->current_stack_frame = &frame;
    switch (function->u.cfunc.cproto) {
    case JS_CFUNC_getter:
        result = native.getter(realm, this_obj);
        break;
    case JS_CFUNC_getter_magic:
        result = native.getter_magic(realm, this_obj, magic);
        break;
    case JS_CFUNC_setter:
        result = native.setter(realm, this_obj, argument);
        break;
    default:
        result = native.setter_magic(realm, this_obj, argument, magic);
        break;
    }
    rt->current_stack_frame = frame.prev_frame;
    return result;
}

static JSValue js_jit_call_accessor(JSContext *ctx, JSObject *function, JSValueConst this_obj,
                                    int argc, JSValueConst *argv)
{
    JSValue held = js_dup(JS_MKPTR(JS_TAG_OBJECT, function));
    JSValue result;

    if (js_jit_is_native_accessor(function))
        result = js_jit_call_native_accessor(ctx, function, this_obj, argc ? argv[0] : JS_UNDEFINED);
    else
        result = js_dispatch_call(ctx, held, this_obj, argc, argv, 0);
    JS_FreeValue(ctx, held);
    return result;
}

static JSValue js_jit_call_getter(JSJitFrame *f, JSProperty *pr, JSValueConst obj,
                                  const uint8_t *next)
{
    if (!pr->u.getset.getter)
        return JS_UNDEFINED;
    f->sf->cur_pc = (uint8_t *)next;
    return js_jit_call_accessor(f->ctx, pr->u.getset.getter, obj, 0, NULL);
}

static int js_jit_call_setter(JSContext *ctx, JSProperty *pr, JSValueConst obj, JSValue value)
{
    JSObject *setter = pr->u.getset.setter;
    JSValue result;

    if (!setter)
        return call_setter(ctx, NULL, obj, value, JS_PROP_THROW_STRICT);
    result = js_jit_call_accessor(ctx, setter, obj, 1, vc(&value));
    JS_FreeValue(ctx, value);
    if (JS_IsException(result))
        return -1;
    JS_FreeValue(ctx, result);
    return true;
}

static JSProperty *js_jit_cached_accessor(JSRuntime *rt, JSJitIC *ic, JSValueConst obj, JSAtom atom)
{
    JSObject *p;
    JSJitICEntry *e;
    int i;

    if (JS_VALUE_GET_TAG(obj) != JS_TAG_OBJECT)
        return NULL;
    p = JS_VALUE_GET_OBJ(obj);
    if (!js_jit_ordinary_for_atom(rt, p, atom))
        return NULL;
    for (i = 0; i < JIT_IC_WAYS; i++) {
        e = &ic->e[i];
        if (e->shape != p->shape)
            continue;
        if (!(e->offset & JIT_IC_GETTER) || e->offset == JIT_IC_ABSENT || e->offset == JIT_IC_TRANSITION
            || (e->holder && e->epoch != *js_prototype_epoch(rt, atom)))
            return NULL;
        return (JSProperty *)((uint8_t *)(e->holder ? e->holder : p)->prop + (e->offset & ~JIT_IC_GETTER));
    }
    return NULL;
}

static bool js_jit_is_string(JSValueConst value)
{
    return JS_VALUE_GET_TAG(value) == JS_TAG_STRING || JS_VALUE_GET_TAG(value) == JS_TAG_STRING_ROPE;
}

static JSObject *js_jit_primitive_prototype(JSContext *ctx, JSValueConst value, JSAtom atom)
{
    int tag = JS_VALUE_GET_NORM_TAG(value);
    JSValueConst proto;

    if (__JS_AtomIsTaggedInt(atom))
        return NULL;
    if (js_jit_is_string(value) && atom != JS_ATOM_length)
        proto = ctx->class_proto[JS_CLASS_STRING];
    else if (tag == JS_TAG_INT || tag == JS_TAG_FLOAT64)
        proto = ctx->class_proto[JS_CLASS_NUMBER];
    else if (tag == JS_TAG_BOOL)
        proto = ctx->class_proto[JS_CLASS_BOOLEAN];
    else
        return NULL;
    return JS_VALUE_GET_TAG(proto) == JS_TAG_OBJECT ? JS_VALUE_GET_OBJ(proto) : NULL;
}

static bool js_jit_cached_primitive_value(JSContext *ctx, const JSJitIC *ic, JSValueConst obj, JSValue *value)
{
    const JSObject *proto = js_jit_primitive_prototype(ctx, obj, ic->atom);
    const JSJitICEntry *e;
    int i;

    if (!proto)
        return false;
    for (i = 0; i < JIT_IC_WAYS; i++) {
        e = &ic->e[i];
        if (e->shape != proto->shape)
            continue;
        if (e->holder && e->epoch != *js_prototype_epoch(ctx->rt, ic->atom))
            return false;
        if (e->holder && e->offset == JIT_IC_ABSENT) {
            *value = JS_UNDEFINED;
            return true;
        }
        if (e->offset > INT32_MAX)
            return false;
        *value = js_dup(*(const JSValue *)((const uint8_t *)(e->holder ? e->holder : proto)->prop + e->offset));
        return true;
    }
    return false;
}

static JSValue js_jit_get_field_ic_value(JSJitFrame *f, JSValueConst obj, JSAtom atom,
                                         const uint8_t *next, JSJitIC *ic)
{
    JSRuntime *rt = f->ctx->rt;
    JSObject *receiver, *p;
    JSProperty *pr;
    JSShapeProperty *prs;
    uint32_t offset;

    receiver = JS_VALUE_GET_TAG(obj) == JS_TAG_OBJECT ? JS_VALUE_GET_OBJ(obj)
        : js_jit_primitive_prototype(f->ctx, obj, atom);
    if (likely(receiver)) {
        p = receiver;
        for (;;) {
            prs = find_own_property(&pr, p, atom);
            if (prs) {
                offset = (uint8_t *)pr - (uint8_t *)p->prop;
                if (unlikely(prs->flags & JS_PROP_TMASK)) {
                    if ((prs->flags & JS_PROP_TMASK) != JS_PROP_GETSET)
                        break;
                    js_jit_ic_set(rt, ic, receiver, p == receiver ? NULL : p, offset | JIT_IC_GETTER, atom);
                    return js_jit_call_getter(f, pr, obj, next);
                }
                js_jit_ic_set(rt, ic, receiver, p == receiver ? NULL : p, offset, atom);
                return js_dup(pr->u.value);
            }
            if (unlikely(!js_jit_readable_for_atom(rt, p, atom))) {
                f->sf->cur_pc = (uint8_t *)next;
                return JS_GetPropertyInternal(f->ctx, JS_MKPTR(JS_TAG_OBJECT, p), atom, obj, false);
            }
            if (!p->shape->proto) {
                if (p != receiver)
                    js_jit_ic_set(rt, ic, receiver, p, JIT_IC_ABSENT, atom);
                return JS_UNDEFINED;
            }
            p = p->shape->proto;
        }
    }
    f->sf->cur_pc = (uint8_t *)next;
    return JS_GetPropertyInternal(f->ctx, obj, atom, obj, false);
}

static JSValue *js_jit_get_field_ic(JSJitFrame *f, JSValue *sp, const uint8_t *arg)
{
    JSRuntime *rt = f->ctx->rt;
    JSJitIC *ic = (JSJitIC *)arg;
    const uint8_t *next = f->b->byte_code_buf + ic->pc + ic->size;
    JSProperty *getter = js_jit_cached_accessor(rt, ic, sp[-1], ic->atom);
    JSValue val;
    if (getter) {
        rt->jit_stats.field_getter_hits++;
        val = js_jit_call_getter(f, getter, sp[-1], next);
    } else if (js_jit_cached_primitive_value(f->ctx, ic, sp[-1], &val)) {
        rt->jit_stats.string_method_hits++;
    } else {
        rt->jit_stats.field_slow_paths++;
        val = js_jit_get_field_ic_value(f, sp[-1], ic->atom, next, ic);
    }
    if (unlikely(JS_IsException(val)))
        return js_jit_exception(f, sp, next);
    if (ic->op == OP_get_field2) {
        *sp++ = val;
    } else {
        JS_FreeValue(f->ctx, sp[-1]);
        sp[-1] = val;
    }
    return sp;
}

static JSProperty *js_jit_find_setter(JSRuntime *rt, JSJitIC *ic, JSObject *receiver, JSAtom atom)
{
    JSObject *p;
    JSProperty *pr;
    JSShapeProperty *prs;

    for (p = receiver; p; p = p->shape->proto) {
        prs = find_own_property(&pr, p, atom);
        if (prs) {
            if ((prs->flags & JS_PROP_TMASK) != JS_PROP_GETSET)
                return NULL;
            js_jit_ic_set(rt, ic, receiver, p == receiver ? NULL : p,
                          ((uint8_t *)pr - (uint8_t *)p->prop) | JIT_IC_GETTER, atom);
            return pr;
        }
        if (!js_jit_ordinary_for_atom(rt, p, atom))
            return NULL;
    }
    return NULL;
}

static JSValue *js_jit_put_field_ic(JSJitFrame *f, JSValue *sp, const uint8_t *arg)
{
    JSContext *ctx = f->ctx;
    JSRuntime *rt = ctx->rt;
    JSJitIC *ic = (JSJitIC *)arg;
    const uint8_t *next = f->b->byte_code_buf + ic->pc + ic->size;
    JSValue obj = sp[-2];
    JSAtom atom = ic->atom;
    JSObject *p;
    JSProperty *pr;
    JSShapeProperty *prs;
    JSProperty *accessor = NULL;
    int ret;

    if (likely(JS_VALUE_GET_TAG(obj) == JS_TAG_OBJECT)) {
        const JSJitICEntry *transition;
        p = JS_VALUE_GET_OBJ(obj);
        transition = js_jit_find_transition(ic, p);
        if (transition && transition->epoch == *ic->current_epoch) {
            rt->jit_stats.field_transitions++;
            pr = js_jit_add_cached_field(ctx, p, transition->next_shape);
            if (unlikely(!pr))
                return js_jit_exception(f, sp, next);
            pr->u.value = sp[-1];
            JS_FreeValue(ctx, obj);
            return sp - 2;
        }
        accessor = js_jit_cached_accessor(rt, ic, obj, atom);
        if (accessor)
            goto call_accessor;
        rt->jit_stats.field_slow_paths++;
        prs = find_own_property(&pr, p, atom);
        if (!prs && js_jit_can_add_field(rt, p, atom, true)) {
            pr = js_jit_add_field(ctx, ic, p, atom);
            if (unlikely(!pr))
                return js_jit_exception(f, sp, next);
            pr->u.value = sp[-1];
            JS_FreeValue(ctx, obj);
            return sp - 2;
        }
        if (prs && likely((prs->flags & (JS_PROP_TMASK | JS_PROP_WRITABLE |
                                         JS_PROP_LENGTH)) == JS_PROP_WRITABLE)) {
            js_jit_ic_set(rt, ic, p, NULL, (uint8_t *)pr - (uint8_t *)p->prop, atom);
            set_value(ctx, &pr->u.value, sp[-1]);
            JS_FreeValue(ctx, obj);
            return sp - 2;
        }
        accessor = js_jit_find_setter(rt, ic, p, atom);
    }
call_accessor:
    f->sf->cur_pc = (uint8_t *)next;
    if (accessor)
        ret = js_jit_call_setter(ctx, accessor, obj, sp[-1]);
    else
        ret = JS_SetPropertyInternal2(ctx, obj, atom, sp[-1], obj, JS_PROP_THROW_STRICT);
    JS_FreeValue(ctx, obj);
    sp -= 2;
    if (unlikely(ret < 0))
        return js_jit_exception(f, sp, next);
    return sp;
}

static JSAtom js_jit_interned_key(JSRuntime *rt, JSValueConst key)
{
    JSString *str;

    if (JS_VALUE_GET_TAG(key) != JS_TAG_STRING)
        return JS_ATOM_NULL;
    str = JS_VALUE_GET_STRING(key);
    if (str->atom_type == JS_ATOM_TYPE_STRING)
        return js_get_atom_index(rt, str);
    return str->atom_type == 0 && str->hash != 0 ? str->hash_next : JS_ATOM_NULL;
}

static JSValue *js_jit_get_array_el(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    JSValue val;
    JSAtom atom;

    if (JS_VALUE_GET_TAG(sp[-2]) == JS_TAG_OBJECT &&
        JS_VALUE_GET_TAG(sp[-1]) == JS_TAG_INT &&
        js_get_fast_array_element(ctx, JS_VALUE_GET_OBJ(sp[-2]),
                                  JS_VALUE_GET_INT(sp[-1]), &val)) {
    } else {
        f->sf->cur_pc = (uint8_t *)pc + 1;
        atom = js_jit_interned_key(ctx->rt, sp[-1]);
        if (likely(atom != JS_ATOM_NULL)) {
            val = JS_GetPropertyInternal(ctx, sp[-2], atom, sp[-2], false);
            JS_FreeValue(ctx, sp[-1]);
        } else {
            val = JS_GetPropertyValue(ctx, sp[-2], sp[-1]);
        }
    }
    if (pc[0] != OP_get_array_el2) {
        JS_FreeValue(ctx, sp[-2]);
        sp--;
    }
    sp[-1] = val;
    if (unlikely(JS_IsException(val)))
        return js_jit_exception(f, sp, pc + 1);
    return sp;
}

static JSValue *js_jit_put_array_el(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    JSAtom atom = js_jit_interned_key(ctx->rt, sp[-2]);
    int ret;

    f->sf->cur_pc = (uint8_t *)pc + 1;
    if (atom != JS_ATOM_NULL) {
        ret = JS_SetPropertyInternal2(ctx, sp[-3], atom, sp[-1], sp[-3], JS_PROP_THROW_STRICT);
        JS_FreeValue(ctx, sp[-2]);
    } else {
        ret = JS_SetPropertyValue(ctx, sp[-3], sp[-2], sp[-1], JS_PROP_THROW_STRICT);
    }
    JS_FreeValue(ctx, sp[-3]);
    sp -= 3;
    if (unlikely(ret < 0))
        return js_jit_exception(f, sp, pc + 1);
    return sp;
}

static inline __attribute__((always_inline)) JSValue js_jit_enter(JSContext *caller_ctx, JSValueConst func_obj,
                                                                 JSValueConst this_obj, JSValueConst new_target,
                                                                 int argc, JSValueConst *argv, int flags)
{
    JSRuntime *rt = caller_ctx->rt;
    JSObject *p = JS_VALUE_GET_OBJ(func_obj);
    JSFunctionBytecode *b = p->u.func.function_bytecode;
    JSJitCode *jc = b->jit_code;
    JSStackFrame sf_s, *sf = &sf_s;
    JSJitFrame jf;
    JSValue *local_buf, *arg_buf, *var_buf, *pval;
    int arg_allocated_size, i, status;
    size_t alloca_size;
    int (*fn)(JSJitFrame *, const void *);

    if (js_poll_interrupts(caller_ctx))
        return JS_EXCEPTION;
    arg_allocated_size = (argc < b->arg_count || (flags & JS_CALL_FLAG_COPY_ARGV)) ? b->arg_count : 0;
    alloca_size = sizeof(JSValue) * (arg_allocated_size + b->var_count +
                                     b->stack_size) +
        sizeof(JSVarRef *) * b->var_ref_count;
    if (js_check_stack_overflow(rt, alloca_size))
        return JS_ThrowStackOverflow(caller_ctx);

    sf->is_strict_mode = b->is_strict_mode;
    sf->is_constructor = (flags & JS_CALL_FLAG_CONSTRUCTOR) != 0;
    sf->arg_count = argc;
    sf->cur_func = unsafe_unconst(func_obj);
    arg_buf = (JSValue *)argv;
    local_buf = alloca(alloca_size);
    if (unlikely(arg_allocated_size)) {
        int copied = min_int(argc, b->arg_count);
        arg_buf = local_buf;
        for(i = 0; i < copied; i++)
            arg_buf[i] = js_dup(argv[i]);
        for(; i < b->arg_count; i++)
            arg_buf[i] = JS_UNDEFINED;
        sf->arg_count = b->arg_count;
    }
    var_buf = local_buf + arg_allocated_size;
    sf->var_buf = var_buf;
    sf->arg_buf = arg_buf;
    for(i = 0; i < b->var_count; i++)
        var_buf[i] = JS_UNDEFINED;
    sf->var_refs = (JSVarRef **)(var_buf + b->var_count + b->stack_size);
    sf->var_ref_count = b->var_ref_count;
    for(i = 0; i < b->var_ref_count; i++)
        sf->var_refs[i] = NULL;
    sf->cur_gc_obj = NULL;
    sf->cur_pc = NULL;
    sf->prev_frame = rt->current_stack_frame;
    rt->current_stack_frame = sf;

    jf.ctx = b->realm;
    jf.caller_ctx = caller_ctx;
    jf.sf = sf;
    jf.b = b;
    jf.local_buf = local_buf;
    jf.var_buf = var_buf;
    jf.arg_buf = arg_buf;
    jf.var_refs = p->u.func.var_refs;
    jf.sp = var_buf + b->var_count;
    jf.pc = b->byte_code_buf;
    jf.argv = argv;
    jf.argc = argc;
    jf.status = JS_JIT_CONTINUE;
    jf.this_obj = unsafe_unconst(this_obj);
    jf.new_target = unsafe_unconst(new_target);
    fn = (int (*)(JSJitFrame *, const void *))(void *)((uintptr_t)jc->code + JIT_ENTRY_BIT);
    rt->jit_stats.entries++;
    status = fn(&jf, jc->entry);
    if (status == JS_JIT_BAILOUT)
        rt->jit_stats.bailouts++;
    if (likely(status == JS_JIT_RETURN)) {
        if (unlikely(sf->var_ref_count != 0))
            close_var_refs(rt, sf);
        for(pval = local_buf; pval < jf.sp; pval++)
            JS_FreeValue(jf.ctx, *pval);
        rt->current_stack_frame = sf->prev_frame;
        return jf.ret_val;
    }
    jf.status = status;
    return JS_CallInternal(caller_ctx, func_obj, this_obj, JS_UNDEFINED, argc,
                           (JSValueConst *)(void *)&jf, JS_CALL_FLAG_JIT_RESUME);
}

static no_inline JSValue js_jit_invoke(JSContext *caller_ctx, JSValueConst func_obj,
                                       JSValueConst this_obj, JSValueConst new_target,
                                       int argc, JSValueConst *argv, int flags)
{
    return js_jit_enter(caller_ctx, func_obj, this_obj, new_target, argc, argv, flags);
}

static inline JSValue js_jit_call_value(JSContext *ctx, JSValueConst func_obj, JSValueConst this_obj,
                                        int argc, JSValueConst *argv)
{
    if (likely(JS_VALUE_GET_TAG(func_obj) == JS_TAG_OBJECT)) {
        JSObject *p = JS_VALUE_GET_OBJ(func_obj);
        if (p->class_id == JS_CLASS_BYTECODE_FUNCTION && p->u.func.function_bytecode->jit_code)
            return js_jit_enter(ctx, func_obj, this_obj, JS_UNDEFINED, argc, argv, 0);
    }
    return js_dispatch_call(ctx, func_obj, this_obj, argc, argv, 0);
}

static JSValue js_jit_construct_value(JSContext *ctx, JSValueConst func_obj,
                                      JSValueConst new_target, int argc, JSValueConst *argv)
{
    JSObject *p;
    JSFunctionBytecode *b;
    JSValue obj, ret;

    if (JS_VALUE_GET_TAG(func_obj) != JS_TAG_OBJECT)
        return JS_CallConstructorInternal(ctx, func_obj, new_target, argc, argv, 0);
    p = JS_VALUE_GET_OBJ(func_obj);
    if (!p->is_constructor || p->class_id != JS_CLASS_BYTECODE_FUNCTION
        || !p->u.func.function_bytecode->jit_code)
        return JS_CallConstructorInternal(ctx, func_obj, new_target, argc, argv, 0);
    b = p->u.func.function_bytecode;
    if (b->is_derived_class_constructor)
        return js_jit_invoke(ctx, func_obj, JS_UNDEFINED, new_target, argc, argv, JS_CALL_FLAG_CONSTRUCTOR);
    obj = js_create_from_ctor_sized(ctx, new_target, JS_CLASS_OBJECT, b->instance_capacity);
    if (unlikely(JS_IsException(obj)))
        return JS_EXCEPTION;
    ret = js_jit_invoke(ctx, func_obj, obj, new_target, argc, argv, JS_CALL_FLAG_CONSTRUCTOR);
    p = JS_VALUE_GET_OBJ(obj);
    if (p->shape->prop_size > b->instance_capacity)
        b->instance_capacity = js_property_capacity(p->shape->prop_count);
    if (JS_VALUE_GET_TAG(ret) == JS_TAG_OBJECT || JS_IsException(ret)) {
        JS_FreeValue(ctx, obj);
        return ret;
    }
    JS_FreeValue(ctx, ret);
    return obj;
}

static JSValue *js_jit_construct(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    int argc = get_u16(pc + 1), i;
    JSValue *argv = sp - argc, ret;

    f->sf->cur_pc = (uint8_t *)pc + 3;
    ret = js_jit_construct_value(ctx, argv[-2], argv[-1], argc, vc(argv));
    if (unlikely(JS_IsException(ret)))
        return js_jit_exception(f, sp, pc + 3);
    for (i = -2; i < argc; i++)
        JS_FreeValue(ctx, argv[i]);
    sp -= argc + 2;
    *sp++ = ret;
    return sp;
}

static JSValue *js_jit_instanceof(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    f->sf->cur_pc = (uint8_t *)pc + 1;
    if (unlikely(js_operator_instanceof(f->ctx, sp)))
        return js_jit_exception(f, sp, pc + 1);
    return sp - 1;
}

static JSValue *js_jit_for_in(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    bool start = pc[0] == OP_for_in_start;

    f->sf->cur_pc = (uint8_t *)pc + 1;
    if (unlikely(start ? js_for_in_start(f->ctx, sp) : js_for_in_next(f->ctx, sp)))
        return js_jit_exception(f, sp, pc + 1);
    return start ? sp : sp + 2;
}

static JSValue *js_jit_for_of_start(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    f->sf->cur_pc = (uint8_t *)pc + 1;
    if (unlikely(js_for_of_start(f->ctx, sp, false)))
        return js_jit_exception(f, sp, pc + 1);
    sp[1] = JS_NewCatchOffset(f->ctx, 0);
    return sp + 2;
}

static JSValue *js_jit_for_of_next(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    if (likely(js_step_standard_array_iteration(f->ctx, sp, -3 - pc[1])))
        return sp + 2;
    f->sf->cur_pc = (uint8_t *)pc + 2;
    if (unlikely(js_for_of_next(f->ctx, sp, -3 - pc[1])))
        return js_jit_exception(f, sp, pc + 2);
    return sp + 2;
}

static JSValue *js_jit_iterator_close(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;

    JS_FreeValue(ctx, sp[-2]);
    sp -= 2;
    if (!JS_IsUndefined(sp[-1])) {
        f->sf->cur_pc = (uint8_t *)pc + 1;
        if (!js_array_iterator_lacks_return(ctx, sp[-1]) && unlikely(JS_IteratorClose(ctx, sp[-1], false)))
            return js_jit_exception(f, sp, pc + 1);
        JS_FreeValue(ctx, sp[-1]);
    }
    return sp - 1;
}

static bool js_jit_whole_number(const JSObject *function, double value, double *result)
{
    double (*native)(double) = function->u.cfunc.c_function.f_f;
    int32_t whole;

    if (!(value > INT32_MIN && value < INT32_MAX))
        return false;
    whole = (int32_t)value;
    if (native == js_math_floor)
        whole -= whole > value;
    else if (native == js_math_ceil)
        whole += whole < value;
    else if (native != js_math_trunc)
        return false;
    if (whole == 0)
        return false;
    *result = whole;
    return true;
}

static bool js_jit_call_math(const JSObject *function, int argc, const JSValue *argv, JSValue *result)
{
    double left, right;

    if (argc < 1 || !js_arith_to_float64(argv[0], &left))
        return false;
    if (function->u.cfunc.cproto == JS_CFUNC_f_f) {
        double (*native)(double) = function->u.cfunc.c_function.f_f;
        if (native == js_math_fabs)
            *result = js_number(fabs(left));
        else if (native == js_math_sqrt)
            *result = js_number(sqrt(left));
        else if (js_jit_whole_number(function, left, &right))
            *result = js_int32((int32_t)right);
        else
            *result = js_number(native(left));
        return true;
    }
    if (argc != 2 || !js_arith_to_float64(argv[1], &right))
        return false;
    if (function->u.cfunc.cproto == JS_CFUNC_f_f_f) {
        *result = js_number(function->u.cfunc.c_function.f_f_f(left, right));
        return true;
    }
    if (left == right || isnan(left) || isnan(right))
        return false;
    if (JS_VALUE_IS_BOTH_INT(argv[0], argv[1]))
        *result = argv[(left < right) == (function->u.cfunc.magic != 0)];
    else
        *result = js_number((left < right) == (function->u.cfunc.magic != 0) ? right : left);
    return true;
}

static bool js_jit_is_math(const JSObject *function)
{
    int kind = function->u.cfunc.cproto;
    return kind == JS_CFUNC_f_f || kind == JS_CFUNC_f_f_f
        || (kind == JS_CFUNC_generic_magic
            && function->u.cfunc.c_function.generic_magic == js_math_min_max);
}

static bool js_jit_is_script_function(JSValueConst value)
{
    return JS_VALUE_GET_TAG(value) == JS_TAG_OBJECT
        && JS_VALUE_GET_OBJ(value)->class_id == JS_CLASS_BYTECODE_FUNCTION;
}

static JSValue js_jit_call_native(JSContext *ctx, JSObject *p, JSValueConst func_obj,
                                  JSValueConst this_obj, int argc, JSValueConst *argv)
{
    JSRuntime *rt = ctx->rt;
    JSStackFrame frame;
    JSValueConst padded[JIT_NATIVE_PADDED_ARGS];
    const int cproto = p->u.cfunc.cproto, length = p->u.cfunc.length;
    int i;
    JSValue result;

    if (js_poll_interrupts(ctx))
        return JS_EXCEPTION;
    if ((cproto != JS_CFUNC_generic && cproto != JS_CFUNC_generic_magic)
        || (argc < length && length > JIT_NATIVE_PADDED_ARGS)
        || js_check_stack_overflow(rt, 0))
        return js_call_c_function(ctx, func_obj, this_obj, argc, argv, 0);
    if (cproto == JS_CFUNC_generic && p->u.cfunc.c_function.generic == js_function_call && argc > 0
        && js_jit_is_script_function(this_obj))
        return js_jit_call_value(ctx, this_obj, argv[0], argc - 1, argv + 1);
    frame.arg_count = argc;
    if (argc < length) {
        for (i = 0; i < argc; i++)
            padded[i] = argv[i];
        for (; i < length; i++)
            padded[i] = JS_UNDEFINED;
        argv = padded;
        frame.arg_count = length;
    }
    frame.prev_frame = rt->current_stack_frame;
    frame.cur_func = unsafe_unconst(func_obj);
    frame.arg_buf = (JSValue *)argv;
    frame.is_strict_mode = false;
    frame.is_constructor = false;
    rt->current_stack_frame = &frame;
    if (cproto == JS_CFUNC_generic)
        result = p->u.cfunc.c_function.generic(p->u.cfunc.realm, this_obj, argc, argv);
    else
        result = p->u.cfunc.c_function.generic_magic(p->u.cfunc.realm, this_obj, argc, argv, p->u.cfunc.magic);
    rt->current_stack_frame = frame.prev_frame;
    return result;
}

static __attribute__((used)) JSValue *js_jit_call(JSJitFrame *f, JSValue *sp, const uint8_t *next, uint32_t size)
{
    JSContext *ctx = f->ctx;
    int argc = size & 0xffff;
    bool method = (size & JIT_CALL_METHOD) != 0;
    JSValue *argv = sp - argc, *base = argv - 1 - method, ret;

    f->sf->cur_pc = (uint8_t *)next;
    if (JS_VALUE_GET_TAG(argv[-1]) == JS_TAG_OBJECT
        && JS_VALUE_GET_OBJ(argv[-1])->class_id == JS_CLASS_C_FUNCTION) {
        JSObject *function = JS_VALUE_GET_OBJ(argv[-1]);
        if (!js_jit_is_math(function) || !js_jit_call_math(function, argc, argv, &ret))
            ret = js_jit_call_native(ctx, function, argv[-1], method ? argv[-2] : JS_UNDEFINED,
                                     argc, vc(argv));
    } else {
        ret = js_jit_call_value(ctx, argv[-1], method ? argv[-2] : JS_UNDEFINED, argc, vc(argv));
    }
    if (unlikely(JS_IsException(ret)))
        return js_jit_exception(f, sp, next);
    while (sp > base) {
        JSValue value = *--sp;
        if (JS_VALUE_HAS_REF_COUNT(value) && --JS_REF_COUNT(JS_VALUE_GET_PTR(value)) <= 0)
            js_free_value_rt(ctx->rt, value);
    }
    *sp++ = ret;
    return sp;
}

static bool js_jit_is_plain_literal(const JSObject *p, uint32_t length)
{
    const JSShapeProperty *prs = get_shape_prop(p->shape);
    uint32_t i;

    if (p->class_id != JS_CLASS_OBJECT || p->is_exotic || !p->extensible || p->is_prototype
        || !p->shape->is_hashed || p->shape->prop_count != length)
        return false;
    for (i = 0; i < length; i++) {
        if (prs[i].flags != JS_PROP_C_W_E)
            return false;
    }
    return true;
}

static void js_jit_learn_literal(JSJitIC *literal, const JSObject *p, uint32_t length)
{
    if (!literal->e[0].shape && js_jit_is_plain_literal(p, length))
        literal->e[0].shape = js_dup_shape(p->shape);
}

static JSValue *js_jit_literal(JSJitFrame *f, JSValue *sp, const uint8_t *arg, uint32_t capacity)
{
    JSContext *ctx = f->ctx;
    const JSJitIC *ic = (const JSJitIC *)arg;
    JSShape *shape = ic->e[0].shape;
    JSObject *p;
    int i;

    if (shape && shape->prop_size <= JS_INLINE_CAPACITY_MAX)
        *sp = js_allocate_object(ctx, js_dup_shape(shape), JS_CLASS_OBJECT, 0, capacity);
    else if (shape)
        *sp = JS_NewObjectFromShapeInline(ctx, js_dup_shape(shape), JS_CLASS_OBJECT, NULL, 0, capacity);
    else
        *sp = js_new_object_sized(ctx, ctx->class_proto[JS_CLASS_OBJECT], JS_CLASS_OBJECT, capacity);
    if (unlikely(JS_IsException(*sp)))
        return js_jit_exception(f, sp + 1, f->b->byte_code_buf + ic->pc + ic->size);
    if (shape) {
        p = JS_VALUE_GET_OBJ(*sp);
        for (i = 0; i < shape->prop_count; i++)
            p->prop[i].u.value = JS_UNDEFINED;
    }
    return sp + 1;
}

static JSValue *js_jit_define_field(JSJitFrame *f, JSValue *sp, const uint8_t *arg)
{
    JSContext *ctx = f->ctx;
    JSJitIC *ic = (JSJitIC *)arg;
    const uint8_t *next = f->b->byte_code_buf + ic->pc + ic->size;
    JSAtom atom = ic->atom;
    int ret;

    if (likely(JS_VALUE_GET_TAG(sp[-2]) == JS_TAG_OBJECT)) {
        JSObject *p = JS_VALUE_GET_OBJ(sp[-2]);
        const JSJitICEntry *transition = js_jit_find_transition(ic, p);
        JSProperty *pr;
        if (transition) {
            ctx->rt->jit_stats.field_transitions++;
            pr = js_jit_add_cached_field(ctx, p, transition->next_shape);
        } else if (!find_own_property(&pr, p, atom) && js_jit_can_add_field(ctx->rt, p, atom, false)) {
            pr = js_jit_add_field(ctx, ic, p, atom);
        } else {
            goto generic;
        }
        if (unlikely(!pr))
            return js_jit_exception(f, sp, next);
        pr->u.value = sp[-1];
        if (ic->literal_length)
            js_jit_learn_literal(ic->literal, p, ic->literal_length);
        return sp - 1;
    }
 generic:
    ret = JS_DefinePropertyValue(ctx, sp[-2], atom, sp[-1],
                                 JS_PROP_C_W_E | JS_PROP_THROW);
    sp--;
    if (unlikely(ret < 0))
        return js_jit_exception(f, sp, next);
    return sp;
}

static bool js_jit_has_exact_type(int tag)
{
    return tag == JS_TAG_OBJECT || tag == JS_TAG_STRING || tag == JS_TAG_SYMBOL || tag == JS_TAG_INT
        || tag == JS_TAG_BOOL || tag == JS_TAG_NULL || tag == JS_TAG_UNDEFINED;
}

static bool js_jit_exact_equality(JSValueConst op1, JSValueConst op2, bool strict, bool *equal)
{
    int tag = JS_VALUE_GET_NORM_TAG(op1), other = JS_VALUE_GET_NORM_TAG(op2);

    if (tag != other) {
        *equal = false;
        return strict && js_jit_has_exact_type(tag) && js_jit_has_exact_type(other);
    }
    switch (tag) {
    case JS_TAG_OBJECT:
    case JS_TAG_SYMBOL:
        *equal = JS_VALUE_GET_PTR(op1) == JS_VALUE_GET_PTR(op2);
        return true;
    case JS_TAG_STRING:
        *equal = JS_VALUE_GET_PTR(op1) == JS_VALUE_GET_PTR(op2)
            || js_string_eq(JS_VALUE_GET_STRING(op1), JS_VALUE_GET_STRING(op2));
        return true;
    case JS_TAG_BOOL:
        *equal = JS_VALUE_GET_INT(op1) == JS_VALUE_GET_INT(op2);
        return true;
    case JS_TAG_NULL:
    case JS_TAG_UNDEFINED:
        *equal = true;
        return true;
    default:
        return false;
    }
}

static bool js_jit_is_float_op(int op)
{
    switch (op) {
    case OP_add:
    case OP_sub:
    case OP_mul:
    case OP_div:
    case OP_lt:
    case OP_lte:
    case OP_gt:
    case OP_gte:
    case OP_eq:
    case OP_neq:
    case OP_strict_eq:
    case OP_strict_neq:
        return true;
    default:
        return false;
    }
}

static bool js_jit_is_bitwise_op(int op)
{
    return op == OP_and || op == OP_or || op == OP_xor || op == OP_shl || op == OP_sar || op == OP_shr;
}

static bool js_jit_number_to_int32(JSValueConst value, int32_t *result)
{
    if (JS_VALUE_GET_TAG(value) == JS_TAG_INT)
        *result = JS_VALUE_GET_INT(value);
    else if (JS_TAG_IS_FLOAT64(JS_VALUE_GET_TAG(value)))
        *result = js_float64_to_int32(JS_VALUE_GET_FLOAT64(value));
    else
        return false;
    return true;
}

static JSValue js_jit_bitwise(int op, int32_t left, int32_t right)
{
    switch (op) {
    case OP_and:
        return js_int32(left & right);
    case OP_or:
        return js_int32(left | right);
    case OP_xor:
        return js_int32(left ^ right);
    case OP_shl:
        return js_int32((uint32_t)left << (right & 0x1f));
    case OP_sar:
        return js_int32(left >> (right & 0x1f));
    default:
        return js_uint32((uint32_t)left >> (right & 0x1f));
    }
}

static JSValue *js_jit_binary(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    int op = pc[0], ret;
    int32_t bits1, bits2;
    JSValue op1 = sp[-2], op2 = sp[-1];
    double d1, d2, d;

    if (JS_VALUE_IS_BOTH_INT(op1, op2)) {
        int64_t v1 = JS_VALUE_GET_INT(op1), v2 = JS_VALUE_GET_INT(op2), r;
        switch (op) {
        case OP_add:
            r = v1 + v2;
            goto int_res;
        case OP_sub:
            r = v1 - v2;
            goto int_res;
        case OP_mul:
            r = v1 * v2;
            if (r == 0 && (v1 | v2) < 0) {
                d = -0.0;
                goto float_res;
            }
        int_res:
            if ((int)r != r)
                sp[-2] = js_float64((double)r);
            else
                sp[-2] = js_int32(r);
            return sp - 1;
        case OP_div:
            sp[-2] = js_number((double)v1 / (double)v2);
            return sp - 1;
        case OP_mod:
            if (v1 < 0 || v2 <= 0)
                break;
            sp[-2] = js_int32(v1 % v2);
            return sp - 1;
        case OP_and:
            sp[-2] = js_int32(v1 & v2);
            return sp - 1;
        case OP_or:
            sp[-2] = js_int32(v1 | v2);
            return sp - 1;
        case OP_xor:
            sp[-2] = js_int32(v1 ^ v2);
            return sp - 1;
        case OP_shl:
            sp[-2] = js_int32((uint32_t)v1 << (v2 & 0x1f));
            return sp - 1;
        case OP_sar:
            sp[-2] = js_int32((int32_t)v1 >> (v2 & 0x1f));
            return sp - 1;
        case OP_shr:
            sp[-2] = js_uint32((uint32_t)v1 >> (v2 & 0x1f));
            return sp - 1;
        case OP_lt:
            sp[-2] = js_bool(v1 < v2);
            return sp - 1;
        case OP_lte:
            sp[-2] = js_bool(v1 <= v2);
            return sp - 1;
        case OP_gt:
            sp[-2] = js_bool(v1 > v2);
            return sp - 1;
        case OP_gte:
            sp[-2] = js_bool(v1 >= v2);
            return sp - 1;
        case OP_eq:
        case OP_strict_eq:
            sp[-2] = js_bool(v1 == v2);
            return sp - 1;
        case OP_neq:
        case OP_strict_neq:
            sp[-2] = js_bool(v1 != v2);
            return sp - 1;
        }
    } else if (js_jit_is_float_op(op) &&
               (JS_TAG_IS_FLOAT64(JS_VALUE_GET_TAG(op1)) ||
                JS_TAG_IS_FLOAT64(JS_VALUE_GET_TAG(op2))) &&
               js_arith_to_float64(op1, &d1) && js_arith_to_float64(op2, &d2)) {
        switch (op) {
        case OP_add:
            d = d1 + d2;
            break;
        case OP_sub:
            d = d1 - d2;
            break;
        case OP_mul:
            d = d1 * d2;
            break;
        case OP_lt:
            sp[-2] = js_bool(d1 < d2);
            return sp - 1;
        case OP_lte:
            sp[-2] = js_bool(d1 <= d2);
            return sp - 1;
        case OP_gt:
            sp[-2] = js_bool(d1 > d2);
            return sp - 1;
        case OP_gte:
            sp[-2] = js_bool(d1 >= d2);
            return sp - 1;
        case OP_eq:
        case OP_strict_eq:
            sp[-2] = js_bool(d1 == d2);
            return sp - 1;
        case OP_neq:
        case OP_strict_neq:
            sp[-2] = js_bool(d1 != d2);
            return sp - 1;
        default:
            sp[-2] = js_number(d1 / d2);
            return sp - 1;
        }
    float_res:
        sp[-2] = js_float64(d);
        return sp - 1;
    } else if (js_jit_is_bitwise_op(op) && js_jit_number_to_int32(op1, &bits1)
               && js_jit_number_to_int32(op2, &bits2)) {
        sp[-2] = js_jit_bitwise(op, bits1, bits2);
        return sp - 1;
    } else if (op == OP_strict_eq || op == OP_strict_neq || op == OP_eq || op == OP_neq) {
        bool equal;
        if (js_jit_exact_equality(op1, op2, op == OP_strict_eq || op == OP_strict_neq, &equal)) {
            JS_FreeValue(ctx, op1);
            JS_FreeValue(ctx, op2);
            sp[-2] = js_bool(equal == (op == OP_strict_eq || op == OP_eq));
            return sp - 1;
        }
    }
    f->sf->cur_pc = (uint8_t *)pc + 1;
    switch (op) {
    case OP_add:
        ret = js_add_slow(ctx, sp);
        break;
    case OP_sub:
    case OP_mul:
    case OP_div:
    case OP_mod:
        ret = js_binary_arith_slow(ctx, sp, op);
        break;
    case OP_shr:
        ret = js_shr_slow(ctx, sp);
        break;
    case OP_lt:
    case OP_lte:
    case OP_gt:
    case OP_gte:
        ret = js_relational_slow(ctx, sp, op);
        break;
    case OP_eq:
        ret = js_eq_slow(ctx, sp, 0);
        break;
    case OP_neq:
        ret = js_eq_slow(ctx, sp, 1);
        break;
    case OP_strict_eq:
        ret = js_strict_eq_slow(ctx, sp, 0);
        break;
    case OP_strict_neq:
        ret = js_strict_eq_slow(ctx, sp, 1);
        break;
    default:
        ret = js_binary_logic_slow(ctx, sp, op);
        break;
    }
    if (ret)
        return js_jit_exception(f, sp, pc + 1);
    return sp - 1;
}
static inline void js_jit_release_operand(JSContext *ctx, JSValue value)
{
    if (JS_VALUE_HAS_REF_COUNT(value) && --JS_REF_COUNT(JS_VALUE_GET_PTR(value)) <= 0)
        js_free_value_rt(ctx->rt, value);
}

static JSValue *js_jit_equality(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    const bool strict = pc[0] == OP_strict_eq || pc[0] == OP_strict_neq;
    const bool negated = pc[0] == OP_neq || pc[0] == OP_strict_neq;
    JSValue left = sp[-2], right = sp[-1];
    const int tag = JS_VALUE_GET_TAG(left), other = JS_VALUE_GET_TAG(right);
    bool equal;

    if (tag == JS_TAG_STRING && other == JS_TAG_STRING) {
        JSString *a = JS_VALUE_GET_STRING(left), *b = JS_VALUE_GET_STRING(right);
        equal = a == b || (!(a->atom_type == JS_ATOM_TYPE_STRING && b->atom_type == JS_ATOM_TYPE_STRING)
                           && js_string_eq(a, b));
    } else if (tag == JS_TAG_OBJECT && other == JS_TAG_OBJECT) {
        equal = JS_VALUE_GET_PTR(left) == JS_VALUE_GET_PTR(right);
    } else if (strict && tag != other && js_jit_has_exact_type(tag) && js_jit_has_exact_type(other)) {
        equal = false;
    } else {
        return js_jit_binary(f, sp, pc);
    }
    js_jit_release_operand(f->ctx, left);
    js_jit_release_operand(f->ctx, right);
    sp[-2] = js_bool(equal != negated);
    return sp - 1;
}

static JSValue *js_jit_unary(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    JSValue op1;
    uint32_t tag;
    int32_t bits;
    int ret;

    switch (pc[0]) {
    case OP_push_empty_string:
        *sp++ = js_empty_string(ctx->rt);
        return sp;
    case OP_typeof:
        {
            JSAtom atom;
            op1 = sp[-1];
            atom = js_operator_typeof(ctx, op1);
            JS_FreeValue(ctx, op1);
            sp[-1] = JS_AtomToString(ctx, atom);
        }
        return sp;
    case OP_lnot:
        op1 = sp[-1];
        if ((uint32_t)JS_VALUE_GET_TAG(op1) <= JS_TAG_UNDEFINED)
            ret = JS_VALUE_GET_INT(op1) != 0;
        else
            ret = JS_ToBoolFree(ctx, op1);
        sp[-1] = js_bool(!ret);
        return sp;
    case OP_not:
        if (js_jit_number_to_int32(sp[-1], &bits)) {
            sp[-1] = js_int32(~bits);
            return sp;
        }
        f->sf->cur_pc = (uint8_t *)pc + 1;
        ret = js_not_slow(ctx, sp);
        break;
    default:
        op1 = sp[-1];
        tag = JS_VALUE_GET_TAG(op1);
        if (pc[0] == OP_plus && (tag == JS_TAG_INT || JS_TAG_IS_FLOAT64(tag)))
            return sp;
        if (pc[0] == OP_neg) {
            if (tag == JS_TAG_INT) {
                int val = JS_VALUE_GET_INT(op1);
                if (val == 0)
                    sp[-1] = js_float64(-0.0);
                else if (val == INT32_MIN)
                    sp[-1] = js_float64(-(double)val);
                else
                    sp[-1] = js_int32(-val);
                return sp;
            }
            if (JS_TAG_IS_FLOAT64(tag)) {
                sp[-1] = js_float64(-JS_VALUE_GET_FLOAT64(op1));
                return sp;
            }
        }
        f->sf->cur_pc = (uint8_t *)pc + 1;
        ret = js_unary_arith_slow(ctx, sp, pc[0]);
        break;
    }
    if (ret)
        return js_jit_exception(f, sp, pc + 1);
    return sp;
}

static JSValue *js_jit_set_name(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    if (unlikely(JS_DefineObjectName(f->ctx, sp[-1], get_u32(pc + 1), JS_PROP_CONFIGURABLE) < 0))
        return js_jit_exception(f, sp, pc + 5);
    return sp;
}

static JSValue *js_jit_push_this(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    JSValue val;
    if (!f->b->is_strict_mode) {
        uint32_t tag = JS_VALUE_GET_TAG(f->this_obj);
        if (likely(tag == JS_TAG_OBJECT)) {
            val = js_dup(f->this_obj);
        } else if (tag == JS_TAG_NULL || tag == JS_TAG_UNDEFINED) {
            val = js_dup(ctx->global_obj);
        } else {
            val = JS_ToObject(ctx, f->this_obj);
            if (JS_IsException(val))
                return js_jit_exception(f, sp, pc + 1);
        }
    } else {
        val = js_dup(f->this_obj);
    }
    *sp++ = val;
    return sp;
}

static void js_jit_cache_global(JSContext *ctx, JSJitIC *ic)
{
    JSObject *lexical = JS_VALUE_GET_OBJ(ctx->global_var_obj);
    JSObject *global = JS_VALUE_GET_OBJ(ctx->global_obj);
    JSObject *holder = lexical;
    JSProperty *pr;
    JSShapeProperty *prs = find_own_property(&pr, lexical, ic->atom);

    if (!prs) {
        holder = global;
        prs = find_own_property(&pr, global, ic->atom);
    }
    if (!prs || (prs->flags & JS_PROP_TMASK))
        return;
    lexical->is_prototype = 1;
    global->is_prototype = 1;
    ic->object = holder;
    ic->own_offset = (uint8_t *)pr - (uint8_t *)holder->prop;
    ic->own_epoch = *ic->current_epoch;
}

static JSValue *js_jit_get_var(JSJitFrame *f, JSValue *sp, const uint8_t *arg)
{
    JSJitIC *ic = (JSJitIC *)arg;
    const uint8_t *next = f->b->byte_code_buf + ic->pc + ic->size;
    JSValue val;
    f->sf->cur_pc = (uint8_t *)next;
    js_jit_cache_global(f->ctx, ic);
    val = JS_GetGlobalVar(f->ctx, ic->atom, ic->op - OP_get_var_undef);
    if (unlikely(JS_IsException(val)))
        return js_jit_exception(f, sp, next);
    *sp++ = val;
    return sp;
}

static JSValue *js_jit_put_var(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    int ret;
    f->sf->cur_pc = (uint8_t *)pc + 5;
    ret = JS_SetGlobalVar(f->ctx, get_u32(pc + 1), sp[-1], pc[0] - OP_put_var);
    sp--;
    if (unlikely(ret < 0))
        return js_jit_exception(f, sp, pc + 5);
    return sp;
}

static JSValue *js_jit_throw_uninitialized(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    int idx = get_u16(pc + 1);

    switch (pc[0]) {
    case OP_put_loc_check_init:
        JS_ThrowReferenceError(f->caller_ctx, "'this' can be initialized only once");
        break;
    case OP_get_loc_check:
    case OP_put_loc_check:
        JS_ThrowReferenceErrorUninitialized2(f->caller_ctx, f->b, idx, false);
        break;
    default:
        JS_ThrowReferenceErrorUninitialized2(f->ctx, f->b, idx, true);
        break;
    }
    return js_jit_exception(f, sp, pc + 3);
}

static JSValue *js_jit_typeof_is(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSAtom expected = pc[0] == OP_typeof_is_function ? JS_ATOM_function : JS_ATOM_undefined;
    bool equal = js_operator_typeof(f->ctx, sp[-1]) == expected;

    JS_FreeValue(f->ctx, sp[-1]);
    sp[-1] = js_bool(equal);
    return sp;
}

static JSValue *js_jit_close_loc(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    close_lexical_var(f->ctx, f->b, f->sf, get_u16(pc + 1));
    return sp;
}

static JSValue *js_jit_rest(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    int first = min_int(get_u16(pc + 1), f->argc), count = f->argc - first;

    *sp++ = js_create_array(f->ctx, count, count ? &f->argv[first] : NULL);
    if (unlikely(JS_IsException(sp[-1])))
        return js_jit_exception(f, sp, pc + 3);
    return sp;
}

static JSValue *js_jit_special_object(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSObject *home;

    switch (pc[1]) {
    case OP_SPECIAL_OBJECT_ARGUMENTS:
        *sp++ = js_build_arguments(f->ctx, f->argc, f->argv);
        break;
    case OP_SPECIAL_OBJECT_THIS_FUNC:
        *sp++ = js_dup(f->sf->cur_func);
        return sp;
    case OP_SPECIAL_OBJECT_HOME_OBJECT:
        home = JS_VALUE_GET_OBJ(f->sf->cur_func)->u.func.home_object;
        *sp++ = home ? js_dup(JS_MKPTR(JS_TAG_OBJECT, home)) : JS_UNDEFINED;
        return sp;
    default:
        return js_jit_step(f, sp, pc);
    }
    if (unlikely(JS_IsException(sp[-1])))
        return js_jit_exception(f, sp, pc + 2);
    return sp;
}

static JSValue *js_jit_array_from(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    int argc = get_u16(pc + 1);
    JSValue val = JS_NewArrayFrom(f->ctx, argc, sp - argc);
    sp -= argc;
    if (unlikely(JS_IsException(val)))
        return js_jit_exception(f, sp, pc + 3);
    *sp++ = val;
    return sp;
}

static JSValue *js_jit_fclosure(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSFunctionBytecode *b = f->b;
    int idx = pc[0] == OP_fclosure8 ? pc[1] : (int)get_u32(pc + 1);
    int size = pc[0] == OP_fclosure8 ? 2 : 5;
    *sp++ = js_closure(f->ctx, js_dup(b->cpool[idx]), f->var_refs, f->sf);
    if (unlikely(JS_IsException(sp[-1])))
        return js_jit_exception(f, sp, pc + size);
    return sp;
}
static JSValue *js_jit_named_fclosure(JSJitFrame *f, JSValue *sp, const uint8_t *pc)
{
    JSContext *ctx = f->ctx;
    int idx = pc[0] == OP_fclosure8 ? pc[1] : (int)get_u32(pc + 1);
    int size = short_opcode_info(pc[0]).size;
    JSAtom name = get_u32(pc + size + 1);
    JSValue bytecode = f->b->cpool[idx], closure;
    JSFunctionBytecode *b = JS_VALUE_GET_PTR(bytecode);

    if (b->func_kind != JS_FUNC_NORMAL || b->func_name != JS_ATOM_NULL) {
        sp = js_jit_fclosure(f, sp, pc);
        if (unlikely(!sp))
            return sp;
        if (unlikely(JS_DefineObjectName(ctx, sp[-1], name, JS_PROP_CONFIGURABLE) < 0))
            return js_jit_exception(f, sp, pc + size);
        return sp;
    }
    js_dup(bytecode);
    closure = js_new_plain_function(ctx, b, name);
    if (JS_IsException(closure))
        JS_FreeValue(ctx, bytecode);
    else
        closure = js_closure2(ctx, closure, b, f->var_refs, f->sf);
    *sp++ = closure;
    if (unlikely(JS_IsException(closure)))
        return js_jit_exception(f, sp, pc + size);
    return sp;
}

typedef struct JitLiteralField {
    int32_t object_pc;
    uint8_t index;
    uint8_t length;
} JitLiteralField;

typedef struct JitCompiler {
    JitAsm a;
    JSFunctionBytecode *b;
    JSJitIC *ics;
    int ic_count;
    const JSJitAtomValue *atoms;
    uint32_t atom_count;
    int32_t *pc_label;
    uint8_t *is_target;
    uint8_t *is_entry;
    uint8_t *field_count;
    JitLiteralField *literal_fields;
    const uint8_t *named_closure;
    int exit_status_label;
    int epilogue_label;
    int probe_label;
    bool probe_used;
    JitOperand pending[JIT_PENDING_MAX];
    int pending_count;
    uint64_t checked_locals;
    uint64_t checked_refs;
} JitCompiler;

typedef struct JitBranch {
    const uint8_t *pc;
    const uint8_t *next;
    int target;
    int sense;
    bool backward;
} JitBranch;

#if !defined(JS_JIT_A32)
static const JSValue js_jit_undefined = JS_UNDEFINED;
#endif

static void jv_load(JitAsm *a, int rp, int rt, int base, int32_t off)
{
#if defined(JS_JIT_ARM)
    if (ja_pair(a, true, rp, rt, base, off))
        return;
#endif
    ja_ldw(a, rp, base, off);
    ja_ldw(a, rt, base, off + JIT_TO);
}

static void jv_store(JitAsm *a, int rp, int rt, int base, int32_t off)
{
#if defined(JS_JIT_ARM)
    if (ja_pair(a, false, rp, rt, base, off))
        return;
#endif
    ja_stw(a, rp, base, off);
    ja_stw(a, rt, base, off + JIT_TO);
}

static void jv_dup(JitAsm *a, int rp, int rt)
{
    ja_alu32i(a, JA_CMP, rt, JS_TAG_FIRST);
#if defined(JS_JIT_A32)
    ja_ldw(a, JR_SCRATCH, rp, JIT_RC_OFF);
    a_only_when(a, a_cc[JC_UGE]);
    a_op_imm(a, A32_ADD, false, JR_SCRATCH, JR_SCRATCH, 1);
    a_only_when(a, a_cc[JC_UGE]);
    ja_stw(a, JR_SCRATCH, rp, JIT_RC_OFF);
    a_only_when(a, a_cc[JC_UGE]);
#else
    int skip = ja_label(a);
    ja_jcc_short(a, JC_ULT, skip);
    ja_inc32m(a, rp, JIT_RC_OFF);
    ja_bind(a, skip);
#endif
}

#if defined(JS_JIT_A32)
static const void *a_release_routine(int rp, int rt)
{
    if (rp == JR_T0 && rt == JR_T1)
        return (const void *)js_jit_release_first;
    if (rp == JR_T2 && rt == JR_T3)
        return (const void *)js_jit_release_second;
    if (rp == JR_T3 && rt == JR_T2)
        return (const void *)js_jit_release_swapped;
    if (rp == JR_T0 && rt == JIT_OBJECT_TAG)
        return (const void *)js_jit_release_object;
    return NULL;
}

static void a_release(JitAsm *a, int rp, int rt, int condition)
{
    const void *routine = a_release_routine(rp, rt);
    if (!routine) {
        a->error = true;
        return;
    }
    ja_ldw(a, JR_SCRATCH, rp, JIT_RC_OFF);
    a_only_when(a, condition);
    a_op_imm(a, A32_SUB, true, JR_SCRATCH, JR_SCRATCH, 1);
    a_only_when(a, condition);
    ja_stw(a, JR_SCRATCH, rp, JIT_RC_OFF);
    a_only_when(a, condition);
    a_call_when(a, routine, a_cc[JC_EQ]);
}
#endif

static void jv_release_ref(JitCompiler *c, int rp, int rt, int done)
{
    JitAsm *a = &c->a;
#if defined(JS_JIT_A32)
    a_release(a, rp, rt, 14);
    ja_bind(a, done);
#else
    JitStub *s = ja_stub(a, JSTUB_FREE_TMP, NULL);
    if (!s)
        return;
    s->value_reg = rp;
    s->tag_reg = rt;
    s->resume = done;
    ja_dec32m(a, rp, JIT_RC_OFF);
    ja_jcc(a, JC_LE, s->label);
    ja_bind(a, done);
#endif
}

static void jv_release_object(JitCompiler *c, int rp)
{
    jv_release_ref(c, rp, JIT_OBJECT_TAG, ja_label(&c->a));
}

static void jv_free_regs(JitCompiler *c, int rp, int rt)
{
    JitAsm *a = &c->a;
    ja_alu32i(a, JA_CMP, rt, JS_TAG_FIRST);
#if defined(JS_JIT_A32)
    a_release(a, rp, rt, a_cc[JC_UGE]);
#else
    int done = ja_label(a);
    ja_jcc_short(a, JC_ULT, done);
    jv_release_ref(c, rp, rt, done);
#endif
}

static void jv_free_mem(JitCompiler *c, int base, int32_t off)
{
    jv_load(&c->a, JR_T0, JR_T1, base, off);
    jv_free_regs(c, JR_T0, JR_T1);
}

static void jit_var_ref_ptr(JitAsm *a, int d, int idx)
{
    ja_ldw(a, d, JR_F, JIT_F(var_refs));
    ja_ldw(a, d, d, idx * JIT_W);
    ja_ldw(a, d, d, (int32_t)offsetof(JSVarRef, pvalue));
}

static JitOperand jo_slot(int base, int32_t offset)
{
    return (JitOperand) { .kind = JOP_SLOT, .base = base, .offset = offset, .owned = base == JR_SP };
}

static JitOperand jo_immediate(int32_t tag, int32_t value)
{
    return (JitOperand) { .kind = JOP_IMM, .tag = tag, .value = value };
}

static bool jo_is_int(const JitOperand *o)
{
    return o->kind == JOP_IMM && o->tag == JS_TAG_INT;
}

static bool jo_is_nullish(const JitOperand *o)
{
    return o->kind == JOP_IMM && (o->tag == JS_TAG_NULL || o->tag == JS_TAG_UNDEFINED);
}

static void jo_load(JitAsm *a, const JitOperand *o, int rp, int rt)
{
    switch (o->kind) {
    case JOP_SLOT:
        jv_load(a, rp, rt, o->base, o->offset);
        break;
    case JOP_VAR_REF:
        jit_var_ref_ptr(a, rt, o->offset);
        jv_load(a, rp, rt, rt, 0);
        break;
    case JOP_CONST:
        ja_movi(a, rt, o->value);
        jv_load(a, rp, rt, rt, 0);
        break;
    default:
        ja_movi(a, rp, o->value);
        ja_movi(a, rt, o->tag);
        break;
    }
}

static void jo_load_tag(JitAsm *a, const JitOperand *o, int rt)
{
    switch (o->kind) {
    case JOP_SLOT:
        ja_ldw(a, rt, o->base, o->offset + JIT_TO);
        break;
    case JOP_VAR_REF:
        jit_var_ref_ptr(a, rt, o->offset);
        ja_ldw(a, rt, rt, JIT_TO);
        break;
    case JOP_CONST:
        ja_movi(a, rt, o->value);
        ja_ldw(a, rt, rt, JIT_TO);
        break;
    default:
        ja_movi(a, rt, o->tag);
        break;
    }
}

static void jo_dup(JitAsm *a, const JitOperand *o, int rp, int rt)
{
    if (o->kind == JOP_STRING)
        ja_inc32m(a, rp, JIT_RC_OFF);
    else if (o->kind != JOP_IMM)
        jv_dup(a, rp, rt);
}

static void jo_push(JitAsm *a, const JitOperand *o)
{
    jo_load(a, o, JR_T0, JR_T1);
    jv_store(a, JR_T0, JR_T1, JR_SP, 0);
    ja_addwi(a, JR_SP, JIT_VS);
    jo_dup(a, o, JR_T0, JR_T1);
}

static void jit_spill(JitCompiler *c, int keep)
{
    int count = c->pending_count - keep, i;
    if (count <= 0)
        return;
    for (i = 0; i < count; i++)
        jo_push(&c->a, &c->pending[i]);
    for (i = 0; i < keep; i++)
        c->pending[i] = c->pending[count + i];
    c->pending_count = keep;
}

static void jit_flush(JitCompiler *c)
{
    jit_spill(c, 0);
}

static void jit_defer(JitCompiler *c, JitOperand o)
{
    if (c->pending_count == JIT_PENDING_MAX)
        jit_flush(c);
    c->pending[c->pending_count++] = o;
}

static int jit_take(JitCompiler *c, JitOperand *ops, int count)
{
    int held, stacked, i;
    jit_spill(c, count);
    held = c->pending_count;
    stacked = count - held;
    for (i = 0; i < stacked; i++)
        ops[i] = jo_slot(JR_SP, (i - stacked) * JIT_VS);
    for (i = 0; i < held; i++)
        ops[stacked + i] = c->pending[i];
    c->pending_count = 0;
    return stacked;
}

static void jit_move_sp(JitAsm *a, int values)
{
    if (values)
        ja_addwi(a, JR_SP, values * JIT_VS);
}

#if defined(JS_JIT_A32)
#define JIT_HELPERS(each) \
    each(js_jit_step) each(js_jit_binary) each(js_jit_unary) \
    each(js_jit_equality) each(js_jit_get_field_ic) each(js_jit_put_field_ic) \
    each(js_jit_get_array_el) each(js_jit_put_array_el) each(js_jit_define_field) \
    each(js_jit_get_var) each(js_jit_put_var) each(js_jit_construct) \
    each(js_jit_instanceof) each(js_jit_for_in) each(js_jit_for_of_start) \
    each(js_jit_for_of_next) each(js_jit_iterator_close) each(js_jit_literal) \
    each(js_jit_set_name) each(js_jit_push_this) each(js_jit_throw_uninitialized) \
    each(js_jit_typeof_is) each(js_jit_close_loc) each(js_jit_rest) \
    each(js_jit_special_object) each(js_jit_array_from) each(js_jit_fclosure) \
    each(js_jit_named_fclosure) each(js_jit_call_direct)

#define JIT_HELPER_ENTRY(name) \
JIT_NAKED void name##_entry(void) \
{ \
    __asm__ volatile( \
        "str lr, [sp, #-8]!\n" \
        "mov r0, r4\n" \
        "mov r1, r5\n" \
        "bl %c[helper]\n" \
        "cmp r0, #0\n" \
        "movne r5, r0\n" \
        "ldrne pc, [sp], #8\n" \
        "ldr r0, [r4, #%c[status]]\n" \
        "add sp, sp, #8\n" \
        "pop {r8, r10, r11}\n" \
        "pop {r4, r5, r6, r7, pc}\n" \
        : : [helper] "i" (name), JIT_OFF(status, JSJitFrame, status)); \
}

JIT_HELPERS(JIT_HELPER_ENTRY)

static const void *a_helper_entry(const void *helper)
{
#define JIT_HELPER_PAIR(name) { (const void *)name, (const void *)name##_entry },
    static const struct {
        const void *helper;
        const void *entry;
    } entries[] = { JIT_HELPERS(JIT_HELPER_PAIR) };
    size_t i;
    for (i = 0; i < countof(entries); i++) {
        if (entries[i].helper == helper)
            return entries[i].entry;
    }
    return NULL;
}
#endif

static void jit_call_helper(JitCompiler *c, const void *fn, const void *arg)
{
    JitAsm *a = &c->a;
#if defined(JS_JIT_A32)
    const void *entry = a_helper_entry(fn);
    if (entry) {
        ja_movi(a, JR_A2, (intptr_t)arg);
        ja_call(a, entry);
        return;
    }
#endif
    ja_movw(a, JR_A0, JR_F);
    ja_get_sp(a, JR_A1);
    ja_movi(a, JR_A2, (intptr_t)arg);
    ja_call(a, fn);
    ja_testw(a, JR_RET);
    ja_jcc(a, JC_EQ, c->exit_status_label);
    ja_set_sp(a, JR_RET);
}

static void jit_call_op(JitCompiler *c, JitOpHelper *fn, const void *arg)
{
    jit_flush(c);
    jit_call_helper(c, (const void *)fn, arg);
}

static void jit_call_sized(JitCompiler *c, JitSizedHelper *fn, const uint8_t *pc, uint32_t size)
{
    jit_flush(c);
    ja_movi(&c->a, JR_A3, size);
    jit_call_helper(c, (const void *)fn, pc);
}

static int jit_slow_operands(JitCompiler *c, JitOpHelper *fn, const void *arg, int resume,
                             const JitOperand *ops, int count, const JitBranch *br)
{
    JitStub *s = ja_stub(&c->a, JSTUB_STEP, arg);
    int i;
    if (!s)
        return 0;
    s->resume = resume;
    s->helper = fn;
    for (i = 0; i < count; i++) {
        if (!ops[i].owned)
            s->operands[s->operand_count++] = ops[i];
    }
    if (br) {
        s->target = br->target;
        s->sense = br->sense;
    }
    return s->label;
}

#if defined(JS_JIT_ARM)
static const void *jit_number_routine(int op)
{
    switch (op) {
    case OP_add:
    case OP_add_loc:
    case OP_inc: return (const void *)js_jit_number_add;
    case OP_sub:
    case OP_dec: return (const void *)js_jit_number_sub;
    case OP_mul: return (const void *)js_jit_number_mul;
    case OP_div: return (const void *)js_jit_number_div;
    case OP_mod: return (const void *)js_jit_number_mod;
    case OP_neg: return (const void *)js_jit_number_neg;
    case OP_and: return (const void *)js_jit_number_and;
    case OP_or: return (const void *)js_jit_number_or;
    case OP_xor:
    case OP_not: return (const void *)js_jit_number_xor;
    case OP_shl: return (const void *)js_jit_number_shl;
    case OP_sar: return (const void *)js_jit_number_sar;
    case OP_shr: return (const void *)js_jit_number_shr;
    default: return NULL;
    }
}

static JitStub *jit_routine(JitCompiler *c, const void *routine, JitRoutineResult result,
                            const JitOperand *left, const JitOperand *right, int stacked)
{
    JitStub *s;
    if (c->a.error || !c->a.stub_count)
        return NULL;
    s = &c->a.stubs[c->a.stub_count - 1];
    s->routine = routine;
    s->routine_result = result;
    s->routine_operands[0] = *left;
    s->routine_operands[1] = *right;
    s->stacked = stacked;
    return s;
}

static int jit_emit_routine(JitCompiler *c, const JitStub *s)
{
    JitAsm *a = &c->a;
    int done = ja_label(a);
    if (s->routine_result == JROUTINE_STORE) {
        jo_load(a, &s->routine_operands[1], JR_T1, JR_T3);
    } else if (s->routine_result != JROUTINE_ELEMENT) {
        jo_load(a, &s->routine_operands[0], JR_T0, JR_T1);
        jo_load(a, &s->routine_operands[1], JR_T2, JR_T3);
    }
    ja_call(a, s->routine);
    ja_jmp(a, done);
    return done;
}

static void jit_emit_routine_result(JitCompiler *c, const JitStub *s)
{
    JitAsm *a = &c->a;
    int is_true, stored;
    switch (s->routine_result) {
    case JROUTINE_VALUE:
        jv_store(a, JR_T0, JR_T1, JR_SP, -s->stacked * JIT_VS);
        jit_move_sp(a, 1 - s->stacked);
        break;
    case JROUTINE_LOCAL:
        jv_store(a, JR_T0, JR_T1, JR_VARS, s->result_offset);
        jit_move_sp(a, -s->stacked);
        break;
    case JROUTINE_BRANCH:
        if (s->stacked)
            ja_leaw(a, JR_SP, JR_SP, -s->stacked * JIT_VS);
        ja_jcc_float(a, s->condition, s->sense, s->target);
        break;
    case JROUTINE_BOOL:
        if (s->stacked)
            ja_leaw(a, JR_SP, JR_SP, -s->stacked * JIT_VS);
        is_true = ja_label(a);
        stored = ja_label(a);
        ja_jcc_float(a, s->condition, true, is_true);
        ja_movi(a, JR_T0, 0);
        ja_jmp_short(a, stored);
        ja_bind(a, is_true);
        ja_movi(a, JR_T0, 1);
        ja_bind(a, stored);
        ja_movi(a, JR_T1, JS_TAG_BOOL);
        jv_store(a, JR_T0, JR_T1, JR_SP, 0);
        jit_move_sp(a, 1);
        break;
    case JROUTINE_ELEMENT:
        ja_jmp(a, s->result_offset);
        return;
    case JROUTINE_STORE:
        jit_move_sp(a, -s->stacked);
        if (s->routine_operands[0].owned) {
            ja_ldw(a, JR_T0, JR_SP, 0);
            jv_release_object(c, JR_T0);
        }
        break;
    }
    ja_jmp(a, s->resume);
}

static int jit_typed_element(JitCompiler *c, const void *routine, JitRoutineResult result, int slow,
                             int resume, const JitOperand *object, const JitOperand *value, int stacked)
{
    JitStub *s = ja_stub(&c->a, JSTUB_TYPED, NULL);
    if (!s)
        return 0;
    s->target = slow;
    s->resume = resume;
    s->result_offset = resume;
    jit_routine(c, routine, result, object, value, stacked);
    return s->label;
}
#endif

static int jit_slow_helper(JitCompiler *c, JitOpHelper *fn, const uint8_t *pc, int resume)
{
    return jit_slow_operands(c, fn, pc, resume, NULL, 0, NULL);
}

static int jit_slow(JitCompiler *c, const uint8_t *pc, int resume)
{
    return jit_slow_helper(c, js_jit_step, pc, resume);
}

static void jit_assign(JitCompiler *c, const JitOperand *o, int base, int32_t off, bool keep)
{
    JitAsm *a = &c->a;
    ja_ldw(a, JR_T3, base, off);
    ja_ldw(a, JR_T2, base, off + JIT_TO);
    jo_load(a, o, JR_T0, JR_T1);
    jv_store(a, JR_T0, JR_T1, base, off);
    if (!o->owned || keep)
        jo_dup(a, o, JR_T0, JR_T1);
    if (o->owned && !keep)
        ja_addwi(a, JR_SP, -JIT_VS);
    jv_free_regs(c, JR_T3, JR_T2);
}

static void jit_put_slot(JitCompiler *c, int base, int32_t off, bool keep)
{
    JitOperand o;
    jit_take(c, &o, 1);
    jit_assign(c, &o, base, off, keep);
    if (keep && !o.owned)
        jit_defer(c, o);
}

static void jit_put_var_ref(JitCompiler *c, int idx, bool keep)
{
    JitOperand o;
    jit_take(c, &o, 1);
    jit_var_ref_ptr(&c->a, JR_T4, idx);
    jit_assign(c, &o, JR_T4, 0, keep);
    if (keep && !o.owned)
        jit_defer(c, o);
}

static void jit_push_from(JitAsm *a, int base, int32_t off)
{
    jv_load(a, JR_T0, JR_T1, base, off);
    jv_store(a, JR_T0, JR_T1, JR_SP, 0);
    ja_addwi(a, JR_SP, JIT_VS);
    jv_dup(a, JR_T0, JR_T1);
}

static void jit_poll(JitCompiler *c, const uint8_t *pc_next)
{
    JitAsm *a = &c->a;
    JitStub *s;
    int resume = ja_label(a);
    ja_ld32(a, JR_T0, JR_CTX, (int32_t)offsetof(JSContext, interrupt_counter));
    ja_alu32i(a, JA_SUB, JR_T0, 1);
    ja_st32(a, JR_T0, JR_CTX, (int32_t)offsetof(JSContext, interrupt_counter));
    s = ja_stub(a, JSTUB_POLL, pc_next);
    if (!s)
        return;
    s->resume = resume;
    ja_alu32i(a, JA_CMP, JR_T0, 0);
    ja_jcc(a, JC_LE, s->label);
    ja_bind(a, resume);
}

static int jit_target(JitCompiler *c, const uint8_t *pc)
{
    return c->pc_label[pc - c->b->byte_code_buf];
}

static bool jit_decode_branch(JitCompiler *c, const uint8_t *pc, bool inverted, JitBranch *br)
{
    const uint8_t *dest;
    switch (pc[0]) {
    case OP_if_true:
    case OP_if_false:
        dest = pc + 1 + (int32_t)get_u32(pc + 1);
        break;
    case OP_if_true8:
    case OP_if_false8:
        dest = pc + 1 + (int8_t)pc[1];
        break;
    default:
        return false;
    }
    br->pc = pc;
    br->next = pc + short_opcode_info(pc[0]).size;
    br->target = jit_target(c, dest);
    br->sense = (pc[0] == OP_if_true || pc[0] == OP_if_true8) != inverted;
    br->backward = dest <= pc;
    return true;
}

static bool jit_match_branch(JitCompiler *c, const uint8_t *pc, JitBranch *br)
{
    const uint8_t *start = c->b->byte_code_buf, *end = start + c->b->byte_code_len;
    bool inverted = false;
    while (pc < end && !c->is_target[pc - start]) {
        if (pc[0] != OP_lnot)
            return jit_decode_branch(c, pc, inverted, br);
        inverted = !inverted;
        pc++;
    }
    return false;
}

static int jit_invert(int cond)
{
    return cond ^ 1;
}

static void jit_push_bool(JitCompiler *c, int cond)
{
    JitAsm *a = &c->a;
    int t = ja_label(a), e = ja_label(a);
    ja_jcc_short(a, cond, t);
    ja_movi(a, JR_T0, 0);
    ja_jmp_short(a, e);
    ja_bind(a, t);
    ja_movi(a, JR_T0, 1);
    ja_bind(a, e);
    ja_movi(a, JR_T1, JS_TAG_BOOL);
    jv_store(a, JR_T0, JR_T1, JR_SP, 0);
    ja_addwi(a, JR_SP, JIT_VS);
}

static void jit_finish_condition(JitCompiler *c, int cond, const JitBranch *br)
{
    if (br)
        ja_jcc(&c->a, br->sense ? cond : jit_invert(cond), br->target);
    else
        jit_push_bool(c, cond);
}

static void jit_object_flag(bool exotic, int *off, int *mask)
{
    JSObject o;
    const uint8_t *bytes = (const uint8_t *)&o;
    size_t i;
    memset(&o, 0, sizeof(o));
    if (exotic)
        o.is_exotic = 1;
    else
        o.is_HTMLDDA = 1;
    for (i = 0; i < sizeof(o); i++) {
        if (bytes[i]) {
            *off = i;
            *mask = bytes[i];
            return;
        }
    }
    *off = 0;
    *mask = 0;
}

static void jit_undetectable_check(JitAsm *a, int object, int temp, int label)
{
    int off, mask;
    jit_object_flag(false, &off, &mask);
    ja_ld8u(a, temp, object, off);
    ja_alu32i(a, JA_AND, temp, mask);
    ja_jcc(a, JC_NE, label);
}

static void jit_branch_value(JitCompiler *c, const uint8_t *pc, const JitBranch *br)
{
    JitAsm *a = &c->a;
    JitOperand o;
    JitStub *s;
    int resume = ja_label(a);
    if (br->backward)
        jit_poll(c, pc);
    jit_take(c, &o, 1);
    if (o.kind == JOP_IMM) {
        if ((o.value != 0) == br->sense)
            ja_jmp(a, br->target);
        ja_bind(a, resume);
        return;
    }
    s = ja_stub(a, JSTUB_BRANCH_BOOL, pc);
    if (!s)
        return;
    s->sense = br->sense;
    s->target = br->target;
    s->resume = resume;
    s->operands[0] = o;
    s->operand_count = 1;
    jo_load(a, &o, JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNDEFINED);
    ja_jcc(a, JC_UGT, s->label);
    if (o.owned)
        ja_addwi(a, JR_SP, -JIT_VS);
    ja_alu32i(a, JA_CMP, JR_T0, 0);
    ja_jcc(a, br->sense ? JC_NE : JC_EQ, br->target);
    ja_bind(a, resume);
}

static void jit_not(JitCompiler *c, const uint8_t *pc)
{
    JitAsm *a = &c->a;
    JitOperand o;
    int resume = ja_label(a), stacked = jit_take(c, &o, 1);
    int slow = jit_slow_operands(c, js_jit_unary, pc, resume, &o, 1, NULL);
    jo_load(a, &o, JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNDEFINED);
    ja_jcc(a, JC_UGT, slow);
    jit_move_sp(a, -stacked);
    ja_alu32i(a, JA_CMP, JR_T0, 0);
    jit_push_bool(c, JC_EQ);
    ja_bind(a, resume);
}

static void jit_tag_test(JitCompiler *c, const JitOperand *o, int op, bool negate,
                         const JitBranch *br)
{
    JitAsm *a = &c->a;
    int cond;
    if (!o->owned) {
        jo_load_tag(a, o, JR_T1);
    } else {
        jo_load(a, o, JR_T0, JR_T1);
        ja_addwi(a, JR_SP, -JIT_VS);
    }
    if (op == OP_is_undefined_or_null) {
        ja_movw(a, JR_T2, JR_T1);
        ja_alu32i(a, JA_SUB, JR_T2, JS_TAG_NULL);
        ja_alu32i(a, JA_CMP, JR_T2, JS_TAG_UNDEFINED - JS_TAG_NULL);
        cond = JC_ULE;
    } else {
        ja_alu32i(a, JA_CMP, JR_T1, op == OP_is_null ? JS_TAG_NULL : JS_TAG_UNDEFINED);
        cond = JC_EQ;
    }
    if (!o->owned) {
        jit_finish_condition(c, negate ? jit_invert(cond) : cond, br);
    } else if (!br) {
        int t = ja_label(a), e = ja_label(a);
        ja_jcc(a, cond, t);
        jv_free_regs(c, JR_T0, JR_T1);
        ja_movi(a, JR_T0, negate);
        ja_jmp(a, e);
        ja_bind(a, t);
        ja_movi(a, JR_T0, !negate);
        ja_bind(a, e);
        ja_movi(a, JR_T1, JS_TAG_BOOL);
        jv_store(a, JR_T0, JR_T1, JR_SP, 0);
        ja_addwi(a, JR_SP, JIT_VS);
    } else if ((br->sense != 0) != negate) {
        ja_jcc(a, cond, br->target);
        jv_free_regs(c, JR_T0, JR_T1);
    } else {
        int next = ja_label(a);
        ja_jcc(a, cond, next);
        jv_free_regs(c, JR_T0, JR_T1);
        ja_jmp(a, br->target);
        ja_bind(a, next);
    }
}

static int jit_cmp_cond(int op)
{
    switch (op) {
    case OP_lt: return JC_LT;
    case OP_lte: return JC_LE;
    case OP_gt: return JC_GT;
    case OP_gte: return JC_GE;
    case OP_eq:
    case OP_strict_eq: return JC_EQ;
    default: return JC_NE;
    }
}

static bool jit_compare_nullish(JitCompiler *c, int op, const JitOperand *ops, int slow,
                                const JitBranch *br)
{
    JitAsm *a = &c->a;
    const JitOperand *constant, *value;
    bool negate = op == OP_neq || op == OP_strict_neq;
    if (jo_is_nullish(&ops[1])) {
        constant = &ops[1];
        value = &ops[0];
    } else if (jo_is_nullish(&ops[0]) && !ops[1].owned) {
        constant = &ops[0];
        value = &ops[1];
    } else {
        return false;
    }
    if (op == OP_eq || op == OP_neq) {
        int ordinary = ja_label(a);
        jo_load(a, value, JR_T0, JR_T1);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_OBJECT);
        ja_jcc(a, JC_NE, ordinary);
        jit_undetectable_check(a, JR_T0, JR_T2, slow);
        ja_bind(a, ordinary);
        jit_tag_test(c, value, OP_is_undefined_or_null, negate, br);
    } else {
        jit_tag_test(c, value, constant->tag == JS_TAG_NULL ? OP_is_null : OP_is_undefined,
                     negate, br);
    }
    return true;
}

static bool jo_may_be_number(const JitOperand *o)
{
    return o->kind != JOP_STRING && (o->kind != JOP_IMM || o->tag == JS_TAG_INT);
}

static void jit_number_result(JitCompiler *c, int op, const JitOperand *ops, int stacked)
{
#if defined(JS_JIT_ARM)
    if (jo_may_be_number(&ops[0]) && jo_may_be_number(&ops[1]))
        jit_routine(c, jit_number_routine(op), JROUTINE_VALUE, &ops[0], &ops[1], stacked);
#endif
}

static void jit_number_unary(JitCompiler *c, int op, const JitOperand *o, int32_t operand, int stacked)
{
    JitOperand ops[2] = { *o, jo_immediate(JS_TAG_INT, operand) };
    jit_number_result(c, op, ops, stacked);
}

static void jit_number_local(JitCompiler *c, int op, int32_t local, const JitOperand *o, int stacked)
{
#if defined(JS_JIT_ARM)
    JitOperand slot = jo_slot(JR_VARS, local);
    JitStub *s;
    if (!jo_may_be_number(o))
        return;
    s = jit_routine(c, jit_number_routine(op), JROUTINE_LOCAL, &slot, o, stacked);
    if (s)
        s->result_offset = local;
#endif
}

static void jit_number_compare(JitCompiler *c, const JitOperand *ops, int stacked, int cond,
                               const JitBranch *br)
{
#if defined(JS_JIT_ARM)
    JitStub *s;
    if (!jo_may_be_number(&ops[0]) || !jo_may_be_number(&ops[1]))
        return;
    s = jit_routine(c, (const void *)js_jit_number_compare, br ? JROUTINE_BRANCH : JROUTINE_BOOL,
                    &ops[0], &ops[1], stacked);
    if (s)
        s->condition = cond;
#endif
}

static void jit_compare(JitCompiler *c, const uint8_t *pc, int op, const JitBranch *br)
{
    JitAsm *a = &c->a;
    JitOperand ops[2];
    int resume = ja_label(a), cond = jit_cmp_cond(op), stacked, slow;
    bool equality = op == OP_eq || op == OP_neq || op == OP_strict_eq || op == OP_strict_neq;
    if (br && br->backward)
        jit_poll(c, br->pc);
    stacked = jit_take(c, ops, 2);
    slow = jit_slow_operands(c, equality ? js_jit_equality : js_jit_binary, pc, resume, ops, 2, br);
    jit_number_compare(c, ops, stacked, cond, br);
    if (equality && jit_compare_nullish(c, op, ops, slow, br)) {
        ja_bind(a, resume);
        return;
    }
    jo_load(a, &ops[0], JR_T0, JR_T1);
    if (jo_is_int(&ops[1])) {
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        jit_move_sp(a, -stacked);
        ja_alu32i(a, JA_CMP, JR_T0, ops[1].value);
    } else {
        jo_load(a, &ops[1], JR_T2, JR_T3);
        if (jo_is_int(&ops[0])) {
            ja_alu32i(a, JA_CMP, JR_T3, JS_TAG_INT);
            ja_jcc(a, JC_NE, slow);
        } else if (equality) {
            ja_alu32(a, JA_CMP, JR_T1, JR_T3);
            ja_jcc(a, JC_NE, slow);
            if (!stacked && JIT_W == 4) {
                ja_alu32i(a, JA_SUB, JR_T1, JS_TAG_OBJECT);
                ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNDEFINED - JS_TAG_OBJECT);
            } else {
                ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNDEFINED);
            }
            ja_jcc(a, JC_UGT, slow);
        } else {
            ja_alu32(a, JA_OR, JR_T1, JR_T3);
            ja_jcc(a, JC_NE, slow);
        }
        jit_move_sp(a, -stacked);
        ja_alu32(a, JA_CMP, JR_T0, JR_T2);
    }
    jit_finish_condition(c, cond, br);
    ja_bind(a, resume);
}

static void jit_push_int(JitCompiler *c, int rp, int stacked)
{
    JitAsm *a = &c->a;
    ja_st32(a, rp, JR_SP, -stacked * JIT_VS);
    if (!stacked) {
        ja_movi(a, JR_T1, JS_TAG_INT);
        ja_stw(a, JR_T1, JR_SP, JIT_TO);
    }
    jit_move_sp(a, 1 - stacked);
}

static void jit_int_binary(JitCompiler *c, const uint8_t *pc, int op)
{
    JitAsm *a = &c->a;
    JitOperand ops[2];
    int resume = ja_label(a), stacked = jit_take(c, ops, 2);
    int slow = jit_slow_operands(c, js_jit_binary, pc, resume, ops, 2, NULL);
    jit_number_result(c, op, ops, stacked);
    bool immediate = jo_is_int(&ops[1]);
    int32_t value = immediate ? ops[1].value : 0;
    jo_load(a, &ops[0], JR_T0, JR_T1);
    if (immediate) {
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        if (op != OP_add && op != OP_sub && op != OP_and)
            ja_movi(a, JR_T2, value);
    } else {
        jo_load(a, &ops[1], JR_T2, JR_T3);
        ja_alu32(a, JA_OR, JR_T1, JR_T3);
        ja_jcc(a, JC_NE, slow);
    }
    switch (op) {
    case OP_add:
        if (immediate)
            ja_alu32i(a, JA_ADD, JR_T0, value);
        else
            ja_alu32(a, JA_ADD, JR_T0, JR_T2);
        ja_jcc(a, JC_OV, slow);
        break;
    case OP_sub:
        if (immediate)
            ja_alu32i(a, JA_SUB, JR_T0, value);
        else
            ja_alu32(a, JA_SUB, JR_T0, JR_T2);
        ja_jcc(a, JC_OV, slow);
        break;
    case OP_mul:
        ja_mul32_ov(a, JR_T0, JR_T2, slow);
        ja_alu32i(a, JA_CMP, JR_T0, 0);
        ja_jcc(a, JC_EQ, slow);
        break;
    case OP_and:
        if (immediate)
            ja_alu32i(a, JA_AND, JR_T0, value);
        else
            ja_alu32(a, JA_AND, JR_T0, JR_T2);
        break;
    case OP_or:
        ja_alu32(a, JA_OR, JR_T0, JR_T2);
        break;
    case OP_xor:
        ja_alu32(a, JA_XOR, JR_T0, JR_T2);
        break;
    case OP_shl:
        ja_shift32(a, JSH_SHL, JR_T0, JR_T2);
        break;
    case OP_sar:
        ja_shift32(a, JSH_SAR, JR_T0, JR_T2);
        break;
    case OP_shr:
        ja_shift32(a, JSH_SHR, JR_T0, JR_T2);
        ja_alu32i(a, JA_CMP, JR_T0, 0);
        ja_jcc(a, JC_LT, slow);
        break;
    }
    jit_push_int(c, JR_T0, stacked);
    ja_bind(a, resume);
}

static bool jit_is_power_of_two(int32_t value)
{
    return value > 0 && !(value & (value - 1));
}

static void jit_divide(JitCompiler *c, const uint8_t *pc, int op)
{
    JitAsm *a = &c->a;
    JitOperand ops[2];
    int resume = ja_label(a), stacked = jit_take(c, ops, 2);
    int slow = jit_slow_operands(c, js_jit_binary, pc, resume, ops, 2, NULL);
    jit_number_result(c, op, ops, stacked);
    if (op == OP_mod && jo_is_int(&ops[1]) && jit_is_power_of_two(ops[1].value)) {
        jo_load(a, &ops[0], JR_T0, JR_T1);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        ja_alu32i(a, JA_CMP, JR_T0, 0);
        ja_jcc(a, JC_LT, slow);
        ja_alu32i(a, JA_AND, JR_T0, ops[1].value - 1);
        jit_push_int(c, JR_T0, stacked);
    } else {
        ja_jmp(a, slow);
    }
    ja_bind(a, resume);
}

static void jit_increment(JitCompiler *c, const uint8_t *pc, int delta)
{
    JitAsm *a = &c->a;
    JitOperand o;
    int resume = ja_label(a), stacked = jit_take(c, &o, 1);
    int slow = jit_slow_operands(c, js_jit_unary, pc, resume, &o, 1, NULL);
    jit_number_unary(c, delta > 0 ? OP_inc : OP_dec, &o, 1, stacked);
    jo_load(a, &o, JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
    ja_jcc(a, JC_NE, slow);
    ja_alu32i(a, delta > 0 ? JA_ADD : JA_SUB, JR_T0, 1);
    ja_jcc(a, JC_OV, slow);
    jit_push_int(c, JR_T0, stacked);
    ja_bind(a, resume);
}

static void jit_inc_slot(JitCompiler *c, const uint8_t *pc, int base, int32_t off, int delta)
{
    JitAsm *a = &c->a;
    int resume = ja_label(a);
    int slow = jit_slow(c, pc, resume);
    JitOperand one = jo_immediate(JS_TAG_INT, 1);
    jit_number_local(c, delta > 0 ? OP_inc : OP_dec, off, &one, 0);
    jv_load(a, JR_T0, JR_T1, base, off);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
    ja_jcc(a, JC_NE, slow);
    ja_alu32i(a, delta > 0 ? JA_ADD : JA_SUB, JR_T0, 1);
    ja_jcc(a, JC_OV, slow);
    ja_st32(a, JR_T0, base, off);
    ja_bind(a, resume);
}

static void jit_element_address(JitAsm *a, int d, int object, int index, int slow, int not_array)
{
    ja_ld16u(a, JR_T1, object, (int32_t)offsetof(JSObject, class_id));
    ja_alu32i(a, JA_CMP, JR_T1, JS_CLASS_ARRAY);
    ja_jcc(a, JC_NE, not_array);
    ja_ld32(a, JR_T1, object, (int32_t)offsetof(JSObject, u.array.count));
    ja_alu32(a, JA_CMP, index, JR_T1);
    ja_jcc(a, JC_UGE, slow);
    ja_ldw(a, d, object, (int32_t)offsetof(JSObject, u.array.u.values));
#if defined(JS_JIT_X64)
    x_op_rr(a, 0, 0x89, index, index);
    ja_index(a, d, index, 3);
#endif
    ja_index(a, d, index, 3);
}

static void jit_load_element_operands(JitCompiler *c, const JitOperand *ops, int slow)
{
    JitAsm *a = &c->a;
    jo_load(a, &ops[0], JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_OBJECT);
    ja_jcc(a, JC_NE, slow);
    if (jo_is_int(&ops[1])) {
        ja_movi(a, JR_T2, (uint32_t)ops[1].value);
    } else {
        jo_load(a, &ops[1], JR_T2, JR_T1);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
    }
}

static void jit_array_get(JitCompiler *c, const uint8_t *pc, bool keep_obj)
{
    JitAsm *a = &c->a;
    JitOperand ops[2];
    int resume = ja_label(a), stacked, slow, not_array, loaded = ja_label(a);
    if (keep_obj)
        jit_flush(c);
    stacked = jit_take(c, ops, 2);
    slow = not_array = jit_slow_operands(c, js_jit_get_array_el, pc, resume, ops, 2, NULL);
#if defined(JS_JIT_ARM)
    not_array = jit_typed_element(c, (const void *)js_jit_typed_get, JROUTINE_ELEMENT, slow, loaded,
                                  &ops[0], &ops[1], stacked);
#endif
    jit_load_element_operands(c, ops, slow);
    jit_element_address(a, JR_T3, JR_T0, JR_T2, slow, not_array);
    jv_load(a, JR_T2, JR_T3, JR_T3, 0);
    jv_dup(a, JR_T2, JR_T3);
    ja_bind(a, loaded);
    if (keep_obj) {
        jv_store(a, JR_T2, JR_T3, JR_SP, -JIT_VS);
    } else {
        jv_store(a, JR_T2, JR_T3, JR_SP, -stacked * JIT_VS);
        jit_move_sp(a, 1 - stacked);
        if (ops[0].owned)
            jv_release_object(c, JR_T0);
    }
    ja_bind(a, resume);
}

static void jit_store_property(JitCompiler *c, const JitOperand *object, const JitOperand *value,
                               int stacked)
{
    JitAsm *a = &c->a;
    ja_ldw(a, JR_T3, JR_T4, 0);
    ja_ldw(a, JR_T2, JR_T4, JIT_TO);
    jo_load(a, value, JR_T0, JR_T1);
    jv_store(a, JR_T0, JR_T1, JR_T4, 0);
    if (!value->owned)
        jo_dup(a, value, JR_T0, JR_T1);
    jit_move_sp(a, -stacked);
    jv_free_regs(c, JR_T3, JR_T2);
    if (object->owned) {
        ja_ldw(a, JR_T0, JR_SP, 0);
        jv_release_object(c, JR_T0);
    }
}

static void jit_array_put(JitCompiler *c, const uint8_t *pc)
{
    JitAsm *a = &c->a;
    JitOperand ops[3];
    int resume = ja_label(a), stacked = jit_take(c, ops, 3);
    int slow = jit_slow_operands(c, js_jit_put_array_el, pc, resume, ops, 3, NULL);
    int not_array = slow;
#if defined(JS_JIT_ARM)
    if (jo_may_be_number(&ops[2]))
        not_array = jit_typed_element(c, (const void *)js_jit_typed_put, JROUTINE_STORE, slow, resume,
                                      &ops[0], &ops[2], stacked);
#endif
    jit_load_element_operands(c, ops, slow);
    jit_element_address(a, JR_T4, JR_T0, JR_T2, slow, not_array);
    jit_store_property(c, &ops[0], &ops[2], stacked);
    ja_bind(a, resume);
}

static JSAtomStruct *jit_atom_value(JitCompiler *c, const uint8_t *pc)
{
    uint32_t offset = pc - c->b->byte_code_buf;
    int lo = 0, hi = (int)c->atom_count - 1;
    while (lo <= hi) {
        int mid = (lo + hi) >> 1;
        if (c->atoms[mid].pc == offset)
            return c->atoms[mid].string;
        if (c->atoms[mid].pc < offset)
            lo = mid + 1;
        else
            hi = mid - 1;
    }
    return NULL;
}

static JSJitIC *jit_new_ic(JitCompiler *c, const uint8_t *pc)
{
    JSJitIC *ic = &c->ics[c->ic_count++];
    memset(ic, 0, sizeof(*ic));
    ic->pc = pc - c->b->byte_code_buf;
    ic->op = pc[0];
    ic->size = short_opcode_info(pc[0]).size;
    if (pc[0] == OP_object)
        return ic;
    ic->atom = pc[0] == OP_get_length ? JS_ATOM_length : get_u32(pc + 1);
    ic->current_epoch = js_prototype_epoch(c->a.rt, ic->atom);
    return ic;
}

static int jit_ic_miss(JitCompiler *c, int found, int slow)
{
    JitStub *s = ja_stub(&c->a, JSTUB_PROBE, NULL);
    if (!s)
        return 0;
    s->resume = found;
    s->target = slow;
    c->probe_used = true;
    return s->label;
}

static void jit_ic_lookup(JitCompiler *c, const JSJitIC *ic, int slow)
{
    JitAsm *a = &c->a;
    int found = ja_label(a), miss = jit_ic_miss(c, found, slow);
    ja_ldw(a, JR_T2, JR_T0, (int32_t)offsetof(JSObject, shape));
    ja_movi(a, JR_T3, (intptr_t)ic);
    ja_ldw(a, JR_T1, JR_T3, (int32_t)offsetof(JSJitIC, own_shape));
    ja_cmpw(a, JR_T2, JR_T1);
    ja_jcc(a, JC_NE, miss);
    ja_ld32(a, JR_T1, JR_T3, (int32_t)offsetof(JSJitIC, own_offset));
    ja_ldw(a, JR_T3, JR_T0, (int32_t)offsetof(JSObject, prop));
    ja_index(a, JR_T3, JR_T1, 0);
    ja_bind(a, found);
}

#if !defined(JS_JIT_A32)
static void jit_emit_probe(JitCompiler *c)
{
    JitAsm *a = &c->a;
    int found = ja_label(a), miss = ja_label(a), proto = ja_label(a);
    int ordinary = ja_label(a), property = ja_label(a);
    int way[JIT_IC_WAYS];
    int i, ex_off, ex_mask;

    ja_bind(a, c->probe_label);
    ja_leaw(a, JR_T5, JR_T3, (int32_t)offsetof(JSJitIC, e));
    for (i = 0; i < JIT_IC_WAYS; i++) {
        way[i] = i ? ja_label(a) : found;
        ja_ldw(a, JR_T1, JR_T5, (int32_t)(i * sizeof(JSJitICEntry) + offsetof(JSJitICEntry, shape)));
        ja_cmpw(a, JR_T1, JR_T2);
        ja_jcc(a, JC_EQ, way[i]);
    }
    ja_bind(a, miss);
    ja_movi(a, JR_T1, 0);
    ja_ret(a);
    for (i = JIT_IC_WAYS - 1; i > 0; i--) {
        ja_bind(a, way[i]);
        ja_leaw(a, JR_T5, JR_T5, (int32_t)(i * sizeof(JSJitICEntry)));
        ja_jmp(a, found);
    }
    ja_bind(a, found);
    ja_ld32(a, JR_T2, JR_T5, (int32_t)offsetof(JSJitICEntry, offset));
    ja_ldw(a, JR_T1, JR_T5, (int32_t)offsetof(JSJitICEntry, holder));
    ja_testw(a, JR_T1);
    ja_jcc(a, JC_NE, proto);
    ja_alu32i(a, JA_CMP, JR_T2, 0);
    ja_jcc(a, JC_LT, miss);
    ja_ldw(a, JR_T1, JR_T0, (int32_t)offsetof(JSObject, prop));
    ja_index(a, JR_T1, JR_T2, 0);
    ja_ret(a);
    ja_bind(a, proto);
    jit_object_flag(true, &ex_off, &ex_mask);
    ja_ld8u(a, JR_T1, JR_T0, ex_off);
    ja_alu32i(a, JA_AND, JR_T1, ex_mask);
    ja_jcc(a, JC_EQ, ordinary);
    ja_ld16u(a, JR_T1, JR_T0, (int32_t)offsetof(JSObject, class_id));
    ja_alu32i(a, JA_CMP, JR_T1, JS_CLASS_ARRAY);
    ja_jcc(a, JC_NE, miss);
    ja_bind(a, ordinary);
    ja_ldw(a, JR_T1, JR_T3, (int32_t)offsetof(JSJitIC, current_epoch));
    ja_ld32(a, JR_T1, JR_T1, 0);
    ja_ld32(a, JR_T3, JR_T5, (int32_t)offsetof(JSJitICEntry, epoch));
    ja_alu32(a, JA_CMP, JR_T1, JR_T3);
    ja_jcc(a, JC_NE, miss);
    ja_alu32i(a, JA_CMP, JR_T2, -1);
    ja_jcc(a, JC_NE, property);
    ja_movi(a, JR_T1, (intptr_t)&js_jit_undefined);
    ja_ret(a);
    ja_bind(a, property);
    ja_alu32i(a, JA_CMP, JR_T2, 0);
    ja_jcc(a, JC_LT, miss);
    ja_ldw(a, JR_T1, JR_T5, (int32_t)offsetof(JSJitICEntry, holder));
    ja_ldw(a, JR_T1, JR_T1, (int32_t)offsetof(JSObject, prop));
    ja_index(a, JR_T1, JR_T2, 0);
    ja_ret(a);
}
#endif

static void jit_get_field_ic(JitCompiler *c, const uint8_t *pc)
{
    JitAsm *a = &c->a;
    JSJitIC *ic = jit_new_ic(c, pc);
    JitOperand o;
    bool keep = pc[0] == OP_get_field2, length = ic->atom == JS_ATOM_length;
    int resume, slow, store, stacked;

    if (__JS_AtomIsTaggedInt(ic->atom)) {
        jit_call_op(c, js_jit_get_field_ic, ic);
        return;
    }
    if (keep)
        jit_flush(c);
    stacked = jit_take(c, &o, 1);
    resume = ja_label(a);
    store = ja_label(a);
    slow = jit_slow_operands(c, js_jit_get_field_ic, ic, resume, &o, 1, NULL);
    jo_load(a, &o, JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_OBJECT);
    if (length) {
        int object = ja_label(a), string = ja_label(a), probe = ja_label(a);
        ja_jcc(a, JC_EQ, object);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_STRING);
        ja_jcc(a, JC_EQ, string);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_STRING_ROPE);
        ja_jcc(a, JC_NE, slow);
        ja_bind(a, string);
        ja_ld32(a, JR_T2, JR_T0, 0);
        ja_alu32i(a, JA_AND, JR_T2, INT32_MAX);
        ja_movi(a, JR_T3, JS_TAG_INT);
        ja_jmp(a, store);
        ja_bind(a, object);
        ja_ld16u(a, JR_T2, JR_T0, (int32_t)offsetof(JSObject, class_id));
        ja_alu32i(a, JA_CMP, JR_T2, JS_CLASS_ARRAY);
        ja_jcc(a, JC_NE, probe);
        ja_ldw(a, JR_T3, JR_T0, (int32_t)offsetof(JSObject, prop));
        jv_load(a, JR_T2, JR_T3, JR_T3, (int32_t)offsetof(JSProperty, u.value));
        ja_jmp(a, store);
        ja_bind(a, probe);
    } else {
        ja_jcc(a, JC_NE, slow);
    }
    jit_ic_lookup(c, ic, slow);
    jv_load(a, JR_T2, JR_T3, JR_T3, 0);
    jv_dup(a, JR_T2, JR_T3);
    if (length)
        ja_movi(a, JR_T1, JS_TAG_OBJECT);
    ja_bind(a, store);
    if (keep) {
        jv_store(a, JR_T2, JR_T3, JR_SP, 0);
        ja_addwi(a, JR_SP, JIT_VS);
    } else {
        jv_store(a, JR_T2, JR_T3, JR_SP, -stacked * JIT_VS);
        jit_move_sp(a, 1 - stacked);
        if (o.owned && length)
            jv_release_ref(c, JR_T0, JR_T1, ja_label(a));
        else if (o.owned)
            jv_release_object(c, JR_T0);
    }
    ja_bind(a, resume);
}

static void jit_put_field_ic(JitCompiler *c, const uint8_t *pc)
{
    JitAsm *a = &c->a;
    JSJitIC *ic = jit_new_ic(c, pc);
    JitOperand ops[2];
    int resume, slow, stacked;

    if (__JS_AtomIsTaggedInt(ic->atom)) {
        jit_call_op(c, js_jit_put_field_ic, ic);
        return;
    }
    stacked = jit_take(c, ops, 2);
    resume = ja_label(a);
    slow = jit_slow_operands(c, js_jit_put_field_ic, ic, resume, ops, 2, NULL);
    jo_load(a, &ops[0], JR_T0, JR_T1);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_OBJECT);
    ja_jcc(a, JC_NE, slow);
    jit_ic_lookup(c, ic, slow);
    ja_movw(a, JR_T4, JR_T3);
    jit_store_property(c, &ops[0], &ops[1], stacked);
    ja_bind(a, resume);
}

static JSJitIC *jit_literal_ic(JitCompiler *c, int32_t object_pc)
{
    int i;

    for (i = c->ic_count - 1; i >= 0; i--) {
        if (c->ics[i].pc == (uint32_t)object_pc && c->ics[i].op == OP_object)
            return &c->ics[i];
    }
    return NULL;
}

static void jit_define_field(JitCompiler *c, const uint8_t *pc)
{
    const JitLiteralField *field = &c->literal_fields[pc - c->b->byte_code_buf];
    JitAsm *a = &c->a;
    JSJitIC *ic = jit_new_ic(c, pc);
    int slow, resume;

    ic->literal = field->object_pc >= 0 ? jit_literal_ic(c, field->object_pc) : NULL;
    if (!ic->literal) {
        jit_call_op(c, js_jit_define_field, (const uint8_t *)ic);
        return;
    }
    ic->literal_index = field->index;
    ic->literal_length = field->length;
    jit_flush(c);
    resume = ja_label(a);
    slow = jit_slow_helper(c, js_jit_define_field, (const uint8_t *)ic, resume);
    ja_ldw(a, JR_T0, JR_SP, -2 * JIT_VS);
    ja_movi(a, JR_T3, (intptr_t)&ic->literal->e[0].shape);
    ja_ldw(a, JR_T2, JR_T0, (int32_t)offsetof(JSObject, shape));
    ja_ldw(a, JR_T3, JR_T3, 0);
    ja_cmpw(a, JR_T2, JR_T3);
    ja_jcc(a, JC_NE, slow);
    ja_ldw(a, JR_T0, JR_T0, (int32_t)offsetof(JSObject, prop));
    jv_load(a, JR_T2, JR_T3, JR_SP, -JIT_VS);
    jv_store(a, JR_T2, JR_T3, JR_T0, (int32_t)(ic->literal_index * sizeof(JSProperty)));
    jit_move_sp(a, -1);
    ja_bind(a, resume);
}

static void jit_get_var(JitCompiler *c, const uint8_t *pc)
{
    JitAsm *a = &c->a;
    JSJitIC *ic = jit_new_ic(c, pc);
    int resume, slow;

    ic->own_epoch = *ic->current_epoch - 1;
    jit_flush(c);
    resume = ja_label(a);
    slow = jit_slow_operands(c, js_jit_get_var, (const uint8_t *)ic, resume, NULL, 0, NULL);
    ja_movi(a, JR_T3, (intptr_t)ic);
    ja_ldw(a, JR_T0, JR_T3, (int32_t)offsetof(JSJitIC, current_epoch));
    ja_ld32(a, JR_T0, JR_T0, 0);
    ja_ld32(a, JR_T1, JR_T3, (int32_t)offsetof(JSJitIC, own_epoch));
    ja_alu32(a, JA_CMP, JR_T0, JR_T1);
    ja_jcc(a, JC_NE, slow);
    ja_ldw(a, JR_T0, JR_T3, (int32_t)offsetof(JSJitIC, object));
    ja_ld32(a, JR_T1, JR_T3, (int32_t)offsetof(JSJitIC, own_offset));
    ja_ldw(a, JR_T3, JR_T0, (int32_t)offsetof(JSObject, prop));
    ja_index(a, JR_T3, JR_T1, 0);
    jv_load(a, JR_T0, JR_T1, JR_T3, 0);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNINITIALIZED);
    ja_jcc(a, JC_EQ, slow);
    jv_store(a, JR_T0, JR_T1, JR_SP, 0);
    ja_addwi(a, JR_SP, JIT_VS);
    jv_dup(a, JR_T0, JR_T1);
    ja_bind(a, resume);
}

static void jit_uninit_check(JitCompiler *c, const uint8_t *pc, int tag_reg, int cond)
{
    JitAsm *a = &c->a;
    int slow = jit_slow_helper(c, js_jit_throw_uninitialized, pc, -1);
    ja_alu32i(a, JA_CMP, tag_reg, JS_TAG_UNINITIALIZED);
    ja_jcc(a, cond, slow);
}

static void jit_check_local(JitCompiler *c, const uint8_t *pc, int idx)
{
    uint64_t bit = idx < 64 ? (uint64_t)1 << idx : 0;
    if (c->checked_locals & bit)
        return;
    ja_ldw(&c->a, JR_T1, JR_VARS, idx * JIT_VS + JIT_TO);
    jit_uninit_check(c, pc, JR_T1, JC_EQ);
    c->checked_locals |= bit;
}

static void jit_check_var_ref(JitCompiler *c, const uint8_t *pc, int idx)
{
    uint64_t bit = idx < 64 ? (uint64_t)1 << idx : 0;
    if (c->checked_refs & bit)
        return;
    jit_var_ref_ptr(&c->a, JR_T1, idx);
    ja_ldw(&c->a, JR_T1, JR_T1, JIT_TO);
    jit_uninit_check(c, pc, JR_T1, JC_EQ);
    c->checked_refs |= bit;
}

static void jit_move(JitAsm *a, int32_t from, int32_t to)
{
    jv_load(a, JR_T0, JR_T1, JR_SP, from * JIT_VS);
    jv_store(a, JR_T0, JR_T1, JR_SP, to * JIT_VS);
}

static void jit_insert(JitCompiler *c, int depth)
{
    JitAsm *a = &c->a;
    int i;
    jit_flush(c);
    for (i = 1; i <= depth; i++)
        jit_move(a, -i, 1 - i);
    jv_load(a, JR_T0, JR_T1, JR_SP, 0);
    jv_store(a, JR_T0, JR_T1, JR_SP, -depth * JIT_VS);
    ja_addwi(a, JR_SP, JIT_VS);
    jv_dup(a, JR_T0, JR_T1);
}

static void jit_permute(JitCompiler *c, const int8_t *src, int n)
{
    JitAsm *a = &c->a;
    int i;
    jit_flush(c);
    for (i = 0; i < n; i++) {
        jv_load(a, JR_T0, JR_T1, JR_SP, (src[i] - n) * JIT_VS);
        jv_store(a, JR_T0, JR_T1, JR_F, JIT_F(scratch) + i * JIT_VS);
    }
    for (i = 0; i < n; i++) {
        jv_load(a, JR_T0, JR_T1, JR_F, JIT_F(scratch) + i * JIT_VS);
        jv_store(a, JR_T0, JR_T1, JR_SP, (i - n) * JIT_VS);
    }
}

static void jit_emit_return(JitCompiler *c, bool undef)
{
    JitAsm *a = &c->a;
    JitOperand o = jo_immediate(JS_TAG_UNDEFINED, 0);
    if (undef)
        c->pending_count = 0;
    else
        jit_take(c, &o, 1);
    jo_load(a, &o, JR_T0, JR_T1);
    jv_store(a, JR_T0, JR_T1, JR_F, JIT_F(ret_val));
    if (o.owned)
        ja_addwi(a, JR_SP, -JIT_VS);
    else
        jo_dup(a, &o, JR_T0, JR_T1);
    ja_get_sp(a, JR_T0);
    ja_stw(a, JR_T0, JR_F, JIT_F(sp));
    ja_movi(a, JR_RET, JS_JIT_RETURN);
    ja_jmp(a, c->epilogue_label);
}

static const uint8_t *jit_compile_op(JitCompiler *c, const uint8_t *pc, const uint8_t *next)
{
    JitAsm *a = &c->a;
    JSFunctionBytecode *b = c->b;
    JitBranch branch, *br;
    JitOperand o;
    int op = pc[0];
    int resume, slow, idx;

    switch (op) {
    case OP_push_i32:
        jit_defer(c, jo_immediate(JS_TAG_INT, get_u32(pc + 1)));
        break;
    case OP_push_minus1:
    case OP_push_0:
    case OP_push_1:
    case OP_push_2:
    case OP_push_3:
    case OP_push_4:
    case OP_push_5:
    case OP_push_6:
    case OP_push_7:
        jit_defer(c, jo_immediate(JS_TAG_INT, op - OP_push_0));
        break;
    case OP_push_i8:
        jit_defer(c, jo_immediate(JS_TAG_INT, get_i8(pc + 1)));
        break;
    case OP_push_i16:
        jit_defer(c, jo_immediate(JS_TAG_INT, get_i16(pc + 1)));
        break;
    case OP_undefined:
        jit_defer(c, jo_immediate(JS_TAG_UNDEFINED, 0));
        break;
    case OP_null:
        jit_defer(c, jo_immediate(JS_TAG_NULL, 0));
        break;
    case OP_push_false:
        jit_defer(c, jo_immediate(JS_TAG_BOOL, 0));
        break;
    case OP_push_true:
        jit_defer(c, jo_immediate(JS_TAG_BOOL, 1));
        break;
    case OP_push_const:
    case OP_push_const8:
        idx = op == OP_push_const ? get_u32(pc + 1) : pc[1];
        jit_defer(c, (JitOperand) { .kind = JOP_CONST, .value = (intptr_t)&b->cpool[idx] });
        break;
    case OP_push_atom_value:
        {
            JSAtomStruct *string = jit_atom_value(c, pc);
            if (string)
                jit_defer(c, (JitOperand) { .kind = JOP_STRING, .tag = JS_TAG_STRING,
                                            .value = (intptr_t)string });
            else
                jit_call_op(c, js_jit_step, pc);
        }
        break;
    case OP_get_loc:
    case OP_get_loc8:
    case OP_get_loc0:
    case OP_get_loc1:
    case OP_get_loc2:
    case OP_get_loc3:
        idx = op == OP_get_loc ? get_u16(pc + 1) : op == OP_get_loc8 ? pc[1] : op - OP_get_loc0;
        jit_defer(c, jo_slot(JR_VARS, idx * JIT_VS));
        break;
    case OP_get_loc0_loc1:
        jit_defer(c, jo_slot(JR_VARS, 0));
        jit_defer(c, jo_slot(JR_VARS, JIT_VS));
        break;
    case OP_put_loc:
    case OP_put_loc8:
    case OP_put_loc0:
    case OP_put_loc1:
    case OP_put_loc2:
    case OP_put_loc3:
        idx = op == OP_put_loc ? get_u16(pc + 1) : op == OP_put_loc8 ? pc[1] : op - OP_put_loc0;
        jit_put_slot(c, JR_VARS, idx * JIT_VS, false);
        break;
    case OP_set_loc:
    case OP_set_loc8:
    case OP_set_loc0:
    case OP_set_loc1:
    case OP_set_loc2:
    case OP_set_loc3:
        idx = op == OP_set_loc ? get_u16(pc + 1) : op == OP_set_loc8 ? pc[1] : op - OP_set_loc0;
        jit_put_slot(c, JR_VARS, idx * JIT_VS, true);
        break;
    case OP_get_arg:
    case OP_get_arg0:
    case OP_get_arg1:
    case OP_get_arg2:
    case OP_get_arg3:
        idx = op == OP_get_arg ? get_u16(pc + 1) : op - OP_get_arg0;
        jit_defer(c, jo_slot(JR_ARGS, idx * JIT_VS));
        break;
    case OP_put_arg:
    case OP_put_arg0:
    case OP_put_arg1:
    case OP_put_arg2:
    case OP_put_arg3:
        idx = op == OP_put_arg ? get_u16(pc + 1) : op - OP_put_arg0;
        jit_put_slot(c, JR_ARGS, idx * JIT_VS, false);
        break;
    case OP_set_arg:
    case OP_set_arg0:
    case OP_set_arg1:
    case OP_set_arg2:
    case OP_set_arg3:
        idx = op == OP_set_arg ? get_u16(pc + 1) : op - OP_set_arg0;
        jit_put_slot(c, JR_ARGS, idx * JIT_VS, true);
        break;
    case OP_get_loc_check:
        idx = get_u16(pc + 1);
        jit_check_local(c, pc, idx);
        jit_defer(c, jo_slot(JR_VARS, idx * JIT_VS));
        break;
    case OP_put_loc_check:
        idx = get_u16(pc + 1);
        jit_check_local(c, pc, idx);
        jit_put_slot(c, JR_VARS, idx * JIT_VS, false);
        break;
    case OP_put_loc_check_init:
        idx = get_u16(pc + 1);
        ja_ldw(a, JR_T1, JR_VARS, idx * JIT_VS + JIT_TO);
        jit_uninit_check(c, pc, JR_T1, JC_NE);
        jit_put_slot(c, JR_VARS, idx * JIT_VS, false);
        break;
    case OP_get_var_ref:
    case OP_get_var_ref0:
    case OP_get_var_ref1:
    case OP_get_var_ref2:
    case OP_get_var_ref3:
        idx = op == OP_get_var_ref ? get_u16(pc + 1) : op - OP_get_var_ref0;
        jit_defer(c, (JitOperand) { .kind = JOP_VAR_REF, .offset = idx });
        break;
    case OP_get_var_ref_check:
        idx = get_u16(pc + 1);
        jit_check_var_ref(c, pc, idx);
        jit_defer(c, (JitOperand) { .kind = JOP_VAR_REF, .offset = idx });
        break;
    case OP_put_var_ref:
    case OP_put_var_ref0:
    case OP_put_var_ref1:
    case OP_put_var_ref2:
    case OP_put_var_ref3:
        idx = op == OP_put_var_ref ? get_u16(pc + 1) : op - OP_put_var_ref0;
        jit_put_var_ref(c, idx, false);
        break;
    case OP_set_var_ref:
    case OP_set_var_ref0:
    case OP_set_var_ref1:
    case OP_set_var_ref2:
    case OP_set_var_ref3:
        idx = op == OP_set_var_ref ? get_u16(pc + 1) : op - OP_set_var_ref0;
        jit_put_var_ref(c, idx, true);
        break;
    case OP_put_var_ref_check:
        idx = get_u16(pc + 1);
        jit_check_var_ref(c, pc, idx);
        jit_put_var_ref(c, idx, false);
        break;
    case OP_put_var_ref_check_init:
        idx = get_u16(pc + 1);
        jit_var_ref_ptr(a, JR_T1, idx);
        ja_ldw(a, JR_T1, JR_T1, JIT_TO);
        jit_uninit_check(c, pc, JR_T1, JC_NE);
        jit_put_var_ref(c, idx, false);
        break;
    case OP_drop:
        if (c->pending_count) {
            c->pending_count--;
            break;
        }
        ja_addwi(a, JR_SP, -JIT_VS);
        jv_free_mem(c, JR_SP, 0);
        break;
    case OP_nip:
        if (c->pending_count >= 2) {
            c->pending[c->pending_count - 2] = c->pending[c->pending_count - 1];
            c->pending_count--;
            break;
        }
        jit_flush(c);
        jv_load(a, JR_T2, JR_T3, JR_SP, -2 * JIT_VS);
        jit_move(a, -1, -2);
        ja_addwi(a, JR_SP, -JIT_VS);
        jv_free_regs(c, JR_T2, JR_T3);
        break;
    case OP_nip1:
        jit_flush(c);
        jv_load(a, JR_T2, JR_T3, JR_SP, -3 * JIT_VS);
        jit_move(a, -2, -3);
        jit_move(a, -1, -2);
        ja_addwi(a, JR_SP, -JIT_VS);
        jv_free_regs(c, JR_T2, JR_T3);
        break;
    case OP_dup:
        if (c->pending_count) {
            o = c->pending[c->pending_count - 1];
            jit_defer(c, o);
            break;
        }
        jit_push_from(a, JR_SP, -JIT_VS);
        break;
    case OP_dup1:
        jit_flush(c);
        jit_move(a, -1, 0);
        jv_load(a, JR_T0, JR_T1, JR_SP, -2 * JIT_VS);
        jv_store(a, JR_T0, JR_T1, JR_SP, -JIT_VS);
        ja_addwi(a, JR_SP, JIT_VS);
        jv_dup(a, JR_T0, JR_T1);
        break;
    case OP_dup2:
        jit_flush(c);
        jit_push_from(a, JR_SP, -2 * JIT_VS);
        jit_push_from(a, JR_SP, -2 * JIT_VS);
        break;
    case OP_dup3:
        jit_flush(c);
        jit_push_from(a, JR_SP, -3 * JIT_VS);
        jit_push_from(a, JR_SP, -3 * JIT_VS);
        jit_push_from(a, JR_SP, -3 * JIT_VS);
        break;
    case OP_insert2:
        jit_insert(c, 2);
        break;
    case OP_insert3:
        jit_insert(c, 3);
        break;
    case OP_insert4:
        jit_insert(c, 4);
        break;
    case OP_swap:
        if (c->pending_count >= 2) {
            o = c->pending[c->pending_count - 1];
            c->pending[c->pending_count - 1] = c->pending[c->pending_count - 2];
            c->pending[c->pending_count - 2] = o;
            break;
        }
        jit_flush(c);
        jv_load(a, JR_T0, JR_T1, JR_SP, -2 * JIT_VS);
        jv_load(a, JR_T2, JR_T3, JR_SP, -JIT_VS);
        jv_store(a, JR_T2, JR_T3, JR_SP, -2 * JIT_VS);
        jv_store(a, JR_T0, JR_T1, JR_SP, -JIT_VS);
        break;
    case OP_swap2:
        {
            static const int8_t p[] = { 2, 3, 0, 1 };
            jit_permute(c, p, 4);
        }
        break;
    case OP_rot3l:
        {
            static const int8_t p[] = { 1, 2, 0 };
            jit_permute(c, p, 3);
        }
        break;
    case OP_rot3r:
        {
            static const int8_t p[] = { 2, 0, 1 };
            jit_permute(c, p, 3);
        }
        break;
    case OP_rot4l:
        {
            static const int8_t p[] = { 1, 2, 3, 0 };
            jit_permute(c, p, 4);
        }
        break;
    case OP_rot5l:
        {
            static const int8_t p[] = { 1, 2, 3, 4, 0 };
            jit_permute(c, p, 5);
        }
        break;
    case OP_perm3:
        {
            static const int8_t p[] = { 1, 0, 2 };
            jit_permute(c, p, 3);
        }
        break;
    case OP_perm4:
        {
            static const int8_t p[] = { 2, 0, 1, 3 };
            jit_permute(c, p, 4);
        }
        break;
    case OP_perm5:
        {
            static const int8_t p[] = { 3, 0, 1, 2, 4 };
            jit_permute(c, p, 5);
        }
        break;
    case OP_add:
    case OP_sub:
    case OP_mul:
    case OP_and:
    case OP_or:
    case OP_xor:
    case OP_shl:
    case OP_sar:
    case OP_shr:
        jit_int_binary(c, pc, op);
        break;
    case OP_lt:
    case OP_lte:
    case OP_gt:
    case OP_gte:
    case OP_eq:
    case OP_neq:
    case OP_strict_eq:
    case OP_strict_neq:
        br = jit_match_branch(c, next, &branch) ? &branch : NULL;
        jit_compare(c, pc, op, br);
        if (br)
            return br->next;
        break;
    case OP_inc:
    case OP_dec:
        jit_increment(c, pc, op == OP_inc ? 1 : -1);
        break;
    case OP_post_inc:
    case OP_post_dec:
        jit_flush(c);
        resume = ja_label(a);
        slow = jit_slow(c, pc, resume);
        jv_load(a, JR_T0, JR_T1, JR_SP, -JIT_VS);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        ja_alu32i(a, op == OP_post_inc ? JA_ADD : JA_SUB, JR_T0, 1);
        ja_jcc(a, JC_OV, slow);
        jv_store(a, JR_T0, JR_T1, JR_SP, 0);
        ja_addwi(a, JR_SP, JIT_VS);
        ja_bind(a, resume);
        break;
    case OP_inc_loc:
    case OP_dec_loc:
        jit_flush(c);
        jit_inc_slot(c, pc, JR_VARS, pc[1] * JIT_VS, op == OP_inc_loc ? 1 : -1);
        break;
    case OP_add_loc:
        {
            int stacked;
            idx = pc[1];
            stacked = jit_take(c, &o, 1);
            resume = ja_label(a);
            slow = jit_slow_operands(c, js_jit_step, pc, resume, &o, 1, NULL);
            jit_number_local(c, op, idx * JIT_VS, &o, stacked);
            jo_load(a, &o, JR_T2, JR_T3);
            jv_load(a, JR_T0, JR_T1, JR_VARS, idx * JIT_VS);
            ja_alu32(a, JA_OR, JR_T1, JR_T3);
            ja_jcc(a, JC_NE, slow);
            ja_alu32(a, JA_ADD, JR_T0, JR_T2);
            ja_jcc(a, JC_OV, slow);
            ja_st32(a, JR_T0, JR_VARS, idx * JIT_VS);
            jit_move_sp(a, -stacked);
            ja_bind(a, resume);
        }
        break;
    case OP_lnot:
        if (jit_match_branch(c, pc, &branch)) {
            jit_branch_value(c, pc, &branch);
            return branch.next;
        }
        jit_not(c, pc);
        break;
    case OP_is_undefined_or_null:
    case OP_is_undefined:
    case OP_is_null:
        br = jit_match_branch(c, next, &branch) ? &branch : NULL;
        if (br && br->backward)
            jit_poll(c, br->pc);
        jit_take(c, &o, 1);
        jit_tag_test(c, &o, op, false, br);
        if (br)
            return br->next;
        break;
    case OP_typeof_is_undefined:
    case OP_typeof_is_function:
        jit_call_op(c, js_jit_typeof_is, pc);
        break;
    case OP_not:
        jit_flush(c);
        resume = ja_label(a);
        slow = jit_slow_helper(c, js_jit_unary, pc, resume);
        o = jo_slot(JR_SP, -JIT_VS);
        jit_number_unary(c, op, &o, -1, 1);
        jv_load(a, JR_T0, JR_T1, JR_SP, -JIT_VS);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        ja_alu32i(a, JA_XOR, JR_T0, -1);
        ja_st32(a, JR_T0, JR_SP, -JIT_VS);
        ja_bind(a, resume);
        break;
    case OP_neg:
        jit_flush(c);
        resume = ja_label(a);
        slow = jit_slow_helper(c, js_jit_unary, pc, resume);
        o = jo_slot(JR_SP, -JIT_VS);
        jit_number_unary(c, op, &o, -1, 1);
        jv_load(a, JR_T0, JR_T1, JR_SP, -JIT_VS);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        ja_alu32i(a, JA_CMP, JR_T0, 0);
        ja_jcc(a, JC_EQ, slow);
        ja_movi(a, JR_T2, 0);
        ja_alu32(a, JA_SUB, JR_T2, JR_T0);
        ja_jcc(a, JC_OV, slow);
        ja_st32(a, JR_T2, JR_SP, -JIT_VS);
        ja_bind(a, resume);
        break;
    case OP_plus:
        jit_flush(c);
        resume = ja_label(a);
        slow = jit_slow_helper(c, js_jit_unary, pc, resume);
        ja_ldw(a, JR_T1, JR_SP, -JIT_VS + JIT_TO);
        ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
        ja_jcc(a, JC_NE, slow);
        ja_bind(a, resume);
        break;
    case OP_typeof:
    case OP_push_empty_string:
        jit_call_op(c, js_jit_unary, pc);
        break;
    case OP_set_name:
        if (pc == c->named_closure)
            break;
        jit_call_op(c, js_jit_set_name, pc);
        break;
    case OP_push_this:
        if (b->is_strict_mode)
            jit_defer(c, jo_slot(JR_F, JIT_F(this_obj)));
        else
            jit_call_op(c, js_jit_push_this, pc);
        break;
    case OP_special_object:
        if (pc[1] == OP_SPECIAL_OBJECT_NEW_TARGET)
            jit_defer(c, jo_slot(JR_F, JIT_F(new_target)));
        else
            jit_call_op(c, js_jit_special_object, pc);
        break;
    case OP_rest:
        jit_call_op(c, js_jit_rest, pc);
        break;
    case OP_close_loc:
        jit_call_op(c, js_jit_close_loc, pc);
        break;
    case OP_to_propkey:
    case OP_to_propkey2:
        jit_flush(c);
        resume = ja_label(a);
        slow = jit_slow(c, pc, resume);
        {
            int ok = ja_label(a);
            if (op == OP_to_propkey2) {
                ja_ldw(a, JR_T1, JR_SP, -2 * JIT_VS + JIT_TO);
                ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_UNDEFINED);
                ja_jcc(a, JC_EQ, slow);
                ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_NULL);
                ja_jcc(a, JC_EQ, slow);
            }
            ja_ldw(a, JR_T1, JR_SP, -JIT_VS + JIT_TO);
            ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_INT);
            ja_jcc(a, JC_EQ, ok);
            ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_STRING);
            ja_jcc(a, JC_EQ, ok);
            ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_SYMBOL);
            ja_jcc(a, JC_NE, slow);
            ja_bind(a, ok);
        }
        ja_bind(a, resume);
        break;
    case OP_get_array_el:
        jit_array_get(c, pc, false);
        break;
    case OP_get_array_el2:
        jit_array_get(c, pc, true);
        break;
    case OP_put_array_el:
        jit_array_put(c, pc);
        break;
    case OP_goto:
    case OP_goto8:
    case OP_goto16:
        {
            const uint8_t *dest;
            if (op == OP_goto)
                dest = pc + 1 + (int32_t)get_u32(pc + 1);
            else if (op == OP_goto16)
                dest = pc + 1 + (int16_t)get_u16(pc + 1);
            else
                dest = pc + 1 + (int8_t)pc[1];
            jit_flush(c);
            if (dest <= pc)
                jit_poll(c, dest);
            ja_jmp(a, jit_target(c, dest));
        }
        break;
    case OP_if_true:
    case OP_if_false:
    case OP_if_true8:
    case OP_if_false8:
        jit_decode_branch(c, pc, false, &branch);
        jit_branch_value(c, pc, &branch);
        break;
    case OP_get_field:
    case OP_get_field2:
    case OP_get_length:
        jit_get_field_ic(c, pc);
        break;
    case OP_put_field:
        jit_put_field_ic(c, pc);
        break;
    case OP_div:
    case OP_mod:
        jit_divide(c, pc, op);
        break;
    case OP_get_var:
    case OP_get_var_undef:
        jit_get_var(c, pc);
        break;
    case OP_put_var:
    case OP_put_var_init:
        jit_call_op(c, js_jit_put_var, pc);
        break;
    case OP_object:
        jit_call_sized(c, js_jit_literal, (const uint8_t *)jit_new_ic(c, pc),
                       js_property_capacity(c->field_count[pc - b->byte_code_buf]));
        break;
    case OP_array_from:
        jit_call_op(c, js_jit_array_from, pc);
        break;
    case OP_set_loc_uninitialized:
        idx = get_u16(pc + 1);
        jit_flush(c);
        if (idx < 64)
            c->checked_locals &= ~((uint64_t)1 << idx);
        o = jo_immediate(JS_TAG_UNINITIALIZED, 0);
        jit_assign(c, &o, JR_VARS, idx * JIT_VS, false);
        break;
    case OP_define_field:
        jit_define_field(c, pc);
        break;
    case OP_fclosure:
    case OP_fclosure8:
        if (next[0] == OP_set_name && !c->is_target[next - b->byte_code_buf]
            && !c->is_entry[next - b->byte_code_buf]) {
            c->named_closure = next;
            jit_call_op(c, js_jit_named_fclosure, pc);
        } else {
            jit_call_op(c, js_jit_fclosure, pc);
        }
        break;
    case OP_call0:
    case OP_call1:
    case OP_call2:
    case OP_call3:
        jit_call_sized(c, JIT_CALL_HELPER, next, op - OP_call0);
        break;
    case OP_call:
        jit_call_sized(c, JIT_CALL_HELPER, next, get_u16(pc + 1));
        break;
    case OP_call_method:
        jit_call_sized(c, JIT_CALL_HELPER, next, get_u16(pc + 1) | JIT_CALL_METHOD);
        break;
    case OP_call_constructor:
        jit_call_op(c, js_jit_construct, pc);
        break;
    case OP_instanceof:
        jit_call_op(c, js_jit_instanceof, pc);
        break;
    case OP_for_in_start:
    case OP_for_in_next:
        jit_call_op(c, js_jit_for_in, pc);
        break;
    case OP_for_of_start:
        jit_call_op(c, js_jit_for_of_start, pc);
        break;
    case OP_for_of_next:
        jit_call_op(c, js_jit_for_of_next, pc);
        break;
    case OP_iterator_close:
        jit_call_op(c, js_jit_iterator_close, pc);
        break;
    case OP_tail_call:
        jit_call_sized(c, JIT_CALL_HELPER, next, get_u16(pc + 1));
        jit_emit_return(c, false);
        break;
    case OP_tail_call_method:
        jit_call_sized(c, JIT_CALL_HELPER, next, get_u16(pc + 1) | JIT_CALL_METHOD);
        jit_emit_return(c, false);
        break;
    case OP_return:
        jit_emit_return(c, false);
        break;
    case OP_return_undef:
        jit_emit_return(c, true);
        break;
    case OP_nop:
        break;
    default:
        jit_call_op(c, js_jit_step, pc);
        break;
    }
    return next;
}

static void jit_emit_bool_stub(JitCompiler *c, const JitStub *s)
{
    JitAsm *a = &c->a;
    const JitOperand *o = &s->operands[0];
    int generic = ja_label(a);
    ja_alu32i(a, JA_CMP, JR_T1, JS_TAG_OBJECT);
    ja_jcc(a, JC_NE, generic);
    jit_undetectable_check(a, JR_T0, JR_T2, generic);
    if (o->owned) {
        ja_addwi(a, JR_SP, -JIT_VS);
        jv_release_object(c, JR_T0);
    }
    ja_jmp(a, s->sense ? s->target : s->resume);
    ja_bind(a, generic);
    if (!o->owned)
        jo_push(a, o);
    ja_movw(a, JR_A0, JR_CTX);
    ja_leaw(a, JR_A1, JR_SP, -JIT_VS);
    ja_call(a, (const void *)js_jit_to_bool_free);
    ja_addwi(a, JR_SP, -JIT_VS);
    ja_alu32i(a, JA_CMP, JR_RET, 0);
    ja_jcc(a, s->sense ? JC_NE : JC_EQ, s->target);
    ja_jmp(a, s->resume);
}

static void jit_emit_stubs(JitCompiler *c)
{
    JitAsm *a = &c->a;
    int i, j, done;
    for (i = 0; i < a->stub_count && !a->error; i++) {
        JitStub s = a->stubs[i];
        ja_bind(a, s.label);
        switch (s.kind) {
        case JSTUB_TYPED:
#if defined(JS_JIT_ARM)
            done = jit_emit_routine(c, &s);
            ja_jmp(a, s.target);
            ja_bind(a, done);
            jit_emit_routine_result(c, &s);
#endif
            break;
        case JSTUB_STEP:
            done = -1;
#if defined(JS_JIT_ARM)
            if (s.routine)
                done = jit_emit_routine(c, &s);
#endif
            for (j = 0; j < s.operand_count; j++)
                jo_push(a, &s.operands[j]);
            jit_call_helper(c, (const void *)s.helper, s.pc);
            if (s.target >= 0) {
                ja_ld32(a, JR_T0, JR_SP, -JIT_VS);
                ja_addwi(a, JR_SP, -JIT_VS);
                ja_alu32i(a, JA_CMP, JR_T0, 0);
                ja_jcc(a, s.sense ? JC_NE : JC_EQ, s.target);
            }
            if (s.resume >= 0)
                ja_jmp(a, s.resume);
#if defined(JS_JIT_ARM)
            if (done >= 0) {
                ja_bind(a, done);
                jit_emit_routine_result(c, &s);
            }
#endif
            break;
        case JSTUB_PROBE:
#if defined(JS_JIT_A32)
            ja_call(a, (const void *)js_jit_probe);
#else
            ja_call_label(a, c->probe_label);
#endif
            ja_testw(a, JR_T1);
            ja_jcc(a, JC_EQ, s.target);
            ja_movw(a, JR_T3, JR_T1);
            ja_jmp(a, s.resume);
            break;
        case JSTUB_POLL:
            ja_movw(a, JR_A0, JR_CTX);
            ja_call(a, (const void *)js_jit_poll);
            ja_alu32i(a, JA_CMP, JR_RET, 0);
            ja_jcc(a, JC_EQ, s.resume);
            ja_get_sp(a, JR_T0);
            ja_stw(a, JR_T0, JR_F, JIT_F(sp));
            ja_movi(a, JR_T0, (intptr_t)s.pc);
            ja_stw(a, JR_T0, JR_F, JIT_F(pc));
            ja_movi(a, JR_RET, JS_JIT_EXCEPTION);
            ja_jmp(a, c->epilogue_label);
            break;
        case JSTUB_FREE_TMP:
            ja_stw(a, s.value_reg, JR_F, JIT_F(tmp));
            if (s.tag_reg == JIT_OBJECT_TAG)
                ja_stwi(a, JR_F, JIT_F(tmp) + JIT_TO, JS_TAG_OBJECT);
            else
                ja_stw(a, s.tag_reg, JR_F, JIT_F(tmp) + JIT_TO);
            ja_movw(a, JR_A0, JR_CTX);
            ja_leaw(a, JR_A1, JR_F, JIT_F(tmp));
            ja_call(a, (const void *)js_jit_free_value);
            ja_jmp(a, s.resume);
            break;
        case JSTUB_BRANCH_BOOL:
            jit_emit_bool_stub(c, &s);
            break;
        }
    }
#if !defined(JS_JIT_A32)
    if (c->probe_used)
        jit_emit_probe(c);
#endif
}

static bool jit_ends_block(int op)
{
    return op == OP_goto || op == OP_goto8 || op == OP_goto16 || op == OP_return || op == OP_return_undef
        || op == OP_throw || op == OP_throw_error || op == OP_tail_call || op == OP_tail_call_method
        || op == OP_ret;
}

static void jit_finish_literals(JitCompiler *c, int end, int begin, const int *run_last, int *run_length)
{
    int i;

    for (i = begin; i < end; i++) {
        if (run_length[i] > 0)
            c->literal_fields[run_last[i]].length = run_length[i];
        run_length[i] = -1;
    }
}

static void jit_count_fields(JitCompiler *c, int16_t *depth_at)
{
    const uint8_t *bc = c->b->byte_code_buf;
    int len = c->b->byte_code_len, pos, size, depth = 0, open = 0, i;
    int open_pos[JIT_OPEN_LITERALS], open_slot[JIT_OPEN_LITERALS];
    int run_last[JIT_OPEN_LITERALS], run_length[JIT_OPEN_LITERALS];
    bool terminated = false;

    for (i = 0; i < len; i++)
        depth_at[i] = -1;
    for (pos = 0; pos < len; pos += size) {
        const JSOpCode *info = &short_opcode_info(bc[pos]);
        JitBranch branch;
        int op = bc[pos], pops = info->n_pop, dest = -1;
        size = info->size;
        if (depth_at[pos] >= 0)
            depth = depth_at[pos];
        else if (terminated)
            jit_finish_literals(c, open, 0, run_last, run_length);
        terminated = jit_ends_block(op);
        if ((op == OP_define_field || op == OP_define_method) && open
            && open_slot[open - 1] == depth - 2 && c->field_count[open_pos[open - 1]] < UINT8_MAX)
            c->field_count[open_pos[open - 1]]++;
        if (info->fmt == OP_FMT_npop || info->fmt == OP_FMT_npop_u16)
            pops += get_u16(bc + pos + 1);
        else if (info->fmt == OP_FMT_npopx)
            pops += op - OP_call0;
        depth = max_int(depth - pops, 0);
        for (i = 0; i < open; i++) {
            if (open_slot[i] < depth)
                continue;
            if (op == OP_define_field && open_slot[i] == depth && run_length[i] >= 0
                && run_length[i] < UINT8_MAX) {
                c->literal_fields[pos].object_pc = open_pos[i];
                c->literal_fields[pos].index = run_length[i]++;
                run_last[i] = pos;
            } else {
                jit_finish_literals(c, i + 1, i, run_last, run_length);
            }
        }
        while (open && open_slot[open - 1] >= depth + info->n_push)
            open--;
        if (op == OP_object) {
            if (open == JIT_OPEN_LITERALS)
                return;
            open_pos[open] = pos;
            run_length[open] = 0;
            open_slot[open++] = depth;
        }
        depth = min_int(depth + info->n_push, INT16_MAX);
        if (jit_decode_branch(c, bc + pos, false, &branch))
            dest = op == OP_if_true || op == OP_if_false ? pos + 1 + (int32_t)get_u32(bc + pos + 1)
                : pos + 1 + (int8_t)bc[pos + 1];
        else if (op == OP_goto)
            dest = pos + 1 + (int32_t)get_u32(bc + pos + 1);
        else if (op == OP_goto16)
            dest = pos + 1 + (int16_t)get_u16(bc + pos + 1);
        else if (op == OP_goto8)
            dest = pos + 1 + (int8_t)bc[pos + 1];
        if (dest > pos && dest < len)
            depth_at[dest] = depth;
    }
}

static void jit_mark_targets(JitCompiler *c)
{
    JSFunctionBytecode *b = c->b;
    const uint8_t *bc = b->byte_code_buf;
    int pos = 0, len = b->byte_code_len;
    while (pos < len) {
        int op = bc[pos];
        int size = short_opcode_info(op).size;
        int dest = -1;
        switch (op) {
        case OP_goto:
        case OP_if_true:
        case OP_if_false:
            dest = pos + 1 + (int32_t)get_u32(bc + pos + 1);
            break;
        case OP_goto16:
            dest = pos + 1 + (int16_t)get_u16(bc + pos + 1);
            break;
        case OP_goto8:
        case OP_if_true8:
        case OP_if_false8:
            dest = pos + 1 + (int8_t)bc[pos + 1];
            break;
        }
        if (dest >= 0 && dest < len) {
            c->is_target[dest] = 1;
            if (dest <= pos)
                c->is_entry[dest] = 1;
        }
        pos += size;
    }
    c->is_entry[0] = 1;
}

static JSJitState *js_jit_state(JSRuntime *rt)
{
    if (!rt->jit) {
        rt->jit = js_mallocz_rt(rt, sizeof(JSJitState));
        if (rt->jit)
            init_list_head(&rt->jit->jobs);
    }
    return rt->jit;
}

static void js_jit_flush(void *p, size_t len)
{
#if defined(__APPLE__)
    sys_icache_invalidate(p, len);
#else
    __builtin___clear_cache((char *)p, (char *)p + len);
#endif
}

static size_t js_jit_aligned_size(size_t size)
{
    return (size + 15) & ~(size_t)15;
}

static JSJitChunk *js_jit_reserve(JSRuntime *rt, size_t size)
{
    JSJitState *st = rt->jit;
    JSJitChunk *ch = st->chunks;
    size_t page = (size_t)sysconf(_SC_PAGESIZE);
    void *mem;

    if (ch && ch->used + size <= ch->size)
        return ch;
    size = max_int(JIT_CHUNK_SIZE, (size + page - 1) & ~(page - 1));
    mem = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (mem == MAP_FAILED)
        return NULL;
    ch = js_mallocz_rt(rt, sizeof(*ch));
    if (!ch) {
        munmap(mem, size);
        return NULL;
    }
    ch->base = mem;
    ch->size = size;
    if (mprotect(mem, size, PROT_READ | PROT_EXEC)) {
        munmap(mem, size);
        js_free_rt(rt, ch);
        return NULL;
    }
    ch->next = st->chunks;
    st->chunks = ch;
    return ch;
}

static bool js_jit_protect(const uint8_t *code, size_t size, int protection)
{
    uintptr_t page = (uintptr_t)sysconf(_SC_PAGESIZE);
    uintptr_t start = (uintptr_t)code & ~(page - 1);
    uintptr_t end = ((uintptr_t)code + size + page - 1) & ~(page - 1);
    return mprotect((void *)start, end - start, protection) == 0;
}

static void js_jit_free_code(JSRuntime *rt, JSJitCode *jc)
{
    JSJitState *st = rt->jit;
    JSJitChunk *ch = jc->chunk, **pp;
    ch->live -= js_jit_aligned_size(jc->size);
    if (ch->live == 0 && ch != st->chunks) {
        for (pp = &st->chunks; *pp; pp = &(*pp)->next) {
            if (*pp == ch) {
                *pp = ch->next;
                break;
            }
        }
        munmap(ch->base, ch->size);
        js_free_rt(rt, ch);
    }
    js_free_rt(rt, jc);
}

static void js_jit_free_function(JSRuntime *rt, JSFunctionBytecode *b)
{
    JSJitCode *jc = b->jit_code;
    uint32_t i, j;
    if (jc) {
        b->jit_code = NULL;
        for (i = 0; i < jc->ic_count; i++) {
            for (j = 0; j < JIT_IC_WAYS; j++)
                js_jit_ic_release(rt, &jc->ics[i].e[j]);
        }
        js_free_rt(rt, jc->ics);
        js_jit_free_code(rt, jc);
    }
}

static size_t js_jit_take_entries(JSFunctionBytecode *b, JSJitICEntry *taken)
{
    JSJitCode *jc = b->jit_code;
    size_t count = 0;
    uint32_t i, j;
    if (!jc)
        return 0;
    for (i = 0; i < jc->ic_count; i++) {
        JSJitIC *ic = &jc->ics[i];
        for (j = 0; j < JIT_IC_WAYS; j++) {
            if (!ic->e[j].shape)
                continue;
            if (taken) {
                taken[count] = ic->e[j];
                memset(&ic->e[j], 0, sizeof(ic->e[j]));
            }
            count++;
        }
        if (taken) {
            ic->own_shape = NULL;
            ic->unhashed_updates = 0;
            ic->transition_updates = 0;
        }
    }
    return count;
}

static size_t js_jit_take_all_entries(JSRuntime *rt, JSJitICEntry *taken)
{
    struct list_head *el;
    size_t count = 0;
    list_for_each(el, &rt->gc_obj_list) {
        JSGCObjectHeader *p = list_entry(el, JSGCObjectHeader, link);
        if (JS_GC_TYPE(p) == JS_GC_OBJ_TYPE_FUNCTION_BYTECODE)
            count += js_jit_take_entries((JSFunctionBytecode *)p, taken ? taken + count : NULL);
    }
    return count;
}

static void js_jit_release_caches(JSRuntime *rt)
{
    size_t i, count = js_jit_take_all_entries(rt, NULL);
    JSJitICEntry *taken = count ? js_malloc_rt(rt, sizeof(*taken) * count) : NULL;
    if (!taken)
        return;
    js_jit_take_all_entries(rt, taken);
    for (i = 0; i < count; i++)
        js_jit_ic_release(rt, &taken[i]);
    js_free_rt(rt, taken);
}

static void js_jit_mark(JSRuntime *rt, JSFunctionBytecode *b, JS_MarkFunc *mark_func)
{
    JSJitCode *jc = b->jit_code;
    uint32_t i, j;
    if (jc) {
        for (i = 0; i < jc->ic_count; i++) {
            for (j = 0; j < JIT_IC_WAYS; j++) {
                const JSJitICEntry *e = &jc->ics[i].e[j];
                if (!e->shape)
                    continue;
                if (e->offset == JIT_IC_TRANSITION)
                    mark_func(rt, &e->next_shape->header);
                mark_func(rt, &e->shape->header);
            }
        }
    }
}

static void js_jit_free_runtime(JSRuntime *rt)
{
    JSJitState *st = rt->jit;
    JSJitChunk *ch, *next;
    if (!st)
        return;
    for (ch = st->chunks; ch; ch = next) {
        next = ch->next;
        munmap(ch->base, ch->size);
        js_free_rt(rt, ch);
    }
    js_free_rt(rt, st);
    rt->jit = NULL;
}

static void *js_jit_runtime_reallocate(void *opaque, void *pointer, size_t old_size, size_t new_size)
{
    return js_realloc_rt(opaque, pointer, new_size);
}

static bool js_jit_generate(JSJitCompileJob *job)
{
    JSFunctionBytecode *b = job->b;
    JitCompiler c;
    JitAsm *a = &c.a;
    const uint8_t *bc = b->byte_code_buf;
    int len = b->byte_code_len, pos, i, n_entries;
    size_t label_size = sizeof(int32_t) * (len + 1);
    int16_t *depths = NULL;
    bool ok = false;

    memset(&c, 0, sizeof(c));
#if defined(JS_JIT_A32)
    int exotic_offset, exotic_mask;
    jit_object_flag(true, &exotic_offset, &exotic_mask);
    if (exotic_offset != JIT_EXOTIC_OFFSET || exotic_mask != JIT_EXOTIC_MASK)
        return false;
#endif
    a->rt = job->rt;
    a->reallocate = job->reallocate;
    a->allocator = job->allocator;
    c.b = b;
    c.ics = job->ics;
    c.atoms = job->atoms;
    c.atom_count = job->atom_count;
    c.pc_label = ja_resize(a, NULL, 0, label_size);
    c.is_target = ja_resize(a, NULL, 0, len + 1);
    c.is_entry = ja_resize(a, NULL, 0, len + 1);
    c.field_count = ja_resize(a, NULL, 0, len + 1);
    c.literal_fields = ja_resize(a, NULL, 0, sizeof(*c.literal_fields) * len);
    depths = ja_resize(a, NULL, 0, sizeof(*depths) * len);
    if (!c.pc_label || !c.is_target || !c.is_entry || !c.field_count || !c.literal_fields || !depths)
        goto done;
    for (i = 0; i < len; i++)
        c.literal_fields[i] = (JitLiteralField) { .object_pc = -1 };
    memset(c.field_count, 0, len + 1);
    memset(c.is_target, 0, len + 1);
    memset(c.is_entry, 0, len + 1);
    jit_mark_targets(&c);
    for (pos = 0; pos <= len; pos++)
        c.pc_label[pos] = c.is_target[pos] || c.is_entry[pos] ? ja_label(a) : -1;
    c.exit_status_label = ja_label(a);
    c.epilogue_label = ja_label(a);
    c.probe_label = ja_label(a);
    jit_count_fields(&c, depths);

    ja_prologue(a);
    pos = 0;
    while (pos < len && !a->error) {
        const uint8_t *pc = bc + pos;
        int size = short_opcode_info(pc[0]).size;
        if (c.pc_label[pos] >= 0) {
            jit_flush(&c);
            c.checked_locals = 0;
            c.checked_refs = 0;
            ja_bind(a, c.pc_label[pos]);
        }
        pos = jit_compile_op(&c, pc, pc + size) - bc;
    }
    jit_emit_stubs(&c);
    ja_bind(a, c.exit_status_label);
    ja_ld32(a, JR_RET, JR_F, JIT_F(status));
    ja_bind(a, c.epilogue_label);
    ja_epilogue(a);
    if (a->error || !ja_resolve(a))
        goto done;
    for (i = 0; i <= len; i++) {
        if (c.pc_label[i] >= 0 && a->labels[c.pc_label[i]] < 0)
            goto done;
    }

    n_entries = 0;
    for (i = 0; i < len; i++)
        if (c.is_entry[i])
            n_entries++;
    job->entries = ja_resize(a, NULL, 0, sizeof(JSJitEntry) * n_entries);
    if (!job->entries)
        goto done;
    job->entry_count = n_entries;
    n_entries = 0;
    for (i = 0; i < len; i++) {
        if (c.is_entry[i]) {
            job->entries[n_entries].pc = i;
            job->entries[n_entries].offset = a->labels[c.pc_label[i]];
            n_entries++;
        }
    }
    job->ic_count = c.ic_count;
    job->code = a->buf;
    job->code_size = a->len;
    job->code_capacity = a->cap;
    a->buf = NULL;
    a->cap = 0;
#if defined(JS_JIT_A32)
    job->calls = a->calls;
    job->call_count = a->call_count;
    job->call_capacity = a->call_cap;
    a->calls = NULL;
    a->call_cap = 0;
#endif
    ok = true;
 done:
    ja_resize(a, c.pc_label, label_size, 0);
    ja_resize(a, c.is_target, len + 1, 0);
    ja_resize(a, c.is_entry, len + 1, 0);
    ja_resize(a, c.field_count, len + 1, 0);
    ja_resize(a, c.literal_fields, sizeof(*c.literal_fields) * len, 0);
    ja_resize(a, depths, sizeof(*depths) * len, 0);
    ja_resize(a, a->buf, a->cap, 0);
    ja_resize(a, a->labels, sizeof(*a->labels) * a->label_cap, 0);
    ja_resize(a, a->fixups, sizeof(*a->fixups) * a->fixup_cap, 0);
    ja_resize(a, a->stubs, sizeof(*a->stubs) * a->stub_cap, 0);
#if defined(JS_JIT_A32)
    ja_resize(a, a->literals, sizeof(*a->literals) * a->literal_cap, 0);
    ja_resize(a, a->calls, sizeof(*a->calls) * a->call_cap, 0);
#endif
    return ok;
}

static void js_jit_run_job(JSJitCompileJob *job)
{
    int expected = JIT_JOB_QUEUED;
    int result;
    if (!__atomic_compare_exchange_n(&job->state, &expected, JIT_JOB_RUNNING, false,
                                     __ATOMIC_ACQUIRE, __ATOMIC_ACQUIRE))
        return;
    result = js_jit_generate(job) ? JIT_JOB_DONE : JIT_JOB_FAILED;
    __atomic_store_n(&job->state, result, __ATOMIC_RELEASE);
}

static JSJitCompileJob *js_jit_prepare(JSRuntime *rt, JSJitState *st, JSFunctionBytecode *b)
{
    const uint8_t *bc = b->byte_code_buf;
    int len = b->byte_code_len, pos;
    uint32_t n_ics = 0, n_atoms = 0;
    JSJitCompileJob *job;

    for (pos = 0; pos < len; pos += short_opcode_info(bc[pos]).size) {
        if (bc[pos] == OP_get_field || bc[pos] == OP_get_field2 ||
            bc[pos] == OP_get_length || bc[pos] == OP_put_field ||
            bc[pos] == OP_define_field || bc[pos] == OP_object || bc[pos] == OP_get_var || bc[pos] == OP_get_var_undef)
            n_ics++;
        else if (bc[pos] == OP_push_atom_value)
            n_atoms++;
    }
    job = js_mallocz_rt(rt, sizeof(*job));
    if (!job)
        return NULL;
    if (n_ics) {
        job->ics = js_mallocz_rt(rt, sizeof(JSJitIC) * n_ics);
        if (!job->ics)
            goto fail;
    }
    if (n_atoms) {
        job->atoms = js_malloc_rt(rt, sizeof(JSJitAtomValue) * n_atoms);
        if (!job->atoms)
            goto fail;
    }
    for (pos = 0; pos < len; pos += short_opcode_info(bc[pos]).size) {
        JSAtom atom;
        if (bc[pos] != OP_push_atom_value)
            continue;
        atom = get_u32(bc + pos + 1);
        job->atoms[job->atom_count].pc = pos;
        job->atoms[job->atom_count].string = !__JS_AtomIsTaggedInt(atom) &&
            rt->atom_array[atom]->atom_type == JS_ATOM_TYPE_STRING ? rt->atom_array[atom] : NULL;
        job->atom_count++;
    }
    job->rt = rt;
    job->b = b;
    if (st->executor.submit) {
        job->reallocate = st->executor.reallocate;
        job->allocator = st->executor.opaque;
    } else {
        job->reallocate = js_jit_runtime_reallocate;
        job->allocator = rt;
    }
    job->state = JIT_JOB_QUEUED;
    js_dup(JS_MKPTR(JS_TAG_FUNCTION_BYTECODE, b));
    b->jit_job = job;
    list_add_tail(&job->link, &st->jobs);
    return job;
 fail:
    js_free_rt(rt, job->ics);
    js_free_rt(rt, job);
    return NULL;
}

static JSJitCode *js_jit_new_code(JSRuntime *rt, JSJitCompileJob *job, JSJitChunk *chunk)
{
    JSJitCode *jc = js_malloc_rt(rt, sizeof(*jc) + sizeof(JSJitEntry) * job->entry_count);
    size_t aligned = js_jit_aligned_size(job->code_size);

    if (!jc)
        return NULL;
    jc->chunk = chunk;
    jc->code = chunk->base + chunk->used;
    jc->size = job->code_size;
    jc->ics = job->ics;
    jc->ic_count = job->ic_count;
    job->ics = NULL;
    jc->entry_count = job->entry_count;
    jc->entry = jc->code + job->entries[0].offset + JIT_ENTRY_BIT;
    jc->start = jc->code + JIT_ENTRY_BIT;
    jc->arg_count = job->b->arg_count;
    jc->var_count = job->b->var_count;
    jc->var_ref_count = job->b->var_ref_count;
    jc->var_refs_index = job->b->var_count + job->b->stack_size;
    jc->locals_size = (sizeof(JSValue) * (job->b->var_count + job->b->stack_size) +
                       sizeof(JSVarRef *) * job->b->var_ref_count + 7) & ~7u;
    jc->is_strict = job->b->is_strict_mode;
    memcpy(jc->entries, job->entries, sizeof(JSJitEntry) * job->entry_count);
    memcpy(jc->code, job->code, job->code_size);
#if defined(JS_JIT_A32)
    a_link_calls(jc->code, job->calls, job->call_count);
#endif
    chunk->used += aligned;
    chunk->live += aligned;
    return jc;
}

static void js_jit_finish(JSRuntime *rt, JSJitCompileJob *job, bool failed, bool background)
{
    JSFunctionBytecode *b = job->b;

    list_del(&job->link);
    b->jit_job = NULL;
    if (job->installed) {
        b->jit_code = job->installed;
        rt->jit_stats.compiled++;
        rt->jit_stats.generated_bytes += b->jit_code->size;
        if (background)
            rt->jit_stats.background_compiled++;
    } else if (failed) {
        b->jit_disabled = 1;
        rt->jit_stats.failed++;
    }
    job->reallocate(job->allocator, job->code, job->code_capacity, 0);
    job->reallocate(job->allocator, job->entries, sizeof(JSJitEntry) * job->entry_count, 0);
#if defined(JS_JIT_A32)
    job->reallocate(job->allocator, job->calls, sizeof(JSJitCall) * job->call_capacity, 0);
#endif
    js_free_rt(rt, job->ics);
    js_free_rt(rt, job->atoms);
    js_free_rt(rt, job);
    JS_FreeValueRT(rt, JS_MKPTR(JS_TAG_FUNCTION_BYTECODE, b));
}

static bool js_jit_job_finished(JSJitCompileJob *job)
{
    int state = __atomic_load_n(&job->state, __ATOMIC_ACQUIRE);
    return state == JIT_JOB_DONE || state == JIT_JOB_FAILED;
}

static bool js_jit_installable(const JSJitCompileJob *job)
{
    return job->finished && job->code && JS_REF_COUNT(job->b) > 1;
}

static bool js_jit_install_code(JSRuntime *rt, size_t size)
{
    JSJitState *st = rt->jit;
    struct list_head *el;
    JSJitChunk *chunk;
    uint8_t *code;

    if (st->disabled)
        return false;
    chunk = js_jit_reserve(rt, size);
    if (!chunk)
        return false;
    code = chunk->base + chunk->used;
    if (!js_jit_protect(code, size, PROT_READ | PROT_WRITE))
        return false;
    list_for_each(el, &st->jobs) {
        JSJitCompileJob *job = list_entry(el, JSJitCompileJob, link);
        if (js_jit_installable(job))
            job->installed = js_jit_new_code(rt, job, chunk);
    }
    if (js_jit_protect(code, size, PROT_READ | PROT_EXEC)) {
        js_jit_flush(code, size);
        return true;
    }
    list_for_each(el, &st->jobs) {
        JSJitCompileJob *job = list_entry(el, JSJitCompileJob, link);
        if (job->installed) {
            job->ics = job->installed->ics;
            js_jit_free_code(rt, job->installed);
            job->installed = NULL;
        }
    }
    return false;
}

static void js_jit_install_finished(JSRuntime *rt)
{
    JSJitState *st = rt->jit;
    struct list_head *el, *el1;
    size_t size = 0;

    if (!st)
        return;
    list_for_each(el, &st->jobs) {
        JSJitCompileJob *job = list_entry(el, JSJitCompileJob, link);
        job->finished = js_jit_job_finished(job);
        if (js_jit_installable(job))
            size += js_jit_aligned_size(job->code_size);
    }
    if (size && !js_jit_install_code(rt, size)) {
        st->disabled = true;
        rt->jit_stats.disabled = 1;
    }
    list_for_each_safe(el, el1, &st->jobs) {
        JSJitCompileJob *job = list_entry(el, JSJitCompileJob, link);
        if (job->finished)
            js_jit_finish(rt, job, !job->code || JS_REF_COUNT(job->b) > 1, st->executor.submit != NULL);
    }
}

static bool js_jit_compile(JSContext *ctx, JSFunctionBytecode *b)
{
    JSRuntime *rt = ctx->rt;
    JSJitState *st = js_jit_state(rt);
    JSJitCompileJob *job;

    if (!st || st->disabled || b->func_kind != JS_FUNC_NORMAL || b->byte_code_len <= 0) {
        b->jit_disabled = 1;
        rt->jit_stats.failed++;
        return false;
    }
    job = js_jit_prepare(rt, st, b);
    if (!job) {
        b->jit_disabled = 1;
        rt->jit_stats.failed++;
        return false;
    }
    if (st->executor.submit && st->executor.submit(st->executor.opaque, job))
        return false;
    js_jit_run_job(job);
    js_jit_install_finished(rt);
    return b->jit_code != NULL;
}

static bool js_jit_collect(JSRuntime *rt, JSFunctionBytecode *b)
{
    if (++b->jit_counter % JS_JIT_COLLECT_INTERVAL || !js_jit_job_finished(b->jit_job))
        return false;
    js_jit_install_finished(rt);
    return b->jit_code != NULL;
}

static void js_jit_cancel_jobs(JSRuntime *rt)
{
    JSJitState *st = rt->jit;
    struct list_head *el, *el1;
    if (!st || list_empty(&st->jobs))
        return;
    list_for_each(el, &st->jobs) {
        JSJitCompileJob *job = list_entry(el, JSJitCompileJob, link);
        int expected = JIT_JOB_QUEUED;
        __atomic_compare_exchange_n(&job->state, &expected, JIT_JOB_CANCELLED, false,
                                    __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
    }
    if (st->executor.drain)
        st->executor.drain(st->executor.opaque);
    list_for_each_safe(el, el1, &st->jobs) {
        js_jit_finish(rt, list_entry(el, JSJitCompileJob, link), false, false);
    }
}

static int js_jit_run(JSContext *caller_ctx, JSStackFrame *sf, JSFunctionBytecode *b,
                      JSValueConst this_obj, JSValueConst new_target,
                      int argc, JSValueConst *argv, JSValue *local_buf,
                      JSValue **psp, uint8_t **ppc, JSValue *pret)
{
    JSJitCode *jc = b->jit_code;
    JSJitFrame jf;
    uint32_t off = *ppc - b->byte_code_buf;
    int lo = 0, hi = off ? jc->entry_count - 1 : 0, status;
    int (*fn)(JSJitFrame *, const void *);

    while (lo <= hi) {
        int mid = (lo + hi) >> 1;
        uint32_t epc = jc->entries[mid].pc;
        if (epc == off) {
            jf.ctx = b->realm;
            jf.caller_ctx = caller_ctx;
            jf.sf = sf;
            jf.b = b;
            jf.local_buf = local_buf;
            jf.var_buf = sf->var_buf;
            jf.arg_buf = sf->arg_buf;
            jf.var_refs = JS_VALUE_GET_OBJ(sf->cur_func)->u.func.var_refs;
            jf.sp = *psp;
            jf.pc = *ppc;
            jf.argv = argv;
            jf.argc = argc;
            jf.status = JS_JIT_CONTINUE;
            jf.this_obj = unsafe_unconst(this_obj);
            jf.new_target = unsafe_unconst(new_target);
            fn = (int (*)(JSJitFrame *, const void *))(void *)((uintptr_t)jc->code + JIT_ENTRY_BIT);
            caller_ctx->rt->jit_stats.entries++;
            status = fn(&jf, jc->code + jc->entries[mid].offset + JIT_ENTRY_BIT);
            if (status == JS_JIT_BAILOUT)
                caller_ctx->rt->jit_stats.bailouts++;
            *psp = jf.sp;
            *ppc = jf.pc;
            if (status == JS_JIT_RETURN)
                *pret = jf.ret_val;
            return status;
        }
        if (epc < off)
            lo = mid + 1;
        else
            hi = mid - 1;
    }
    return JS_JIT_BAILOUT;
}

#endif
