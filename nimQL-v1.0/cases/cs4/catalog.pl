% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% catalog.pl: the catalog of a small (fictional) library, and the questions the window asks
:- module(catalog, [count/1, record/8, genre/1, search/6, report/2, loan/2]).
:- dynamic loan/2.

% book(Id, Title, Author, Year, Genre, Shelf): invented titles and authors
book(b01, 'The Lighthouse Keeper''s Almanac', 'Irene Calloway', 1998, novel, 'A-12').
book(b02, 'A Short History of Bridges', 'Tomas Wexley', 2011, history, 'H-03').
book(b03, 'Seven Winters in Tallinder', 'Mara Okonkwo', 2005, novel, 'A-07').
book(b04, 'The Patient Garden', 'Lucien Abernathy', 2016, science, 'S-21').
book(b05, 'Counting Stars with Grandmother', 'Pia Lindqvist', 2019, children, 'C-02').
book(b06, 'Salt Roads of the North', 'Tomas Wexley', 2003, travel, 'T-05').
book(b07, 'Notes on Small Machines', 'Hana Moreau', 2021, science, 'S-08').
book(b08, 'The Glass Orchard', 'Irene Calloway', 2008, novel, 'A-12').
book(b09, 'Evening Psalms', 'Oscar Mbeki', 1994, poetry, 'P-01').
book(b10, 'Maps of Forgotten Islands', 'Pia Lindqvist', 2014, travel, 'T-09').
book(b11, 'The Clockmaker''s Daughter', 'Mara Okonkwo', 2012, novel, 'A-07').
book(b12, 'Why Rivers Bend', 'Lucien Abernathy', 2009, science, 'S-21').
book(b13, 'The Reluctant Dragon of Pell', 'Pia Lindqvist', 2017, children, 'C-02').
book(b14, 'Letters from the Silk Road', 'Hana Moreau', 1999, history, 'H-11').
book(b15, 'Harbor Lights', 'Oscar Mbeki', 2002, poetry, 'P-01').
book(b16, 'An Atlas of Clouds', 'Lucien Abernathy', 2020, science, 'S-21').
book(b17, 'The Quiet Revolution of 1848', 'Tomas Wexley', 2018, history, 'H-03').
book(b18, 'Paper Boats', 'Oscar Mbeki', 2010, poetry, 'P-02').
book(b19, 'The Owl Who Counted Backwards', 'Pia Lindqvist', 2022, children, 'C-03').
book(b20, 'Twelve Days in Andalucia', 'Hana Moreau', 2007, travel, 'T-05').

loan(b03, '2026-12-02').
loan(b10, '2026-12-11').
loan(b16, '2026-12-15').

% the records, in alphabetical order of the titles
ordered(Ids) :- findall(T-Id, book(Id, T, _, _, _, _), L), keysort(L, S), pairs_values(S, Ids).

count(N) :- aggregate_all(count, book(_, _, _, _, _, _), N).

% record(+Position, -Id, -Title, -Author, -Year, -Genre, -Shelf, -Status)
record(I, Id, T, A, Y, G, Sh, Status) :-
    ordered(Ids), nth1(I, Ids, Id),
    book(Id, T, A, Y, G, Sh),
    (   loan(Id, D) -> format(atom(Status), "on loan since ~w", [D]) ; Status = available ).

genre(G) :- setof(X, T^A^Y^S^I^book(I, T, A, Y, X, S), Gs), member(G, Gs).

% search(+Text, +Genre, -Position, -Title, -Author, -Year): Text in the title or the author
search(Text, Genre, Pos, T, A, Y) :-
    downcase_atom(Text, Low),
    ordered(Ids), nth1(Pos, Ids, Id),
    book(Id, T, A, Y, G, _),
    ( Genre == any -> true ; G == Genre ),
    downcase_atom(T, LT), downcase_atom(A, LA),
    ( Low == '' -> true ; sub_atom(LT, _, _, _, Low) -> true ; sub_atom(LA, _, _, _, Low) ).

% report(+File, -Pages): the catalog by genre, as a PDF (publication package of Lexis+)
report(File, Pages) :-
    count(N), aggregate_all(count, loan(_, _), L),
    findall(Section, ( genre(G), genre_section(G, Section) ), Sections),
    atomic_list_concat(Sections, Body),
    format(atom(Md),
"# Catalog of the library

The library holds **~d books**; **~d** are currently on loan. This report lists them by genre, in alphabetical order of the titles.

~w", [N, L, Body]),
    lexis_package(publication, Pub),
    lexis_call(Pub, pdf, [File, Md, [titre='Library catalog', format=a4, numeroter=true,
                                     pied='Library catalog||page {page} of {pages}']], Info),
    memberchk(pages-Pages, Info).

genre_section(G, Section) :-
    findall(Row, ( book(Id, T, A, Y, G, Sh),
                   ( loan(Id, _) -> St = 'on loan' ; St = '' ),
                   format(atom(Row), "| ~w | ~w | ~w | ~w | ~w |~n", [T, A, Y, Sh, St]) ), Rows0),
    msort(Rows0, Rows), length(Rows, N),
    atomic_list_concat(Rows, Table),
    upcase_atom(G, _), sub_atom(G, 0, 1, _, F), upcase_atom(F, UF), sub_atom(G, 1, _, 0, R),
    format(atom(Section), "## ~w~w (~d)~n~n| Title | Author | Year | Shelf | Status |~n|---|---|---:|---|---|~n~w~n", [UF, R, N, Table]).
