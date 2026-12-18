# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   nimQL - console executable: interactive top level (REPL), running files,
#   conformance tests, language server (LSP) and documentation generation.
#
#   nimqlrt                          interactive top level
#   nimqlrt f1.pl f2.pl ...          loads the files then the interactive top level
#   nimqlrt f.pl -g goal [-t halt]   loads, runs the goal, then ends (or REPL)
#   nimqlrt --tests tests.txt        conformance tests (query TAB expected answer)
#   nimqlrt --lsp                    language server on standard input/output
#   nimqlrt --doc directory          markdown documentation of the packages
#   nimqlrt --version

import std/[os, strutils, terminal, rdstdin, times, atomics, tables]
import nimql/[interpreter, documentation, packages, lsp, terms, knownatoms]

proc usage() =
  echo "nimQL ", versionNimQL, " - Prolog interpreter (Nim, multithreaded, modules)"
  echo ""
  echo "  nimqlrt [files.pl...] [-g goal] [-t halt] [-l package] [-- arguments]"
  echo "  nimqlrt --tests tests.txt"
  echo "  nimqlrt --lsp"
  echo "  nimqlrt --doc directory"
  echo "  nimqlrt --version"

var interpreteCourant: Interprete

proc surInterruption() {.noconv.} =
  if interpreteCourant != nil: interpreteCourant.m.arret.store(true)

proc lireRequete(invite: string, fini: var bool): string =
  ## reads lines up to an end dot
  var texte = ""
  var p = invite
  while true:
    var ligne: string
    var ok: bool
    if isatty(stdin):
      ok = readLineFromStdin(p, ligne)
    else:
      ok = stdin.readLine(ligne)
    if not ok:
      fini = true
      return texte
    texte.add ligne & "\n"
    let s = texte.strip
    if s.len == 0:
      texte = ""
      continue
    if s.endsWith(".") and not s.endsWith(".."):
      return s
    p = "|    "

proc repl(I: Interprete) =
  if isatty(stdout):
    echo "nimQL ", versionNimQL, " - \"halt.\" to exit, \";\" for the next solution."
  while true:
    var fini = false
    let q = lireRequete("?- ", fini)
    if fini and q.strip.len == 0: break
    I.m.sortie.col = 0              # the Enter of the user brought the cursor back to column 0
    var R: Requete
    try:
      R = I.preparer(q)
    except ErreurSyntaxe as e:
      echo "Syntax error: ", e.msg
      continue
    try:
      var encore = true
      while encore:
        let ok = R.suivante()
        I.m.sortie.vider()
        if I.m.sortie.col != 0:       # the goal wrote without a final newline
          echo ""
          I.m.sortie.col = 0
        if not ok:
          echo "false."
          break
        let rep = R.reponse()
        if not R.encore():
          echo rep, "."
          break
        if not isatty(stdin):
          echo rep, "."
          R.fermer()
          break
        stdout.write rep, " "
        stdout.flushFile
        var ligne: string
        if not stdin.readLine(ligne): ligne = ""
        I.m.sortie.col = 0
        if ligne.strip.startsWith(";") or ligne.strip == "n" or ligne.strip == " ":
          echo ";"
        else:
          echo "."
          R.fermer()
          encore = false
    except PrologError as e:
      I.m.sortie.vider()
      echo "ERROR: ", I.m.messageErreur(e.ball)
    except Interrompu:
      echo "% interrupted"
    except Halt as e:
      quit(e.code)
    except CatchableError as e:
      echo "Internal ERROR: ", e.msg
    I.m.sortie.vider()

proc executerBut(I: Interprete, but: string): int =
  try:
    let R = I.preparer(but)
    if R.suivante():
      R.fermer()
      return 0
    stderr.writeLine "Warning: goal failed: ", but
    return 1
  except PrologError as e:
    stderr.writeLine "ERROR: ", I.m.messageErreur(e.ball)
    return 2
  except ErreurSyntaxe as e:
    stderr.writeLine "Syntax error in the goal: ", e.msg
    return 2
  except Halt as e:
    return e.code

proc testsConformite(chemin: string): int =
  let I = nouvelInterprete()
  I.charger(":- dynamic counter/1. :- op(700, xfx, ===). :- op(200, xfy, ^^).")
  var n, ok = 0
  for ligne in readFile(chemin).splitLines:
    if ligne.strip == "" or ligne.startsWith("%"): continue
    let parts = ligne.split('\t')
    let q = parts[0]
    let attendu = if parts.len > 1: parts[1] else: ""
    var obtenu = ""
    try: obtenu = I.une(q)
    except PrologError as e: obtenu = "error " & I.m.texteQ(e.ball)
    except ErreurSyntaxe as e: obtenu = "error syntax " & e.msg
    except CatchableError as e: obtenu = "error " & e.msg
    inc n
    let bon = obtenu == attendu or (attendu == "error" and obtenu.startsWith("error")) or
              (attendu.startsWith("error(") and obtenu.startsWith("error"))
    if bon: inc ok
    else:
      I.m.sortie.vider()
      echo "#", n, " ", q
      echo "    expected: ", attendu
      echo "    got:      ", (if obtenu.len > 300: obtenu[0 ..< 300] & "…" else: obtenu)
  I.m.sortie.vider()
  echo ok, " / ", n, " tests passed"
  if ok == n: 0 else: 1

proc main(): int =
  let args = commandLineParams()
  if args.len >= 1 and args[0] in ["--version", "-v"]:
    echo "nimQL ", versionNimQL
    return 0
  if args.len >= 1 and args[0] in ["--help", "-h"]:
    usage()
    return 0
  if args.len >= 2 and args[0] == "--tests":
    return testsConformite(args[1])
  if args.len >= 1 and args[0] == "--lsp":
    return serveurLsp()
  if args.len >= 2 and args[0] == "--doc":
    let n = ecrireDocumentation(nouveauProgrammeComplet(), args[1])
    echo n, " documentation pages written to ", args[1]
    return 0
  cheminsBibliotheque.add getAppDir() / "library"
  let I = nouvelInterprete()
  interpreteCourant = I
  setControlCHook(surInterruption)
  var buts: seq[string]
  var toplevel = ""
  var i = 0
  # argv: the executable then the arguments placed after "--"
  var argv = @[mkAtom(getAppFilename())]
  let k = args.find("--")
  if k >= 0:
    for x in args[k + 1 .. ^1]: argv.add mkAtom(x)
  I.prog.flags[A"argv"] = mkListe(argv)
  let argsOpt = if k >= 0: args[0 ..< k] else: args
  while i < argsOpt.len:
    let a = argsOpt[i]
    if a == "-g" and i + 1 < argsOpt.len:
      buts.add argsOpt[i + 1]
      inc i
    elif a == "-t" and i + 1 < argsOpt.len:
      toplevel = argsOpt[i + 1]
      inc i
    elif a == "-l" and i + 1 < argsOpt.len:
      try: discard I.m.resoudreUne(mkCmp("load_package", mkAtom(argsOpt[i + 1])), I.prog.user)
      except PrologError as e: stderr.writeLine "ERROR: ", I.m.messageErreur(e.ball)
      inc i
    else:
      let ch = absolutePath(a)
      if not fileExists(ch):
        stderr.writeLine "File not found: ", a
        return 1
      try:
        I.consulter(ch)
      except Halt as e:
        I.m.sortie.vider()
        return e.code
      except PrologError as e:
        stderr.writeLine "ERROR: ", I.m.messageErreur(e.ball)
    inc i
  if buts.len == 0 and toplevel == "" and I.prog.flags.hasKey(A"$main_exit"):
    I.m.sortie.vider()
    return int(I.prog.flags[A"$main_exit"].ival)
  for b in buts:
    let r = executerBut(I, b)
    I.m.sortie.vider()
    if r != 0 and toplevel == "": return r
  if toplevel == "halt": return 0
  if buts.len > 0 and toplevel == "": return 0
  if toplevel.len > 0 and toplevel != "prolog":
    return executerBut(I, toplevel)
  repl(I)
  0

quit(main())
