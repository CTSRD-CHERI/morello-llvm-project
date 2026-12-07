# REQUIRES: aarch64
# RUN: llvm-mc -triple=aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap -filetype=obj %s -o %t.o
# RUN: ld.lld -shared --cheri-codeptr-relocs %t.o -o %t.so
# RUN: llvm-readelf -S -r --dyn-syms -x .c18n.signature %t.so | FileCheck %s

# Verify:
# 1. .dynsym has 3 entries (0: null, 1: ptr1, 2: ptr2).
# 2. .c18n.signature has 4 entries (0..2 matching .dynsym, plus index 3 = 0x91 for local_fn).
# 3. Both relative relocations to local_fn embed deduplicated index 0x3 in r_sym,
#    and llvm-readelf displays them without failing on out-of-range r_sym.

# CHECK: .dynsym           DYNSYM {{.*}} 000048
# CHECK: .c18n.signature   CHERI_C18N_SIG {{.*}} 000004

# CHECK:      00000003{{[0-9a-f]+}} R_MORELLO_FUNC_RELATIVE 0000000000000000 <null>
# CHECK-NEXT: 00000003{{[0-9a-f]+}} R_MORELLO_FUNC_RELATIVE 0000000000000000 <null>

# CHECK:      Hex dump of section '.c18n.signature':
# CHECK-NEXT: 0x{{[0-9a-f]+}} 00000091

.text
.type local_fn, %function
.c18n_signature local_fn, 0x91, 1
local_fn:
  ret c30
.size local_fn, .-local_fn

.data
.global ptr1, ptr2
.p2align 4
ptr1:
  .chericap local_fn
.size ptr1, 16
ptr2:
  .chericap local_fn
.size ptr2, 16
