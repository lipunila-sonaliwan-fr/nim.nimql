# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
#   IDE - Prolog: highlighting tokens (editor interface: TokKind, Token,
#   LexState) and control structure diagram (CSD) in the style of jGRASP, adapted to Prolog:
#     predicate (procedure)       cbRoutine  : all its clauses, one mark per clause;
#     if-then-else ( -> ; )       cbIf       : diamond, marks at the alternatives;
#     disjunction ( ; )           cbCase     : diamond, marks at the alternatives;
#     negation \+ ( )             cbWhen     : dotted diamond;
#     catch/3                     cbTry      : triangle, mark at the recovery;
#     findall, forall, bagof...   cbLoop     : double bar (iteration by backtracking);
#     directive :- ...            cbSection.
#   Only structures spanning several lines are drawn (as for Lexis+).

import std/[strutils, sets]
import lexistok
from codeeditor import CsdBlock, CsdKind

var predicatsConnus*: HashSet[string]
  ## names of built-in and library predicates (highlighted as "built-in function")

const MotsControle = ["is", "mod", "rem", "div", "xor", "rdiv", "divmod"]
const ButsBoucle = ["findall", "forall", "aggregate_all", "bagof", "setof", "foreach", "foldl", "maplist",
                    "between", "repeat", "thread_create", "concurrent_forall", "include", "exclude"]
const Symboles = {'+', '-', '*', '/', '\\', '^', '<', '>', '=', '~', ':', '.', '?', '@', '#', '&', '$'}

proc lexPrologLine*(line: string, state: var LexState, depth: var int): seq[Token] =
  ## tokens of a line; state = lsBlockComment inside a /* */ comment
  var i = 0
  let n = line.len
  template push(k: TokKind, a, b: int) =
    if b > a: result.add Token(kind: k, start: a, len: b - a)
  if state == lsBlockComment:
    let f = line.find("*/")
    if f < 0:
      push(tkComment, 0, n)
      return
    push(tkComment, 0, f + 2)
    i = f + 2
    state = lsNormal
  var debutLigne = true
  while i < n:
    let c = line[i]
    if c in {' ', '\t', '\r'}:
      inc i
      continue
    if c == '%':
      push(if i + 1 < n and line[i + 1] in {'!', '%'}: tkDocComment else: tkComment, i, n)
      return
    if c == '/' and i + 1 < n and line[i + 1] == '*':
      let f = line.find("*/", i + 2)
      if f < 0:
        push(tkComment, i, n)
        state = lsBlockComment
        return
      push(tkComment, i, f + 2)
      i = f + 2
      continue
    if c in {'"', '\'', '`'}:
      var j = i + 1
      while j < n:
        if line[j] == '\\': j += 2
        elif line[j] == c:
          if j + 1 < n and line[j + 1] == c: j += 2
          else: break
        else: inc j
      let fin = min(j + 1, n)
      # quoted atom followed by "(": predicate name
      if c == '\'' and fin < n and line[fin] == '(': push(tkProcName, i, fin)
      else: push(tkString, i, fin)
      i = fin
      debutLigne = false
      continue
    if c in {'0'..'9'}:
      var j = i
      if c == '0' and j + 1 < n and line[j + 1] == '\'':
        j += 2
        if j < n and line[j] == '\\': inc j
        if j < n: inc j
      elif c == '0' and j + 1 < n and line[j + 1] in {'x', 'o', 'b'}:
        j += 2
        while j < n and line[j] in HexDigits: inc j
      else:
        while j < n and line[j] in {'0'..'9', '_'}: inc j
        if j + 1 < n and line[j] == '.' and line[j + 1] in {'0'..'9'}:
          inc j
          while j < n and line[j] in {'0'..'9'}: inc j
        if j < n and line[j] in {'e', 'E'} and j + 1 < n and line[j + 1] in {'0'..'9', '+', '-'}:
          inc j
          if line[j] in {'+', '-'}: inc j
          while j < n and line[j] in {'0'..'9'}: inc j
      push(tkNumber, i, j)
      i = j
      debutLigne = false
      continue
    if c in {'A'..'Z', '_'}:
      var j = i
      while j < n and line[j] in {'a'..'z', 'A'..'Z', '0'..'9', '_'}: inc j
      push(tkType, i, j)           # variable
      i = j
      debutLigne = false
      continue
    if c in {'a'..'z'} or ord(c) >= 128:
      var j = i
      while j < n and (line[j] in {'a'..'z', 'A'..'Z', '0'..'9', '_'} or ord(line[j]) >= 128): inc j
      let w = line[i ..< j]
      let appel = j < n and line[j] == '('
      let k = if w in MotsControle: tkKeyword
              elif i == 0 and (appel or j >= n or line[j] in {' ', ':', ',', '.', '-'}): tkProcName   # clause head
              elif w in predicatsConnus: tkBuiltin
              else: tkText
      push(k, i, j)
      i = j
      debutLigne = false
      continue
    if c in {'(', ')', '[', ']', '{', '}', ',', '|'}:
      push(tkPunct, i, i + 1)
      inc i
      continue
    if c == '!' or c == ';':
      push(tkKeyword, i, i + 1)
      inc i
      continue
    if c in Symboles:
      var j = i
      while j < n and line[j] in Symboles: inc j
      let w = line[i ..< j]
      # end dot: "." followed by layout, the end of line or a comment
      if w == "." and (j >= n or line[j] in {' ', '\t', '%', '\r'}):
        push(tkPunct, i, j)
      elif w in [":-", "-->", "->", "*->", "\\+", "?-"]: push(tkKeyword, i, j)
      else: push(tkOperator, i, j)
      i = j
      continue
    push(tkText, i, i + 1)
    inc i
  depth = 0

proc prologCsd*(lines: seq[string], toks: seq[seq[Token]], maxLevel: var int): seq[CsdBlock] =
  ## control structure diagram (see the header)
  type Cadre = object
    genre: CsdKind
    premiere: int
    branches: seq[int]
    virgules: int            # catch/3: arguments seen
    decide: bool             # bare parenthesis: kind decided (-> seen)
    garder: bool
  var pile: seq[Cadre]
  var predicat = ""          # name of the head of the current clause
  var debutPred = -1
  var finPred = -1
  var clausesPred: seq[int]
  var debutClause = -1
  var directive = false
  var avant = ""             # text of the previous token (excluding comments)
  var avantGenre = tkText
  var avantFin = -1          # end (byte) of the previous token on the same line
  var avantLigne = -1
  maxLevel = 0
  proc fermerPredicat(res: var seq[CsdBlock], dernier: int) =
    if debutPred >= 0 and dernier > debutPred:
      var b = CsdBlock(kind: cbRoutine, first: debutPred, last: dernier, level: 0)
      for k in 1 ..< clausesPred.len: b.branches.add clausesPred[k]
      res.add b
    debutPred = -1
    clausesPred.setLen 0
  for l in 0 ..< lines.len:
    for t in toks[l]:
      if t.kind in {tkComment, tkDocComment}: continue
      let w = lines[l][t.start ..< t.start + t.len]
      if debutClause < 0:
        # first token of a clause
        debutClause = l
        directive = w in [":-", "?-"]
        if directive:
          fermerPredicat(result, finPred)
          predicat = ""
        else:
          let nom = w
          if nom != predicat:
            fermerPredicat(result, finPred)
            predicat = nom
            debutPred = l
          clausesPred.add l
      if t.kind == tkPunct:
        case w
        of "(":
          var c = Cadre(genre: cbBlock, premiere: l)
          let colle = avantLigne == l and avantFin == t.start
          if colle and avantGenre in {tkText, tkBuiltin, tkProcName, tkKeyword}:
            if avant == "catch": (c.genre = cbTry; c.garder = true)
            elif avant in ButsBoucle: (c.genre = cbLoop; c.garder = true)
            else: c.decide = true          # ordinary call: no structure
          elif avant == "\\+": (c.genre = cbWhen; c.garder = true; c.decide = true)
          else: c.genre = cbCase           # bare parenthesis: disjunction or if-then-else
          pile.add c
        of ")":
          if pile.len > 0:
            let c = pile.pop()
            let garder = c.garder or (c.genre in {cbIf, cbCase} and c.branches.len > 0)
            if garder and l > c.premiere:
              result.add CsdBlock(kind: c.genre, first: c.premiere, last: l, level: pile.len + 1, branches: c.branches)
              maxLevel = max(maxLevel, pile.len + 1)
        of ",":
          if pile.len > 0 and pile[^1].genre == cbTry:
            inc pile[^1].virgules
            if pile[^1].virgules == 2 and l > pile[^1].premiere: pile[^1].branches.add l
        of "|":
          if pile.len > 0 and pile[^1].genre in {cbCase, cbIf} and not pile[^1].decide:
            pile[^1].branches.add l
        of ".":
          if pile.len == 0:
            finPred = l
            if directive and l > debutClause:
              result.add CsdBlock(kind: cbSection, first: debutClause, last: l, level: 0)
            debutClause = -1
        else: discard
      elif t.kind == tkKeyword:
        if w == ";" and pile.len > 0 and pile[^1].genre in {cbCase, cbIf} and not pile[^1].decide:
          if pile[^1].premiere != l or true: pile[^1].branches.add l
        elif (w == "->" or w == "*->") and pile.len > 0 and pile[^1].genre in {cbCase, cbIf} and not pile[^1].decide:
          pile[^1].genre = cbIf
          pile[^1].garder = true
      avant = w
      avantGenre = t.kind
      avantFin = t.start + t.len
      avantLigne = l
  fermerPredicat(result, finPred)
  # keep only the marks on a line other than the header
  for b in result.mitems:
    var br: seq[int]
    for x in b.branches:
      if x > b.first and x <= b.last and x notin br: br.add x
    b.branches = br
