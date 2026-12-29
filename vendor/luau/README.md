# Luau Tree-sitter sources

Based on [tree-sitter-luau at a8914d6](https://github.com/tree-sitter-grammars/tree-sitter-luau/tree/a8914d6c1fc5131f8e1c13f769fa704c9f5eb02f).
The scanner and metadata are upstream files. The expanded grammar includes
rules from @muniftanjim/tree-sitter-lua 0.0.19. Both MIT licenses are included.

Local changes in `src/grammar.json` cover const declarations and functions,
condition bindings, read/write table members, nested typeof types, generic
function types, explicit call type arguments, type packs and defaults,
leading union/intersection operators and @native functions. The const token
aliases local so the existing Luau queries capture both declaration forms.

Keep generated C and shared libraries out of this directory. The installer
copies the inputs to a temporary directory and runs Tree-sitter there.
When changing inputs, bump the revision in `lua/bread/luau_parser.lua` and run
`nvim --headless -u NONE -l scripts/treesitter-smoke.lua`.
