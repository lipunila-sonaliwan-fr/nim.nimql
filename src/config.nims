# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
switch("path", "../../src")
switch("threads", "on")
switch("mm", "atomicArc")
# C allocator (thread-safe): wdgui runs each event handler on
# its own thread, and the shared interpreter frees there values allocated by
# other (already finished) threads. With Nim's allocator, this ended up
# crashing (SIGSEGV in addToSharedFreeList) under a burst of events.
switch("define", "useMalloc")
switch("define", "sdlttf")
switch("define", "ssl")          # HTTPS and TLS (OpenSSL loaded at run time).
switch("stackTrace", "on")
# With stackTrace, Nim abruptly stops the process (quit) beyond 2000 nested
# calls: a Lexis+ recursion of about 200 levels (about ten Nim calls per
# level) would have killed the IDE. Lexis+ has its own guards (200 levels, stack
# budget: lexis/interp.nim) that raise a catchable Lexis+ error; Nim's guard
# is pushed to the maximum (int16).
switch("define", "nimCallDepthLimit=32000")

# Icon and version information of the Windows executables (nimql, nimqlrt, nimqlgen;
# wdlexis+, wdlexisrt, wdlexisgen): precompiled resources in COFF object format, produced by
# "nimble icons" from src/ressources/nimql.ico. Accepted as is
# by MinGW (ld), Zig, clang (lld) and MSVC (link), including when cross-compiling.
when defined(windows):
  block:
    let exe = projectName()
    let cpu = when defined(amd64): "amd64" elif defined(arm64): "arm64" else: ""
    let res = thisDir() & "/ressources/windows/" & exe & "-" & cpu & ".o"
    if exe in ["nimqlide", "nimqlrt", "nimqlgen", "wdlexis", "wdlexisrt", "wdlexisgen"] and cpu.len > 0 and fileExists(res):
      switch("passL", "\"" & res & "\"")
