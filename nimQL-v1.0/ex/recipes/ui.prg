&& CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
&& ui.prg: the window of the recipe finder; the reasoning is done by Prolog (paquet nimql)
procedure DEMARRER()
  ui = paquet("interface")
  pl = paquet("nimql")
  fen = ui.fenetre{titre = "Recipe finder", largeur = 620, hauteur = 420, disposition = "horizontal"}
  gauche = fen:ajouter(ui.colonne())
  gauche.largeurfixe = 190
  gauche:ajouter(ui.etiquette("What is in your kitchen?"))
  noms = {}
  pour chaque r dans pl.query_all("ingredient(I)", 100)
    noms[#noms + 1] = r.i
  suivant
  cases = gauche:ajouter(ui.cases())
  pour chaque n dans noms
    cases:ajouteroption(n)
  suivant
  droite = fen:ajouter(ui.colonne())
  droite.etirer = vrai
  titre = droite:ajouter(ui.etiquette("Select ingredients on the left."))
  tab = droite:ajouter(ui.tableau())
  tab.etirer = vrai
  tab:ajoutercolonne("Recipe", 150)
  tab:ajoutercolonne("Missing", 200)
  cases.surchangement = @CHERCHER
  ui.executer()
retourner

procedure CHERCHER(ev)
  locale choisis = {}
  pour i = 1 a #noms
    si cases:coche(i)
      choisis[#choisis + 1] = noms[i]
    finsi
  suivant
  locale liste = "[" + joindre(choisis, ",") + "]"
  tab:vider()
  locale n = 0
  pour chaque r dans pl.query_all("suggestion(" + liste + ", R, M)", 50)
    tab:ajouterligne(r.r, r.m)
    n = n + 1
  suivant
  titre.libelle = n + " suggestion(s)"
retourner
