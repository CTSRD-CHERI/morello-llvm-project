// RUN: split-file %s %t
// RUN: llvm-mc -triple aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap \
// RUN:   -filetype=asm %t/ok.s | FileCheck %s --check-prefix=ASM
// RUN: llvm-mc -triple aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap \
// RUN:   -filetype=obj %t/ok.s -o %t/ok.o
// RUN: llvm-readelf -S -s -x .c18n.signature %t/ok.o | FileCheck %s --check-prefix=OBJ
// RUN: not llvm-mc -triple aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap \
// RUN:   -filetype=obj %t/err-incompat.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-INCOMPAT
// RUN: not llvm-mc -triple aarch64-none-elf -mattr=+morello,+c64 -target-abi purecap \
// RUN:   -filetype=obj %t/err-syntax.s -o /dev/null 2>&1 | FileCheck %s --check-prefix=ERR-SYNTAX

//--- ok.s
// ASM: .c18n_signature def_fn, 0x91, 1
// ASM: .c18n_signature ext_meet, 0x9a, 0
// ASM: .c18n_signature ext_meet, 0x92, 0
// ASM: .c18n_signature def_fn, 0x8a, 0

// OBJ: .c18n.signature   CHERI_C18N_SIG
// Verify symbol indices match .c18n.signature bytes:
//   0: null (00), 1: $c.0 (00), 2: $d.1 (00),
//   3: def_fn (91, callee wins over caller 8a), 4: ext_meet (meet(9a, 92) = 92)
// OBJ:      Symbol table '.symtab' contains 5 entries:
// OBJ:      3: {{.*}} def_fn
// OBJ:      4: {{.*}} ext_meet
// OBJ:      Hex dump of section '.c18n.signature':
// OBJ-NEXT: 0x00000000 00000091 92
.text
.global def_fn
.type def_fn, %function
.c18n_signature def_fn, 0x91, 1
def_fn:
  bl ext_meet
  ret c30

// Multiple caller signatures are combined with meet(0x9a, 0x92) = 0x92.
.c18n_signature ext_meet, 0x9a, 0
.c18n_signature ext_meet, 0x92, 0

// Caller signature on an already-defined callee is ignored.
.c18n_signature def_fn, 0x8a, 0

//--- err-incompat.s
// ERR-INCOMPAT: error: Incompatible signatures for ext_bad: 93 (caller) and 92 (caller)
.text
.c18n_signature ext_bad, 0x93, 0
.c18n_signature ext_bad, 0x92, 0

//--- err-syntax.s
// ERR-SYNTAX: error: expected integer signature value
.text
.c18n_signature foo, bad, 0
