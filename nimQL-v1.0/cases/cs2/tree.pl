% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% tree.pl: draws a parse tree with box-drawing characters
:- module(tree, [draw/1]).

draw(T) :- label(T, L, Kids), writeln(L), draw_kids(Kids, '').

draw_kids([], _).
draw_kids([K], P) :- !, branch(K, P, '└── ', '    ').
draw_kids([K|Ks], P) :- branch(K, P, '├── ', '│   '), draw_kids(Ks, P).

branch(K, P, Mark, Next) :-
    label(K, L, Kids), format("~w~w~w~n", [P, Mark, L]),
    atom_concat(P, Next, P1), draw_kids(Kids, P1).

% label(+Node, -Label, -Children): what to show for each kind of node
label(la(C, S), 'sentence with context (la)', [ctx(C), S]).
label(ctx(C), context, [C]).
label(cl(S, Ps), clause, [subj(S)|Ps]).
label(cmd(Ps), 'command (o)', Ps).
label(subj(S), subject, [S]).
label(pro(P), P, []).
label(and(A, B), 'and (en)', [A, B]).
label(np(H, Ms), 'noun phrase', [H|Ms]).
label(c(Ws), L, []) :- atomic_list_concat(Ws, ' ', L).
label(w(W), W, []).
label(name(N), L, []) :- format(atom(L), "~w (name)", [N]).
label(pi(NP), pi, [NP]).
label(pred(V, Os, Ps), 'predicate (li)', Kids) :- findall(o(O), member(O, Os), K1), append([V|K1], Ps, Kids).
label(pp(P, NP), L, [NP]) :- format(atom(L), "preposition ~w", [P]).
label(o(O), 'object (e)', [O]).
label(v(H, Ms), verb, [H|Ms]).
label(not(V), 'negation (ala)', [V]).
label(pv(PV, V), L, [V]) :- format(atom(L), "preverb ~w", [PV]).
label(yesno(W), L, []) :- format(atom(L), "question: ~w ala ~w", [W, W]).
label(A, A, []) :- atomic(A).
