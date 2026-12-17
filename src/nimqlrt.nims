# CC BY-NC-SA 4.0 - jean-marc "jihem" quere 2026
# nimQL: no Nim call stack (stackTrace), which halves the speed of the engine loop;
# Prolog recursion does not use the Nim stack (continuations).
switch("stackTrace", "off")
switch("lineTrace", "off")
