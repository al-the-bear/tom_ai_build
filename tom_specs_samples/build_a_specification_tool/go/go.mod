module github.com/al-the-bear/tom_ai_build/tom_specs_samples/build_a_specification_tool/go

go 1.21

require (
	github.com/al-the-bear/tom_ai_build/tom_som_go_runtime v0.0.0
	github.com/al-the-bear/tom_ai_build/tom_som_go_v0 v0.0.0
)

// The non-Dart runtimes are not published: the module proxy holds v1.0.0 and is
// not updated. The sample runs on the checkout's modules, so the versions above
// are placeholders: a Go workspace over the checkout (README, Run it) supplies
// the modules whatever version the facade requires of the runtime.
replace (
	github.com/al-the-bear/tom_ai_build/tom_som_go_runtime => ../../../tom_som_go_runtime
	github.com/al-the-bear/tom_ai_build/tom_som_go_v0 => ../../../tom_som_go_v0
)
