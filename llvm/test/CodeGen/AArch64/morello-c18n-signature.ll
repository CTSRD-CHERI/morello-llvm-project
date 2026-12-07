; RUN: llc -mtriple=aarch64-none-unknown-elf -mcpu=rainier \
; RUN:   -mattr=+morello,+c64,+bounded-morello-memargs-callee,+cheri-c18n-func-signature \
; RUN:   -target-abi purecap -O2 -o - %s | FileCheck %s
; RUN: llc -mtriple=aarch64-none-unknown-elf -mcpu=rainier \
; RUN:   -mattr=+morello,+c64,+bounded-morello-memargs-callee,+cheri-c18n-func-signature \
; RUN:   -target-abi purecap -O0 -o - %s | FileCheck %s

target datalayout = "e-m:e-pf200:128:128:128:64-i8:8:32-i16:16:32-i64:64-i128:128-n32:64-S128-A200-P200-G200"
target triple = "aarch64-none-unknown-elf"

%struct.Big = type { [5 x i64] }

declare void @ext_two(i32, i32) addrspace(200)
declare void @ext_sret(ptr addrspace(200) sret(%struct.Big), i32, i32) addrspace(200)
declare void @ext_byval(ptr addrspace(200) byval(%struct.Big)) addrspace(200)
declare i64 @ext_returned(i64 returned) addrspace(200)
declare void @ext_vararg(i32, ...) addrspace(200)
declare void @ext_memargs(i32, i32, i32, i32, i32, i32, i32, i32, i32) addrspace(200)
declare void @ext_kr(...) addrspace(200)
declare void @ext_only_ub(i32, i32) addrspace(200)

; 1. Callee with unused trailing argument must still report reg_args=2 (0x92).
; CHECK: .c18n_signature callee_unused_tail, 0x92, 1
define void @callee_unused_tail(i32 %a, i32 %b) addrspace(200) {
  ret void
}

; 2. Callee returning 1 value (0x91), 2 values (0x90), indirect sret (0x93),
;    variadic (0x8e), bounded memargs (0xc6).
; CHECK: .c18n_signature callee_ret1, 0x91, 1
define i64 @callee_ret1(i32 %a, i32 %b) addrspace(200) {
  %ext = sext i32 %a to i64
  ret i64 %ext
}

; CHECK: .c18n_signature callee_ret2, 0x90, 1
define { i64, i64 } @callee_ret2(i32 %a, i32 %b) addrspace(200) {
  %s = insertvalue { i64, i64 } { i64 1, i64 2 }, i64 3, 0
  ret { i64, i64 } %s
}

; CHECK: .c18n_signature callee_sret, 0x93, 1
define void @callee_sret(ptr addrspace(200) sret(%struct.Big) %out, i32 %a, i32 %b) addrspace(200) {
  ret void
}

; CHECK: .c18n_signature callee_vararg, 0x8e, 1
define void @callee_vararg(i32 %a, ...) addrspace(200) {
  ret void
}

; CHECK: .c18n_signature callee_memargs, 0xc6, 1
define void @callee_memargs(i32 %a1, i32 %a2, i32 %a3, i32 %a4, i32 %a5, i32 %a6, i32 %a7, i32 %a8, i32 %a9) addrspace(200) {
  ret void
}

; Noreturn/unreachable callee gets exact return signature from its IR return type
; (0x91 for i64).
; CHECK: .c18n_signature callee_unreachable, 0x91, 1
define i64 @callee_unreachable(i32 %a, i32 %b) addrspace(200) {
  unreachable
}

; 3. Unused trailing argument / undef / poison at call site must still emit
;    reg_args=2 (0x92), not 0x8a.
; CHECK-LABEL: call_undef_trailing:
; CHECK: .c18n_signature ext_two, 0x92, 0
; CHECK: .c18n_signature ext_two, 0x92, 0
define void @call_undef_trailing(i32 %x) addrspace(200) {
  call void @ext_two(i32 %x, i32 undef)
  call void @ext_two(i32 %x, i32 poison)
  ret void
}

; 4. sret call with undef sret pointer and undef trailing arg must still emit 0x93.
; CHECK-LABEL: call_sret_undef:
; CHECK: .c18n_signature ext_sret, 0x93, 0
define void @call_sret_undef(i32 %x) addrspace(200) {
  call void @ext_sret(ptr addrspace(200) sret(%struct.Big) undef, i32 %x, i32 undef)
  ret void
}

; 5. `returned` (IsThisReturn) keeps X0 live-through (not killed) and returns
;    one value; must emit reg_args=1, ret_args=ONE (0x89).
; CHECK-LABEL: call_returned:
; CHECK: .c18n_signature ext_returned, 0x89, 0
define i64 @call_returned(i64 %x) addrspace(200) {
  %r = call i64 @ext_returned(i64 returned %x)
  ret i64 %r
}

; 6. Incompatible function-type UB call (wrong arity) must be skipped, leaving
;    only the valid 0x92 caller signature (and none for ext_only_ub).
; CHECK-LABEL: call_ub_incompat_type:
; CHECK: .c18n_signature ext_two, 0x92, 0
; CHECK-NOT: .c18n_signature ext_two, 0x8a
; CHECK-NOT: .c18n_signature ext_only_ub
define void @call_ub_incompat_type(i1 %cond, i32 %x) addrspace(200) {
  br i1 %cond, label %ok, label %ub
ok:
  call void @ext_two(i32 %x, i32 2)
  ret void
ub:
  call void @ext_two(i32 %x)
  call void @ext_only_ub(i32 %x)
  ret void
}

; 7. Under opaque pointers, missing `sret` or `byval` attribute on a prototyped
;    callee is an incompatible ABI call and must be skipped.
; CHECK-LABEL: call_ub_incompat_attrs:
; CHECK-NOT: .c18n_signature ext_sret
; CHECK-NOT: .c18n_signature ext_byval
define void @call_ub_incompat_attrs(ptr addrspace(200) %p, i32 %x) addrspace(200) {
  call void @ext_sret(ptr addrspace(200) %p, i32 %x, i32 1)
  call void @ext_byval(ptr addrspace(200) %p)
  ret void
}

; 8. Variadic, bounded memargs, and K&R unprototyped calls.
; CHECK-LABEL: call_vararg_memargs_kr:
; CHECK: .c18n_signature ext_vararg, 0x8e, 0
; CHECK: .c18n_signature ext_memargs, 0xc6, 0
; CHECK: .c18n_signature ext_kr, 0x92, 0
define void @call_vararg_memargs_kr(i32 %x) addrspace(200) {
  call void (i32, ...) @ext_vararg(i32 %x, i32 1, i32 2)
  call void @ext_memargs(i32 1, i32 2, i32 3, i32 4, i32 5, i32 6, i32 7, i32 8, i32 9)
  call void (i32, i32) @ext_kr(i32 %x, i32 2)
  ret void
}

; 9. Tail call preserves callee's exact return signature (0x8a for void, 0x89 for
;    i64) and still emits caller sig for target.
; CHECK: .c18n_signature call_tail, 0x8a, 1
; CHECK-LABEL: call_tail:
; CHECK: .c18n_signature ext_two, 0x92, 0
define void @call_tail(i32 %x) addrspace(200) {
  tail call void @ext_two(i32 %x, i32 7)
  ret void
}

; CHECK: .c18n_signature call_tail_ret1, 0x89, 1
; CHECK-LABEL: call_tail_ret1:
; CHECK: .c18n_signature ext_returned, 0x89, 0
define i64 @call_tail_ret1(i64 %x) addrspace(200) {
  %r = tail call i64 @ext_returned(i64 returned %x)
  ret i64 %r
}

; Void caller tail-calling a function returning i64: caller gets RET_NONE
; (0x8a, fewer return values) while tail-called callee gets RET_ONE (0x89).
; CHECK: .c18n_signature call_tail_void_ret1, 0x8a, 1
; CHECK-LABEL: call_tail_void_ret1:
; CHECK: .c18n_signature ext_returned, 0x89, 0
define void @call_tail_void_ret1(i64 %x) addrspace(200) {
  %r = tail call i64 @ext_returned(i64 returned %x)
  ret void
}
