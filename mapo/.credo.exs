# Solo los avisos de modularidad de la 30a (docs/desarrollo.md, "Avisos de
# tamaño y complejidad"); el estilo lo decide `mix format`.
%{
  configs: [
    %{
      name: "default",
      files: %{included: ["lib/"], excluded: []},
      checks: %{
        enabled: [
          {Credo.Check.Refactor.CyclomaticComplexity, [max_complexity: 12]},
          {Credo.Check.Refactor.Nesting, [max_nesting: 3]},
          {Credo.Check.Refactor.FunctionArity, [max_arity: 6]},
          {Credo.Check.Refactor.LongQuoteBlocks, [max_line_count: 150]}
        ]
      }
    }
  ]
}
