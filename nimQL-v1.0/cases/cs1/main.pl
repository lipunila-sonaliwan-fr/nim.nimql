% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% main.pl - case study 1: an epidemic model computed in Prolog, charts drawn by matplotlexis,
% a PDF report with notes written by the program, and the charts on screen (GUI application).
:- use_module(sir).
:- initialization(main, main).

gamma(0.1).                                  % recovery rate: 10 days of infection on average
baseline(2.5).                               % basic reproduction number of the reference scenario
sweep([1.2, 1.5, 2.0, 2.5, 3.0, 4.0]).

% ---------------------------------------------------------------- computations
scenario(R0, row(R0, Day, Peak, Final, Theory)) :-
    gamma(G), simulate(R0, G, 800, Ps),
    peak(Ps, Day, Peak), final_size(Ps, Final), final_size_theory(R0, Theory).

results(Rows) :- sweep(L), maplist(scenario, L, Rows).

columns(Points, Days, S, I, R) :-
    findall(D, member(p(D, _, _, _), Points), Days),
    findall(X, member(p(_, X, _, _), Points), S),
    findall(X, member(p(_, _, X, _), Points), I),
    findall(X, member(p(_, _, _, X), Points), R).

% ---------------------------------------------------------------- charts (matplotlexis)
chart_curves(Plt, Note) :-
    baseline(R0), gamma(G), simulate(R0, G, 200, Ps),
    columns(Ps, Days, S, I, R), peak(Ps, PD, PI),
    lexis_call(Plt, figure, [[figsize-[7.2, 3.6]]], _),
    lexis_call(Plt, plot, [Days, S, [label-'susceptible', color-'#2C58DD', lw-2]], _),
    lexis_call(Plt, plot, [Days, I, [label-'infected', color-'#EC605F', lw-2]], _),
    lexis_call(Plt, plot, [Days, R, [label-'recovered', color-'#03AF5C', lw-2]], _),
    format(atom(Peak), "peak: day ~d, ~1f %", [PD, PI * 100]),
    X2 is PD + 60, Y2 is PI + 0.1,
    lexis_call(Plt, annotate, [Peak, [PD, PI], [xytext-[X2, Y2], arrowprops-[arrowstyle-'->', color-'#0B1A4F']]], _),
    format(atom(T), "SIR model, R0 = ~1f, infectious period 10 days", [R0]),
    lexis_call(Plt, title, [T], _),
    lexis_call(Plt, xlabel, ['day'], _), lexis_call(Plt, ylabel, ['fraction of the population'], _),
    lexis_call(Plt, ylim, [-0.02, 1.22], _),
    lexis_call(Plt, legend, [[loc-'upper center', ncol-3]], _), lexis_call(Plt, grid, [true, [alpha-0.3]], _),
    lexis_call(Plt, text, [0.97, 0.5, Note, [transform-axes, ha-right, fontsize-7.5, color-'#6B707A']], _),
    lexis_call(Plt, savefig, ['fig_curves.png', [dpi-120]], _),
    lexis_call(Plt, savefig, ['fig_curves.pdf'], _).

chart_sweep(Plt) :-
    gamma(G), sweep(L),
    lexis_call(Plt, figure, [[figsize-[7.2, 3.6]]], _),
    forall(member(R0, L),
           ( simulate(R0, G, 200, Ps), columns(Ps, Days, _, I, _),
             format(atom(Lab), "R0 = ~1f", [R0]),
             lexis_call(Plt, plot, [Days, I, [label-Lab, lw-1.6]], _) )),
    lexis_call(Plt, title, ['Infected over time: the higher R0, the earlier and higher the peak'], _),
    lexis_call(Plt, xlabel, ['day'], _), lexis_call(Plt, ylabel, ['infected'], _),
    lexis_call(Plt, legend, [], _), lexis_call(Plt, grid, [true, [alpha-0.3]], _),
    lexis_call(Plt, savefig, ['fig_sweep.png', [dpi-120]], _).

chart_final(Plt, Rows) :-
    findall(R0, member(row(R0, _, _, _, _), Rows), Xs),
    findall(F, member(row(_, _, _, F, _), Rows), Fs),
    findall(X, ( between(101, 400, K), X is K / 100 ), Xt),
    maplist([X, Z]>>final_size_theory(X, Z), Xt, Zt),
    maplist([X, H]>>(H is 1 - 1 / X), Xt, Herd),
    lexis_call(Plt, figure, [[figsize-[7.2, 3.6]]], _),
    lexis_call(Plt, plot, [Xt, Zt, [label-'theory: z = 1 - exp(-R0 z)', color-'#0B1A4F', lw-1.5]], _),
    lexis_call(Plt, plot, [Xt, Herd, [label-'herd immunity threshold 1 - 1/R0', color-'#F2B33D', ls-'--']], _),
    lexis_call(Plt, scatter, [Xs, Fs, [label-'simulation (RK4)', color-'#EC605F', s-40, zorder-3]], _),
    lexis_call(Plt, title, ['Final size of the epidemic: simulation and theory'], _),
    lexis_call(Plt, xlabel, ['R0'], _), lexis_call(Plt, ylabel, ['fraction ever infected'], _),
    lexis_call(Plt, legend, [[loc-'lower right']], _), lexis_call(Plt, grid, [true, [alpha-0.3]], _),
    lexis_call(Plt, savefig, ['fig_final.png', [dpi-120]], _).

% ---------------------------------------------------------------- synthesis notes (computed)
notes(Rows, Notes) :-
    baseline(R0B), memberchk(row(R0B, Day, Peak, Final, Theory), Rows),
    Gap is abs(Final - Theory) * 100,
    Herd is (1 - 1 / R0B) * 100,
    Over is Final * 100 - Herd,
    aggregate_all(max(E), ( member(row(_, _, _, F, T), Rows), E is abs(F - T) * 100 ), MaxGap),
    memberchk(row(1.5, D15, P15, _, _), Rows),
    Ratio is Peak / P15,
    format(atom(N1), "With **R0 = ~1f**, the epidemic peaks on **day ~d**, with **~1f %** of the population infected at the same time.", [R0B, Day, Peak * 100]),
    format(atom(N2), "In the end, **~1f %** of the population has been infected; the theory predicts ~2f %: the simulation is off by only ~3f points.", [Final * 100, Theory * 100, Gap]),
    format(atom(N3), "The epidemic overshoots the herd immunity threshold (~1f %) by **~1f points**: infections continue after the threshold is passed.", [Herd, Over]),
    format(atom(N4), "Bringing R0 down from 2.5 to 1.5 divides the peak by **~1f** and delays it from day ~d to day ~d.", [Ratio, Day, D15]),
    format(atom(N5), "Over the six scenarios, simulation and theory never differ by more than ~3f points.", [MaxGap]),
    Notes = [N1, N2, N3, N4, N5].

% ---------------------------------------------------------------- the report (publication)
table_md(Rows, Md) :-
    findall(L, ( member(row(R0, D, P, F, T), Rows),
                 format(atom(L), "| ~1f | ~d | ~1f % | ~1f % | ~1f % |~n", [R0, D, P * 100, F * 100, T * 100]) ), Ls),
    atomic_list_concat(['| R0 | Peak day | Peak infected | Final size (simulation) | Final size (theory) |\n|---:|---:|---:|---:|---:|\n'|Ls], Md).

report(Rows, Notes) :-
    table_md(Rows, Table),
    findall(B, ( member(N, Notes), atom_concat('- ', N, B0), atom_concat(B0, '\n', B) ), Bullets),
    atomic_list_concat(Bullets, NotesMd),
    format(atom(Md),
"# The SIR model

An epidemic spreads in a population of fixed size, divided into three groups: the **susceptible** (S), the **infected** (I) and the **recovered** (R), as fractions of the population. Each infected person meets and infects others at the rate beta, and recovers at the rate gamma:

> dS/dt = -beta S I,   dI/dt = beta S I - gamma I,   dR/dt = gamma I

The basic reproduction number **R0 = beta / gamma** is the number of people that one infected person infects in a fully susceptible population. Here gamma = 0.1 (ten days of infection on average) and 0.1 % of the population is infected on day 0.

## Synthesis

~w
## The reference scenario

![The three groups over time, for R0 = 2.5](fig_curves.png)

## Six scenarios

~w
![The infected for each value of R0](fig_sweep.png)

## Simulation and theory

The final size z of an epidemic (the fraction of the population ever infected) obeys z = 1 - exp(-R0 z). The program solves this equation with Newton's method and compares it with the end of each simulation. The small gap observed for the lowest R0 comes from the 0.1 % of infected people at the start, which the theory neglects: when the epidemic grows slowly, this initial seed weighs more.

![Final size: theory (line) and simulations (points)](fig_final.png)

## Method

The equations are integrated by the Runge-Kutta method of order 4 with a step of 0.1 day, in Prolog (module `sir`). The charts are drawn by the `matplotlexis` library of lexis.lib, this report is laid out by the `publication` package of Lexis+, and every figure and sentence of the synthesis was computed by the program.
", [NotesMd, Table]),
    lexis_package(publication, Pub),
    lexis_call(Pub, pdf, ['report.pdf', Md,
                          [titre='An epidemic in Prolog', soustitre='The SIR model, simulated and explained',
                           auteur='nimQL case study 1', format=a4, numeroter=true,
                           pied='nimQL case study 1|{chapitre}|page {page} of {pages}']], Info),
    memberchk(pages-N, Info),
    format("report.pdf: ~d pages~n", [N]).

% ---------------------------------------------------------------- main
main :-
    results(Rows),
    format("~w~t~6|~w~t~16|~w~t~28|~w~t~40|~w~n", ['R0', 'peak day', 'peak (%)', 'final (%)', 'theory (%)']),
    forall(member(row(R0, D, P, F, T), Rows),
           ( P1 is P * 100, F1 is F * 100, T1 is T * 100,
             format("~1f~t~6|~d~t~16|~1f~t~28|~2f~t~40|~2f~n", [R0, D, P1, F1, T1]) )),
    notes(Rows, Notes),
    nl, forall(member(N, Notes), ( atomic_list_concat(Parts, '**', N), atomic_list_concat(Parts, Plain), format("* ~w~n", [Plain]) )),
    lexis_package(matplotlexis, Plt),
    Notes = [_, _, _, _, _], baseline(R0B), memberchk(row(R0B, _, _, FB, TB), Rows),
    format(atom(Plain2), "final size: ~1f % (theory ~1f %)", [FB * 100, TB * 100]),
    chart_curves(Plt, Plain2),
    chart_sweep(Plt),
    chart_final(Plt, Rows),
    writeln('charts: fig_curves.png (and .pdf), fig_sweep.png, fig_final.png'),
    report(Rows, Notes),
    (   catch(console_window(minimized), _, fail)      % in a GUI application: show the charts
    ->  lexis_call(Plt, show, [], _)
    ;   true
    ).
