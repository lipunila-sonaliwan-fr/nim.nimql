```
   _._   
 o|- -|o This project is licensed under CC BY-NC-SA 4.0 international license.
  ( l )  http://sonaliwan.fr - SIRET 13033319800013
    =    Author: jean-marc "jihem" quere 2026          
```

[![NimQL](nimql.png)](https://lipunila.sonaliwan.fr)

# nimQL (Nim)
> Lab'Oratoire / Project magenta – Laboratory of Cognitive and Social Psycholinguistics
> https://lipunila.sonaliwan.fr – metalab(at)sonaliwan.fr (french)

Multithreaded Prolog with modules, written in Nim: IDE (editor, control structure diagram in the style of
jGRASP, debugger), interactive console, language server (LSP), uniform database access
(SQLite, DuckDB and SQL Server through its mssql extension, Firebird, ODBC), FFI, native and Lexis+ packages,
generation of executables with Zig (console, GUI, system library; Linux x64, macOS arm64,
Windows x64).

**IMPORTANT**\
To run the applications, you must first extract the 7-Zip archives: linOS.7z (creates a "linOS" folder), macOS.7z (creates a "macOS" folder), winOS.7z (creates a "winOS" folder) and zig.7z (creates a "zig" folder). **Do not touch the ttf.7z file.**. All the missing *.7z files are available in the **Releases (Latest)** section (in the column on the right side of this webpage).

## Documentation

- [Progressive manual](src/nimql/MANUAL_nimQL.md): the language, then the packages and the tools, in 24 chapters,
  each with its folder of examples (`src/nimql/examples/01_hello` to `22_puzzles`).
- [User guide](src/nimql/GUIDE_nimQL.md) and [package documentation](src/nimql/doc/README.md).

## Building

Requirements: Nim 2.2.4 or later. No other nimble dependency (without network access: `nimble --offline <task>`).

```sh
nimble all           # nimql (IDE), nimqlrt (console), nimqlgen (generation)
nimble test          # conformance tests
nimble examples      # examples of the manual (src/nimql/examples/*/main.pl)
```

| Task | Effect |
|---|---|
| `nimble console` | `nimqlrt`: REPL, `--lsp`, `--doc`, `--tests` |
| `nimble ide` | `nimql`: development environment |
| `nimble generator` | `nimqlgen`: application generation |
| `nimble rtc` | C runtime of the generated applications (`rtcnimql/`, three targets; several minutes) |
| `nimble distribution` | copies `zig/`, `linOS/`, `macOS/`, `winOS/`, `ttf/`, `LICENCES/` from a wdlexis+ distribution (`WDLEXIS=folder`) |
| `nimble app` | macOS: `nimql.app` bundle (IDE in `Contents/MacOS`, `nimqlgen`, `zig/`, `rtcnimql/`, `linOS/`, `macOS/`, `winOS/`, `tools/`, `ttf.7z`, `licenses.7z`, `LICENSE.md` in `Contents/Resources`) |
| `nimble icons` | Windows: icon (`src/ressources/nimql.ico`) and version information of `nimql.exe`, `nimqlrt.exe`, `nimqlgen.exe` (COFF objects in `src/ressources/windows/`, already provided) |
| `nimble docs` | markdown documentation of the packages (`src/nimql/doc/`) |
| `nimble cpackage` | native package example in C (Zig) |
| `nimble atoms` | regenerates the table of constant atoms (after adding `A"..."` in the sources) |

## Running

- `./nimqlrt` (top level), `./nimqlrt file.pl -g main`, `./nimqlrt --lsp`.
- `./nimql [folder]`: the IDE needs the `ttf/` fonts and SDL3 (`linOS/`, `macOS/` or
  `winOS/`) next to the executable, or in the folder named by `WDGUI_PATH` (`nimble distribution`).
- Generation: `./nimqlgen project --type=console|gui|library --targets=linux-x64,macos-arm64,windows-x64`
  with `zig/` and `rtcnimql/` next to the executable (`nimble distribution`, `nimble rtc`).

![](nimql-ide.png)

## Layout

- `src/nimql/`: engine, predicates, packages, debugger, LSP, generation; documentation in
  [OVERVIEW.md](src/nimql/OVERVIEW.md), [GUIDE_nimQL.md](src/nimql/GUIDE_nimQL.md),
  [MANUAL_nimQL.md](src/nimql/MANUAL_nimQL.md) and [doc/README.md](src/nimql/doc/README.md); examples, tests,
  C header of native packages (`include/nimql.h`).
- `src/nimqlrt.nim`, `src/nimqlide.nim`, `src/nimqlgen.nim`, `src/nimqlapp.nim` (runtime
  of the generated applications).
- `src/lexis/`, `src/ide/`, `src/wdgui/`, `src/paquets/`: reused wdlexis+ modules (Lexis+ interpreter,
  editor, graphical interface, packages, database drivers, Zig toolchain). Their internal comments are
  those of wdlexis+; the texts that nimQL shows (dialogs, tooltips, messages) are in English.
- `tools/`: `rtc_nimql.nim` (C runtime), `atoms_nimql.pl`, `compat/` (macOS cross-compilation).

## License

nimQL: CC BY-NC-SA 4.0 (Creative Commons Attribution - NonCommercial - ShareAlike
4.0 International), https://creativecommons.org/licenses/by-nc-sa/4.0/

Third-party libraries loaded at run time (SDL3, DuckDB, SQLite, OpenSSL...) and Zig keep their own
licenses (LICENSES.7z folder).

### One more thing!
A small gesture that can—hugely—help us out... [Caffeine is important for a team of neurodivergent individuals: ASD, ADHD, GAD, gifted IQ and highly/exceptionally gifted (members of **mensa.fr** and **triplenine.org**).]

[![Buy Me a Coffee](buymeacoffe-eng.png)](https://buymeacoffee.com/sonaliwan.fr)
