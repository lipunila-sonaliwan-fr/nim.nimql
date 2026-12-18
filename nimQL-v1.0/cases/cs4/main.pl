% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% main.pl - case study 4: a library catalog with windows (generate with nimqlgen --type=gui)
:- use_module(catalog).
:- initialization(main, main).

main :-
    (   catch(console_window(minimized), _, fail)
    ->  lexis_load('ui.prg'),
        lexis_call(demarrer, [], _)
    ;   % in the console: the same questions as the window, as a test
        count(N), format("~d books~n", [N]),
        record(1, _, T, A, Y, _, _, St), format("record 1: ~w, ~w (~w), ~w~n", [T, A, Y, St]),
        findall(P-T2, search(lindqvist, any, P, T2, _, _), R), format("search 'lindqvist': ~w~n", [R]),
        findall(G, genre(G), Gs), format("genres: ~w~n", [Gs]),
        report('catalog.pdf', Pages), format("catalog.pdf: ~d page(s)~n", [Pages])
    ).
