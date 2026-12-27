/// The `tom_som` bridged-library building block (`llm_and_d4rt_tools.md` §5).
///
/// Wraps the generated [TomSomRuntimeBridge] and [TomSomBridge] registrations as a reusable
/// [BridgedLibrary] so a scope — chiefly the `spec` scope
/// (`llm_and_d4rt_tools.md` §5) — can expose the complete `tom_som` document
/// API (generic runtime + reflection + typed `tom_som_dart_v0`) to a sandboxed
/// script. Binding it to the *live controller* (change log / undo) is the
/// `spec` scope's concern; this block exposes the bridged surface itself.
library;

import 'package:tom_som_dart_scripting/tom_som_dart_scripting.dart'
    show TomSomRuntimeBridge;

import '../../dartscript.b.dart';
import 'package:tom_spec_engine_scripting/tom_spec_engine_scripting.dart';

/// The canonical name of the `tom_som` bridged-library block.
const String somLibraryName = 'tom_som';

/// Returns the reusable [BridgedLibrary] that registers the full generated
/// `tom_som` D4rt surface on an interpreter: the runtime's bridges
/// ([TomSomRuntimeBridge], generated in tom_som_dart_scripting) and the typed
/// v0 facade's ([TomSomBridge], generated here).
BridgedLibrary somBridgedLibrary() => BridgedLibrary(somLibraryName, (d4rt) {
  TomSomRuntimeBridge.register(d4rt);
  TomSomBridge.register(d4rt);
});
