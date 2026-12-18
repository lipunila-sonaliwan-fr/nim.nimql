% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% lips.pl - LIPS benchmark (naive reverse of a 30-element list = 496 inferences)

app([], L, L).
app([H|T], L, [H|R]) :- app(T, L, R).

nrev([], []).
nrev([H|T], R) :- nrev(T, RT), app(RT, [H], R).

range(N, N, [N]) :- !.
range(I, N, [I|T]) :- I1 is I + 1, range(I1, N, T).

% N reversals of the list L
loop(0, _) :- !.
loop(N, L) :- nrev(L, _), N1 is N - 1, loop(N1, L).

% the same loop without work, to subtract its cost
dummy(0) :- !.
dummy(N) :- N1 is N - 1, dummy(N1).

bench(N) :-
    range(1, 30, L),
    statistics(cputime, T0), loop(N, L),
    statistics(cputime, T1), dummy(N),
    statistics(cputime, T2),
    T is (T1 - T0) - (T2 - T1),
    LIPS is 496 * N / T,
    format("~d iterations, ~3f s, ~0f LIPS~n", [N, T, LIPS]).
