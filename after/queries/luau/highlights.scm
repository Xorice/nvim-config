; extends
; Older Luau grammars parse the declaration modifier as an identifier.
((ERROR (identifier) @keyword)
  (#eq? @keyword "const"))
