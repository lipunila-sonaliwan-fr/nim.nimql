% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% gloss.pl: a rough English gloss of a parse tree (word by word, present tense)
:- module(gloss, [gloss/2]).
:- use_module(lexicon).

gloss(T, Text) :-
    phrase(g_sentence(T), Words), !,
    atomic_list_concat(Words, ' ', T0),
    atomic_list_concat(P1, ' ,', T0), atomic_list_concat(P1, ',', T1),
    atomic_list_concat(P2, ' ?', T1), atomic_list_concat(P2, '?', T2),
    sub_atom(T2, 0, 1, _, F), upcase_atom(F, U), sub_atom(T2, 1, _, 0, R),
    atom_concat(U, R, Text).

g_sentence(la(C, S)) --> [in], g_np(C, object), [','], g_sentence(S).
g_sentence(cmd(Ps)) --> g_preds(Ps, you, command).
g_sentence(cl(S, [pred(yesno(W), Objs, Pps)])) --> !,
    { phrase(g_subject(S, Pers), Subj) }, g_aux(Pers), Subj,
    ( { verb_sense(W, V) } -> [V] ; { adj_sense(W, A) }, [be, A] ),
    g_objects(Objs), g_pps(Pps), ['? (yes or no)'].
g_sentence(cl(S, Ps)) --> g_subject(S, Person), g_preds(Ps, Person, statement).

g_subject(pro(mi), i) --> !, ['I'].
g_subject(pro(sina), you) --> !, [you].
g_subject(and(A, B), plural) --> g_np(A, subject), [and], g_np(B, subject).
g_subject(np(w(P), Ms), plural) --> { memberchk(P, [mi, sina]), Ms \== [] }, !,
    { P == mi -> E = we ; E = 'you all' }, [E].
g_subject(np(w(ona), []), third) --> !, ['he or she'].
g_subject(NP, third) --> g_np(NP, subject).

g_preds([P], Pers, Mood) --> !, g_pred(P, Pers, Mood).
g_preds([P|Ps], Pers, Mood) --> g_pred(P, Pers, Mood), [and], g_preds(Ps, Pers, Mood).

g_pred(pp(tawa, NP), Pers, Mood) --> !, g_verb('go to', Pers, Mood), g_np(NP, object).
g_pred(pp(kepeken, NP), Pers, Mood) --> !, g_verb(use, Pers, Mood), g_np(NP, object).
g_pred(pp(Prep, NP), Pers, Mood) --> { preposition(Prep, E) }, g_be(Pers, Mood), [E], g_np(NP, object).
g_pred(pred(V, Objs, Pps), Pers, Mood) --> g_vp(V, Objs, Pers, Mood), g_objects(Objs), g_pps(Pps).

% a verb when the word can be one and has an object (or no adjective use); else "is ..."
g_vp(not(V), Objs, Pers, Mood) --> !, g_vp_neg(V, Objs, Pers, Mood).
g_vp(pv(PV, V), Objs, Pers, Mood) --> !, { preverb(PV, E) }, g_verb(E, Pers, Mood), ['to'], g_vp(V, Objs, base, base).
g_vp(v(H, Ms), Objs, Pers, Mood) --> g_head_as_predicate(H, Ms, Objs, Pers, Mood).

g_vp_neg(pv(PV, V), Objs, Pers, Mood) --> !, { preverb(PV, E) }, g_dont(Pers, Mood), [E, to], g_vp(V, Objs, base, base).
g_vp_neg(v(w(W), Ms), Objs, Pers, Mood) --> { verb_sense(W, V), ( Objs \== [] ; \+ adj_sense(W, _) ) }, !,
    g_dont(Pers, Mood), [V], g_mods(Ms).
g_vp_neg(v(w(W), Ms), [], Pers, Mood) --> { adj_sense(W, A) }, !, g_be(Pers, Mood), [not], g_mods(Ms), [A].
g_vp_neg(v(H, Ms), _, Pers, Mood) --> g_be(Pers, Mood), [not, a], g_np_bare(H, Ms).

g_head_as_predicate(w(W), Ms, Objs, Pers, Mood) -->
    { verb_sense(W, V), ( Objs \== [] ; \+ adj_sense(W, _) ; Mood == base ) }, !,
    g_verb(V, Pers, Mood), g_mods(Ms).
g_head_as_predicate(w(W), Ms, [], Pers, Mood) --> { adj_sense(W, A) }, !, g_be(Pers, Mood), g_mods(Ms), [A].
g_head_as_predicate(H, Ms, _, Pers, Mood) --> g_be(Pers, Mood), [a], g_np_bare(H, Ms).

g_objects([]) --> [].
g_objects([O]) --> !, g_np(O, object).
g_objects([O|Os]) --> g_np(O, object), [and], g_objects(Os).

g_pps([]) --> [].
g_pps([pp(P, NP)|Ps]) --> { preposition(P, E) }, [E], g_np(NP, object), g_pps(Ps).

% noun phrases: modifiers before the noun, "pi" groups after it
g_np(np(w(P), []), Role) --> { pronoun(P, E0) }, !, { Role == object, P == mi -> E = me ; E = E0 }, [E].
g_np(np(H, Ms), _) --> ( { no_article(H, Ms) } -> [] ; [the] ), g_np_bare(H, Ms).

no_article(_, Ms) :- member(M, Ms), ( memberchk(M, [ni, mute, ale, tu, wan]) ; pronoun(M, _) ; M = name(_) ), !.
no_article(c(Ws), _) :- compound(Ws, E), ( sub_atom(E, 0, _, _, 'the ') ; E == now ), !.

g_np_bare(_, Ms) --> { memberchk(name(N), Ms) }, !, [N].     % jan Ali: Ali
g_np_bare(H, Ms) --> { partition([M]>>(M = pi(_)), Ms, Pis, Simple) },
    g_mods(Simple), g_head_noun(H, Simple), g_pis(Pis).

g_head_noun(c(Ws), _) --> { compound(Ws, E) }, [E].
g_head_noun(w(W), Ms) --> { noun_sense(W, N0), ( memberchk(mute, Ms) -> atom_concat(N0, s, N) ; N = N0 ) }, [N].

g_mods([]) --> [].
g_mods([M|Ms]) --> { pronoun(M, _) }, !, { M == mi -> E = my ; M == sina -> E = your ; E = their }, [E], g_mods(Ms).
g_mods([M|Ms]) --> { adj_sense(M, A) }, [A], g_mods(Ms).

g_pis([]) --> [].
g_pis([pi(NP)|Ps]) --> [of], g_np(NP, object), g_pis(Ps).

% the little words of English
g_be(i, statement) --> !, [am].
g_be(you, statement) --> !, [are].
g_be(plural, statement) --> !, [are].
g_be(_, statement) --> !, [is].
g_be(_, command) --> [be].
g_be(_, base) --> [be].
g_aux(third) --> !, [does].
g_aux(_) --> [do].
g_dont(third, statement) --> !, ['does not'].
g_dont(_, statement) --> !, ['do not'].
g_dont(_, _) --> ['do not'].
g_verb(V, third, statement) --> !, { third_person(V, V3) }, [V3].
g_verb(V, _, _) --> [V].

third_person(V, V3) :-
    atomic_list_concat([First|Rest], ' ', V),
    (   First == have -> F3 = has
    ;   sub_atom(First, _, 1, 0, Last), memberchk(Last, [s, h, x, o]) -> atom_concat(First, es, F3)
    ;   atom_concat(First, s, F3)
    ),
    atomic_list_concat([F3|Rest], ' ', V3).

noun_sense(W, N) :- word(W, N, _, _), N \== '-', !.
noun_sense(W, N) :- word(W, _, _, N), N \== '-', !.
noun_sense(W, W).
verb_sense(W, V) :- word(W, _, V, _), V \== '-'.
adj_sense(W, A) :- word(W, _, _, A), A \== '-'.
