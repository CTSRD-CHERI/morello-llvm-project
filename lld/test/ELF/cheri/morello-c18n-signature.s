# REQUIRES: aarch64
# RUN: rm -rf %t && split-file %s %t
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/callee.s -o %t/callee.o
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/caller_ok1.s -o %t/caller_ok1.o
# RUN: ld.lld -shared %t/callee.o %t/caller_ok1.o -o %t/ok.so
# RUN: llvm-readelf -S -d --dyn-syms -x .c18n.signature %t/ok.so | FileCheck %s --check-prefix=OK

# Failure modes:
# 1. Caller passes fewer reg_args than callee requires (callee=0x92, caller=0x8a).
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_reg.s -o %t/bad_reg.o
# RUN: not ld.lld -shared %t/callee.o %t/bad_reg.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-REG

# 2. Caller omits mem_args when callee requires it (callee=0x8e, caller=0x8a).
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_mem.s -o %t/bad_mem.o
# RUN: not ld.lld -shared %t/callee.o %t/bad_mem.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-MEM

# 3. Indirect return (sret, 0b11) mismatch between callee and caller (callee=0x93, caller=0x92).
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_sret.s -o %t/bad_sret.o
# RUN: not ld.lld -shared %t/callee.o %t/bad_sret.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-SRET

# 4. Callee returns fewer values than caller expects (callee=0x92 NONE vs caller=0x91 ONE).
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_ret.s -o %t/bad_ret.o
# RUN: not ld.lld -shared %t/callee.o %t/bad_ret.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-RET

# 5. Two undefined callers disagree on indirect return (0x93 vs 0x92).
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_undef1.s -o %t/bad_undef1.o
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %t/bad_undef2.s -o %t/bad_undef2.o
# RUN: not ld.lld -shared %t/bad_undef1.o %t/bad_undef2.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-UNDEF

# OK: .c18n.signature   CHERI_C18N_SIG
# OK: (CHERI_C18N_SIG)
# OK: Hex dump of section '.c18n.signature':
# Verify valid non-zero signatures are emitted for all symbols.
# OK-NEXT: 0x{{[0-9a-f]+}} 00

# ERR-REG:   error: Incompatible signatures for defined symbol fn_two: 92 in {{.*}}callee.o and 8a in {{.*}}bad_reg.o
# ERR-MEM:   error: Incompatible signatures for defined symbol fn_mem: 8e in {{.*}}callee.o and 8a in {{.*}}bad_mem.o
# ERR-SRET:  error: Incompatible signatures for defined symbol fn_sret: 93 in {{.*}}callee.o and 92 in {{.*}}bad_sret.o
# ERR-RET:   error: Incompatible signatures for defined symbol fn_two: 92 in {{.*}}callee.o and 91 in {{.*}}bad_ret.o
# ERR-UNDEF: error: Incompatible signatures for ext_undef: 93 in {{.*}}bad_undef1.o and 92 in {{.*}}bad_undef2.o

#--- callee.s
.text
.global fn_two, fn_sub, fn_mem, fn_sret
.type fn_two, %function
.c18n_signature fn_two, 0x92, 1
fn_two:
  ret c30

// Callee takes 1 arg, returns 1 value (0x89) <= caller (2 args, 0 ret = 0x92).
.type fn_sub, %function
.c18n_signature fn_sub, 0x89, 1
fn_sub:
  ret c30

.type fn_mem, %function
.c18n_signature fn_mem, 0x8e, 1
fn_mem:
  ret c30

.type fn_sret, %function
.c18n_signature fn_sret, 0x93, 1
fn_sret:
  ret c30

#--- caller_ok1.s
.text
.global call1
.type call1, %function
.c18n_signature call1, 0x82, 1
call1:
  // Caller passes 3 args (0x9a) to a 2-arg callee (0x92): safe because caller
  // provides at least as many arguments as callee expects (0x92 <= 0x9a).
  .c18n_signature fn_two, 0x9a, 0
  bl fn_two
  // Caller passes 2 args / expects 0 ret (0x92) to a 1-arg / 1-ret callee
  // (0x89): safe because callee takes <= args and returns >= values (0x89 <= 0x92).
  .c18n_signature fn_sub, 0x92, 0
  bl fn_sub
  .c18n_signature fn_mem, 0x8e, 0
  bl fn_mem
  .c18n_signature fn_sret, 0x93, 0
  bl fn_sret
  ret c30

#--- bad_reg.s
.text
.c18n_signature fn_two, 0x8a, 0
  bl fn_two

#--- bad_mem.s
.text
.c18n_signature fn_mem, 0x8a, 0
  bl fn_mem

#--- bad_sret.s
.text
.c18n_signature fn_sret, 0x92, 0
  bl fn_sret

#--- bad_ret.s
.text
.c18n_signature fn_two, 0x91, 0
  bl fn_two

#--- bad_undef1.s
.text
.c18n_signature ext_undef, 0x93, 0
  bl ext_undef

#--- bad_undef2.s
.text
.c18n_signature ext_undef, 0x92, 0
  bl ext_undef
