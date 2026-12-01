# Sample — author a Solution Blueprint (Java)

**Teaches:** the same as [the Dart sample](../README.md) — authoring a TomSpecs
specification end to end through the typed facade: write, serialise both
renditions, round-trip, validate, and read a real diagnostic.
**Phase:** 2 (Solution Blueprint) of `tom_specs_project_flow.md`.
**Language:** Java, on `tom_som_java_v0` and `tom_som_java_runtime`.

A port of `../bin/author_solution_blueprint.dart`, step for step.

## Prerequisites

* JDK 17 or later and Maven 3.9 or later (`mvn -v`).
* A checkout of `tom_ai/ai_build`. The Java artifacts,
  `io.github.al-the-bear:tom_som_java_runtime` and
  `io.github.al-the-bear:tom_som_java_v0`, are **not on Maven Central** (the
  non-Dart runtimes are not published), so they come from the local Maven
  repository: install both from the checkout first, the runtime before the
  facade that depends on it. Neither has dependencies of its own.

## Run it

```bash
(cd ../../../tom_som_java_runtime && mvn -q install)
(cd ../../../tom_som_java_v0 && mvn -q install)
mvn -q compile exec:java
```

The installs are needed once per model version; `run_all_samples.sh` does them
once per run. The pom's two dependency versions are the checkout's
(`tom_som_java_runtime/pom.xml`, `tom_som_java_v0/pom.xml`): a pom left on an
older version resolves that version's jar from the local repository instead,
an older object model that refuses the newer documents of the checkout. `exec:java` comes from `exec-maven-plugin`, which Maven fetches
like any other plugin the first time. The pom passes the checkout to the program
as the system property `tomspecs.checkout` (`${project.basedir}/../../..`), so it
finds the files it reads wherever Maven is started.

## What you should see

What the Dart sample prints, except two lines, so the port has its own
[`expected_output.txt`](expected_output.txt): the port runs the checkout's
runtime at model 1.13, where the Dart sample resolves the published
`tom_som_dart_runtime` ^1.12.2. The object model version reads 1.13, not 1.12,
and the Markdown rendition has 26 lines, not 22: the 1.13 emitter follows each
of the two operational metrics' headings with its `linked` marker (SOM §11.11)
and a blank line. The two renditions in `build/` differ from the Dart sample's
in the same places: the model version stamp and the two markers.

The facade jar ships the model as a file in the checkout, not inside the jar:
the port reads `tom_som_java_v0/meta/spec_model.meta.json`.
