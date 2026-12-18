% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% sir.pl: the SIR epidemic model, integrated with the Runge-Kutta method (order 4)
:- module(sir, [simulate/4, peak/3, final_size/2, final_size_theory/2]).

%! derivative(+Beta, +Gamma, +State, -Derivative) is det.
%  State = s(S, I, R), fractions of the population.
derivative(B, G, s(S, I, _), d(DS, DI, DR)) :-
    Inf is B * S * I,
    Rec is G * I,
    DS is -Inf,
    DI is Inf - Rec,
    DR is Rec.

% one step of Runge-Kutta 4: X(t + h) from X(t)
rk4(B, G, H, X0, X) :-
    derivative(B, G, X0, K1),
    move(X0, K1, H / 2, X1), derivative(B, G, X1, K2),
    move(X0, K2, H / 2, X2), derivative(B, G, X2, K3),
    move(X0, K3, H, X3),     derivative(B, G, X3, K4),
    X0 = s(S0, I0, R0),
    K1 = d(A1, B1, C1), K2 = d(A2, B2, C2), K3 = d(A3, B3, C3), K4 = d(A4, B4, C4),
    S is S0 + H / 6 * (A1 + 2 * A2 + 2 * A3 + A4),
    I is I0 + H / 6 * (B1 + 2 * B2 + 2 * B3 + B4),
    R is R0 + H / 6 * (C1 + 2 * C2 + 2 * C3 + C4),
    X = s(S, I, R).

move(s(S, I, R), d(DS, DI, DR), F, s(S1, I1, R1)) :-
    S1 is S + F * DS, I1 is I + F * DI, R1 is R + F * DR.

%! simulate(+R0, +Gamma, +Days, -Points) is det.
%  Points: list of p(Day, S, I, R), one per day; I(0) = 0.1 % of the population.
simulate(R0, G, Days, Points) :-
    B is R0 * G,
    H = 0.1,
    Steps is round(Days / H),
    I0 = 0.001, S0 is 1 - I0,
    run(0, Steps, H, B, G, s(S0, I0, 0.0), Points).

run(K, N, _, _, _, s(S, I, R), [p(D, S, I, R)]) :- K >= N, !, D is K // 10.
run(K, N, H, B, G, X, Points) :-
    (   K mod 10 =:= 0
    ->  X = s(S, I, R), D is K // 10, Points = [p(D, S, I, R)|Ps]
    ;   Points = Ps
    ),
    rk4(B, G, H, X, X1),
    K1 is K + 1,
    run(K1, N, H, B, G, X1, Ps).

%! peak(+Points, -Day, -Infected) is det.
peak(Points, Day, Imax) :-
    aggregate_all(max(I, D), member(p(D, _, I, _), Points), max(Imax, Day)).

%! final_size(+Points, -Z) is det: fraction of the population infected at the end.
final_size(Points, Z) :- last(Points, p(_, _, _, R)), Z = R.

%! final_size_theory(+R0, -Z) is det: solution of Z = 1 - exp(-R0 * Z), by Newton's method.
final_size_theory(R0, 0.0) :- R0 =< 1, !.
final_size_theory(R0, Z) :- newton(R0, 0.9, 0, Z).

newton(R0, Z0, K, Z) :-
    F is Z0 - 1 + exp(-R0 * Z0),
    DF is 1 - R0 * exp(-R0 * Z0),
    Z1 is Z0 - F / DF,
    (   ( abs(Z1 - Z0) < 1.0e-12 ; K > 50 ) -> Z = Z1
    ;   K1 is K + 1, newton(R0, Z1, K1, Z)
    ).
