# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   nimQL - command-line application generation.
#
#   nimqlgen <project_folder> [--type=console|gui|library]
#                  [--targets=linux-x64,macos-arm64,windows-x64] [--main=main.pl]
#                  [--goal=main] [--archive] [--libs]
#
#   Toolchain: zig/ and rtcnimql/ next to the executable (or variables WDLEXIS_ZIG, NIMQL_RTC).
#   The former French option names (--cibles, --principal, --but, --bibliotheques,
#   --type=graphique|bibliotheque) are still accepted.

import std/[os, strutils]
import nimql/generation
import ide/toolchain

proc usage() =
  echo "nimqlgen <project_folder> [--type=console|gui|library]"
  echo "               [--targets=linux-x64,macos-arm64,windows-x64] [--main=file.pl]"
  echo "               [--goal=main] [--archive] [--libs]"

proc valeur(a, prefixe: string): string = a[prefixe.len .. ^1]

proc main(): int =
  var dossier = ""
  var o = OptionsGeneration(typ: taConsole)
  var principal, but = ""
  var cibles: seq[Target]
  for a in commandLineParams():
    if a.startsWith("--type="):
      case a.valeur("--type=")
      of "console": o.typ = taConsole
      of "gui", "graphique": o.typ = taGraphique
      of "library", "bibliotheque", "bibliothèque": o.typ = taBibliotheque
      else:
        echo "unknown type: ", a.valeur("--type=")
        return 2
    elif a.startsWith("--targets=") or a.startsWith("--cibles="):
      for c in a[a.find('=') + 1 .. ^1].split(','):
        var ok = false
        for t in Target:
          if $t == c.strip:
            cibles.add t
            ok = true
        if not ok:
          echo "unknown target: ", c
          return 2
    elif a.startsWith("--main="): principal = a.valeur("--main=")
    elif a.startsWith("--principal="): principal = a.valeur("--principal=")
    elif a.startsWith("--goal="): but = a.valeur("--goal=")
    elif a.startsWith("--but="): but = a.valeur("--but=")
    elif a == "--archive": o.archive = true
    elif a in ["--libs", "--bibliotheques"]: o.bibliotheques = true
    elif a in ["-h", "--help"]:
      usage()
      return 0
    else: dossier = a
  if dossier.len == 0 or not dirExists(dossier):
    usage()
    return 2
  o.cibles = if cibles.len > 0: cibles else: @[hostTarget()]
  let p = analyserProjet(dossier, principal, but)
  let ok = generer(p, o, getAppDir(), proc (k: LogKind, s: string) =
    let prefixe = case k
      of lgStep: "== "
      of lgError: "ERROR: "
      of lgWarning: "(!) "
      of lgDone, lgFinal: "-> "
      else: "   "
    echo prefixe, s)
  if ok: 0 else: 1

quit(main())
