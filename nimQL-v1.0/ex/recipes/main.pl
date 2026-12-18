% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% main.pl: the knowledge (Prolog) of the recipe finder; the window is in ui.prg (Lexis+)
:- initialization(main, main).

recipe(omelette,        [eggs, butter, salt]).
recipe(pancakes,        [eggs, flour, milk, butter, sugar]).
recipe('french toast',  [bread, eggs, milk, sugar]).
recipe('tomato salad',  [tomato, onion, olive_oil, salt]).
recipe(bruschetta,      [bread, tomato, garlic, olive_oil]).
recipe('garlic bread',  [bread, butter, garlic]).
recipe(crepes,          [eggs, flour, milk]).

ingredient(I) :- setof(X, R^Is^(recipe(R, Is), member(X, Is)), L), member(I, L).

% match(+Have, -Recipe, -Missing): Missing is what lacks to cook Recipe
match(Have, Recipe, Missing) :-
    recipe(Recipe, Needed),
    subtract(Needed, Have, Missing).

% suggestion(+Have, -Recipe, -MissingText): best recipes first, at most 2 missing ingredients
suggestion(Have, Recipe, Text) :-
    findall(N-(R-M), ( match(Have, R, M), length(M, N), N =< 2 ), L),
    keysort(L, Sorted),
    member(_-(Recipe-Missing), Sorted),
    (   Missing == [] -> Text = '(nothing: cook it!)'
    ;   atomic_list_concat(Missing, ', ', Text)
    ).

main :-
    catch(console_window(minimized), _, true),   % hides the output window
    lexis_load('ui.prg'),
    lexis_call(demarrer, [], _).
