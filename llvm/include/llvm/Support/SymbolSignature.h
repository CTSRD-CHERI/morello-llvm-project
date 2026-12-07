//===- llvm/Support/SymbolSignature.h - Encoding function signatures --*- C++ //
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains a representation that encodes function signatures usable
// at runtime by the compartmentalising dynamic linker (c18n).
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_SUPPORT_SYMBOLSIGNATURE_H
#define LLVM_SUPPORT_SYMBOLSIGNATURE_H

#include <algorithm>
#include <cstdint>

namespace llvm {

struct SymbolSignature {
  enum RetArgs : uint8_t {
    RET_TWO = 0b00,
    RET_ONE = 0b01,
    RET_NONE = 0b10,
    RET_INDIRECT = 0b11,
  };

  static constexpr uint8_t ValidShift = 7;
  static constexpr uint8_t RegArgsShift = 3;
  static constexpr uint8_t MemArgsShift = 2;
  static constexpr uint8_t RetArgsMask = 0b11;
  static constexpr uint8_t MemArgsMask = 0b1;
  static constexpr uint8_t RegArgsMask = 0b1111;
  static constexpr unsigned MaxRegArgs = 8;

  unsigned char ret_args : 2;
  unsigned char mem_args : 1;
  unsigned char reg_args : 4;
  unsigned char valid : 1;

  static RetArgs retArgsFromCount(unsigned NumRetRegs) {
    return static_cast<RetArgs>(RET_NONE - std::min(NumRetRegs, 2u));
  }

  static SymbolSignature fromInt(uint8_t Raw) {
    SymbolSignature Sig{};
    Sig.valid = (Raw >> ValidShift) & 1u;
    Sig.reg_args = (Raw >> RegArgsShift) & RegArgsMask;
    Sig.mem_args = (Raw >> MemArgsShift) & MemArgsMask;
    Sig.ret_args = Raw & RetArgsMask;
    return Sig;
  }

  uint8_t toInt() const {
    return (valid << ValidShift) | (reg_args << RegArgsShift) |
           (mem_args << MemArgsShift) | ret_args;
  }

  // For all signatures A and B, A <= B iff it is safe to cast a function with
  // signature A to a function with signature B. More precisely, A takes equal
  // or fewer arguments than B and A returns equal or more values than B. A
  // signature with an indirect return value cannot be cast to one without, nor
  // vice versa. An invalid signature cannot be cast to any valid signature.
  bool leq(const SymbolSignature &other) const {
    if (!other.valid)
      return true;
    return valid &&
        reg_args <= other.reg_args &&
        mem_args <= other.mem_args &&
        (other.ret_args == RET_INDIRECT ?
            ret_args == RET_INDIRECT :
            ret_args <= other.ret_args);
  }

  // Compute the infimum with the other signature.
  bool meet(const SymbolSignature &other) {
    if (!valid)
      *this = other;
    else if (other.valid) {
      if ((ret_args == RET_INDIRECT) != (other.ret_args == RET_INDIRECT))
        return false;
      ret_args = std::min(ret_args, other.ret_args);
      mem_args = std::min(mem_args, other.mem_args);
      reg_args = std::min(reg_args, other.reg_args);
    }
    return true;
  }
};

} // End llvm namespace

#endif
