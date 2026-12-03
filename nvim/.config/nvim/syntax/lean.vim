if exists('b:current_syntax')
  finish
endif

" 撇号可以出现在 Lean 标识符中，例如 map'。
syntax iskeyword @,48-57,_,39

syntax keyword leanDeclaration abbrev axiom class def example inductive instance lemma opaque structure theorem
syntax keyword leanCommand end export import mutual namespace open prelude section set_option universe variable
syntax keyword leanCommand attribute declare_syntax_cat elab elab_rules infix infixl infixr macro macro_rules notation postfix prefix syntax
syntax keyword leanModifier noncomputable partial private protected scoped unsafe
syntax keyword leanKeyword by calc catch do else finally for fun have if in let match return show then try where with
syntax keyword leanSort Prop Sort Type
syntax keyword leanPlaceholder sorry
syntax match leanDirective /#\%(check\|eval\|print\|reduce\|synth\)\>/

syntax match leanOperator /:=\|=>\|->\|[=<>+*\/^%&|!?~:-]\|[∀∃λ→←↔∧∨¬≠≤≥∈∉∘×]/
syntax match leanDelimiter /[()\[\]{},;⟨⟩]/
syntax region leanIdentifier start=/«/ end=/»/ oneline
syntax match leanNumber /\<\d\%(_\?\d\)*\%(\.\d\%(_\?\d\)*\)\?\>/
syntax match leanNumber /\<0\%(x\x\%(_\?\x\)*\|o\o\%(_\?\o\)*\|b[01]\%(_\?[01]\)*\)\>/
syntax match leanEscape /\\./ contained
syntax region leanString start=/"/ skip=/\\./ end=/"/ contains=leanEscape
syntax region leanString start=/\<r\z(#*\)"/ end=/"\z1/
syntax match leanCharacter /\k\@<!'\%([^'\\]\|\\.\)'/ contains=leanEscape

syntax keyword leanTodo TODO FIXME XXX contained
syntax match leanComment /--.*/ contains=leanTodo,@Spell
syntax region leanBlockComment start=+/-+ end=+-/+ contains=leanBlockComment,leanTodo,@Spell
syntax sync minlines=200

highlight default link leanDeclaration Statement
highlight default link leanCommand Keyword
highlight default link leanModifier StorageClass
highlight default link leanKeyword Keyword
highlight default link leanSort Type
highlight default link leanPlaceholder Todo
highlight default link leanDirective PreProc
highlight default link leanOperator Operator
highlight default link leanDelimiter Delimiter
highlight default link leanIdentifier Identifier
highlight default link leanNumber Number
highlight default link leanEscape SpecialChar
highlight default link leanString String
highlight default link leanCharacter Character
highlight default link leanTodo Todo
highlight default link leanComment Comment
highlight default link leanBlockComment Comment

let b:current_syntax = 'lean'
