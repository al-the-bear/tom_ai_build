# Changelog

## 0.1.0

- The TomSpecs scripting plane as a package of its own, out of
  `tom_spec_engine`: the scope model and `ScopeRegistry`, the `spec` scope
  over the `SpecController` port (`SpecApi`, `SpecModelApi`,
  `SpecSearchApi`), the `files` scope over `SpecFileFacade`, and the
  `ScriptTools`, `DocTools` and `FileTools` with `FileScriptStore`. It
  depends on `tom_d4rt` and `tom_som_dart_runtime` only, so a host of the
  scripting plane resolves no Tom Brain package and nothing that reaches
  `tom_core_agentic`. `tom_spec_engine` depends on it and re-exports it.
