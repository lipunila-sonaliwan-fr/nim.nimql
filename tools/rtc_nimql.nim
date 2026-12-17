# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   nimQL - preparation of the C sources of the application runtime (rtcnimql/ folder)
#
#   nim r tools/rtc_nimql.nim [output_folder] [comma-separated targets]
#
# Transpiles src/nimqlapp.nim to C (nim --compileOnly --noMain:on) for each target and
# each variant, then stores the files in rtcnimql/ (same layout as rtc/ in
# wdlexis+):
#   rtcnimql/VERSION, rtcnimql/include/nimbase.h, rtcnimql/compat/darwin/...,
#   rtcnimql/pool/<hash>.c, rtcnimql/<target>-<variant>.txt (options and list of files)
# Targets: linux-x64 macos-arm64 windows-x64 (and linux-arm64 macos-x64 windows-arm64)
# Variants: cli (console, library), gui (wdgui window)

import std/[os, osproc, json, strutils, tables, times]

const
  ToutesCibles = [("linux-x64", "linux", "amd64"), ("macos-arm64", "macosx", "arm64"),
                  ("windows-x64", "windows", "amd64"), ("linux-arm64", "linux", "arm64"),
                  ("macos-x64", "macosx", "amd64"), ("windows-arm64", "windows", "arm64")]
  Variantes = [("cli", ""), ("gui", "-d:nimqlGui")]

proc fnv64(s: string): uint64 =
  result = 0xcbf29ce484222325'u64
  for c in s: result = (result xor uint64(ord(c))) * 0x100000001b3'u64

proc garderCFlag(f: string): bool =
  if f.len == 0: return false
  if f in ["-c", "-w"] or f.startsWith("-O") or f.startsWith("-fmax-errors") or
     f.startsWith("-ferror-limit") or f.startsWith("-I") or f.startsWith("-o"): return false
  f.startsWith("-D") or f.startsWith("-f") or f.startsWith("-m") or f == "-pthread"

proc main() =
  let depot = currentSourcePath().parentDir.parentDir
  let sortie = if paramCount() >= 1: absolutePath(paramStr(1)) else: depot / "rtcnimql"
  let voulues = if paramCount() >= 2: paramStr(2).split(',') else: @["linux-x64", "macos-arm64", "windows-x64"]
  let tmp = getTempDir() / "nimql-rtc"
  let nimExe = findExe("nim")
  if nimExe.len == 0: quit "nim not found in the PATH"
  let nimLib = nimExe.parentDir.parentDir / "lib"
  removeDir(sortie / "pool")
  createDir(sortie / "pool")
  createDir(sortie / "include")
  copyFile(nimLib / "nimbase.h", sortie / "include" / "nimbase.h")
  for compat in [depot / "tools" / "compat", depot / "rtc" / "compat", getEnv("WDLEXIS_RTC") / "compat"]:
    if dirExists(compat):
      removeDir(sortie / "compat")
      copyDir(compat, sortie / "compat")
      break
  var pool = initTable[string, string]()
  var total, uniques = 0
  for (cible, os, cpu) in ToutesCibles:
    if cible notin voulues: continue
    for (vnom, vdef) in Variantes:
      let cache = tmp / (cible & "-" & vnom)
      removeDir(cache)
      let cmd = quoteShellCommand(@[nimExe, "c", "-d:release", "--hints:off", "--warnings:off",
        "--noMain:on", "--compileOnly", "--os:" & os, "--cpu:" & cpu, "--nimcache:" & cache] &
        (if vdef.len > 0: @[vdef] else: @[]) & @[depot / "src" / "nimqlapp.nim"])
      echo "• ", cible, " ", vnom
      let (sortieCmd, code) = execCmdEx(cmd)
      if code != 0:
        echo sortieCmd
        quit "transpilation failed: " & cible & " " & vnom
      let j = parseFile(cache / "nimqlapp.json")
      var cflags: seq[string]
      var lignes: seq[string]
      for item in j["compile"]:
        let src = item[0].getStr
        for f in item[1].getStr.splitWhitespace:
          if garderCFlag(f) and f notin cflags: cflags.add f
        let data = readFile(src)
        var cle = toHex(fnv64(data)).toLowerAscii & toHex(data.len, 6).toLowerAscii
        var n = 0
        while pool.hasKey(cle) and pool[cle] != data:
          inc n
          cle = cle[0 ..< 22] & "-" & $n
        if not pool.hasKey(cle):
          pool[cle] = data
          writeFile(sortie / "pool" / cle & ".c", data)
          inc uniques
        inc total
        lignes.add cle & " " & extractFilename(src)
      var ldflags: seq[string]
      let lien = j["linkcmd"].getStr.splitWhitespace
      var i = 0
      while i < lien.len:
        let f = lien[i]
        if f == "-framework" and i + 1 < lien.len:
          if lien[i + 1] != "Security": ldflags.add f & " " & lien[i + 1]
          inc i
        elif f.startsWith("-l") and f != "-lpthread": ldflags.add f
        elif f == "-pthread": ldflags.add f
        inc i
      writeFile(sortie / (cible & "-" & vnom & ".txt"),
        "# nimql rtc " & cible & " " & vnom & "\n" & "cflags: " & cflags.join(" ") & "\n" &
        "ldflags: " & ldflags.join(" ") & "\n" & lignes.join("\n") & "\n")
  let (nv, _) = execCmdEx(quoteShellCommand([nimExe, "-v"]))
  writeFile(sortie / "VERSION", "nimQL runtime C (rtcnimql)\nnim: " & nv.splitLines()[0] & "\ndate: " &
            now().format("yyyy-MM-dd HH:mm") & "\nfichiers: " & $total & " (" & $uniques & " distincts)\n")
  echo "rtcnimql: ", total, " files, ", uniques, " distinct -> ", sortie

main()
