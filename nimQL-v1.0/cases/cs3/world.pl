% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% world.pl: a windy grid world. The agent starts at S and must reach G; X are walls,
% T is a trap. Each move costs 1; G gives +20, T gives -20 and both end the episode.
% The wind: with probability 0.2 the agent slips to a side instead of going straight.
:- module(world, [cell/3, start/1, actions/1, step/4, state_id/2, id_state/2, size/2, show_grid/1]).

grid([ "S . . . X . . .",
       ". X X . X . T .",
       ". . . . . . X .",
       ". X T X X . . .",
       ". . . . X . X G",
       "X X . . . . . ." ]).

size(W, H) :- grid(Rows), length(Rows, H), Rows = [R|_], split_string(R, " ", "", Cs), length(Cs, W).

cell(X, Y, C) :-
    grid(Rows), nth0(Y, Rows, Row), split_string(Row, " ", "", Cs),
    nth0(X, Cs, S), atom_string(C, S).

start(X-Y) :- cell(X, Y, 'S'), !.
actions([up, down, left, right]).

state_id(X-Y, Id) :- size(W, _), Id is Y * W + X.
id_state(Id, X-Y) :- size(W, _), X is Id mod W, Y is Id // W.

delta(up, 0, -1).  delta(down, 0, 1).  delta(left, -1, 0).  delta(right, 1, 0).
sides(up, left, right).  sides(down, left, right).
sides(left, up, down).   sides(right, up, down).

% step(+State, +Action, -Reward, -Next): Next is done(Pos) when the episode ends
step(P, A, R, Next) :-
    random(U),
    sides(A, S1, S2),
    (   U < 0.1 -> Move = S1
    ;   U < 0.2 -> Move = S2
    ;   Move = A
    ),
    move(P, Move, P1),
    cell_at(P1, C),
    (   C == 'G' -> R = 20, Next = done(P1)
    ;   C == 'T' -> R = -20, Next = done(P1)
    ;   R = -1, Next = P1
    ).

move(X-Y, A, P1) :-
    delta(A, DX, DY), X1 is X + DX, Y1 is Y + DY, size(W, H),
    (   X1 >= 0, X1 < W, Y1 >= 0, Y1 < H, \+ cell(X1, Y1, 'X')
    ->  P1 = X1-Y1
    ;   P1 = X-Y                               % a wall or the border: the agent stays
    ).

cell_at(X-Y, C) :- cell(X, Y, C).

% show_grid(+Policy): the grid, with an arrow per free cell (Policy: a list of Id-Action)
show_grid(Policy) :-
    size(W, H), H1 is H - 1, W1 is W - 1,
    forall(between(0, H1, Y),
           ( forall(between(0, W1, X),
                    ( cell(X, Y, C), state_id(X-Y, Id),
                      (   memberchk(C, ['X', 'G', 'T']) -> Sym = C
                      ;   memberchk(Id-A, Policy) -> arrow(A, Sym)
                      ;   Sym = '?'
                      ),
                      format(" ~w", [Sym]) )),
             nl )).

arrow(up, '↑').  arrow(down, '↓').  arrow(left, '←').  arrow(right, '→').
