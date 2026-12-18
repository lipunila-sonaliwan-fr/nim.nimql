# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   nimQL - runtime of the generated applications (nimqlgen, IDE: Generate).
#
# This module is not compiled on the user's machine: it is transpiled to C once and for all,
# for each target, by tools/rtc_nimql.nim (--noMain:on), then shipped in the rtcnimql/ folder.
# At generation time, nimql_project.c brings the project (precompiled, scrambled clauses), the
# application type and main(); Zig compiles and links everything.
#
# Variants:
#   -d:nimqlGui   wdgui window (program output, input line) and the "interface" package
#               of Lexis+ (lexis_package(interface, UI));
#   (default)   console and system library.
#
# Functions provided by nimql_project.c: nimql_bundle_data(), nimql_bundle_size(), nimql_base_dir().
# Exported functions: nimql_main() (executables), nimql_lib_* (libraries: published by
# nimql_project.c under the names nimql_*).

import std/[os, strutils, tables, locks, json, atomics, deques]
import nimql/[interpreter, precompile, lexisbridge]
import lexis/embarque
import wdgpath
when defined(nimqlGui):
  import wdgui
  from ide/compat import KReturn, KKpEnter

proc nimql_bundle_data(): ptr UncheckedArray[uint8] {.importc, cdecl.}
proc nimql_bundle_size(): csize_t {.importc, cdecl.}
proc nimql_base_dir(): cstring {.importc, cdecl.}

type
  Bundle = object
    typ, nom, principal, but, cible: string
    fichiers: seq[tuple[rel, data: string]]

var
  gBundle: Bundle
  gBase: string
  gInterp: Interprete

proc lireBundle(): Bundle =
  let n = int(nimql_bundle_size())
  let p = nimql_bundle_data()
  var data = newString(n)
  for i in 0 ..< n: data[i] = char(p[i])
  for (k, v) in decoderProjet(data):
    case k
    of "@type": result.typ = v
    of "@name": result.nom = v
    of "@main": result.principal = v
    of "@goal": result.but = v
    of "@target": result.cible = v
    else:
      if k.startsWith("plc:"): result.fichiers.add (k[4 .. ^1], v)

proc installer() =
  gBundle = lireBundle()
  let b = $nimql_base_dir()
  gBase = normalizedPath(absolutePath(if b.len > 0 and dirExists(b): b else: getAppDir()))
  for (rel, data) in gBundle.fichiers:
    fichiersEmbarques[normalizedPath(gBase / rel.replace('/', DirSep))] = decoderTermes(data)
  cheminsBibliotheque.add gBase / "library"
  cheminsBibliotheque.add gBase

proc cheminPrincipal(): string = normalizedPath(gBase / gBundle.principal.replace('/', DirSep))

proc nouvelInterpreteApp(args: seq[string]): Interprete =
  result = nouvelInterprete()
  var l: seq[Term]
  l.add mkAtom(getAppFilename())
  for a in args: l.add mkAtom(a)
  result.prog.flags[A"argv"] = mkListe(l)
  result.prog.flags[A"executable"] = mkAtom(getAppFilename())

proc aMain(I: Interprete): bool =
  let pr = I.m.chercher(I.prog.user, intern("main"), 0)
  pr != nil and pr.integre == nil and I.prog.instantane(pr).c.len > 0

proc executer(I: Interprete, but: string): int =
  ## 0: success, 1: failure, 2: exception; halt(N): N
  try:
    let R = I.preparer(but)
    let ok = R.suivante()
    R.fermer()
    I.m.sortie.vider()
    if ok: 0 else: (stderr.writeLine "Warning: goal failed: " & but; 1)
  except PrologError as e:
    I.m.sortie.vider()
    I.m.erreurs.ecrire("ERROR: " & I.m.messageErreur(e.ball) & "\n")
    2
  except Halt as e:
    I.m.sortie.vider()
    e.code

proc repl(I: Interprete) =
  ## minimal interactive top level (line by line)
  while true:
    I.m.sortie.ecrire("?- ")
    I.m.sortie.vider()
    var q = ""
    var l: string
    var fin = false
    while true:
      if not stdin.readLine(l):
        fin = true
        break
      q.add l & "\n"
      if q.strip.endsWith("."): break
    if fin and q.strip.len == 0: break
    if q.strip.len == 0: continue
    try:
      let R = I.preparer(q)
      if R.suivante():
        I.m.sortie.vider()
        echo R.reponse(), "."
        R.fermer()
      else: echo "false."
    except ErreurSyntaxe as e: echo "Syntax error: ", e.msg
    except PrologError as e:
      I.m.sortie.vider()
      echo "ERROR: ", I.m.messageErreur(e.ball)
    except Halt as e: quit(e.code)
    if fin: break

proc lancerProgramme(I: Interprete): int =
  ## loads the main file then runs the goal (or main/0, or the interactive top level)
  try:
    I.consulter(cheminPrincipal())
  except Halt as e:
    I.m.sortie.vider()
    return e.code
  except PrologError as e:
    I.m.erreurs.ecrire("ERROR: " & I.m.messageErreur(e.ball) & "\n")
    return 2
  if gBundle.but.len > 0: return I.executer(gBundle.but)
  if I.aMain(): return I.executer("main")
  repl(I)
  0

when defined(nimqlGui):
  var
    fen: Window
    sortieId, entreeId, boutonId: ControlId
    verrouEntree: Lock
    condEntree: Cond
    fileEntree: Deque[string]
    fini: Atomic[bool]
  initLock(verrouEntree)
  initCond(condEntree)

  proc ajouterSortie(s: string) =
    {.cast(gcsafe).}:
      withControl(sortieId, Edit, e):
        var t = e.text & s
        if t.len > 400_000: t = t[t.len - 300_000 .. ^1]
        e.setValueText(t)

  proc lireLigneFenetre(): (bool, string) =
    {.cast(gcsafe).}:
      withLock verrouEntree:
        while fileEntree.len == 0 and not fini.load: wait(condEntree, verrouEntree)
        if fileEntree.len == 0: return (false, "")
        return (true, fileEntree.popFirst())

  proc envoyer() =
    let t = entreeId.value
    entreeId.value = ""
    ajouterSortie(t & "\n")
    {.cast(gcsafe).}:
      withLock verrouEntree: fileEntree.addLast t
    condEntree.broadcast()

  proc gestionnaire(ev: var Event) {.nimcall, gcsafe.} =
    {.cast(gcsafe).}:
      if ev.current != ev.id: return
      case ev.kind
      of evClick:
        if ev.id == boutonId: envoyer()
      of evKeyDown:
        if ev.id == entreeId and int(ev.key) in [KReturn, KKpEnter]: envoyer()
      of evWindowClose:
        fini.store(true)
        condEntree.broadcast()
        quitApplication()
      else: discard

  var filProg: Thread[int]   # global: the Thread object must outlive the thread

  proc filProgramme(x: int) {.thread.} =
    {.cast(gcsafe).}:
      let I = nouvelInterpreteApp(commandLineParams())
      gInterp = I
      for id in [1, 2]:
        let f = I.prog.fluxStd(id)
        f.rappel = proc (s: string) = ajouterSortie(s)
      I.prog.fluxStd(0).lireLigne = lireLigneFenetre
      I.prog.paquetCourant = "io"
      I.prog.det("console_window", 1, "console_window(+State): GUI applications: state of the output window (normal, minimized, maximized), for programs that open their own Lexis+ windows."):
        let st = case $atomeDe(a[0])
          of "minimized": wsMinimized
          of "maximized": wsMaximized
          else: wsNormal
        setWindowState(fen.id, st)
        true
      I.prog.paquetCourant = ""
      let code = lancerProgramme(I)
      ajouterSortie("\n[program finished, exit code " & $code & "]\n")

proc nimql_main(): cint {.exportc, cdecl.} =
  try:
    installer()
  except CatchableError as e:
    stderr.writeLine "damaged application: ", e.msg
    return 3
  when defined(nimqlGui):
    fen = newWindow(gBundle.nom, 900, 620, gestionnaire, layout = lkBorder)
    let bas = fen.addChild(newContainer(lkHorizontal, 2, 4))
    bas.dock = dkBottom
    let e = bas.addChild(newEdit(placeholder = "Input (Enter to send)"))
    e.weight = 1
    entreeId = e.id
    boutonId = bas.addChild(newButton("Send")).id
    let s = fen.addChild(newEdit("", multiline = true))
    s.dock = dkCenter
    sortieId = s.id
    lexisHeberge = true        # the Lexis+ windows of the program are run by this main loop
    createThread(filProg, filProgramme, 0)
    runApplication()
    0
  else:
    let I = nouvelInterpreteApp(commandLineParams())
    gInterp = I
    cint(lancerProgramme(I))

# --- system library -----------------------------------------------------------------------

var
  verrouLib: Lock
  derniereErreur: string
  pretLib = false
initLock(verrouLib)

proc versJson(m: Machine, t0: Term): JsonNode =
  let t = deref(t0)
  case t.kind
  of tVar: result = newJNull()
  of tInt: result = %t.ival
  of tFloat: result = %t.fval
  of tAtom:
    if t.atom == A"true": result = %true
    elif t.atom == A"false": result = %false
    elif t.atom == A"[]": result = newJArray()
    else: result = %($t.atom)
  of tStr: result = %t.sval
  of tCmp:
    var partielle = false
    let l = versSeq(t, partielle)
    if estCons(t) and not partielle:
      result = newJArray()
      for x in l: result.add versJson(m, x)
    else: result = %m.texteQ(t)

proc reponseJson(I: Interprete, R: Requete): JsonNode =
  result = newJObject()
  for (nom, v) in R.noms:
    if not nom.startsWith("_"): result[nom] = versJson(I.m, v)

proc copieC(s: string): cstring =
  let p = cast[cstring](allocShared0(s.len + 1))
  if s.len > 0: copyMem(p, unsafeAddr s[0], s.len)
  p

proc nimql_lib_initialize(): cint {.exportc, cdecl.} =
  withLock verrouLib:
    if pretLib: return 1
    try:
      installer()
      gInterp = nouvelInterpreteApp(@[])
      gInterp.consulter(cheminPrincipal())
      pretLib = true
      return 1
    except CatchableError as e:
      derniereErreur = e.msg
      return 0

proc nimql_lib_query(but: cstring): cstring {.exportc, cdecl.} =
  if nimql_lib_initialize() == 0: return nil
  withLock verrouLib:
    try:
      let R = gInterp.preparer($but)
      if R.suivante():
        let j = reponseJson(gInterp, R)
        R.fermer()
        return copieC($j)
      return copieC("null")
    except PrologError as e:
      derniereErreur = gInterp.m.messageErreur(e.ball)
    except CatchableError as e:
      derniereErreur = e.msg

proc nimql_lib_query_all(but: cstring, maximum: cint): cstring {.exportc, cdecl.} =
  if nimql_lib_initialize() == 0: return nil
  withLock verrouLib:
    try:
      let R = gInterp.preparer($but)
      var arr = newJArray()
      while (maximum <= 0 or arr.len < maximum) and R.suivante(): arr.add reponseJson(gInterp, R)
      R.fermer()
      return copieC($arr)
    except PrologError as e:
      derniereErreur = gInterp.m.messageErreur(e.ball)
    except CatchableError as e:
      derniereErreur = e.msg

proc nimql_lib_load(texte: cstring): cint {.exportc, cdecl.} =
  if nimql_lib_initialize() == 0: return 0
  withLock verrouLib:
    try:
      gInterp.charger($texte)
      return 1
    except CatchableError as e:
      derniereErreur = e.msg
      return 0

proc nimql_lib_free(s: cstring) {.exportc, cdecl.} =
  if s != nil: deallocShared(cast[pointer](s))

proc nimql_lib_error(): cstring {.exportc, cdecl.} =
  {.cast(gcsafe).}: cstring(derniereErreur)

proc nimql_lib_shutdown() {.exportc, cdecl.} =
  withLock verrouLib:
    pretLib = false
    gInterp = nil

proc nimql_lib_version(): cstring {.exportc, cdecl.} = cstring(versionNimQL)
