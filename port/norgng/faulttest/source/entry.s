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
    mov     x0, x3                  // svcSetMemoryPermission(page, 0x1000, Perm_Rw)
    mov     x1, #0x1000
    mov     w2, #3
    svc     #0x2
    adrp    x5, g_ngLastRc
    str     w0, [x5, #:lo12:g_ngLastRc]
    mov     w0, wzr
    svc     #0x28                   // svcReturnFromException(0)
    b       .
1:  mov     w0, #0xf801
    svc     #0x28
    b       .
