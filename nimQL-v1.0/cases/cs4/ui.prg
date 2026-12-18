&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& ui.prg: the windows of the library catalog. Every piece of data comes from Prolog (package nimql).

procedure DEMARRER()
  ui = paquet("interface")
  pl = paquet("nimql")
  courant = 1
  total = pl.query("count(N)").n
  fen = ui.fenetre{titre = "Library catalog", largeur = 560, hauteur = 400, disposition = "bordure"}
  menu = fen:ajouter(ui.barremenu())
  menu.ancrage = "haut"
  menu:ajouter("File", "Print the catalog…")
  menu:ajouter("File", "Quit")
  menu:ajouter("Record", "First")
  menu:ajouter("Record", "Previous")
  menu:ajouter("Record", "Next")
  menu:ajouter("Record", "Last")
  menu:ajouter("Search", "Find…")
  menu:ajouter("Help", "About")
  menu.surselection = @MENU
  fiche = fen:ajouter(ui.conteneur("grille"))
  fiche.ancrage = "centre"
  fiche.colonnes = 2
  champs = {}
  pour chaque nom dans {"Title", "Author", "Year", "Genre", "Shelf", "Status"}
    fiche:ajouter(ui.etiquette(nom))
    champs[nom] = fiche:ajouter(ui.saisie(""))
  suivant
  bas = fen:ajouter(ui.rangee())
  bas.ancrage = "bas"
  b1 = bas:ajouter(ui.bouton("|<"))
  b2 = bas:ajouter(ui.bouton("<"))
  position = bas:ajouter(ui.etiquette("", "centre"))
  position.etirer = vrai
  b3 = bas:ajouter(ui.bouton(">"))
  b4 = bas:ajouter(ui.bouton(">|"))
  b1.surclic = @PREMIER
  b2.surclic = @PRECEDENT
  b3.surclic = @SUIVANT
  b4.surclic = @DERNIER
  AFFICHER()
  ui.executer()
retourner

procedure AFFICHER()
  locale r = pl.query("record(" + courant + ", Id, T, A, Y, G, Sh, St)")
  champs["Title"].valeur = r.t
  champs["Author"].valeur = r.a
  champs["Year"].valeur = "" + r.y
  champs["Genre"].valeur = r.g
  champs["Shelf"].valeur = r.sh
  champs["Status"].valeur = r.st
  position.libelle = "record " + courant + " / " + total
retourner

procedure PREMIER(ev)
  courant = 1
  AFFICHER()
retourner

procedure PRECEDENT(ev)
  si courant > 1
    courant = courant - 1
  finsi
  AFFICHER()
retourner

procedure SUIVANT(ev)
  si courant < total
    courant = courant + 1
  finsi
  AFFICHER()
retourner

procedure DERNIER(ev)
  courant = total
  AFFICHER()
retourner

procedure MENU(ev)
  locale choix = ev.chemin[#ev.chemin]
  si choix = "First"
    PREMIER(nul)
  sinonsi choix = "Previous"
    PRECEDENT(nul)
  sinonsi choix = "Next"
    SUIVANT(nul)
  sinonsi choix = "Last"
    DERNIER(nul)
  sinonsi choix = "Find…"
    RECHERCHE()
  sinonsi choix = "Print the catalog…"
    IMPRIMER()
  sinonsi choix = "Quit"
    fen:fermer()
  sinon
    ui.alerte("Library catalog: a nimQL case study. The data and the rules are in Prolog, the windows in Lexis+.", "information", "About")
  finsi
retourner

&& ---------------------------------------------------------------- the search window
procedure RECHERCHE()
  rfen = ui.fenetre{titre = "Find a book", largeur = 520, hauteur = 340, disposition = "bordure"}
  locale haut = rfen:ajouter(ui.rangee())
  haut.ancrage = "haut"
  texte = haut:ajouter(ui.saisie{indication = "words of the title or of the author"})
  texte.etirer = vrai
  genres = {"any"}
  pour chaque g dans pl.query_all("genre(G)", 0)
    genres[#genres + 1] = g.g
  suivant
  genre = haut:ajouter(ui.combo())
  pour chaque g dans genres
    genre:ajouter(g)
  suivant
  genre:selectionner(1)
  locale ok = haut:ajouter(ui.bouton("Search", {defaut = vrai}))
  resultats = rfen:ajouter(ui.tableau())
  resultats.ancrage = "centre"
  resultats:ajoutercolonne("#", 40)
  resultats:ajoutercolonne("Title", 250)
  resultats:ajoutercolonne("Author", 140)
  resultats:ajoutercolonne("Year", 50)
  ok.surclic = @CHERCHER
  texte.survalidation = @CHERCHER
  resultats.surdoubleclic = @OUVRIR
  CHERCHER(nul)
retourner

procedure CHERCHER(ev)
  && quotes are doubled, so that the text typed by the user stays a Prolog atom
  locale t = remplacertexte(texte.valeur, "'", "''")
  locale g = genres[genre.num] ou "any"
  resultats:vider()
  pour chaque r dans pl.query_all("search('" + t + "', " + g + ", P, T, A, Y)", 0)
    resultats:ajouterligne("" + r.p, r.t, r.a, "" + r.y)
  suivant
retourner

procedure OUVRIR(ev)
  locale i = resultats:selection()
  si i > 0
    courant = nombre(resultats:cellule(i, 1))
    AFFICHER()
    rfen:fermer()
  finsi
retourner

&& ---------------------------------------------------------------- the report
procedure IMPRIMER()
  && Prolog writes the report (publication package), the window only tells where it is
  locale r = pl.query("report('catalog.pdf', Pages)")
  ui.alerte("The catalog was written to catalog.pdf (" + r.pages + " pages).", "information", "Print the catalog")
retourner
