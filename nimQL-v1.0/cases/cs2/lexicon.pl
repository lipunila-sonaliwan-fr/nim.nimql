% CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
% lexicon.pl: words of toki pona with English glosses
%   word(Word, Noun, Verb, Adjective): '-' when the word has no such use
:- module(lexicon, [word/4, compound/2, pronoun/2, preposition/2, preverb/2, particle/1, content/1]).

word(ala,    nothing,   '-',          no).
word(ale,    everything,'-',          all).
word(anpa,   bottom,    '-',          low).
word(awen,   '-',       stay,         remaining).
word(ijo,    thing,     '-',          '-').
word(ike,    evil,      '-',          bad).
word(jan,    person,    '-',          human).
word(jo,     '-',       have,         '-').
word(kala,   fish,      '-',          '-').
word(kalama, sound,     'make noise', loud).
word(kama,   event,     come,         coming).
word(kasi,   plant,     '-',          '-').
word(kili,   fruit,     '-',          '-').
word(kon,    air,       breathe,      '-').
word(lape,   sleep,     sleep,        sleeping).
word(lawa,   head,      lead,         main).
word(lili,   '-',       '-',          small).
word(lipu,   book,      '-',          '-').
word(lukin,  eye,       see,          visual).
word(ma,     land,      '-',          outdoor).
word(mama,   parent,    '-',          '-').
word(meli,   woman,     '-',          female).
word(mije,   man,       '-',          male).
word(moku,   food,      eat,          '-').
word(mun,    moon,      '-',          '-').
word(musi,   game,      play,         fun).
word(mute,   quantity,  '-',          many).
word(nasa,   '-',       '-',          strange).
word(nasin,  way,       '-',          '-').
word(ni,     this,      '-',          this).
word(nimi,   name,      '-',          '-').
word(olin,   love,      love,         '-').
word(ona,    '-',       '-',          '-').
word(pali,   work,      make,         working).
word(pan,    bread,     '-',          '-').
word(pilin,  feeling,   feel,         '-').
word(pini,   end,       finish,       finished).
word(pona,   goodness,  fix,          good).
word(seli,   fire,      heat,         hot).
word(seme,   what,      '-',          which).
word(sewi,   sky,       '-',          high).
word(sike,   circle,    '-',          round).
word(sin,    '-',       renew,        new).
word(sitelen,picture,   draw,         '-').
word(sona,   knowledge, know,         wise).
word(soweli, animal,    '-',          '-').
word(suli,   '-',       grow,         big).
word(suno,   sun,       shine,        bright).
word(telo,   water,     wash,         wet).
word(tenpo,  time,      '-',          '-').
word(toki,   language,  speak,        '-').
word(tomo,   house,     '-',          domestic).
word(tu,     '-',       divide,       two).
word(utala,  fight,     fight,        '-').
word(uta,    mouth,     '-',          oral).
word(waso,   bird,      '-',          '-').
word(wan,    '-',       unite,        one).
word(wawa,   strength,  '-',          strong).
word(wile,   desire,    want,         '-').
word(kute,   ear,       hear,         '-').
word(kepeken,'-',       use,          '-').
word(lon,    '-',       exist,        true).
word(tawa,   '-',       go,           moving).
word(tan,    origin,    '-',          '-').
word(sama,   '-',       '-',          same).
word(loje,   '-',       '-',          red).
word(laso,   '-',       '-',          'blue or green').
word(jelo,   '-',       '-',          yellow).
word(walo,   '-',       '-',          white).
word(pimeja, darkness,  '-',          black).

% fixed expressions, read as one noun
compound([tomo, tawa], car).
compound([jan, pona], friend).
compound([jan, lili], child).
compound([ma, tomo], city).
compound([tenpo, pini], 'the past').
compound([tenpo, kama], 'the future').
compound([tenpo, ni], now).
compound([telo, nasa], alcohol).
compound([kala, lili], 'small fish').

pronoun(mi, 'I').
pronoun(sina, you).
pronoun(ona, 'he or she').

preposition(lon, in).
preposition(tawa, to).
preposition(tan, from).
preposition(kepeken, with).
preposition(sama, like).

preverb(wile, want).
preverb(kama, become).
preverb(awen, 'keep on').
preverb(sona, 'know how').
preverb(pini, finish).

particle(P) :- memberchk(P, [li, e, la, pi, o, en, anu, taso]).

content(W) :- word(W, _, _, _), \+ particle(W).
content(W) :- pronoun(W, _).
