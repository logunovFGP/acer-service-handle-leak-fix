"""Run the changed code in an emulator with fake Windows calls and compare the original file with the patched one.

    uv run --with pefile --with unicorn verify/emulate.py original.exe patched.exe
"""
import struct
import sys

import pefile
from unicorn import UC_ARCH_X86, UC_HOOK_CODE, UC_MODE_64, Uc
from unicorn.x86_const import *

STACK, STUBS = 0x20008000, 0x30000000
VOLATILE = (UC_X86_REG_RCX, UC_X86_REG_RDX, UC_X86_REG_R8, UC_X86_REG_R9, UC_X86_REG_R10, UC_X86_REG_R11)


def load(path):
    pe = pefile.PE(path)
    base, image = pe.OPTIONAL_HEADER.ImageBase, bytes(pe.get_memory_mapped_image())
    cpu, names = Uc(UC_ARCH_X86, UC_MODE_64), {}
    cpu.mem_map(base, len(image) + 0xFFFF & ~0xFFF)
    cpu.mem_write(base, image)
    cpu.mem_map(0x20000000, 0x10000)
    cpu.mem_map(STUBS, 0x10000)
    cpu.mem_write(STUBS, b"\xc3" * 0x10000)  # every fake Windows call returns at once
    for n, item in enumerate(i for dll in pe.DIRECTORY_ENTRY_IMPORT for i in dll.imports):
        names[STUBS + n * 16] = (item.name or b"?").decode()
        cpu.mem_write(item.address, struct.pack("<Q", STUBS + n * 16))
    return cpu, names


def run(cpu, names, start, stop, result):
    calls = []

    def on_call(cpu, address, size, _):
        if address not in names:
            return
        calls.append((names[address], cpu.reg_read(UC_X86_REG_RCX), cpu.reg_read(UC_X86_REG_RSP) % 16))
        cpu.reg_write(UC_X86_REG_RAX, result(names[address]))
        for register in VOLATILE:  # a real call may destroy these
            cpu.reg_write(register, 0xDEAD)

    hook = cpu.hook_add(UC_HOOK_CODE, on_call, begin=STUBS, end=STUBS + 0x10000)
    cpu.emu_start(start, stop, count=5000)
    cpu.hook_del(hook)
    return calls


SITES = {
    "acersystemcentralservice.exe": [(0x140007514, UC_X86_REG_RBX), (0x1400079C1, UC_X86_REG_RDI)],
    "acercentralservice.exe": [(0x140007274, UC_X86_REG_RBX), (0x1400075A1, UC_X86_REG_RBX), (0x1400079B4, UC_X86_REG_RBX)],
}
original, patched = sys.argv[1:3]
for address, handle_register in next(v for k, v in SITES.items() if original.lower().endswith(k)):
    seen = []
    for path in (original, patched):
        cpu, names = load(path)
        cpu.reg_write(UC_X86_REG_RSP, STACK)
        cpu.reg_write(handle_register, 0x1234)
        calls = run(cpu, names, address, address + 6, lambda name: 1)
        seen.append((calls, cpu.reg_read(handle_register), cpu.reg_read(UC_X86_REG_RSP)))
    assert seen[0][0] == [], "the original must not close anything here"
    assert seen[1][0] == [("CloseHandle", 0x1234, 8)], seen[1][0]
    assert seen[0][1:] == seen[1][1:], "register or stack differs"
    print(f"{address:#x}: original closes nothing, patched closes the handle once")
