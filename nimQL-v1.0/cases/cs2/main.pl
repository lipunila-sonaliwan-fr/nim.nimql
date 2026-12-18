% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% main.pl - case study 2: a grammar of toki pona
:- use_module(lexicon).
:- use_module(grammar).
:- use_module(gloss).
:- use_module(tree).

% ---------------------------------------------------------------- from text to sentences
% sentences(+Text, -Sentences): Sentences is a list of s(Words, Punctuation)
sentences(Text, Ss) :-
    atom_codes(Text, Cs),
    phrase(sents(Ss), Cs).

sents([s(Ws, P)|Ss]) --> blanks, words(Ws), { Ws \== [] }, !, end(P), sents(Ss).
sents([]) --> blanks.

words([W|Ws]) --> word_(W), !, blanks_inline, words(Ws).
words([]) --> [].

% a capitalized word that is not a word of the language is a proper name: jan Ali
word_(W) --> letters(Ls), { Ls \== [], atom_codes(W0, Ls), downcase_atom(W0, W1),
                            ( Ls = [C|_], code_type(C, upper), \+ known(W1) -> W = name(W0) ; W = W1 ) }.
letters([L|Ls]) --> [L], { code_type(L, alpha) }, !, letters(Ls).
letters([]) --> [].

end(P) --> [C], { memberchk(C, `.!?:`) }, !, { atom_codes(P, [C]) }.
end('.') --> [].

blanks --> [C], { code_type(C, space) ; C == 0', }, !, blanks.
blanks --> [].
blanks_inline --> [C], { C == 0'  ; C == 0', ; C == 0'\n }, !, blanks_inline.
blanks_inline --> [].

% ---------------------------------------------------------------- analysis of one sentence
analyse(s(Ws, P)) :-
    maplist([W, A]>>( W = name(A) -> true ; A = W ), Ws, Plain),
    atomic_list_concat(Plain, ' ', Text),
    format("~n~w~w~n", [Text, P]),
    (   include([W]>>( \+ known(W) ), Ws, Unknown), Unknown \== []
    ->  format("  unknown word(s): ~w~n", [Unknown])
    ;   phrase(sentence(T), Ws)
    ->  gloss(T, G), format("  \"~w\"~n", [G]), draw(T)
    ;   writeln('  not a sentence of this grammar')
    ).

known(name(_)) :- !.
known(W) :- ( word(W, _, _, _) ; pronoun(W, _) ; particle(W) ), !.

% ---------------------------------------------------------------- generation
% all the sentences of the form SUBJECT li VERB e OBJECT with a small vocabulary
generated(S) :-
    member(Subj, [jan, soweli, waso]),
    member(Verb, [moku, lukin]),
    member(Obj, [kili, telo]),
    Ws = [Subj, li, Verb, e, Obj],
    phrase(sentence(T), Ws),
    gloss(T, G),
    atomic_list_concat(Ws, ' ', A),
    format(atom(S), "~w -> ~w", [A, G]).

main :-
    Text = 'mi moku e kili. jan pi ma tomo li toki e toki pona.
            tenpo pini la soweli lili li lape lon tomo mi!
            sina moku ala moku? o lukin e sitelen ni. mi wile ala lape.
            waso en kala li lon telo. mi li moku. jan Ali li moku e kili loje. mi en jan Ali li musi.',
    sentences(Text, Ss),
    length(Ss, N), format("~d sentences~n", [N]),
    forall(member(S, Ss), analyse(S)),
    nl, writeln('Generated sentences (the first 5):'),
    findall(G, generated(G), Gs), length(Gs, NG),
    forall(( nth1(I, Gs, G), I =< 5 ), format("  ~w~n", [G])),
    format("  ... ~d sentences in all~n", [NG]).
