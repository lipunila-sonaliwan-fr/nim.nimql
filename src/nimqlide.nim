# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   nimQL - IDE (integrated development environment)
#
#   wdlexis+ editor (tabs, line numbers, breakpoints, minimap, completion,
#   tooltips) with Prolog highlighting and the control structure diagram (CSD, in the style
#   of jGRASP); analysis while typing (syntax, singletons, unknown predicates,
#   recursion); file outline; package reference (markdown, updated according to the
#   word under the cursor when the page is active); interactive console; debugger (threads,
#   stack, variables that can be inspected and modified, step into / over / out,
#   breakpoints, pause); generation of executables (Zig).
#
#   nimql [folder | file.pl]

import std/[os, strutils, sets, tables, atomics, locks, algorithm, deques, sequtils, browsers]
import wdgui
import ide/[compat, codeeditor, dockpane, prologtok, lexistok]
from ide/lexislint import Diagnostic, Severity, sevError, sevWarning, sevInfo
import ide/toolchain
import nimql/[interpreter, analysis, documentation, generation]

const
  AppName = "nimQL"
  NouveauFichier = """% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
%! main: entry point of the program
main :-
    format("Hello from nimQL!~n"),
    findall(N-F, (between(1, 6, N), factorial(N, F)), L),
    format("Factorials: ~w~n", [L]).

%! factorial(+N, -F): F = N!
factorial(0, 1) :- !.
factorial(N, F) :-
    N > 0,
    N1 is N - 1,
    factorial(N1, F1),
    F is N * F1.
"""
  Raccourcis = """### Keyboard shortcuts

| Key | Action |
|---|---|
| Ctrl+S | save |
| Ctrl+R | consult the current file |
| Ctrl+G | run a goal |
| F5 | debug / continue |
| F9 or click in the margin | breakpoint |
| F10 | step over |
| F11 | step into |
| Shift+F11 | step out of the predicate |
| Shift+F5 | stop |
| Ctrl+B | comment / uncomment (%) |
| Ctrl+Space | completion |
| Ctrl+F / Ctrl+H | find / replace |
"""

type
  GenreCommande = enum ccConsulter, ccRequete, ccSuivante, ccFermer, ccQuitter
  Commande = object
    genre: GenreCommande
    texte: string
    chemins: seq[string]
    debug: bool

var
  win: Window
  gWin: ControlId
  mnu, edId, trProj, trOutline, trRef, mdRef, edRefSearch, tabLeft, tabBottom, tblProb, edOut, edIn,
    btnEnvoyer, btnSuivante, lstFils, lstPile, tblVars, edVar, btnVarSet, lblStatus, lblPos,
    btnOuvrir, btnNouveau, btnSave, btnConsulter, btnBut, btnDebug, btnCont, btnEntrer, btnPasser,
    btnSortir, btnPause, btnStop, btnPaneL, btnWinL, btnPaneB, btnWinB: ControlId
  paneL, paneB: DockPane
  gLock: Lock
  racine: string
  fiches: Table[string, seq[DocPredicat]]
  docs: seq[DocPredicat]
  diagsParUid: Table[int, tuple[title, path: string, diags: seq[Diagnostic]]]
  lignesProb: seq[tuple[uid: int, path: string, line: int]]
  lignesOutline: Table[string, int]
  lintGen: Atomic[int]
  # execution
  verrouCmd: Lock
  condCmd: Cond
  fileCmd: Deque[Commande]
  enCours: Atomic[bool]
  attenteSuivante: Atomic[bool]
  verrouEntree: Lock
  condEntree: Cond
  fileEntree: Deque[string]
  attenteEntree: Atomic[bool]
  interpreteIde: Interprete
  dbg: Debogueur
  pause: PauseInfo
  enPause: Atomic[bool]
  cadreChoisi: int
  varsAffichees: seq[VarInfo]
  filsAffiches: seq[int]
  filTravail: Thread[int]

initLock(gLock)
initLock(verrouCmd)
initCond(condCmd)
initLock(verrouEntree)
initCond(condEntree)

template avecEtat(corps: untyped) =
  {.cast(gcsafe).}:
    withLock gLock:
      corps

proc statut(msg: string) = lblStatus.caption = msg

proc consoleAjouter(s: string) =
  {.cast(gcsafe).}:
    withControl(edOut, Edit, e):
      var t = e.text & s
      if t.len > 400_000: t = t[t.len - 300_000 .. ^1]
      e.setValueText(t)

proc envoyerCommande(c: Commande) =
  {.cast(gcsafe).}:
    withLock verrouCmd: fileCmd.addLast c
  condCmd.broadcast()

proc rafraichirBoutons() =
  let r = enCours.load
  let p = enPause.load
  for b in [btnConsulter, btnBut, btnDebug]: b.state = (if r and not p: csGrayed else: csActive)
  btnCont.state = (if p: csActive else: csGrayed)
  btnEntrer.state = (if p: csActive else: csGrayed)
  btnPasser.state = (if p: csActive else: csGrayed)
  btnSortir.state = (if p: csActive else: csGrayed)
  btnPause.state = (if r and not p: csActive else: csGrayed)
  btnStop.state = (if r: csActive else: csGrayed)
  btnSuivante.state = (if attenteSuivante.load: csActive else: csGrayed)

proc mettreTitre() =
  let uid = editorActiveUid(edId)
  var t = AppName
  if uid >= 0:
    let info = editorInfo(edId, uid)
    t = (if info.dirty: "● " else: "") & info.title & "  -  " & AppName
  if racine.len > 0: t.add "  [" & extractFilename(racine) & "]"
  if enCours.load: t.add "  (running)"
  gWin.caption = t

# --- reference and contextual help -------------------------------------------------------

proc chargerReference() =
  let p = nouveauProgrammeComplet()
  avecEtat:
    docs = collecter(p)
    fiches.clear()
    for d in docs:
      fiches.mgetOrPut(d.nom, @[]).add d
      predicatsConnus.incl d.nom

proc remplirReference() =
  var ds: seq[DocPredicat]
  avecEtat: ds = docs
  let mots = edRefSearch.value.toLowerAscii.splitWhitespace
  treeDeleteAll(trRef)
  var vus: seq[string]
  for d in ds:
    if mots.len > 0:
      let botte = (d.paquet & " " & d.nom & " " & d.texte).toLowerAscii
      var ok = true
      for w in mots:
        if w notin botte: ok = false
      if not ok: continue
    treeAdd(trRef, d.paquet & TreeSep & d.nom & "/" & $d.arite)
    if d.paquet notin vus: vus.add d.paquet
  if mots.len > 0:
    for p in vus: treeExpand(trRef, p)

proc ficheMd(d: DocPredicat): string =
  "### `" & d.nom & "/" & $d.arite & "`\n\nPackage [" & d.paquet & "](" & d.paquet & ".md) · [Index](README.md)\n\n" &
    d.texte & "\n"

var paquetAffiche = ""   # package page shown in the Reference (links "#anchor")

proc afficherPaquet(paquet: string) =
  var ds: seq[DocPredicat]
  avecEtat: ds = docs
  paquetAffiche = paquet
  mdRef.value = "[Index](README.md)\n\n" & pagePaquet(ds, paquet, html = false)

proc afficherIndex() =
  var ds: seq[DocPredicat]
  avecEtat: ds = docs
  paquetAffiche = ""
  mdRef.value = pageIndex(ds, html = false)

proc suivreLien(url: string) =
  ## documentation links: "README.md", "package.md", "package.md#anchor", "#anchor"
  if url.startsWith("http://") or url.startsWith("https://"):
    openDefaultBrowser(url)
    return
  let k = url.find('#')
  let fichier = if k >= 0: url[0 ..< k] else: url
  let ancreCible = if k >= 0: url[k + 1 .. ^1] else: ""
  if ancreCible.len == 0:
    if fichier.len == 0 or fichier == "README.md": afficherIndex()
    elif fichier.endsWith(".md"): afficherPaquet(fichier[0 ..< fichier.len - 3])
    return
  let paquet = if fichier.endsWith(".md"): fichier[0 ..< fichier.len - 3] else: paquetAffiche
  var ds: seq[DocPredicat]
  avecEtat: ds = docs
  var md = ""
  for d in ds:
    if ancre(d.nom, d.arite) == ancreCible and (paquet.len == 0 or d.paquet == paquet): md.add ficheMd(d) & "\n"
  if md.len > 0: mdRef.value = md

proc docsDe(nom: string, ar: int): seq[DocPredicat] =
  avecEtat:
    for d in fiches.getOrDefault(nom, @[]):
      if ar < 0 or d.arite == ar: result.add d

proc aideContextuelle() =
  ## Reference page active: entry of the predicate under the cursor
  if tabLeft.value != "3": return
  let mot = editorWordAtCursor(edId)
  if mot.len == 0: return
  let ds = docsDe(mot, -1)
  if ds.len > 0:
    var md = ""
    for d in ds: md.add ficheMd(d) & "\n"
    mdRef.value = md
  else:
    # predicate of the program: documentation comment
    let uid = editorActiveUid(edId)
    if uid < 0: return
    let an = analyser(editorText(edId, uid), nouveauxOperateurs(), Drapeaux(doubleQuotes: "codes", backQuotes: "codes"),
                      proc (n: string, a: int): bool = true)
    var md = ""
    for d in an.definitions:
      if d.nom == mot:
        md.add "### `" & d.nom & "/" & $d.arite & "`\n\nDefined at line " & $(d.ligne + 1) &
               (if d.dynamique: " (dynamic)" else: "") & ", " & $d.clauses.len & " clause(s)\n\n" & d.doc & "\n\n"
    if md.len > 0: mdRef.value = md

proc fournisseurInfobulle(source, texte: string, ligne, col: int): string {.gcsafe.} =
  {.cast(gcsafe).}:
    let lignes = texte.splitLines
    if ligne >= lignes.len: return ""
    let (a, z) = motA(lignes[ligne], col)
    if z <= a: return ""
    let mot = lignes[ligne][a ..< z]
    let ar = ariteAppel(lignes[ligne], z)
    for d in docsDe(mot, ar): result.add d.nom & "/" & $d.arite & " [" & d.paquet & "] " & d.texte & "\n"
    if result.len == 0 and ar >= 0:
      for d in docsDe(mot, -1): result.add d.nom & "/" & $d.arite & " [" & d.paquet & "] " & d.texte & "\n"
    result = result.strip

# --- analysis (diagnostics, outline, completion) -------------------------------------------

proc rafraichirProblemes() =
  tableDeleteAll(tblProb)
  var lignes: seq[tuple[uid: int, path: string, line: int]]
  var vus: seq[string]          # a document known under two identifiers is listed once
  avecEtat:
    for uid, x in diagsParUid:
      for d in x.diags:
        let cle = x.path & "\t" & $d.line & "\t" & d.msg
        if cle in vus: continue
        vus.add cle
        discard tableAddLine(tblProb, $d.sev, x.title, $(d.line + 1), d.msg)
        lignes.add (uid, x.path, d.line)
  avecEtat: lignesProb = lignes

proc analyserDoc(uid: int) =
  if uid < 0: return
  let info = editorInfo(edId, uid)
  if editorLanguage(edId, uid) != "prolog":
    let p = info.path.toLowerAscii
    var pl = false
    for e in ExtensionsPl:
      if p.endsWith(e): pl = true
    if not pl: return
  let snap = editorSnapshot(edId, uid)
  let texte = snap.lines.join("\n")
  let an = analyser(texte, nouveauxOperateurs(), Drapeaux(doubleQuotes: "codes", backQuotes: "codes"),
                    proc (n: string, a: int): bool =
                      {.cast(gcsafe).}:
                        for d in docsDe(n, a): return true
                      false)
  var diags: seq[Diagnostic]
  for d in an.diagnostics:
    let ln = if d.ligne < snap.lines.len: snap.lines[d.ligne].len else: 0
    diags.add Diagnostic(line: d.ligne, col: d.colonne, len: (if d.longueur > 0: d.longueur else: max(1, ln)),
                         sev: (if d.gravite == gvErreur: sevError elif d.gravite == gvAvertissement: sevWarning else: sevInfo),
                         msg: d.message)
  editorSetDiagnostics(edId, uid, snap.version, diags)
  var marques: seq[EditorMark]
  for (l, cle) in an.recursions: marques.add EditorMark(line: l, kind: 4, msg: "recursive call of " & cle)
  editorSetMarks(edId, uid, marques)
  avecEtat: diagsParUid[uid] = (title: info.title, path: info.path, diags: diags)
  # outline and completion
  if uid == editorActiveUid(edId):
    treeDeleteAll(trOutline)
    var table = initTable[string, int]()
    for d in an.definitions:
      let lib = d.nom & "/" & $d.arite & "   :" & $(d.ligne + 1) & (if d.dynamique: "  (dynamic)" elif d.exporte: "  (exported)" else: "")
      treeAdd(trOutline, lib)
      table[lib] = d.ligne
    avecEtat: lignesOutline = table
    var noms: seq[string]
    avecEtat:
      for d in docs: noms.add d.nom & "\t" & d.nom & "/" & $d.arite & " [" & d.paquet & "]"
    for d in an.definitions: noms.add d.nom & "\t" & d.nom & "/" & $d.arite & " [programme]"
    editorSetProjectNames(edId, noms)
  rafraichirProblemes()

proc planifierAnalyse() =
  let g = lintGen.fetchAdd(1) + 1
  sleep(350)
  if lintGen.load == g:
    analyserDoc(editorActiveUid(edId))
    mettreTitre()

# --- files -----------------------------------------------------------------------------------

proc remplirProjet() =
  treeDeleteAll(trProj)
  if racine.len == 0: return
  let top = extractFilename(racine)
  treeAdd(trProj, top, expanded = true)
  var fichiers: seq[string]
  for f in walkDirRec(racine, relative = true):
    let r = f.replace('\\', '/')
    if r.startsWith("distribution/") or r.startsWith(".") or "/." in r: continue
    fichiers.add r
  fichiers.sort()
  for r in fichiers: treeAdd(trProj, top & TreeSep & r.replace("/", TreeSep))

proc ouvrirFichier(chemin: string): int =
  let uid = editorUidOf(edId, chemin)
  if uid >= 0:
    editorActivate(edId, uid)
    return uid
  try: result = editorOpen(edId, chemin, readFile(chemin))
  except IOError, OSError:
    alert(iconExclamation, "Cannot read: " & chemin)
    return -1
  for e in ExtensionsPl:
    if chemin.toLowerAscii.endsWith(e): editorSetLanguage(edId, result, "prolog")
  editorSetKind(edId, result, dkCode)
  analyserDoc(result)

proc ouvrirDossier(d: string) =
  racine = absolutePath(d).normalizedPath
  cheminsBibliotheque = @[racine, racine / "library", getAppDir() / "library"]
  remplirProjet()
  for cand in ["main.pl"]:
    if fileExists(racine / cand):
      discard ouvrirFichier(racine / cand)
      break
  mettreTitre()

proc enregistrerSous(uid: int): bool
proc enregistrer(uid: int): bool =
  if uid < 0: return false
  let info = editorInfo(edId, uid)
  if info.path.len == 0: return enregistrerSous(uid)
  try:
    writeFile(info.path, editorText(edId, uid))
    editorMarkSaved(edId, uid, info.version)
    statut("Saved: " & info.path)
    result = true
  except IOError, OSError:
    alert(iconExclamation, "Cannot write: " & info.path)
  mettreTitre()

proc enregistrerSous(uid: int): bool =
  let info = editorInfo(edId, uid)
  var cible = saveFileDialog(defaultName = info.title, folder = racine,
                             filter = "Prolog sources|*.pl;*.pro;*.prolog;*.nql\nAll files|*")
  if cible.len == 0: return false
  if splitFile(cible).ext.len == 0: cible.add ".pl"
  try:
    writeFile(cible, editorText(edId, uid))
    editorMarkSaved(edId, uid, info.version, cible)
    editorSetTitle(edId, uid, extractFilename(cible))
    editorSetLanguage(edId, uid, "prolog")
    result = true
  except IOError, OSError: alert(iconExclamation, "Cannot write: " & cible)
  remplirProjet()
  mettreTitre()

proc toutEnregistrer() =
  for d in editorDocs(edId):
    if d.dirty and d.path.len > 0: discard enregistrer(d.uid)

proc fichiersProlog(): seq[string] =
  ## current (saved) file to consult
  let uid = editorActiveUid(edId)
  if uid >= 0:
    let p = editorInfo(edId, uid).path
    if p.len > 0: result.add p

# --- execution (worker thread) ----------------------------------------------------------------

proc allerA(fichier: string, ligne: int) =
  if fichier.len == 0 or ligne <= 0: return
  var uid = editorUidOf(edId, fichier)
  if uid < 0 and fileExists(fichier): uid = ouvrirFichier(fichier)
  if uid < 0: return
  editorActivate(edId, uid)
  editorGoto(edId, uid, ligne - 1, 0)
  editorSetExecLine(edId, uid, ligne - 1)
  editorFlush(edId)

proc effacerLigneExec() =
  for d in editorDocs(edId): editorSetExecLine(edId, d.uid, -1)

proc afficherVariables(fil, cadre: int) =
  let vs = dbg.variablesFil(fil, cadre)
  avecEtat:
    varsAffichees = vs
    cadreChoisi = cadre
  tableDeleteAll(tblVars)
  for v in vs: discard tableAddLine(tblVars, v.nom, v.valeur, (if v.libre: "unbound" else: "bound"),
                                   (if v.modifiable: "modifiable" else: ""))
  edVar.state = csGrayed
  btnVarSet.state = csGrayed

proc afficherFils() =
  listDeleteAll(lstFils)
  var ids = @[0]
  for f in listeFils(): ids.add f.id
  let enP = dbg.filsEnPause()
  for id in ids:
    let nom = if id == 0: "main" else: "thread " & $id
    discard listAdd(lstFils, nom & (if id in enP: "   (paused)" else: "   (running)"))
  avecEtat: filsAffiches = ids

proc afficherPause(info: PauseInfo) =
  avecEtat: pause = info
  listDeleteAll(lstPile)
  discard listAdd(lstPile, "▶ " & info.port & " : " & info.but & (if info.ligne > 0: "   (" & extractFilename(info.fichier) & ":" & $info.ligne & ")" else: ""))
  for c in info.pile:
    discard listAdd(lstPile, "   " & c.predicat & " : " & c.but & "   (" & extractFilename(c.fichier) & ":" & $c.ligne & ")")
  afficherFils()
  afficherVariables(info.fil, 0)
  allerA(info.fichier, info.ligne)
  tabBottom.value = "3"
  statut("Paused (" & info.port & "): " & info.but)
  rafraichirBoutons()

proc surPause(info: PauseInfo) {.gcsafe.} =
  {.cast(gcsafe).}:
    enPause.store(true)
    afficherPause(info)

proc surReprise(fil: int) {.gcsafe.} =
  {.cast(gcsafe).}:
    enPause.store(false)
    effacerLigneExec()
    rafraichirBoutons()

proc lireLigneConsole(): (bool, string) {.gcsafe.} =
  {.cast(gcsafe).}:
    attenteEntree.store(true)
    statut("The program is waiting for input (bottom line of the console)")
    withLock verrouEntree:
      while fileEntree.len == 0 and enCours.load: wait(condEntree, verrouEntree)
      attenteEntree.store(false)
      if fileEntree.len == 0: return (false, "")
      return (true, fileEntree.popFirst())

proc corpsTravail(x: int) {.thread.} =
  {.cast(gcsafe).}:
    let I = nouvelInterprete()
    interpreteIde = I
    for id in [1, 2]:
      I.prog.fluxStd(id).rappel = proc (s: string) = consoleAjouter(s)
    I.prog.fluxStd(0).lireLigne = lireLigneConsole
    var R: Requete = nil
    while true:
      var c: Commande
      withLock verrouCmd:
        while fileCmd.len == 0: wait(condCmd, verrouCmd)
        c = fileCmd.popFirst()
      if c.genre == ccQuitter: break
      enCours.store(true)
      rafraichirBoutons()
      try:
        case c.genre
        of ccConsulter:
          if R != nil:
            R.fermer()
            R = nil
            attenteSuivante.store(false)
          for ch in c.chemins:
            consoleAjouter("% consult('" & ch & "')\n")
            I.consulter(ch)
          consoleAjouter("% loaded.\n")
        of ccRequete:
          if R != nil: R.fermer()
          R = nil
          attenteSuivante.store(false)
          if c.debug:
            I.m.lignesButs.clear()
            I.m.traceur = traceurDe(dbg)
            dbg.oublierFil(0)
            for ch in c.chemins: I.consulter(ch)
          else:
            I.m.traceur = nil
          consoleAjouter("?- " & c.texte.strip & "\n")
          R = I.preparer(c.texte)
          if R.suivante():
            I.m.sortie.vider()
            let rep = R.reponse()
            if R.encore():
              consoleAjouter(rep & " ;   (Next or \";\": another solution)\n")
              attenteSuivante.store(true)
            else:
              consoleAjouter(rep & ".\n")
              R = nil
          else:
            consoleAjouter("false.\n")
            R = nil
        of ccSuivante:
          if R != nil:
            if R.suivante():
              let rep = R.reponse()
              if R.encore(): consoleAjouter(rep & " ;\n")
              else:
                consoleAjouter(rep & ".\n")
                R = nil
                attenteSuivante.store(false)
            else:
              consoleAjouter("false.\n")
              R = nil
              attenteSuivante.store(false)
        of ccFermer:
          if R != nil:
            R.fermer()
            R = nil
          attenteSuivante.store(false)
        else: discard
      except ErreurSyntaxe as e:
        consoleAjouter("Syntax error: " & e.msg & "\n")
        R = nil
        attenteSuivante.store(false)
      except PrologError as e:
        I.m.sortie.vider()
        consoleAjouter("ERROR: " & I.m.messageErreur(e.ball) & "\n")
        R = nil
        attenteSuivante.store(false)
      except Interrompu:
        consoleAjouter("% interrupted\n")
        R = nil
        attenteSuivante.store(false)
      except Halt as e:
        consoleAjouter("% halt(" & $e.code & ")\n")
        R = nil
        attenteSuivante.store(false)
      except CatchableError as e:
        consoleAjouter("Internal ERROR: " & e.msg & "\n")
        R = nil
        attenteSuivante.store(false)
      I.m.traceur = nil
      I.m.arret.store(false)
      enCours.store(false)
      enPause.store(false)
      effacerLigneExec()
      rafraichirBoutons()
      mettreTitre()
      statut("Ready")

proc consulterCourant() =
  toutEnregistrer()
  let fs = fichiersProlog()
  if fs.len == 0:
    statut("Save the file first (Ctrl+S).")
    return
  tabBottom.value = "1"
  envoyerCommande(Commande(genre: ccConsulter, chemins: fs))

proc butParDefaut(): string =
  let uid = editorActiveUid(edId)
  if uid >= 0:
    let an = analyser(editorText(edId, uid), nouveauxOperateurs(), Drapeaux(doubleQuotes: "codes", backQuotes: "codes"),
                      proc (n: string, a: int): bool = true)
    for d in an.definitions:
      if d.nom == "main" and d.arite == 0: return "main"
  ""

proc executerBut(debug: bool) =
  toutEnregistrer()
  var but = butParDefaut()
  but = prompt(iconQuestion, (if debug: "Goal to debug" else: "Goal to run") &
               " (the current file is consulted first):", but, title = AppName)
  if but.strip.len == 0: return
  let fs = fichiersProlog()
  tabBottom.value = (if debug: "3" else: "1")
  if not debug and fs.len > 0: envoyerCommande(Commande(genre: ccConsulter, chemins: fs))
  envoyerCommande(Commande(genre: ccRequete, texte: but, debug: debug, chemins: fs))

proc reprendre(mode: ModeDebug) =
  var f = 0
  avecEtat: f = pause.fil
  dbg.reprendre(f, mode)

proc arreter() =
  if interpreteIde != nil: interpreteIde.m.arret.store(true)
  for f in listeFils():
    if f.machine != nil: f.machine.arret.store(true)
  dbg.reprendreTous(mdArreter)
  enCours.store(false)
  condEntree.broadcast()
  statut("Stop requested")

proc envoyerSaisie() =
  let t = edIn.value
  edIn.value = ""
  if attenteEntree.load:
    consoleAjouter(t & "\n")
    {.cast(gcsafe).}:
      withLock verrouEntree: fileEntree.addLast t
    condEntree.broadcast()
    return
  if attenteSuivante.load:
    if t.strip in ["", ";", "n", "r"]:
      envoyerCommande(Commande(genre: ccSuivante))
      return
    envoyerCommande(Commande(genre: ccFermer))
  if t.strip.len == 0: return
  envoyerCommande(Commande(genre: ccRequete, texte: t))

proc appliquerVariable() =
  let i = tableSelect(tblVars) - 1
  var v: VarInfo
  var f, c: int
  avecEtat:
    if i < 0 or i >= varsAffichees.len: return
    v = varsAffichees[i]
    f = pause.fil
    c = cadreChoisi
  let err = dbg.modifierVariable(f, c, v.nom, edVar.value)
  if err.len > 0: alert(iconExclamation, err)
  else:
    statut(v.nom & " = " & edVar.value)
    afficherVariables(f, c)

var sombre = true
var taillePolice = 14.0

# --- generation ------------------------------------------------------------------------------

var
  fenGen: ControlId
  genType, genArchive, genLibs, genBut, genLog, genBouton: ControlId
  genCibles: array[3, ControlId]
  genEnCours: Atomic[bool]
  # the Thread object must outlive the thread (Nim's wrapper reads and writes it until the
  # thread ends): a global, not a local of the event handler. A local worked by chance on
  # macOS but crashed on Windows ("unhandled win32 exception") once the handler had returned.
  filGen: Thread[int]
  filGenLance: bool

proc genJournal(k: LogKind, s: string) {.gcsafe.} =
  {.cast(gcsafe).}:
    let prefixe = case k
      of lgStep: "== "
      of lgError: "ERROR: "
      of lgWarning: "(!) "
      of lgDone, lgFinal: "-> "
      else: "   "
    withControl(genLog, Edit, e): e.setValueText(e.text & prefixe & s & "\n")

proc filGeneration(x: int) {.thread.} =
  {.cast(gcsafe).}:
    var o = OptionsGeneration()
    o.typ = case genType.value
      of "2": taGraphique
      of "3": taBibliotheque
      else: taConsole
    for i, t in CiblesProposees:
      if genCibles[i].value == "1": o.cibles.add t
    o.archive = genArchive.value == "1"
    o.bibliotheques = genLibs.value == "1"
    let p = analyserProjet(racine, "", genBut.value.strip)
    discard generer(p, o, getAppDir(), genJournal)
    genEnCours.store(false)
    genBouton.state = csActive

proc gestionGen(ev: var Event) {.nimcall, gcsafe.} =
  {.cast(gcsafe).}:
    if ev.current != ev.id: return
    if ev.kind == evClick and ev.id == genBouton and not genEnCours.load:
      genEnCours.store(true)
      genBouton.state = csGrayed
      genLog.value = ""
      if filGenLance: joinThread(filGen)   # previous generation: already finished
      createThread(filGen, filGeneration, 0)
      filGenLance = true
    elif ev.kind == evWindowClose and ev.id == fenGen:
      closeWindow(fenGen)

proc dialogueGeneration() =
  if racine.len == 0:
    alert(iconExclamation, "Open the project folder first (File › Open folder).")
    return
  toutEnregistrer()
  let w = newWindow("Generate application - " & extractFilename(racine), 760, 560, gestionGen, layout = lkBorder, theme = themeFor(sombre, 0))
  fenGen = w.id
  let haut = w.addChild(newContainer(lkVertical, 6, 4))
  haut.dock = dkTop
  discard haut.addChild(newLabel("Application type:"))
  genType = haut.addChild(newRadioButton(["Console", "GUI (window)", "System library (.so / .dylib / .dll)"], 0, horizontal = true)).id
  discard haut.addChild(newLabel("Platforms (Zig):"))
  let lc = haut.addChild(newContainer(lkHorizontal, 0, 8))
  for i, t in CiblesProposees:
    genCibles[i] = lc.addChild(newCheckBox(t.label, t == hostTarget())).id
  let lo = haut.addChild(newContainer(lkHorizontal, 0, 8))
  genArchive = lo.addChild(newCheckBox("Archive (.zip / .tar.gz)")).id
  genLibs = lo.addChild(newCheckBox("Platform libraries (linOS / macOS / winOS)")).id
  let lb = haut.addChild(newContainer(lkHorizontal, 0, 8))
  discard lb.addChild(newLabel("Goal run at startup (empty: main/0, otherwise the interactive top level):"))
  let eb = lb.addChild(newEdit(butParDefaut()))
  eb.weight = 1
  genBut = eb.id
  genBouton = haut.addChild(newButton("Generate", isDefault = true)).id
  let lg = w.addChild(newEdit("", multiline = true, placeholder = "Generation log"))
  lg.dock = dkCenter
  genLog = lg.id

# --- menus and events ----------------------------------------------------------------------

proc construireMenu(m: ControlId) =
  let menus = [
    ("File", @["New file", "Open file…", "Open folder…", "Save",
                  "Save as…", "Save all", "Close tab", "-", "Quit"]),
    ("Edit", @["Undo", "Redo", "Cut", "Copy", "Paste", "Select all",
                  "Comment / uncomment", "Indent", "Unindent", "-", "Find…", "Replace…",
                  "Go to line…"]),
    ("Run", @["Consult file (Ctrl+R)", "Run a goal… (Ctrl+G)", "-",
                   "Debug a goal… (F5)", "Continue (F5)", "Step into (F11)", "Step over (F10)",
                   "Step out (Shift+F11)", "Pause", "Stop (Shift+F5)", "-",
                   "Toggle breakpoint (F9)", "Remove all breakpoints",
                   "Break on exceptions", "-", "Generate application…"]),
    ("View", @["Larger font (Ctrl++)", "Smaller font (Ctrl+-)", "Show / hide minimap",
                    "Dark / light theme", "-", "Clear console"]),
    ("Help", @["Package documentation", "Write the documentation (markdown)…", "Keyboard shortcuts",
               "About"])]
  for (top, items) in menus:
    for it in items: menuAdd(m, top & TreeSep & it)


proc surMenu(chemin: string) =
  let p = chemin.split(TreeSep)
  if p.len < 2: return
  case p[1]
  of "New file":
    let uid = editorNew(edId, "untitled.pl")
    discard editorSetText(edId, uid, NouveauFichier, modified = true)
    editorSetLanguage(edId, uid, "prolog")
    editorSetKind(edId, uid, dkCode)
  of "Open file…":
    let f = openFileDialog(folder = racine, filter = "Prolog sources|*.pl;*.pro;*.prolog;*.nql\nAll files|*")
    if f.len > 0: discard ouvrirFichier(f)
  of "Open folder…":
    let f = openFileDialog(title = "Choose a file in the project folder", folder = racine)
    if f.len > 0: ouvrirDossier(f.parentDir)
  of "Save": discard enregistrer(editorActiveUid(edId))
  of "Save as…": discard enregistrerSous(editorActiveUid(edId))
  of "Save all": toutEnregistrer()
  of "Close tab": editorClose(edId, editorActiveUid(edId))
  of "Quit":
    arreter()
    quitApplication()
  of "Undo": editorCommand(edId, "undo")
  of "Redo": editorCommand(edId, "redo")
  of "Cut": editorCommand(edId, "cut")
  of "Copy": editorCommand(edId, "copy")
  of "Paste": editorCommand(edId, "paste")
  of "Select all": editorCommand(edId, "selectall")
  of "Comment / uncomment": editorCommand(edId, "comment")
  of "Indent": editorCommand(edId, "indent")
  of "Unindent": editorCommand(edId, "unindent")
  of "Find…", "Replace…":
    var req = FindRequest()
    if findDialog(req, replace = p[1] == "Replace…") == drOk:
      if p[1] == "Replace…": discard editorReplaceAll(edId, req)
      else: discard editorFind(edId, req)
  of "Go to line…":
    let s = prompt(iconQuestion, "Line:", "", title = AppName)
    try: editorGoto(edId, editorActiveUid(edId), parseInt(s.strip) - 1, 0) except ValueError: discard
  of "Consult file (Ctrl+R)": consulterCourant()
  of "Run a goal… (Ctrl+G)": executerBut(false)
  of "Debug a goal… (F5)": executerBut(true)
  of "Continue (F5)": reprendre(mdContinuer)
  of "Step into (F11)": reprendre(mdEntrer)
  of "Step over (F10)": reprendre(mdPasser)
  of "Step out (Shift+F11)": reprendre(mdSortir)
  of "Pause": dbg.pauseDemandee.store(true)
  of "Stop (Shift+F5)": arreter()
  of "Toggle breakpoint (F9)": editorToggleBreakpoint(edId)
  of "Remove all breakpoints":
    editorClearBreakpoints(edId)
    for d in editorDocs(edId):
      if d.path.len > 0: dbg.definirPointsArret(d.path, @[])
  of "Break on exceptions":
    dbg.arretSurException = not dbg.arretSurException
    statut("Break on exceptions: " & (if dbg.arretSurException: "on" else: "off"))
  of "Generate application…": dialogueGeneration()
  of "Larger font (Ctrl++)":
    taillePolice += 1
    editorSetFontSize(edId, taillePolice)
  of "Smaller font (Ctrl+-)":
    taillePolice = max(8.0, taillePolice - 1)
    editorSetFontSize(edId, taillePolice)
  of "Show / hide minimap": editorSetOptions(edId, true, sombre)
  of "Dark / light theme":
    sombre = not sombre
    editorSetOptions(edId, true, sombre)
  of "Clear console": edOut.value = ""
  of "Package documentation":
    paneL.setHidden(false)
    tabLeft.value = "3"
    afficherIndex()
  of "Write the documentation (markdown)…":
    let f = saveFileDialog(title = "Documentation folder (README.md)", folder = racine, defaultName = "README.md")
    if f.len > 0:
      let n = ecrireDocumentation(nouveauProgrammeComplet(), f.parentDir)
      statut($n & " pages written to " & f.parentDir)
  of "Keyboard shortcuts":
    paneL.setHidden(false)
    tabLeft.value = "3"
    mdRef.value = Raccourcis
  of "About":
    alert(iconInformation, AppName & " " & versionNimQL & "\nMultithreaded engine, modules, databases, FFI, " &
          "native and Lexis+ packages, debugger, language server, generation with Zig.\n" &
          "CC BY NC SA 4.0 - Jean-Marc QUÉRÉ 2026\n" &
          "⛶ https://sonaliwan.fr  ✉ metalab (at) sonaliwan.fr\n" &
          "SIRET 13033319800013", "About")
  else: discard

proc surSignalEditeur(texte: string) =
  if texte.startsWith("pos:"):
    let p = texte.split(':')
    if p.len >= 3: lblPos.caption = "Ln " & p[1] & ", Col " & p[2]
    aideContextuelle()
  elif texte.startsWith("doc:"):
    let uid = try: parseInt(texte[4 .. ^1]) except ValueError: -1
    analyserDoc(uid)
    mettreTitre()
  elif texte.startsWith("bp:"):
    let uid = try: parseInt(texte[3 .. ^1]) except ValueError: -1
    if uid >= 0:
      let path = editorInfo(edId, uid).path
      if path.len > 0:
        var ls: seq[int]
        for l in editorBreakpoints(edId, uid): ls.add l + 1
        dbg.definirPointsArret(path, ls)
  elif texte.startsWith("cmd:"):
    let parts = texte[4 .. ^1].split(':', maxsplit = 1)
    case parts[0]
    of "save": discard enregistrer(editorActiveUid(edId))
    of "saveas": discard enregistrerSous(editorActiveUid(edId))
    of "run": consulterCourant()
    of "debug": (if enPause.load: reprendre(mdContinuer) else: executerBut(true))
    of "stop": arreter()
    of "stepinto": reprendre(mdEntrer)
    of "stepover": reprendre(mdPasser)
    of "stepout": reprendre(mdSortir)
    of "new": surMenu("File" & TreeSep & "New file")
    of "open": surMenu("File" & TreeSep & "Open file…")
    of "goto": surMenu("Edit" & TreeSep & "Go to line…")
    of "find": surMenu("Edit" & TreeSep & "Find…")
    of "replace": surMenu("Edit" & TreeSep & "Replace…")
    of "fontbigger": surMenu("View" & TreeSep & "Larger font (Ctrl++)")
    of "fontsmaller": surMenu("View" & TreeSep & "Smaller font (Ctrl+-)")
    of "close":
      try: editorClose(edId, parseInt(parts[1])) except CatchableError: discard
    else: discard

proc traiterEvenement(ev: var Event) =
  if ev.current != ev.id: return
  case ev.kind
  of evSelection:
    if ev.id == mnu: surMenu(ev.text)
    elif ev.id == edId: surSignalEditeur(ev.text)
    elif ev.id == trProj:
      let parts = ev.text.split(TreeSep)
      if racine.len > 0 and parts.len > 1:
        let p = racine / parts[1 .. ^1].join($DirSep)
        if fileExists(p): discard ouvrirFichier(p)
    elif ev.id == trOutline:
      var l = -1
      avecEtat: l = lignesOutline.getOrDefault(ev.text, -1)
      if l >= 0:
        editorGoto(edId, editorActiveUid(edId), l, 0)
        editorFlush(edId)
    elif ev.id == mdRef: suivreLien(ev.text)
    elif ev.id == trRef:
      let parts = ev.text.split(TreeSep)
      var ds: seq[DocPredicat]
      avecEtat: ds = docs
      if parts.len == 1: afficherPaquet(parts[0])
      elif parts.len == 2:
        let k = parts[1].rfind('/')
        if k > 0:
          let ar = try: parseInt(parts[1][k + 1 .. ^1]) except ValueError: -1
          var md = ""
          for d in docsDe(parts[1][0 ..< k], ar): md.add ficheMd(d)
          mdRef.value = md
    elif ev.id == tblProb:
      var row: tuple[uid: int, path: string, line: int]
      var ok = false
      avecEtat:
        if ev.index >= 1 and ev.index <= lignesProb.len:
          row = lignesProb[ev.index - 1]
          ok = true
      if ok:
        editorGoto(edId, row.uid, row.line, 0)
        editorFlush(edId)
    elif ev.id == lstPile:
      let i = ev.index - 1
      var info: PauseInfo
      avecEtat: info = pause
      if i >= 0 and enPause.load:
        afficherVariables(info.fil, max(0, i - 1))
        if i == 0: allerA(info.fichier, info.ligne)
        elif i - 1 < info.pile.len: allerA(info.pile[i - 1].fichier, info.pile[i - 1].ligne)
    elif ev.id == lstFils:
      let i = ev.index - 1
      var ids: seq[int]
      avecEtat: ids = filsAffiches
      if i >= 0 and i < ids.len:
        let f = ids[i]
        if f in dbg.filsEnPause():
          avecEtat: pause.fil = f
          listDeleteAll(lstPile)
          for c in dbg.pileFil(f):
            discard listAdd(lstPile, "   " & c.predicat & " : " & c.but & "   (" & extractFilename(c.fichier) & ":" & $c.ligne & ")")
          afficherVariables(f, 0)
    elif ev.id == tblVars:
      let i = ev.index - 1
      var v: VarInfo
      var ok = false
      avecEtat:
        if i >= 0 and i < varsAffichees.len:
          v = varsAffichees[i]
          ok = true
      if ok and v.modifiable:
        edVar.state = csActive
        btnVarSet.state = csActive
        edVar.value = (if v.libre: "" else: v.valeur)
      else:
        edVar.state = csGrayed
        btnVarSet.state = csGrayed
  of evChange:
    if ev.id == edRefSearch: remplirReference()
    elif ev.id == edId:
      mettreTitre()
      planifierAnalyse()
  of evKeyDown:
    if ev.id == edIn and int(ev.key) in [KReturn, KKpEnter]: envoyerSaisie()
    elif ev.id == edVar and int(ev.key) in [KReturn, KKpEnter]: appliquerVariable()
  of evClick:
    if paneL.handleClick(ev.id) or paneB.handleClick(ev.id): return
    if ev.id == btnOuvrir: surMenu("File" & TreeSep & "Open folder…")
    elif ev.id == btnNouveau: surMenu("File" & TreeSep & "New file")
    elif ev.id == btnSave: discard enregistrer(editorActiveUid(edId))
    elif ev.id == btnConsulter: consulterCourant()
    elif ev.id == btnBut: executerBut(false)
    elif ev.id == btnDebug: executerBut(true)
    elif ev.id == btnCont: reprendre(mdContinuer)
    elif ev.id == btnEntrer: reprendre(mdEntrer)
    elif ev.id == btnPasser: reprendre(mdPasser)
    elif ev.id == btnSortir: reprendre(mdSortir)
    elif ev.id == btnPause: dbg.pauseDemandee.store(true)
    elif ev.id == btnStop: arreter()
    elif ev.id == btnEnvoyer: envoyerSaisie()
    elif ev.id == btnSuivante: envoyerCommande(Commande(genre: ccSuivante))
    elif ev.id == btnVarSet: appliquerVariable()
  of evWindowClose:
    if paneL.handleClose(ev.id) or paneB.handleClose(ev.id): return
    if ev.id != gWin: return
    arreter()
    envoyerCommande(Commande(genre: ccQuitter))
    quitApplication()
  else: discard

proc gestionnaire(ev: var Event) {.nimcall, gcsafe.} =
  {.cast(gcsafe).}: traiterEvenement(ev)

proc analyseurPl(lines: seq[string], toks: var seq[seq[Token]], csd: var seq[CsdBlock], maxLevel: var int) {.nimcall.} =
  var st = lsNormal
  var d = 0
  toks.setLen(lines.len)
  for i, l in lines: toks[i] = lexPrologLine(l, st, d)
  csd = prologCsd(lines, toks, maxLevel)

proc construireInterface() =
  extensionsProlog = @[".pl", ".pro", ".prolog", ".nql"]
  analyseurProlog = analyseurPl
  chargerReference()
  dbg = nouveauDebogueur()
  dbg.surPause = surPause
  dbg.surReprise = surReprise
  {.cast(gcsafe).}: fileCmd = initDeque[Commande]()
  win = newWindow(AppName, 1500, 920, gestionnaire, layout = lkBorder, theme = themeFor(true, 0))
  win.placed = true
  win.placeX = 40
  win.placeY = 40
  gWin = win.id
  win.root.margin = 0
  win.root.spacing = 0
  let haut = win.addChild(newContainer(lkVertical, 0, 0))
  haut.dock = dkTop
  mnu = haut.addChild(newMenuBar()).id
  construireMenu(mnu)
  let bar = haut.addChild(newContainer(lkHorizontal, 2, 1))
  proc ib(icone, titre, aide: string): ControlId = bar.iconTool(icone, titre, aide).id
  btnOuvrir = ib("ouvrir", "Open folder", "project folder")
  btnNouveau = ib("nouveau", "New file", "Ctrl+N")
  btnSave = ib("enregistrer", "Save", "Ctrl+S")
  bar.toolSeparator()
  btnConsulter = ib("verifier", "Consult", "Ctrl+R: load the current file")
  btnBut = ib("executer", "Run a goal", "Ctrl+G")
  btnDebug = ib("deboguer", "Debug", "F5: debug a goal (breakpoints, stepping)")
  bar.toolSeparator()
  btnCont = ib("continuer", "Continue", "F5 (when paused)")
  btnEntrer = ib("pasapas", "Step into", "F11: step into the calls")
  btnPasser = ib("pasprincipal", "Step over", "F10: step over the calls")
  btnSortir = ib("sortir", "Step out", "Shift+F11: until the predicate exits")
  btnPause = ib("pause", "Pause", "interrupt at the next call")
  btnStop = ib("arreter", "Stop", "Shift+F5")
  bar.toolSpacer()
  btnPaneL = ib("masquer", "Project / Outline / Reference", "")
  btnWinL = ib("fenetre", "Project / Outline / Reference", "")
  bar.toolSeparator()
  btnPaneB = ib("descendre", "Console / Problems / Debugger", "")
  btnWinB = ib("fenetre", "Console / Problems / Debugger", "")
  let sb = win.addChild(newContainer(lkHorizontal, 0, 6))
  sb.dock = dkBottom
  sb.fixedHeight = 20
  let ls = sb.addChild(newLabel(" Ready"))
  ls.weight = 1
  lblStatus = ls.id
  let lp = sb.addChild(newLabel("Ln 1, Col 1"))
  lp.fixedWidth = 130
  lblPos = lp.id
  let spG = win.addChild(newSplitter(vertical = true, position = 0.22))
  spG.dock = dkCenter
  spG.thickness = 4
  let hoteG = spG.addChild(newContainer(lkBorder, 0, 0))
  let gauche = hoteG.addChild(newTab())
  gauche.dock = dkCenter
  tabLeft = gauche.id
  let pgProj = gauche.addPage("Project", lkVertical)
  let tp = pgProj.addChild(newTreeView())
  tp.weight = 1
  trProj = tp.id
  let pgStruct = gauche.addPage("Outline", lkVertical)
  let to = pgStruct.addChild(newTreeView())
  to.weight = 1
  trOutline = to.id
  let pgRef = gauche.addPage("Reference", lkBorder)
  let rech = pgRef.addChild(newEdit(placeholder = "Search (name, package, description…)"))
  rech.dock = dkTop
  edRefSearch = rech.id
  let spR = pgRef.addChild(newSplitter(vertical = false, position = 0.45))
  spR.dock = dkCenter
  spR.thickness = 4
  trRef = spR.addChild(newTreeView()).id
  mdRef = spR.addChild(newMarkdownView("### Reference\n\nChoose a package or a predicate. " &
    "When this page is shown, the entry follows the predicate under the editor cursor.")).id
  let droite = spG.addChild(newSplitter(vertical = false, position = 0.68))
  droite.thickness = 4
  let ed = newLexisEditor()
  ed.plainNumbers = true     # plain line numbers (not the wdlexis+ markers every 10 lines)
  let hoteEd = droite.addChild(newContainer(lkBorder, 0, 0))
  let e2 = hoteEd.addChild(ed)
  e2.dock = dkCenter
  edId = ed.id
  let hoteB = droite.addChild(newContainer(lkBorder, 0, 0))
  let bas = hoteB.addChild(newTab())
  bas.dock = dkCenter
  tabBottom = bas.id
  let pgCon = bas.addPage("Console", lkBorder)
  let ligneIn = pgCon.addChild(newContainer(lkHorizontal, 1, 2))
  ligneIn.dock = dkBottom
  let ei = ligneIn.addChild(newEdit(placeholder = "?- query (Enter); \";\": next solution; input for read/1"))
  ei.weight = 1
  edIn = ei.id
  btnEnvoyer = ligneIn.iconTool("envoyer", "Send", "Enter").id
  btnSuivante = ligneIn.iconTool("continuer", "Next solution", "\";\"").id
  let eo = pgCon.addChild(newEdit("", multiline = true, placeholder = "Program output and answers"))
  eo.dock = dkCenter
  edOut = eo.id
  let pgProb = bas.addPage("Problems", lkVertical)
  let tb = pgProb.addChild(newTable(multiSelection = false))
  tb.weight = 1
  tblProb = tb.id
  tableAddColumn(tblProb, "Type", 110)
  tableAddColumn(tblProb, "File", 160)
  tableAddColumn(tblProb, "Line", 60, alRight)
  tableAddColumn(tblProb, "Message", 700)
  let pgDbg = bas.addPage("Debugger", lkBorder)
  let spD = pgDbg.addChild(newSplitter(vertical = true, position = 0.18))
  spD.dock = dkCenter
  spD.thickness = 4
  let colFils = spD.addChild(newContainer(lkVertical, 2, 2))
  discard colFils.addChild(newLabel("Threads"))
  let lf = colFils.addChild(newListBox())
  lf.weight = 1
  lstFils = lf.id
  let spD2 = spD.addChild(newSplitter(vertical = true, position = 0.45))
  spD2.thickness = 4
  let colPile = spD2.addChild(newContainer(lkVertical, 2, 2))
  discard colPile.addChild(newLabel("Stack (port, goal, frames)"))
  let lk = colPile.addChild(newListBox())
  lk.weight = 1
  lstPile = lk.id
  let colVars = spD2.addChild(newContainer(lkBorder, 2, 2))
  let lv = colVars.addChild(newLabel("Variables of the selected frame"))
  lv.dock = dkTop
  let rowV = colVars.addChild(newContainer(lkHorizontal, 1, 4))
  rowV.dock = dkBottom
  let ev = rowV.addChild(newEdit(placeholder = "new value (Prolog term, Enter to bind)"))
  ev.weight = 1
  ev.state = csGrayed
  edVar = ev.id
  let bv = rowV.iconTool("verifier", "Apply", "binds the variable (undone on backtracking)")
  bv.state = csGrayed
  btnVarSet = bv.id
  let tv = colVars.addChild(newTable(multiSelection = false))
  tv.dock = dkCenter
  tblVars = tv.id
  tableAddColumn(tblVars, "Name", 120)
  tableAddColumn(tblVars, "Value", 420)
  tableAddColumn(tblVars, "State", 70)
  tableAddColumn(tblVars, "", 90)
  {.cast(gcsafe).}:
    paneL = newDockPane("Project / Outline / Reference - " & AppName, hoteG, gauche,
                        Button(control(btnPaneL)), Button(control(btnWinL)), gestionnaire, 380, 860)
    paneB = newDockPane("Console / Problems / Debugger - " & AppName, hoteB, bas,
                        Button(control(btnPaneB)), Button(control(btnWinB)), gestionnaire, 1000, 360,
                        hideIcon = "descendre", showIcon = "monter")
  editorSetHoverProvider(edId, fournisseurInfobulle)
  editorSetOptions(edId, true, true)
  editorSetFontSize(edId, taillePolice)
  editorSetWelcome(edId, @[AppName & " " & versionNimQL, "Prolog in Nim: modules, threads, databases, FFI, debugger",
                           "", "Ctrl+N new file · Open folder: project", "Ctrl+R consult · Ctrl+G run a goal · F5 debug"])
  remplirReference()
  rafraichirBoutons()
  createThread(filTravail, corpsTravail, 0)
  if paramCount() >= 1:
    let a = absolutePath(paramStr(1))
    if dirExists(a): ouvrirDossier(a)
    elif fileExists(a):
      ouvrirDossier(a.parentDir)
      discard ouvrirFichier(a)

when isMainModule:
  construireInterface()
  runApplication()
