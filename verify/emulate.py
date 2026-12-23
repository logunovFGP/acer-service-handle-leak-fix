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


def launch(path, failing=None):
    """Run AcerCentralService's function that starts a program as the user. Return the handles it opened but did not close."""
    cpu, names = load(path)
    info, opened, closed = 0x20001000, {}, []
    cpu.reg_write(UC_X86_REG_RSP, STACK - 8)
    cpu.mem_write(STACK - 8, struct.pack("<Q", STUBS + 0xF000))  # return address
    cpu.reg_write(UC_X86_REG_RCX, 0x20002000)
    cpu.reg_write(UC_X86_REG_R8, info)
    cpu.mem_write(0x1400175D0, b"\x31\xc0\xc3")  # the name comparison always says: this is winlogon.exe

    def new_handle(kind):
        opened[0x100 + 4 * len(opened)] = kind
        return 0x100 + 4 * (len(opened) - 1)

    def on_call(cpu, address, size, _):
        if address not in names:
            return
        name, stack = names[address], cpu.reg_read(UC_X86_REG_RSP)
        assert stack % 16 == 8, f"{name}: stack not aligned"
        rcx, rdx, r8 = (cpu.reg_read(r) for r in (UC_X86_REG_RCX, UC_X86_REG_RDX, UC_X86_REG_R8))
        argument = lambda n: struct.unpack("<Q", cpu.mem_read(stack + 8 * n, 8))[0]
        put = lambda where, *values: cpu.mem_write(where, struct.pack(f"<{len(values)}Q", *values))
        result = 0 if name == failing else 1
        if name == "CloseHandle":
            assert rcx in opened, f"closes {rcx:#x}, which is not an open handle"
            assert rcx not in closed, f"closes the {opened[rcx]} twice"
            closed.append(rcx)
        elif name == "CreateToolhelp32Snapshot":
            result = new_handle("snapshot") if result else 0xFFFFFFFFFFFFFFFF
            assert (rcx, rdx) == (2, 0), "wrong snapshot arguments"
        elif name == "OpenProcess":
            result = new_handle("winlogon process") if result else 0
        elif result and name == "WTSQueryUserToken":
            put(rdx, new_handle("user token"))
        elif result and name == "OpenProcessToken":
            assert rcx not in closed, "uses a closed handle"
            if rcx in opened:
                put(r8, new_handle("winlogon token"))
            else:
                result = 0
        elif result and name == "DuplicateTokenEx":
            assert rcx not in closed, "uses a closed handle"
            put(argument(6), new_handle("new token"))
        elif result and name == "Process32FirstW":
            cpu.mem_write(rdx + 8, struct.pack("<I", 0x42))  # process ID
        elif result and name == "ProcessIdToSessionId":
            cpu.mem_write(rdx, struct.pack("<I", 1))
        elif result and name == "CreateEnvironmentBlock":
            assert rdx not in closed, "uses a closed handle"
        elif result and name == "CreateProcessAsUserW":
            assert rcx not in closed, "uses a closed handle"
            assert argument(11) == info
            put(info, new_handle("started process"), new_handle("started thread"))
        cpu.reg_write(UC_X86_REG_RAX, result)
        for register in VOLATILE:
            cpu.reg_write(register, 0xDEAD)

    kept = {r: 0x7000 + r for r in (UC_X86_REG_RBX, UC_X86_REG_RSI, UC_X86_REG_RDI, UC_X86_REG_R12, UC_X86_REG_R14, UC_X86_REG_R15)}
    for register, value in kept.items():
        cpu.reg_write(register, value)
    cpu.hook_add(UC_HOOK_CODE, on_call, begin=STUBS, end=STUBS + 0x10000)
    cpu.emu_start(0x140006080, STUBS + 0xF000, count=20000)
    assert cpu.reg_read(UC_X86_REG_RIP) == STUBS + 0xF000, "did not return"
    assert cpu.reg_read(UC_X86_REG_RSP) == STACK, "stack differs"
    assert all(cpu.reg_read(r) == v for r, v in kept.items()), "a saved register differs"
    return cpu.reg_read(UC_X86_REG_RAX), [kind for handle, kind in opened.items() if handle not in closed]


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

if original.lower().endswith("acercentralservice.exe"):
    CALLS = (None, "WTSQueryUserToken", "CreateEnvironmentBlock", "CreateToolhelp32Snapshot", "OpenProcess",
             "OpenProcessToken", "DuplicateTokenEx", "CreateProcessAsUserW")
    for failing in CALLS:
        (result, before), (patched_result, after) = launch(original, failing), launch(patched, failing)
        assert result == patched_result, "different result"
        assert set(after) <= set(before), "leaks something new"
        assert "user token" not in after
        if failing is None:
            assert (result, before) == (1, ["user token", "started process", "started thread"]), before
            assert after == [], after
        print(f"start a program, {failing or 'nothing'} fails: original leaks {before}, patched leaks {after}")
