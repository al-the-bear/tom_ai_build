# tom_som_c_runtime — generic TomSpecs SOM runtime in C.
#
# `make`          builds the static + shared library and the pkg-config file
# `make test`     builds + runs the conformance harness against the shared corpus
# `make unit`     builds + runs the standalone unit tests (no corpus needed)
# `make install`  installs headers, libraries, and the .pc file under PREFIX
# `make dist`     packages the source tree into a versioned tarball
# `make clean`    removes build artefacts

# VERSION is the TomSpecs model version. It is realigned by the packaging hook
# (`tomspecs :som-generate`, tom_specs_clitool) so the runtime, the generated facade,
# and the emitted pkg-config file all agree on one version.
VERSION := 1.31.1

CC      ?= gcc
AR      ?= ar
CFLAGS  ?= -std=c11 -Wall -Wextra -O2
PICFLAGS := -fPIC
INCLUDE := -Iinclude
# -MMD -MP emit per-object .d files listing every header each .o depends on, so
# editing a header recompiles its dependents. Without this the build silently
# links objects compiled against different struct layouts (ABI mismatch).
DEPFLAGS := -MMD -MP

# Install layout (GNU-standard; DESTDIR-aware for staged / packaged installs).
PREFIX       ?= /usr/local
INCLUDEDIR   ?= $(PREFIX)/include
LIBDIR       ?= $(PREFIX)/lib
PKGCONFIGDIR ?= $(LIBDIR)/pkgconfig

NAME := tom_som_c_runtime

# The build folder; another one keeps a second build apart (e.g. a scratch
# build beside the default one).
BUILD ?= build

SRC := $(wildcard src/*.c)
OBJ := $(patsubst src/%.c,$(BUILD)/%.o,$(SRC))
# Position-independent objects for the shared library (separate suffix so the
# static and shared builds never share objects with different flags).
PICOBJ := $(patsubst src/%.c,$(BUILD)/%.pic.o,$(SRC))
DEP := $(OBJ:.o=.d) $(PICOBJ:.o=.d) $(BUILD)/conformance.d

STATIC := $(BUILD)/lib$(NAME).a
SHARED := $(BUILD)/lib$(NAME).so
# soname carries only the major version (ABI compatibility boundary).
SONAME := lib$(NAME).so.$(firstword $(subst ., ,$(VERSION)))
# Apple's ld spells the soname option -install_name; GNU ld uses -soname.
ifeq ($(shell uname -s),Darwin)
SONAME_FLAG := -Wl,-install_name,$(SONAME)
else
SONAME_FLAG := -Wl,-soname,$(SONAME)
endif
PC     := $(BUILD)/$(NAME).pc

HARNESS := $(BUILD)/conformance
CORPUS ?= ../tom_som_conformance/corpus
HEADERS := $(wildcard include/*.h)

# Standalone unit tests (each links the static lib; no corpus needed).
UNIT_SRC  := $(wildcard tests/*_test.c) tests/facade_editability.c
UNIT_BIN  := $(patsubst tests/%.c,$(BUILD)/%,$(UNIT_SRC))
DEP += $(UNIT_BIN:=.d)

.PHONY: all test unit unit-bins unit-list memcheck clean install dist FORCE

all: $(STATIC) $(SHARED) $(PC)

FORCE:

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/%.o: src/%.c | $(BUILD)
	$(CC) $(CFLAGS) $(DEPFLAGS) $(INCLUDE) -c $< -o $@

$(BUILD)/%.pic.o: src/%.c | $(BUILD)
	$(CC) $(CFLAGS) $(PICFLAGS) $(DEPFLAGS) $(INCLUDE) -c $< -o $@

$(STATIC): $(OBJ)
	$(AR) rcs $@ $(OBJ)

$(SHARED): $(PICOBJ)
	$(CC) -shared $(SONAME_FLAG) -o $@ $(PICOBJ)

# pkg-config metadata; Version tracks the TomSpecs model version. Regenerated on
# every build (FORCE) so an install-time PREFIX override is reflected in the .pc.
$(PC): FORCE | $(BUILD)
	@printf '%s\n' \
	  'prefix=$(PREFIX)' \
	  'exec_prefix=$${prefix}' \
	  'libdir=$(LIBDIR)' \
	  'includedir=$(INCLUDEDIR)' \
	  '' \
	  'Name: $(NAME)' \
	  'Description: Generic TomSpecs object-model runtime (C).' \
	  'Version: $(VERSION)' \
	  'Libs: -L$${libdir} -l$(NAME)' \
	  'Cflags: -I$${includedir}' \
	  > $@

$(HARNESS): tests/conformance.c $(STATIC)
	$(CC) $(CFLAGS) $(DEPFLAGS) -MF $(BUILD)/conformance.d $(INCLUDE) tests/conformance.c $(STATIC) -o $@

$(BUILD)/%: tests/%.c $(STATIC) | $(BUILD)
	$(CC) $(CFLAGS) $(DEPFLAGS) -MF $@.d $(INCLUDE) $< $(STATIC) -o $@

test: $(HARNESS)
	$(HARNESS) $(CORPUS)

unit: $(UNIT_BIN)
	@rc=0; for t in $(UNIT_BIN); do echo "== $$t =="; $$t || rc=1; done; exit $$rc

# The unit binaries built but not run, and their list: testkit :test runs each
# on its own and records its result for testkit.
unit-bins: $(UNIT_BIN)

unit-list:
	@echo $(UNIT_BIN)

# Leak check: every unit binary and the conformance harness under the
# platform's leak checker — `leaks --atExit` on macOS (Apple clang's
# AddressSanitizer has no leak detection), else valgrind. Without either it
# says so and passes: a skip, not a check. A finding prints the checker's
# report. AddressSanitizer + UBSan (memory errors, not leaks) is a separate
# build: make clean && make CFLAGS="-std=c11 -Wall -Wextra -O1 -g
# -fsanitize=address,undefined" unit test.
MEMCHECK_LOG := $(BUILD)/memcheck.log
memcheck: $(UNIT_BIN) $(HARNESS)
	@if [ "$$(uname -s)" = Darwin ] && command -v leaks >/dev/null 2>&1; then \
	  check='leaks --quiet --atExit --'; \
	elif command -v valgrind >/dev/null 2>&1; then \
	  check='valgrind --quiet --leak-check=full --errors-for-leak-kinds=definite --error-exitcode=1'; \
	else \
	  echo "memcheck: skipped (no leak checker: leaks on macOS, valgrind elsewhere)"; exit 0; \
	fi; \
	rc=0; \
	for t in $(UNIT_BIN) "$(HARNESS) $(CORPUS)"; do \
	  if $$check ./$$t >$(MEMCHECK_LOG) 2>&1; then echo "  ok    $$t"; \
	  else echo "  LEAK  $$t"; cat $(MEMCHECK_LOG); rc=1; fi; \
	done; \
	exit $$rc

# Install headers, the static + shared libraries (with the versioned soname
# symlinks), and the pkg-config file. Honours DESTDIR for staged packaging.
install: all
	install -d $(DESTDIR)$(INCLUDEDIR) $(DESTDIR)$(LIBDIR) $(DESTDIR)$(PKGCONFIGDIR)
	install -m 0644 $(HEADERS) $(DESTDIR)$(INCLUDEDIR)/
	install -m 0644 $(STATIC) $(DESTDIR)$(LIBDIR)/
	install -m 0755 $(SHARED) $(DESTDIR)$(LIBDIR)/lib$(NAME).so.$(VERSION)
	ln -sf lib$(NAME).so.$(VERSION) $(DESTDIR)$(LIBDIR)/$(SONAME)
	ln -sf $(SONAME) $(DESTDIR)$(LIBDIR)/lib$(NAME).so
	install -m 0644 $(PC) $(DESTDIR)$(PKGCONFIGDIR)/

# Source distribution tarball, versioned by the model version.
DIST := $(NAME)-$(VERSION)
DIST_FILES := Makefile \
  $(wildcard README.md LICENSE CHANGELOG.md readme_howtointegrate.md)
DIST_DIRS := src include tests
dist:
	rm -rf $(BUILD)/$(DIST) $(BUILD)/$(DIST).tar.gz
	mkdir -p $(BUILD)/$(DIST)
	cp -r $(DIST_DIRS) $(DIST_FILES) $(BUILD)/$(DIST)/
	tar -czf $(BUILD)/$(DIST).tar.gz -C $(BUILD) $(DIST)
	rm -rf $(BUILD)/$(DIST)

clean:
	rm -rf $(BUILD)

-include $(DEP)
