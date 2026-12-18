# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
import std/algorithm
version       = "1.0.2"
author        = "jean-marc \"jihem\" quere"
description   = "nimQL: multithreaded Prolog in Nim (IDE, console, LSP, databases, FFI, generation with Zig)"
license       = "CC BY-NC-SA 4.0"
bin           = @[]
requires      "nim >= 2.2.4"

# Executables produced at the root of the repository:
#   nimql      IDE (editor, CSD, debugger, reference, generation)
#   nimqlrt    console (REPL, --lsp, --doc, --tests)
#   nimqlgen   command-line application generation
# Running: the IDE and GUI applications look for ttf/ and linOS / macOS / winOS
# (SDL3...) next to the executable or in WDGUI_PATH; generation needs zig/ and rtcnimql/
# (see the "distribution" and "rtc" tasks).

proc zigExe(): string =
  let os = when defined(windows): "windows"
           elif defined(macosx): "macos"
           else: "linux"
  let cpu = if hostCPU == "arm64": "arm64" else: "x64"
  let exe = "zig/" & os & "-" & cpu & "/zig" & (when defined(windows): ".exe" else: "")
  if fileExists(exe): exe else: "zig"

proc exe(n: string): string =
  when defined(windows): n & ".exe" else: n

proc buildConsole() =
  when defined(windows):
    exec "nim c -d:release -o:nimqlrt src/nimqlrt.nim"
  else:
    exec "nim c -d:release -d:useLinenoise -o:nimqlrt src/nimqlrt.nim"

proc buildIde() =
  when defined(windows):
    exec "nim c --app:gui -d:release -d:sdlttf -d:nimqlPublication -o:nimql src/nimqlide.nim"
  else:
    exec "nim c -d:release -d:sdlttf -d:nimqlPublication -o:nimql src/nimqlide.nim"

proc buildGenerator() =
  exec "nim c -d:release -o:nimqlgen src/nimqlgen.nim"

task console, "Builds the nimqlrt console (REPL, LSP, documentation, tests)":
  buildConsole()

task ide, "Builds the nimql IDE":
  buildIde()

task generator, "Builds the nimqlgen generation tool":
  buildGenerator()

task all, "Builds the three executables":
  buildConsole()
  buildIde()
  buildGenerator()

task rtc, "C runtime of the generated applications (rtcnimql/ folder: linux-x64, macos-arm64, windows-x64)":
  exec "nim r --hints:off tools/rtc_nimql.nim rtcnimql linux-x64,macos-arm64,windows-x64"

task test, "Conformance tests (tests.txt) and extra tests (modules, threads, DCG...)":
  if not fileExists(exe("nimqlrt")): buildConsole()
  # tests.txt: 202 / 204 expected (yall lambdas follow SWI-Prolog, see OVERVIEW.md)
  withDir "src/nimql/tests":
    for f in ["tests.txt", "extra.txt"]:
      echo "== ", f
      try: exec "../../../" & exe("nimqlrt") & " --tests " & f
      except OSError: discard

task examples, "Runs the examples (src/nimql/examples/*/main.pl, goal main)":
  if not fileExists(exe("nimqlrt")): buildConsole()
  var dirs: seq[string]
  for d in listDirs("src/nimql/examples"): dirs.add d
  dirs.sort()
  for d in dirs:
    if not fileExists(d & "/main.pl"): continue
    echo "== ", d.substr(d.rfind({'/', '\\'}) + 1)
    withDir d:
      try: exec "../../../../" & exe("nimqlrt") & " main.pl -g main"
      except OSError: echo "   (failed)"

task docs, "Regenerates the markdown documentation of the packages (src/nimql/doc)":
  if not fileExists(exe("nimqlrt")): buildConsole()
  exec "./" & exe("nimqlrt") & " --doc src/nimql/doc"

task atoms, "Regenerates src/nimql/knownatoms.nim (A\"...\" atoms of the sources) with nimqlrt":
  # an out-of-date table does not prevent building nimqlrt (unknown atoms are interned at run time)
  if not fileExists(exe("nimqlrt")): buildConsole()
  exec "./" & exe("nimqlrt") & " tools/atoms_nimql.pl -g main -- src/nimql"

task cpackage, "Builds the native package example (examples/17_c_package/mathx.c) with Zig":
  let ext = when defined(windows): ".dll" elif defined(macosx): ".dylib" else: ".so"
  exec zigExe() & " cc -shared -O2 -fPIC -Isrc/nimql/include -o src/nimql/examples/17_c_package/mathx" & ext &
       " src/nimql/examples/17_c_package/mathx.c"

# --- Windows icon and version information ---------------------------------------------------
# Resources (icon src/ressources/nimql.ico + VERSIONINFO) compiled by "zig rc" into COFF objects
# src/ressources/windows/<program>-<cpu>.o, linked by src/config.nims when building for Windows
# (MinGW, Zig, clang and MSVC accept them, cross-compilation included). The objects are kept in
# the repository: rebuild them only after changing the icon or the version.

proc rcText(file, description: string): string =
  let v = version.split('.')
  var n = @["0", "0", "0", "0"]
  for i in 0 ..< min(4, v.len): n[i] = v[i]
  let nums = n.join(",")
  result = "1 ICON \"../nimql.ico\"\n" &
    "1 VERSIONINFO\n FILEVERSION " & nums & "\n PRODUCTVERSION " & nums & "\n" &
    " FILEOS 0x40004\n FILETYPE 0x1\nBEGIN\n" &
    "  BLOCK \"StringFileInfo\"\n  BEGIN\n    BLOCK \"040904B0\"\n    BEGIN\n" &
    "      VALUE \"CompanyName\", \"Jean-Marc QUERE\"\n" &
    "      VALUE \"FileDescription\", \"" & description & "\"\n" &
    "      VALUE \"FileVersion\", \"" & version & "\"\n" &
    "      VALUE \"ProductName\", \"nimQL\"\n" &
    "      VALUE \"ProductVersion\", \"" & version & "\"\n" &
    "      VALUE \"LegalCopyright\", \"CC BY-NC-SA 4.0\"\n" &
    "      VALUE \"OriginalFilename\", \"" & file & ".exe\"\n" &
    "    END\n  END\n  BLOCK \"VarFileInfo\"\n  BEGIN\n    VALUE \"Translation\", 0x409, 1200\n  END\nEND\n"

task icons, "Windows: icon and version resources of nimql.exe, nimqlrt.exe, nimqlgen.exe (zig rc)":
  let dir = "src/ressources/windows"
  mkDir(dir)
  # project name (src/<project>.nim) -> executable name, description
  for (project, file, description) in [("nimqlide", "nimql", "nimQL IDE"),
                                       ("nimqlrt", "nimqlrt", "nimQL console"),
                                       ("nimqlgen", "nimqlgen", "nimQL application generator")]:
    let rc = dir & "/" & project & ".rc"
    writeFile(rc, rcText(file, description))
    for (cpu, target) in [("amd64", "x86_64"), ("arm64", "aarch64")]:
      exec zigExe() & " rc /:no-preprocess /:output-format coff /:target " & target & " " &
           rc & " " & dir & "/" & project & "-" & cpu & ".o"
    rmFile(rc)
  echo "-> ", dir

# --- macOS application bundle -----------------------------------------------------------------
#   nimble app   ->   nimql.app/
#     Contents/Info.plist
#     Contents/MacOS/nimql                  the IDE
#     Contents/Resources/nimql.icns         icon (src/ressources/nimql.icns)
#     Contents/Resources/LICENSE.md, licenses.7z, ttf.7z, nimqlgen
#     Contents/Resources/linOS, macOS, winOS, rtcnimql, tools, zig
# The IDE finds the fonts (ttf.7z) and SDL3 (macOS/) in ../Resources, and the generation
# toolchain (zig/, rtcnimql/) in Contents/Resources (see chainRoot in src/ide/toolchain.nim).
# licenses.7z and ttf.7z are taken from the root of the repository, otherwise from the wdlexis+
# distribution named by WDLEXIS (LICENCES.7z / ttf.7z).

const appName = "nimql"
const bundleId = "fr.sonaliwan.nimql"

proc infoPlist(): string =
  """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>nimQL</string>
  <key>CFBundleDisplayName</key><string>nimQL</string>
  <key>CFBundleExecutable</key><string>""" & appName & """</string>
  <key>CFBundleIdentifier</key><string>""" & bundleId & """</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>""" & version & """</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleIconFile</key><string>""" & appName & """.icns</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>nimQL connects to servers on your local network (databases, services).</string>
  <key>NSCameraUsageDescription</key><string>nimQL uses the camera (vision, hand tracking, gestures).</string>
  <key>NSMicrophoneUsageDescription</key><string>nimQL uses the microphone (audio recording and recognition).</string>
</dict>
</plist>
"""

proc firstExisting(names: openArray[string]): string =
  for n in names:
    if n.len > 0 and (fileExists(n) or dirExists(n)): return n
  ""

task app, "macOS: builds the nimql.app bundle (IDE, nimqlgen and toolchain in Contents/Resources)":
  when not defined(macosx):
    echo "warning: nimql.app is meant to be built on macOS (the executables are those of this system)"
  let app = appName & ".app"
  let contents = app & "/Contents"
  let res = contents & "/Resources"
  if dirExists(app): rmDir(app)
  mkDir(contents & "/MacOS")
  mkDir(res)
  # executables: the IDE in MacOS/, nimqlgen in Resources/ (next to zig/ and rtcnimql/)
  exec "nim c -d:release -d:sdlttf -d:nimqlPublication -o:" & contents & "/MacOS/" & appName & " src/nimqlide.nim"
  exec "nim c -d:release -o:" & res & "/nimqlgen src/nimqlgen.nim"
  writeFile(contents & "/Info.plist", infoPlist())
  writeFile(contents & "/PkgInfo", "APPL????")
  cpFile("src/ressources/nimql.icns", res & "/" & appName & ".icns")
  cpFile("LICENSE.md", res & "/LICENSE.md")
  let wd = "."
  # archives: licenses.7z and ttf.7z
  let lic = firstExisting(["licenses.7z", "LICENCES.7z",
                           (if wd.len > 0: wd & "/licenses.7z" else: ""),
                           (if wd.len > 0: wd & "/LICENCES.7z" else: "")])
  if lic.len > 0: cpFile(lic, res & "/licenses.7z")
  else: echo "warning: licenses.7z not found (root of the repository or WDLEXIS)"
  let ttf = firstExisting(["ttf.7z", (if wd.len > 0: wd & "/ttf.7z" else: "")])
  if ttf.len > 0: cpFile(ttf, res & "/ttf.7z")
  elif dirExists("ttf"):
    cpDir("ttf", res & "/ttf")
    echo "note: ttf.7z not found, ttf/ folder copied instead"
  else: echo "warning: ttf.7z not found (root of the repository or WDLEXIS)"
  # folders
  if not dirExists("rtcnimql"): echo "note: rtcnimql/ missing: run \"nimble rtc\" first"
  for d in ["linOS", "macOS", "winOS", "rtcnimql", "tools", "zig"]:
    let src = firstExisting([d, (if wd.len > 0: wd & "/" & d else: "")])
    if src.len > 0:
      echo "copying ", d, "/"
      cpDir(src, res & "/" & d)
    else: echo "warning: ", d, "/ not found"
  # quarantine attributes and ad-hoc signature (local use; a Developer ID is needed to distribute)
  when defined(macosx):
    exec "xattr -cr " & app
    try: exec "codesign --force --sign - " & app
    except OSError: echo "warning: ad-hoc signature failed"
  echo "-> ", app
