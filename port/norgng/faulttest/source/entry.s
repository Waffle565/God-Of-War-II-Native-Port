// nor-gng fault test: our own __libnx_exception_entry (replaces libnx's, which resumes into a C handler on a separate
// stack and svcBreak()s when it returns: no resume). Entered by crt0 in exception state: x0 = error desc, x1 = the
// kernel's saved context (x0-x8, lr, sp, pc, pstate, afsr0/1, esr at +0..+108, far at +112); x9-x30 still live.
// A write fault inside g_ngPage's page: count it, make the page RW (svcSetMemoryPermission, only x0-x8 touched: the
// kernel restores them from the context), svcReturnFromException(0) = resume at the faulting store with every
// register as it was. Anything else: svcReturnFromException(0xF801) = the default crash path.
    .section .text.__libnx_exception_entry, "ax", %progbits
    .global __libnx_exception_entry
    .type __libnx_exception_entry, %function
    .align 2
__libnx_exception_entry:
    cbz     x1, 1f
    ldr     x2, [x1, #112]          // far
    adrp    x3, g_ngPage
    ldr     x3, [x3, #:lo12:g_ngPage]
    cbz     x3, 1f
    sub     x4, x2, x3
    mov     x5, #0x1000
    cmp     x4, x5
    b.hs    1f                      // not our page
    adrp    x5, g_ngFaults
    ldr     x6, [x5, #:lo12:g_ngFaults]
    add     x6, x6, #1
    str     x6, [x5, #:lo12:g_ngFaults]
    adrp    x5, g_ngSave            // v2: x9-x17 saved before the svc (Horizon's svc return zeroes them)
    add     x5, x5, #:lo12:g_ngSave
    stp     x9, x10, [x5]
    stp     x11, x12, [x5, #16]
    stp     x13, x14, [x5, #32]
    stp     x15, x16, [x5, #48]
    str     x17, [x5, #64]
    mov     x0, x3                  // svcSetMemoryPermission(page, 0x1000, Perm_Rw)
    mov     x1, #0x1000
    mov     w2, #3
    svc     #0x2
    adrp    x5, g_ngLastRc
    str     w0, [x5, #:lo12:g_ngLastRc]
    adrp    x5, g_ngPost            // what the svc left in x9-x17 (OR over all faults)
    add     x5, x5, #:lo12:g_ngPost
    ldr     x6, [x5]
    orr     x6, x6, x9
    orr     x6, x6, x10
    orr     x6, x6, x11
    orr     x6, x6, x12
    orr     x6, x6, x13
    orr     x6, x6, x14
    orr     x6, x6, x15
    orr     x6, x6, x16
    orr     x6, x6, x17
    str     x6, [x5]
    adrp    x5, g_ngSave            // restore x9-x17, then the return svc
    add     x5, x5, #:lo12:g_ngSave
    ldp     x9, x10, [x5]
    ldp     x11, x12, [x5, #16]
    ldp     x13, x14, [x5, #32]
    ldp     x15, x16, [x5, #48]
    ldr     x17, [x5, #64]
    mov     w0, wzr
    svc     #0x28                   // svcReturnFromException(0)
    b       .
1:  mov     w0, #0xf801
    svc     #0x28
    b       .
