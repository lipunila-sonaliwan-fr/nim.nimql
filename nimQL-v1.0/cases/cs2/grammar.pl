% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% grammar.pl: a DCG of toki pona; each rule builds its part of the parse tree
:- module(grammar, [sentence//1]).
:- use_module(lexicon).

% sentence: an optional context ending with "la", then a clause
sentence(la(C, S)) --> context(C), [la], !, clause(S).
sentence(S) --> clause(S).

context(C) --> noun_phrase(C).

clause(cmd(Ps)) --> [o], !, predicates(Ps).
clause(cl(S, Ps)) --> subject(S), { \+ bare_mi_sina(S) }, [li], predicates(Ps).
% "mi" and "sina" alone as subject: no "li"
clause(cl(pro(P), Ps)) --> [P], { memberchk(P, [mi, sina]) }, \+ [li], predicates(Ps).

% "mi li" is not toki pona; "mi mute li" (we) is; "mi moku li lape" is "I eat and sleep"
bare_mi_sina(np(w(P), Ms)) :-
    memberchk(P, [mi, sina]),
    \+ ( Ms \== [], forall(member(M, Ms), memberchk(M, [mute, tu, ale])) ).

subject(S) --> noun_phrase(N), ( [en] -> subject(S2), { S = and(N, S2) } ; { S = N } ).

% one or several predicates, joined by "li"
predicates([P|Ps]) --> predicate(P), ( [li] -> predicates(Ps) ; { Ps = [] } ).

predicate(pp(P, NP)) --> [P], { preposition(P, _) }, noun_phrase(NP), \+ [e].
predicate(pred(V, Objs, Pps)) --> verb_phrase(V), objects(Objs), prep_phrases(Pps).

verb_phrase(yesno(W)) --> [W, ala, W], !.
verb_phrase(not(pv(PV, V))) --> [PV, ala], { preverb(PV, _) }, !, verb_phrase(V).
verb_phrase(pv(PV, V)) --> [PV], { preverb(PV, _) }, verb_phrase(V).
verb_phrase(not(V)) --> head(H), modifiers(Ms), [ala], !, { V = v(H, Ms) }.
verb_phrase(v(H, Ms)) --> head(H), modifiers(Ms).

objects([O|Os]) --> [e], !, noun_phrase(O), objects(Os).
objects([]) --> [].

prep_phrases([pp(P, NP)|Ps]) --> [P], { preposition(P, _) }, noun_phrase(NP), !, prep_phrases(Ps).
prep_phrases([]) --> [].

% noun phrase: a head (a word or a fixed expression), modifiers, and "pi" groups
noun_phrase(np(H, Ms)) --> head(H), modifiers(Ms).

head(c(Ws)) --> { compound(Ws, _) }, Ws.
head(w(W)) --> [W], { content(W), W \== ala, \+ preposition(W, _) }.

modifiers([pi(NP)|Ms]) --> [pi], !, noun_phrase(NP), modifiers(Ms).
modifiers([M|Ms]) --> [M], { content(M), M \== ala, \+ preposition(M, _), \+ pronoun(M, _) }, modifiers(Ms).
modifiers([M]) --> [M], { pronoun(M, _) }.                  % "tomo mi": my house
modifiers([name(N)|Ms]) --> [name(N)], modifiers(Ms).          % "jan Ali": the person Ali
modifiers([]) --> [].
