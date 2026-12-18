% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% main.pl - case study 3: reinforcement learning with the experience stored and processed in DuckDB
:- use_module(world).
:- initialization(main, main).

gamma(0.95).

% ---------------------------------------------------------------- 1. exploring: random episodes
% episode(+Policy, +Number, -Transitions, -Steps, -Return, -Outcome)
episode(Policy, N, Ts, Steps, Return, Outcome) :-
    start(P), run(Policy, N, P, 0, 0, Ts, Steps, Return, Outcome).

run(_, _, _, 60, G, [], 60, G, timeout) :- !.
run(Policy, N, P, K, G, [t(N, K, S, A, R, S2, Done)|Ts], Steps, Return, Outcome) :-
    choose(Policy, P, A),
    step(P, A, R, Next),
    state_id(P, S),
    G1 is G + R, K1 is K + 1,
    (   Next = done(P1)
    ->  state_id(P1, S2), Done = true, Ts = [], Steps = K1, Return = G1,
        ( R > 0 -> Outcome = goal ; Outcome = trap )
    ;   state_id(Next, S2), Done = false,
        run(Policy, N, Next, K1, G1, Ts, Steps, Return, Outcome)
    ).

choose(random, _, A) :- actions(As), random_member(A, As).
choose(greedy, P, A) :- state_id(P, S), ( policy(S, A) -> true ; choose(random, P, A) ).

:- dynamic policy/2.

% the transitions go to a CSV file, that DuckDB loads in one statement
explore(C, Episodes) :-
    setup_call_cleanup(open('experience.csv', write, Out),
        ( format(Out, "episode,step,s,a,r,s2,done~n", []),
          forall(between(1, Episodes, N),
                 ( episode(random, N, Ts, _, _, _),
                   forall(member(t(E, K, S, A, R, S2, D), Ts),
                          format(Out, "~d,~d,~d,~w,~w,~d,~w~n", [E, K, S, A, R, S2, D])) )) ),
        close(Out)),
    db_execute(C, 'CREATE OR REPLACE TABLE experience AS SELECT * FROM read_csv_auto(''experience.csv'')').

% ---------------------------------------------------------------- 2. learning: Q-iteration in SQL
learn(C, MaxIter) :-
    % the experience, summarized: how often each (s, a) led to each (s2, done), and the mean reward
    db_execute(C, 'CREATE OR REPLACE TABLE model AS
                   SELECT s, a, s2, done, count(*) AS n, avg(r) AS r
                   FROM experience GROUP BY s, a, s2, done'),
    db_execute(C, 'CREATE OR REPLACE TABLE visits AS SELECT s, a, sum(n) AS total FROM model GROUP BY s, a'),
    db_execute(C, 'CREATE OR REPLACE TABLE q AS SELECT s, a, 0.0 AS v FROM visits'),
    db_execute(C, 'CREATE OR REPLACE TABLE training(iteration INTEGER, delta DOUBLE, start_value DOUBLE)'),
    gamma(G),
    format(atom(Update),
      'CREATE OR REPLACE TABLE q_new AS
       WITH best AS (SELECT s, max(v) AS v FROM q GROUP BY s)
       SELECT m.s, m.a,
              sum(m.n * (m.r + ~w * CASE WHEN m.done THEN 0 ELSE coalesce(best.v, 0) END)) / any_value(t.total) AS v
       FROM model m JOIN visits t ON t.s = m.s AND t.a = m.a
       LEFT JOIN best ON best.s = m.s2
       GROUP BY m.s, m.a', [G]),
    start(P0), state_id(P0, S0),
    iterate(C, Update, S0, 1, MaxIter).

iterate(C, Update, S0, I, Max) :-
    db_execute(C, Update),
    db_value(C, 'SELECT max(abs(n.v - o.v)) FROM q_new n JOIN q o USING (s, a)', [], Delta),
    db_execute(C, 'CREATE OR REPLACE TABLE q AS SELECT * FROM q_new'),
    db_value(C, 'SELECT max(v) FROM q WHERE s = ?', [S0], V0),
    db_execute(C, 'INSERT INTO training VALUES (?, ?, ?)', [I, Delta, V0]),
    (   ( Delta < 1.0e-4 ; I >= Max )
    ->  format("Q-iteration: ~d iterations, last change ~6f, value of the start ~2f~n", [I, Delta, V0])
    ;   I1 is I + 1, iterate(C, Update, S0, I1, Max)
    ).

% the greedy policy: for each state, the action of highest value (arg_max in DuckDB)
extract_policy(C, Policy) :-
    retractall(policy(_, _)),
    findall(S-A, db_query(C, 'SELECT s, arg_max(a, v) FROM q GROUP BY s ORDER BY s', [], row(S, A)), Policy),
    forall(member(S-A, Policy), assertz(policy(S, A))).

% ---------------------------------------------------------------- 3. evaluating both policies
evaluate(C, Name, Episodes) :-
    forall(between(1, Episodes, N),
           ( episode(Name, N, _, Steps, Return, Outcome),
             db_execute(C, 'INSERT INTO evaluation VALUES (?, ?, ?, ?, ?)', [Name, N, Steps, Return, Outcome]) )).

% ---------------------------------------------------------------- 4. charts (matplotlexis)
charts(C) :-
    findall(I-D, db_query(C, 'SELECT iteration, delta FROM training ORDER BY iteration', [], row(I, D)), L),
    pairs_keys_values(L, Is, Ds),
    lexis_package(matplotlexis, Plt),
    lexis_call(Plt, figure, [[figsize-[7, 3]]], _),
    lexis_call(Plt, plot, [Is, Ds, [color-'#03AF5C', lw-2]], _),
    lexis_call(Plt, yscale, [log], _),
    lexis_call(Plt, title, ['Q-iteration in DuckDB: largest change of Q per iteration'], _),
    lexis_call(Plt, xlabel, [iteration], _), lexis_call(Plt, grid, [true, [alpha-0.3]], _),
    lexis_call(Plt, savefig, ['convergence.png', [dpi-110]], _),
    findall(P-R, db_query(C, 'SELECT policy, 100.0 * avg(CASE WHEN outcome = ''goal'' THEN 1 ELSE 0 END)
                              FROM evaluation GROUP BY policy ORDER BY policy', [], row(P, R)), Rs),
    pairs_keys_values(Rs, Ps, Vs),
    lexis_call(Plt, figure, [[figsize-[4.5, 3]]], _),
    lexis_call(Plt, bar, [Ps, Vs, [color-['#03AF5C', '#B0B6C3']]], _),
    lexis_call(Plt, ylabel, ['episodes reaching the goal (%)'], _),
    lexis_call(Plt, ylim, [0, 100], _),
    lexis_call(Plt, savefig, ['success.png', [dpi-110]], _).

% ---------------------------------------------------------------- main
main :-
    set_random(seed(2026)),
    ( exists_file('rl.duckdb') -> delete_file('rl.duckdb') ; true ),
    db_connect(duckdb, 'rl.duckdb', C),
    explore(C, 3000),
    db_value(C, 'SELECT count(*) FROM experience', [], NT),
    db_value(C, 'SELECT count(DISTINCT episode) FROM experience', [], NE),
    format("experience: ~D transitions from ~D random episodes~n", [NT, NE]),
    learn(C, 200),
    extract_policy(C, Policy),
    writeln('learned policy:'), show_grid(Policy),
    db_execute(C, 'CREATE TABLE evaluation(policy VARCHAR, episode INTEGER, steps INTEGER, total DOUBLE, outcome VARCHAR)'),
    db_transaction(C, ( evaluate(C, random, 500), evaluate(C, greedy, 500) )),
    writeln('evaluation (500 episodes each):'),
    forall(db_query(C, 'SELECT policy, round(100.0 * avg(CASE WHEN outcome = ''goal'' THEN 1 ELSE 0 END), 1),
                               round(100.0 * avg(CASE WHEN outcome = ''trap'' THEN 1 ELSE 0 END), 1),
                               round(avg(steps), 1), round(avg(total), 2)
                        FROM evaluation GROUP BY policy ORDER BY policy', [], row(P, G, T, S, R)),
           format("  ~w~t~10|goal ~w %~t~24|trap ~w %~t~37|~w steps~t~50|return ~w~n", [P, G, T, S, R])),
    charts(C),
    db_disconnect(C),
    writeln('rl.duckdb, convergence.png and success.png written').
