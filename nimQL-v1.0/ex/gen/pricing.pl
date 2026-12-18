% pricing.pl: business rules, compiled into a shared library
:- module(pricing, [price/3, category/2]).

base_price(book, 12.0).
base_price(ebook, 7.5).
base_price(course, 49.0).

category(Age, child)  :- Age < 12, !.
category(Age, senior) :- Age >= 65, !.
category(_, adult).

discount(child, 0.5).
discount(senior, 0.3).
discount(adult, 0.0).

% price(+Product, +Age, -Price)
price(Product, Age, Price) :-
    base_price(Product, Base),
    category(Age, Cat),
    discount(Cat, D),
    Price is round(Base * (1 - D) * 100) / 100.
