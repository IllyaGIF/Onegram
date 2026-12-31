#if defined(JS_JIT_ARM)

#define JIT_NAKED static __attribute__((naked, noinline, used))
#define JIT_OFF(name, type, field) [name] "i" (offsetof(type, field))

#if defined(JS_JIT_THUMB2)
#define JIT_ASM_IF_ZERO(register, label) "cbz " register ", " label "\n"
#define JIT_ASM_COPY_ARGUMENT \
    "add.w r0, r10, r1\n" \
    "ldrd r0, r12, [r0]\n" \
    "add r2, r1\n" \
    "strd r0, r12, [r2]\n" \
    "sub r2, r1\n"
#define JIT_ASM_STORE_FUNCTION "strd r4, r1, [r12, #%c[sf_cur_func]]\n"
#define JIT_ASM_REMAINDER "mls r0, r3, r2, r0\n"
#define JIT_ASM_SELECT(...) "tbb [pc, r1]\n" "70:\n" ".byte " JIT_ASM_DISTANCES(__VA_ARGS__) "\n"
#define JIT_ASM_DISTANCE(label) "(" #label "f-70b)/2"
#define JIT_ASM_DISTANCES(a, b, c, d, e, f, g, h, i, j, k, l) \
    JIT_ASM_DISTANCE(a) ", " JIT_ASM_DISTANCE(b) ", " JIT_ASM_DISTANCE(c) ", " \
    JIT_ASM_DISTANCE(d) ", " JIT_ASM_DISTANCE(e) ", " JIT_ASM_DISTANCE(f) "\n.byte " \
    JIT_ASM_DISTANCE(g) ", " JIT_ASM_DISTANCE(h) ", " JIT_ASM_DISTANCE(i) ", " \
    JIT_ASM_DISTANCE(j) ", " JIT_ASM_DISTANCE(k) ", " JIT_ASM_DISTANCE(l)
#define JIT_ASM_HALF(operation, value) operation ".w " value ", [r3, r2, lsl #1]\n"
#define JIT_ASM_NOT_A_NUMBER "movs r3, #0\n" "movt r3, #0x7ff8\n"
#define JIT_ASM_NEGATE \
    "movs r0, #0\n" \
    "mov.w r1, #0x80000000\n" \
    "vmov d1, r0, r1\n" \
    "vsub.f64 d0, d1, d0\n"
#else
#define JIT_ASM_IF_ZERO(register, label) "cmp " register ", #0\n" "beq " label "\n"
#define JIT_ASM_COPY_ARGUMENT \
    "add r3, r10, r1\n" \
    "ldr r0, [r3]\n" \
    "ldr r12, [r3, #4]\n" \
    "add r3, r2, r1\n" \
    "str r0, [r3]\n" \
    "str r12, [r3, #4]\n" \
    "mov r3, r2\n"
#define JIT_ASM_STORE_FUNCTION \
    "str r4, [r12, #%c[sf_cur_func]]\n" \
    "str r1, [r12, #(%c[sf_cur_func] + 4)]\n"
#define JIT_ASM_REMAINDER "mul r3, r2, r3\n" "sub r0, r0, r3\n"
#define JIT_ASM_GO(label) "b " #label "f\n"
#define JIT_ASM_SELECT(a, b, c, d, e, f, g, h, i, j, k, l) \
    "add pc, pc, r1, lsl #2\n" \
    "nop\n" \
    JIT_ASM_GO(a) JIT_ASM_GO(b) JIT_ASM_GO(c) JIT_ASM_GO(d) JIT_ASM_GO(e) JIT_ASM_GO(f) \
    JIT_ASM_GO(g) JIT_ASM_GO(h) JIT_ASM_GO(i) JIT_ASM_GO(j) JIT_ASM_GO(k) JIT_ASM_GO(l)
#define JIT_ASM_HALF(operation, value) \
    "add r3, r3, r2, lsl #1\n" \
    operation " " value ", [r3]\n"
#define JIT_ASM_NOT_A_NUMBER "mov r3, #0x7f000000\n" "orr r3, r3, #0x00f80000\n"
#define JIT_ASM_NEGATE \
    "vcmp.f64 d0, d0\n" \
    "vmrs APSR_nzcv, fpscr\n" \
    "vnegvc.f64 d0, d0\n"
#endif

typedef struct JSJitActivation {
    JSJitFrame jit;
    JSStackFrame stack;
} JSJitActivation;

_Static_assert(sizeof(JSJitActivation) % 8 == 0, "activation keeps the stack aligned");
_Static_assert(JS_TAG_FIRST == -9 && JS_TAG_FLOAT64 == 8, "tag ranges are encoded in the routines");

static JSValue *js_jit_call(JSJitFrame *f, JSValue *sp, const uint8_t *next, uint32_t size);
static JSValue *js_jit_exception(JSJitFrame *f, JSValue *sp, const uint8_t *pc);
static void js_jit_free_value(JSContext *ctx, JSValue *pv);

static __attribute__((noinline, used)) void js_jit_resume_call(JSJitFrame *jf, int status)
{
    if (status == JS_JIT_BAILOUT)
        jf->caller_ctx->rt->jit_stats.bailouts++;
    jf->status = status;
    jf->ret_val = JS_CallInternal(jf->caller_ctx, jf->sf->cur_func, jf->this_obj, JS_UNDEFINED,
                                  jf->argc, (JSValueConst *)(void *)jf, JS_CALL_FLAG_JIT_RESUME);
}

#define JIT_ASM_RELEASE_RANGE(from, to, ctx, loop) \
    loop ":\n" \
    "cmp " from ", " to "\n" \
    "bhs 9" loop "f\n" \
    "ldrd r0, r1, [" from "], #8\n" \
    "cmn r1, #9\n" \
    "blo " loop "b\n" \
    "ldr r2, [r0, #%c[refs]]\n" \
    "subs r2, r2, #1\n" \
    "str r2, [r0, #%c[refs]]\n" \
    "bgt " loop "b\n" \
    "mov r0, " ctx "\n" \
    "sub r1, " from ", #8\n" \
    "bl %c[free_value]\n" \
    "b " loop "b\n" \
    "9" loop ":\n"

JIT_NAKED JSValue *js_jit_call_direct(JSJitFrame *f, JSValue *sp, const uint8_t *next, uint32_t size)
{
    __asm__ volatile(
        "push {r4, r5, r6, r7, lr}\n"
        "add r7, sp, #12\n"
        "push.w {r8, r10, r11}\n"
        "push {r0, r1, r2, r3}\n"
        "uxth r8, r3\n"
        "sub.w r10, r1, r8, lsl #3\n"
        "ldrd r4, r5, [r10, #-8]\n"
        "cmn r5, #1\n"
        "bne.w 20f\n"
        "ldrh r5, [r4, #%c[class_id]]\n"
        "cmp r5, %[bytecode_class]\n"
        "bne.w 20f\n"
        "ldr r6, [r4, #%c[bytecode]]\n"
        "ldr r11, [r6, #%c[jit_code]]\n"
        "cmp.w r11, #0\n"
        "beq.w 20f\n"
        "ldr r5, [r0, #%c[jf_ctx]]\n"
        "ldr r3, [r0, #%c[jf_sf]]\n"
        "ldr.w lr, [r5, #%c[ctx_rt]]\n"
        "str r2, [r3, #%c[caller_pc]]\n"
        "ldr.w r3, [r5, #%c[interrupts]]\n"
        "ldrh.w r0, [r11, #%c[jc_args]]\n"
        "ldr.w r12, [r11, #%c[jc_locals]]\n"
        "subs r3, r3, #1\n"
        "ble.w 20f\n"
        "movs r1, #0\n"
        "cmp r8, r0\n"
        "it lt\n"
        "lsllt r1, r0, #3\n"
        "ldr.w r0, [lr, #%c[stack_limit]]\n"
        "sub.w r2, sp, r12\n"
        "sub.w r2, r2, r1\n"
        "sub.w r2, r2, %[activation]\n"
        "cmp r2, r0\n"
        "blo.w 20f\n"
        "str.w r3, [r5, #%c[interrupts]]\n"
        "mov sp, r2\n"
        "mov r3, r10\n"
        JIT_ASM_IF_ZERO("r1", "30f")
        "mov r3, r2\n"
        "31:\n"
        "subs r1, r1, #8\n"
        "cmp.w r1, r8, lsl #3\n"
        "blt 32f\n"
        "add.w r12, r2, r1\n"
        "movs r0, #0\n"
        "str.w r0, [r12]\n"
        "movs r0, #3\n"
        "str.w r0, [r12, #4]\n"
        "b 31b\n"
        "32:\n"
        "cmp r1, #0\n"
        "blt 33f\n"
        JIT_ASM_COPY_ARGUMENT
        "cmn.w r12, #9\n"
        "blo 34f\n"
        "ldr r12, [r0, #%c[refs]]\n"
        "add.w r12, r12, #1\n"
        "str r12, [r0, #%c[refs]]\n"
        "34:\n"
        "subs r1, r1, #8\n"
        "b 32b\n"
        "33:\n"
        "ldrh.w r8, [r11, #%c[jc_args]]\n"
        "ldr.w r12, [r11, #%c[jc_locals]]\n"
        "add.w r2, r2, r8, lsl #3\n"
        "30:\n"
        "add.w r12, r12, r2\n"
        "str.w r6, [r12, #%c[jf_b]]\n"
        "str.w r5, [r12, #%c[jf_caller]]\n"
        "ldr.w r0, [r6, #%c[realm]]\n"
        "str.w sp, [r12, #%c[jf_local_buf]]\n"
        "str.w r0, [r12, #%c[jf_ctx]]\n"
        "str.w r3, [r12, #%c[jf_arg_buf]]\n"
        "str.w r3, [r12, #%c[sf_arg_buf]]\n"
        "str.w r2, [r12, #%c[jf_var_buf]]\n"
        "str.w r2, [r12, #%c[sf_var_buf]]\n"
        "str.w r10, [r12, #%c[jf_argv]]\n"
        "ldr.w r0, [r4, #%c[func_refs]]\n"
        "ldr r3, [r7, #-28]\n"
        "str.w r0, [r12, #%c[jf_var_refs]]\n"
        "mov.w r1, #-1\n"
        JIT_ASM_STORE_FUNCTION
        "uxth r0, r3\n"
        "str.w r0, [r12, #%c[jf_argc]]\n"
        "movs r1, #3\n"
        "movs r0, #0\n"
        "lsrs r3, r3, #16\n"
        "strd r0, r1, [r12, #%c[jf_new_target]]\n"
        "it ne\n"
        "ldrdne r0, r1, [r10, #-16]\n"
        "strd r0, r1, [r12, #%c[jf_this]]\n"
        "ldrh.w r3, [r11, #%c[jc_refs]]\n"
        "strh.w r3, [r12, #%c[sf_ref_count]]\n"
        "strh.w r8, [r12, #%c[sf_arg_count]]\n"
        "ldrb.w r0, [r11, #%c[jc_strict]]\n"
        "strh.w r0, [r12, #%c[sf_strict]]\n"
        "ldr.w r1, [lr, #%c[current_frame]]\n"
        "add.w r0, r12, %[stack_part]\n"
        "str.w r0, [lr, #%c[current_frame]]\n"
        "str.w r0, [r12, #%c[jf_sf]]\n"
        "str.w r1, [r12, #%c[sf_prev]]\n"
        "ldrh.w r1, [r11, #%c[jc_refs_at]]\n"
        "add.w r1, r2, r1, lsl #3\n"
        "str.w r1, [r12, #%c[sf_var_refs]]\n"
        "movs r0, #0\n"
        "str.w r0, [r12, #%c[sf_cur_pc]]\n"
        "str.w r0, [r12, #%c[sf_gc_obj]]\n"
        JIT_ASM_IF_ZERO("r3", "36f")
        "35:\n"
        "str r0, [r1], #4\n"
        "subs r3, r3, #1\n"
        "bne 35b\n"
        "36:\n"
        "ldrh.w r3, [r11, #%c[jc_vars]]\n"
        "movs r1, #3\n"
        JIT_ASM_IF_ZERO("r3", "38f")
        "37:\n"
        "subs r3, r3, #1\n"
        "strd r0, r1, [r2], #8\n"
        "bne 37b\n"
        "38:\n"
        "str.w r2, [r12, #%c[jf_sp]]\n"
        "mov r4, r12\n"
        "mov r6, lr\n"
        "ldr.w r2, [r11, #%c[jc_start]]\n"
        "ldr.w r1, [r11, #%c[jc_entry]]\n"
        "mov r0, r4\n"
        "blx r2\n"
        "cmp r0, %[returned]\n"
        "bne 21f\n"
        "ldrh.w r0, [r4, #%c[sf_ref_count]]\n"
        JIT_ASM_IF_ZERO("r0", "39f")
        "mov r0, r6\n"
        "ldr.w r1, [r4, #%c[jf_sf]]\n"
        "bl %c[close_refs]\n"
        "39:\n"
        "ldr.w r8, [r4, #%c[jf_local_buf]]\n"
        "ldr.w r11, [r4, #%c[jf_sp]]\n"
        JIT_ASM_RELEASE_RANGE("r8", "r11", "r5", "4")
        "ldr.w r0, [r4, #%c[sf_prev]]\n"
        "str.w r0, [r6, #%c[current_frame]]\n"
        "22:\n"
        "sub.w r8, r10, #8\n"
        "ldr r0, [r7, #-28]\n"
        "ldr r11, [r7, #-36]\n"
        "lsrs r0, r0, #16\n"
        "it ne\n"
        "subne.w r8, r8, #8\n"
        "mov r10, r8\n"
        JIT_ASM_RELEASE_RANGE("r8", "r11", "r5", "5")
        "ldrd r2, r3, [r4, #%c[jf_ret_val]]\n"
        "mov r0, r10\n"
        "strd r2, r3, [r0], #8\n"
        "23:\n"
        "sub.w r4, r7, #24\n"
        "mov sp, r4\n"
        "pop.w {r8, r10, r11}\n"
        "pop {r4, r5, r6, r7, pc}\n"
        "21:\n"
        "mov r1, r0\n"
        "mov r0, r4\n"
        "bl %c[resume]\n"
        "ldr.w r1, [r4, #%c[jf_ret_tag]]\n"
        "cmp r1, #6\n"
        "bne 22b\n"
        "ldr r0, [r7, #-40]\n"
        "ldr r1, [r7, #-36]\n"
        "ldr r2, [r7, #-32]\n"
        "bl %c[exception]\n"
        "b 23b\n"
        "20:\n"
        "pop {r0, r1, r2, r3}\n"
        "pop.w {r8, r10, r11}\n"
        "pop.w {r4, r5, r6, r7, lr}\n"
        "b.w %c[slow]\n"
        :
        : JIT_OFF(class_id, JSObject, class_id),
          JIT_OFF(bytecode, JSObject, u.func.function_bytecode),
          JIT_OFF(func_refs, JSObject, u.func.var_refs),
          JIT_OFF(jit_code, JSFunctionBytecode, jit_code),
          JIT_OFF(realm, JSFunctionBytecode, realm),
          JIT_OFF(ctx_rt, JSContext, rt),
          JIT_OFF(interrupts, JSContext, interrupt_counter),
          JIT_OFF(stack_limit, JSRuntime, stack_limit),
          JIT_OFF(current_frame, JSRuntime, current_stack_frame),
          JIT_OFF(jc_args, JSJitCode, arg_count),
          JIT_OFF(jc_vars, JSJitCode, var_count),
          JIT_OFF(jc_refs, JSJitCode, var_ref_count),
          JIT_OFF(jc_refs_at, JSJitCode, var_refs_index),
          JIT_OFF(jc_strict, JSJitCode, is_strict),
          JIT_OFF(jc_locals, JSJitCode, locals_size),
          JIT_OFF(jc_entry, JSJitCode, entry),
          JIT_OFF(jc_start, JSJitCode, start),
          JIT_OFF(jf_ctx, JSJitActivation, jit.ctx),
          JIT_OFF(jf_caller, JSJitActivation, jit.caller_ctx),
          JIT_OFF(jf_sf, JSJitActivation, jit.sf),
          JIT_OFF(jf_b, JSJitActivation, jit.b),
          JIT_OFF(jf_local_buf, JSJitActivation, jit.local_buf),
          JIT_OFF(jf_var_buf, JSJitActivation, jit.var_buf),
          JIT_OFF(jf_arg_buf, JSJitActivation, jit.arg_buf),
          JIT_OFF(jf_var_refs, JSJitActivation, jit.var_refs),
          JIT_OFF(jf_sp, JSJitActivation, jit.sp),
          JIT_OFF(jf_argv, JSJitActivation, jit.argv),
          JIT_OFF(jf_argc, JSJitActivation, jit.argc),
          JIT_OFF(jf_this, JSJitActivation, jit.this_obj),
          JIT_OFF(jf_new_target, JSJitActivation, jit.new_target),
          JIT_OFF(jf_ret_val, JSJitActivation, jit.ret_val),
          [jf_ret_tag] "i" (offsetof(JSJitActivation, jit.ret_val) + 4),
          JIT_OFF(sf_prev, JSJitActivation, stack.prev_frame),
          JIT_OFF(sf_cur_func, JSJitActivation, stack.cur_func),
          JIT_OFF(sf_arg_buf, JSJitActivation, stack.arg_buf),
          JIT_OFF(sf_var_buf, JSJitActivation, stack.var_buf),
          JIT_OFF(sf_var_refs, JSJitActivation, stack.var_refs),
          JIT_OFF(sf_ref_count, JSJitActivation, stack.var_ref_count),
          JIT_OFF(sf_arg_count, JSJitActivation, stack.arg_count),
          JIT_OFF(sf_strict, JSJitActivation, stack.is_strict_mode),
          JIT_OFF(sf_gc_obj, JSJitActivation, stack.cur_gc_obj),
          JIT_OFF(caller_pc, JSStackFrame, cur_pc),
          [sf_cur_pc] "i" (offsetof(JSJitActivation, stack.cur_pc)),
          [stack_part] "i" (offsetof(JSJitActivation, stack)),
          [activation] "i" (sizeof(JSJitActivation)),
          [refs] "i" (offsetof(JSMallocBlockHeader, ref_count) - offsetof(JSMallocBlockHeader, user_data)),
          [bytecode_class] "i" (JS_CLASS_BYTECODE_FUNCTION),
          [returned] "i" (JS_JIT_RETURN),
          [free_value] "i" (js_jit_free_value),
          [close_refs] "i" (close_var_refs),
          [resume] "i" (js_jit_resume_call),
          [exception] "i" (js_jit_exception),
          [slow] "i" (js_jit_call));
}

#define JIT_ASM_TO_DOUBLE(low, high, wide, single, fail, integer, done) \
    "cmp " high ", #0\n" \
    "beq " integer "f\n" \
    "add.w r12, " high ", #9\n" \
    "cmp.w r12, #17\n" \
    "blo " fail "f\n" \
    "add " high ", r11\n" \
    "vmov " wide ", " low ", " high "\n" \
    "b " done "f\n" \
    integer ":\n" \
    "vmov " single ", " low "\n" \
    "vcvt.f64.s32 " wide ", " single "\n" \
    done ":\n"

#define JIT_ASM_LOAD_NUMBERS(fail) \
    JIT_ASM_TO_DOUBLE("r0", "r1", "d0", "s0", fail, "40", "41") \
    JIT_ASM_TO_DOUBLE("r2", "r3", "d1", "s2", fail, "42", "43")

#define JIT_ASM_BOX "vmov r0, r1, d0\nsub.w r1, r1, r11\nbx lr\n"
#define JIT_ASM_REJECT(label) label ":\nadd.w r12, lr, #4\nbx r12\n"

#define JIT_NUMBER_ROUTINE(name, operation) \
JIT_NAKED void name(void) \
{ \
    __asm__ volatile( \
        JIT_ASM_LOAD_NUMBERS("50") \
        operation \
        JIT_ASM_REJECT("50")); \
}

JIT_NUMBER_ROUTINE(js_jit_number_add, "vadd.f64 d0, d0, d1\n" JIT_ASM_BOX)
JIT_NUMBER_ROUTINE(js_jit_number_sub, "vsub.f64 d0, d0, d1\n" JIT_ASM_BOX)
JIT_NUMBER_ROUTINE(js_jit_number_mul,
    "vmul.f64 d0, d0, d1\n"
    "vmov r0, r1, d0\n"
    JIT_ASM_IF_ZERO("r1", "60f")
    "61:\n"
    "sub.w r1, r1, r11\n"
    "bx lr\n"
    "60:\n"
    "cmp r0, #0\n"
    "bne 61b\n"
    "bx lr\n")
JIT_NUMBER_ROUTINE(js_jit_number_compare, "vcmp.f64 d0, d1\nvmrs APSR_nzcv, fpscr\nbx lr\n")
JIT_NUMBER_ROUTINE(js_jit_number_div,
    "vdiv.f64 d0, d0, d1\n"
    "vcvt.s32.f64 s4, d0\n"
    "vcvt.f64.s32 d3, s4\n"
    "vcmp.f64 d0, d3\n"
    "vmrs APSR_nzcv, fpscr\n"
    "vmov r0, r1, d0\n"
    "bne 60f\n"
    "vmov r2, s4\n"
    "orrs.w r3, r2, r1\n"
    "beq 61f\n"
    JIT_ASM_IF_ZERO("r2", "60f")
    "61:\n"
    "mov r0, r2\n"
    "movs r1, #0\n"
    "bx lr\n"
    "60:\n"
    "sub.w r1, r1, r11\n"
    "bx lr\n")

JIT_NAKED void js_jit_number_neg(void)
{
    __asm__ volatile(
        JIT_ASM_TO_DOUBLE("r0", "r1", "d0", "s0", "50", "40", "41")
        JIT_ASM_NEGATE
        JIT_ASM_BOX
        JIT_ASM_REJECT("50"));
}

JIT_NAKED void js_jit_number_mod(void)
{
    __asm__ volatile(
        "orrs.w r12, r1, r3\n"
        "bne 50f\n"
        "cmp r0, #0\n"
        "blt 50f\n"
        "cmp r2, #0\n"
        "ble 50f\n"
        "cmp r0, r2\n"
        "it lt\n"
        "bxlt lr\n"
        "vmov s0, r0\n"
        "vmov s2, r2\n"
        "vcvt.f64.s32 d0, s0\n"
        "vcvt.f64.s32 d1, s2\n"
        "vdiv.f64 d0, d0, d1\n"
        "vcvt.s32.f64 s0, d0\n"
        "vmov r3, s0\n"
        JIT_ASM_REMAINDER
        "bx lr\n"
        JIT_ASM_REJECT("50"));
}

#define JIT_ASM_TO_INT32(low, high, fail, wide, done) \
    JIT_ASM_IF_ZERO(high, done "f") \
    "add.w r12, " high ", #9\n" \
    "cmp.w r12, #17\n" \
    "blo " fail "f\n" \
    "add " high ", r11\n" \
    "vmov d0, " low ", " high "\n" \
    "vcvt.s32.f64 s2, d0\n" \
    "vmov " low ", s2\n" \
    "eor.w r12, " low ", " low ", asr #31\n" \
    "adds.w r12, r12, #1\n" \
    "bpl " done "f\n" \
    "vcvt.u32.f64 s2, d0\n" \
    "vmov " low ", s2\n" \
    "cmp " low ", #0\n" \
    "beq " fail "f\n" \
    "cmn.w " low ", #1\n" \
    "beq " fail "f\n" \
    done ":\n"

#define JIT_BIT_ROUTINE(name, operation) \
JIT_NAKED void name(void) \
{ \
    __asm__ volatile( \
        JIT_ASM_TO_INT32("r0", "r1", "50", "40", "41") \
        JIT_ASM_TO_INT32("r2", "r3", "50", "42", "43") \
        operation \
        "movs r1, #0\n" \
        "bx lr\n" \
        JIT_ASM_REJECT("50")); \
}

JIT_BIT_ROUTINE(js_jit_number_and, "ands r0, r2\n")
JIT_BIT_ROUTINE(js_jit_number_or, "orrs r0, r2\n")
JIT_BIT_ROUTINE(js_jit_number_xor, "eors r0, r2\n")
JIT_BIT_ROUTINE(js_jit_number_shl, "and.w r2, r2, #31\nlsls r0, r2\n")
JIT_BIT_ROUTINE(js_jit_number_sar, "and.w r2, r2, #31\nasrs r0, r2\n")
JIT_BIT_ROUTINE(js_jit_number_shr,
    "and.w r2, r2, #31\n"
    "lsr.w r0, r0, r2\n"
    "cmp r0, #0\n"
    "bge 60f\n"
    "vmov s0, r0\n"
    "vcvt.f64.u32 d0, s0\n"
    JIT_ASM_BOX
    "60:\n")

#define JIT_ASM_TYPED_ELEMENT(fail) \
    "ldrh r1, [r0, #%c[class_id]]\n" \
    "ldr r3, [r0, #%c[count]]\n" \
    "subs r1, %[first_class]\n" \
    "cmp r1, #11\n" \
    "bhi " fail "f\n" \
    "cmp r2, r3\n" \
    "bhs " fail "f\n" \
    "ldr r3, [r0, #%c[elements]]\n"

#define JIT_TYPED_OPERANDS \
    JIT_OFF(class_id, JSObject, class_id), \
    JIT_OFF(count, JSObject, u.array.count), \
    JIT_OFF(elements, JSObject, u.array.u.ptr), \
    [first_class] "i" (JS_CLASS_UINT8C_ARRAY)

_Static_assert(JS_CLASS_INT8_ARRAY == JS_CLASS_UINT8C_ARRAY + 1 &&
               JS_CLASS_UINT32_ARRAY == JS_CLASS_UINT8C_ARRAY + 6 &&
               JS_CLASS_FLOAT32_ARRAY == JS_CLASS_UINT8C_ARRAY + 10 &&
               JS_CLASS_FLOAT64_ARRAY == JS_CLASS_UINT8C_ARRAY + 11, "order used by the jump table");

JIT_NAKED void js_jit_typed_get(void)
{
    __asm__ volatile(
        JIT_ASM_TYPED_ELEMENT("50")
        JIT_ASM_SELECT(72, 71, 72, 73, 74, 75, 76, 50, 50, 50, 78, 79)
        "71: ldrsb r2, [r3, r2]\n" "b 80f\n"
        "72: ldrb r2, [r3, r2]\n" "b 80f\n"
        "73:\n" JIT_ASM_HALF("ldrsh", "r2") "b 80f\n"
        "74:\n" JIT_ASM_HALF("ldrh", "r2") "b 80f\n"
        "75: ldr.w r2, [r3, r2, lsl #2]\n"
        "80: movs r3, #0\n"
        "bx lr\n"
        "76: ldr.w r2, [r3, r2, lsl #2]\n"
        "cmp r2, #0\n"
        "bge 80b\n"
        "vmov s0, r2\n"
        "vcvt.f64.u32 d0, s0\n"
        "b 81f\n"
        "78: add.w r3, r3, r2, lsl #2\n"
        "vldr s0, [r3]\n"
        "vcvt.f64.f32 d0, s0\n"
        "b 81f\n"
        "79: add.w r3, r3, r2, lsl #3\n"
        "vldr d0, [r3]\n"
        "81:\n"
        "vcmp.f64 d0, d0\n"
        "vmrs APSR_nzcv, fpscr\n"
        "vmov r2, r3, d0\n"
        "bvs 82f\n"
        "sub.w r3, r3, r11\n"
        "bx lr\n"
        "82:\n"
        "movs r2, #0\n"
        JIT_ASM_NOT_A_NUMBER
        "sub.w r3, r3, r11\n"
        "bx lr\n"
        JIT_ASM_REJECT("50")
        : : JIT_TYPED_OPERANDS);
}

JIT_NAKED void js_jit_typed_put(void)
{
    __asm__ volatile(
        "push {r4, r5}\n"
        "mov r4, r1\n"
        "mov r5, r3\n"
        JIT_ASM_TYPED_ELEMENT("50")
        "cmp r1, #7\n"
        "bhs 60f\n"
        JIT_ASM_IF_ZERO("r5", "61f")
        "add.w r12, r5, #9\n"
        "cmp.w r12, #17\n"
        "blo 50f\n"
        JIT_ASM_IF_ZERO("r1", "50f")
        "add r5, r11\n"
        "vmov d0, r4, r5\n"
        "vcvt.s32.f64 s2, d0\n"
        "vmov r4, s2\n"
        "eor.w r12, r4, r4, asr #31\n"
        "adds.w r12, r12, #1\n"
        "bmi 50f\n"
        "b 61f\n"
        "60:\n"
        JIT_ASM_IF_ZERO("r5", "62f")
        "add.w r12, r5, #9\n"
        "cmp.w r12, #17\n"
        "blo 50f\n"
        "add r5, r11\n"
        "vmov d0, r4, r5\n"
        "b 61f\n"
        "62:\n"
        "vmov s0, r4\n"
        "vcvt.f64.s32 d0, s0\n"
        "61:\n"
        JIT_ASM_SELECT(77, 71, 71, 73, 73, 75, 75, 50, 50, 50, 78, 79)
        "77: usat r4, #8, r4\n"
        "71: strb r4, [r3, r2]\n" "b 80f\n"
        "73:\n" JIT_ASM_HALF("strh", "r4") "b 80f\n"
        "75: str.w r4, [r3, r2, lsl #2]\n" "b 80f\n"
        "78: add.w r3, r3, r2, lsl #2\n"
        "vcvt.f32.f64 s0, d0\n"
        "vstr s0, [r3]\n"
        "b 80f\n"
        "79: add.w r3, r3, r2, lsl #3\n"
        "vstr d0, [r3]\n"
        "80:\n"
        "pop {r4, r5}\n"
        "bx lr\n"
        "50:\n"
        "pop {r4, r5}\n"
        "add.w r12, lr, #4\n"
        "bx r12\n"
        : : JIT_TYPED_OPERANDS);
}

#if defined(JS_JIT_A32)
#define JIT_EXOTIC_OFFSET sizeof(JSGCObjectHeader)
#define JIT_EXOTIC_MASK 8

_Static_assert(sizeof(JSJitICEntry) == 16 && JIT_IC_WAYS == 8, "layout used by the lookup routine");

#define JIT_RELEASE_ROUTINE(name, move) \
JIT_NAKED void name(void) \
{ \
    __asm__ volatile( \
        move \
        "str r0, [r4, #%c[tmp]]\n" \
        "str r1, [r4, #(%c[tmp] + 4)]\n" \
        "add r1, r4, %[tmp]\n" \
        "mov r0, r10\n" \
        "b %c[release]\n" \
        : : JIT_OFF(tmp, JSJitFrame, tmp), [release] "i" (js_jit_free_value)); \
}

JIT_RELEASE_ROUTINE(js_jit_release_first, "")
JIT_RELEASE_ROUTINE(js_jit_release_second, "mov r0, r2\nmov r1, r3\n")
JIT_RELEASE_ROUTINE(js_jit_release_swapped, "mov r0, r3\nmov r1, r2\n")
JIT_RELEASE_ROUTINE(js_jit_release_object, "mvn r1, #0\n")

#define JIT_ASM_WAY "ldr r1, [r12], #16\n" "cmp r1, r2\n" "beq 1f\n"

JIT_NAKED void js_jit_probe(void)
{
    __asm__ volatile(
        "add r12, r3, %[entries]\n"
        JIT_ASM_WAY JIT_ASM_WAY JIT_ASM_WAY JIT_ASM_WAY
        JIT_ASM_WAY JIT_ASM_WAY JIT_ASM_WAY JIT_ASM_WAY
        "9:\n"
        "mov r1, #0\n"
        "bx lr\n"
        "1:\n"
        "ldr r1, [r12, #(%c[holder] - 16)]\n"
        "ldr r2, [r12, #(%c[offset] - 16)]\n"
        "cmp r1, #0\n"
        "bne 2f\n"
        "cmp r2, #0\n"
        "blt 9b\n"
        "ldr r1, [r0, #%c[properties]]\n"
        "add r1, r1, r2\n"
        "bx lr\n"
        "2:\n"
        "ldrb r1, [r0, %[exotic_offset]]\n"
        "tst r1, %[exotic_mask]\n"
        "beq 3f\n"
        "ldrh r1, [r0, #%c[class_id]]\n"
        "cmp r1, %[array]\n"
        "bne 9b\n"
        "3:\n"
        "ldr r1, [r3, #%c[current_epoch]]\n"
        "ldr r3, [r12, #(%c[epoch] - 16)]\n"
        "ldr r1, [r1]\n"
        "cmp r1, r3\n"
        "bne 9b\n"
        "cmn r2, #1\n"
        "beq 4f\n"
        "cmp r2, #0\n"
        "blt 9b\n"
        "ldr r1, [r12, #(%c[holder] - 16)]\n"
        "ldr r1, [r1, #%c[properties]]\n"
        "add r1, r1, r2\n"
        "bx lr\n"
        "4:\n"
        "mov r1, #0\n"
        "str r1, [r4, #%c[scratch]]\n"
        "mov r1, #3\n"
        "str r1, [r4, #(%c[scratch] + 4)]\n"
        "add r1, r4, %[scratch]\n"
        "bx lr\n"
        : : [entries] "i" (offsetof(JSJitIC, e)),
            JIT_OFF(holder, JSJitICEntry, holder),
            JIT_OFF(offset, JSJitICEntry, offset),
            JIT_OFF(epoch, JSJitICEntry, epoch),
            JIT_OFF(current_epoch, JSJitIC, current_epoch),
            JIT_OFF(properties, JSObject, prop),
            JIT_OFF(class_id, JSObject, class_id),
            JIT_OFF(scratch, JSJitFrame, scratch),
            [array] "i" (JS_CLASS_ARRAY),
            [exotic_offset] "i" (JIT_EXOTIC_OFFSET),
            [exotic_mask] "i" (JIT_EXOTIC_MASK));
}
#endif

#endif
